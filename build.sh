#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VERSION="v2.6"
APP_NAME="Skylight-${VERSION}.app"
ZIP_NAME="Skylight-${VERSION}-macOS-Universal.zip"
BUILD_DIR="$ROOT_DIR/build"
APP_DIR="$BUILD_DIR/$APP_NAME"
ZIP_PATH="$BUILD_DIR/$ZIP_NAME"
STAGE_DIR="$BUILD_DIR/.Skylight-${VERSION}.staging"
MACOS_DIR="$STAGE_DIR/Contents/MacOS"
RESOURCES_DIR="$STAGE_DIR/Contents/Resources"
EXECUTABLE="$MACOS_DIR/Skylight"
HELPER_SRC="$ROOT_DIR/Sources/Helper/skylight-pmset.c"
HELPER_DST="$RESOURCES_DIR/skylight-pmset"
MIN_MACOS="13.0"

echo "Building Skylight ${VERSION} (Universal macOS ${MIN_MACOS}+)..."
rm -rf "$STAGE_DIR"
mkdir -p "$BUILD_DIR" "$MACOS_DIR" "$RESOURCES_DIR"

# 1. Build tightly scoped privileged pmset helper (Universal Binary)
HELPER_ARM="$BUILD_DIR/skylight-pmset-arm64"
HELPER_X86="$BUILD_DIR/skylight-pmset-x86_64"
rm -f "$HELPER_ARM" "$HELPER_X86"

clang -O2 -Wall -Wextra -arch arm64 -mmacosx-version-min="${MIN_MACOS}" "$HELPER_SRC" -o "$HELPER_ARM"
if clang -O2 -Wall -Wextra -arch x86_64 -mmacosx-version-min="${MIN_MACOS}" "$HELPER_SRC" -o "$HELPER_X86" 2>/dev/null; then
  lipo -create -output "$HELPER_DST" "$HELPER_ARM" "$HELPER_X86"
  rm -f "$HELPER_ARM" "$HELPER_X86"
  echo "Built Universal helper: skylight-pmset"
else
  mv "$HELPER_ARM" "$HELPER_DST"
  rm -f "$HELPER_X86"
  echo "Built arm64 helper: skylight-pmset"
fi
chmod 755 "$HELPER_DST"

# 2. Build main Skylight Swift binary (Universal Binary)
ARM_BIN="$BUILD_DIR/Skylight-arm64"
X86_BIN="$BUILD_DIR/Skylight-x86_64"
rm -f "$ARM_BIN" "$X86_BIN"

SWIFT_CACHE_DIR="${TMPDIR:-/tmp}/skylight-v2-swift-module-cache"
mkdir -p "$SWIFT_CACHE_DIR"

swiftc \
  -module-cache-path "$SWIFT_CACHE_DIR" \
  -parse-as-library \
  -O \
  -target "arm64-apple-macosx${MIN_MACOS}" \
  -lsqlite3 \
  "$ROOT_DIR"/Sources/DaikinAir/*.swift \
  -o "$ARM_BIN"

if swiftc \
  -module-cache-path "$SWIFT_CACHE_DIR" \
  -parse-as-library \
  -O \
  -target "x86_64-apple-macosx${MIN_MACOS}" \
  -lsqlite3 \
  "$ROOT_DIR"/Sources/DaikinAir/*.swift \
  -o "$X86_BIN" 2>/dev/null; then
  lipo -create -output "$EXECUTABLE" "$ARM_BIN" "$X86_BIN"
  rm -f "$ARM_BIN" "$X86_BIN"
  echo "Created Universal Binary (arm64 + x86_64, macOS ${MIN_MACOS}+)."
else
  mv "$ARM_BIN" "$EXECUTABLE"
  rm -f "$X86_BIN"
  echo "Created arm64 Binary (macOS ${MIN_MACOS}+)."
fi

cp "$ROOT_DIR/Resources/Info.plist" "$STAGE_DIR/Contents/Info.plist"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
cp "$ROOT_DIR/Resources/AppIcon-warm.png" "$RESOURCES_DIR/AppIcon-warm.png"
cp "$ROOT_DIR/Resources/AppIcon-aurora.png" "$RESOURCES_DIR/AppIcon-aurora.png"
cp "$ROOT_DIR/Resources/Sponsor-Alipay.jpg" "$RESOURCES_DIR/Sponsor-Alipay.jpg"
cp "$ROOT_DIR/Resources/Sponsor-WeChat.jpg" "$RESOURCES_DIR/Sponsor-WeChat.jpg"

rm -rf "$APP_DIR"
mv "$STAGE_DIR" "$APP_DIR"
codesign --force --sign - "$APP_DIR/Contents/Resources/skylight-pmset"
codesign --force --sign - "$APP_DIR"
touch "$APP_DIR"

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [ -x "$LSREGISTER" ]; then
  "$LSREGISTER" -f "$APP_DIR" >/dev/null 2>&1 || true
fi

rm -f "$ZIP_PATH"
ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$ZIP_PATH"

echo "Built: $APP_DIR"
echo "Archive: $ZIP_PATH"
echo "Run with: open \"$APP_DIR\""

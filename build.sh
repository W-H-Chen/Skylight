#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VERSION="v$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT_DIR/Resources/Info.plist")"
[[ "$VERSION" =~ ^v[0-9]+(\.[0-9]+)+$ ]] || exit 1
APP_NAME="Skylight-${VERSION}.app"
ZIP_NAME="Skylight-${VERSION}-macOS-Universal.zip"
BUILD_DIR="${SKYLIGHT_BUILD_DIR:-$ROOT_DIR/build}"
APP_DIR="$BUILD_DIR/$APP_NAME"
ZIP_PATH="$BUILD_DIR/$ZIP_NAME"
STAGE_DIR="$BUILD_DIR/.Skylight-${VERSION}.staging.app"
MACOS_DIR="$STAGE_DIR/Contents/MacOS"
RESOURCES_DIR="$STAGE_DIR/Contents/Resources"
EXECUTABLE="$MACOS_DIR/Skylight"
SIGN_ID="${SKYLIGHT_SIGN_ID:--}"
mode_flags=()
if [[ "${SKYLIGHT_LOCAL_DEVELOPMENT:-0}" == 1 ]]; then
  mode_flags=(-D SKYLIGHT_LOCAL_DEVELOPMENT)
fi
HELPER_DST="$MACOS_DIR/SkylightLid"
PMSET_DST="$RESOURCES_DIR/skylight-pmset"
LABEL=local.daikin.air.ha-menu.lid
MIN_MACOS="13.0"

echo "Building Skylight ${VERSION} (Universal macOS ${MIN_MACOS}+)..."
rm -rf "$STAGE_DIR"
mkdir -p "$BUILD_DIR" "$MACOS_DIR" "$RESOURCES_DIR"

mkdir -p "$STAGE_DIR/Contents/Library/LaunchDaemons"
cp "$ROOT_DIR/Resources/$LABEL.plist" "$STAGE_DIR/Contents/Library/LaunchDaemons/"
# The host stays compatible with macOS 13. Only the widget needs 27.3.
if [[ ! -d "$(xcrun --show-sdk-path)/System/Library/Frameworks/ActivityKit.framework" ]]; then
  echo "Building Skylight with Live Activities requires the macOS 27.3 SDK or newer." >&2
  exit 1
fi
# 2. Build main Skylight Swift binary (Universal Binary)
ARM_BIN="$BUILD_DIR/Skylight-arm64"
X86_BIN="$BUILD_DIR/Skylight-x86_64"
rm -f "$ARM_BIN" "$X86_BIN"

SWIFT_CACHE_DIR="${TMPDIR:-/tmp}/skylight-v2-swift-module-cache"
mkdir -p "$SWIFT_CACHE_DIR"

swiftc -j 5 ${mode_flags[@]+"${mode_flags[@]}"} \
  -module-cache-path "$SWIFT_CACHE_DIR" \
  -parse-as-library \
  -O \
  -target "arm64-apple-macosx${MIN_MACOS}" \
  -lsqlite3 \
  "$ROOT_DIR"/Sources/DaikinAir/*.swift \
  -o "$ARM_BIN"

# Some CLT installations ship only ARM slices of the sole back-deployment archive.
# Omit that unusable archive only when the Intel driver would otherwise ignore it.
intel_flags=()
packs="$(xcrun --find swiftc | sed 's:/bin/swiftc$:/lib/swift/macosx/libswiftCompatibilityPacks.a:')"
if [[ -f "$packs" ]] && ! lipo -verify_arch x86_64 "$packs"; then
  intel_flags=(-runtime-compatibility-version none)
fi
swiftc -j 5 ${mode_flags[@]+"${mode_flags[@]}"} \
  ${intel_flags[@]+"${intel_flags[@]}"} \
  -module-cache-path "$SWIFT_CACHE_DIR" \
  -parse-as-library \
  -O \
  -target "x86_64-apple-macosx${MIN_MACOS}" \
  -lsqlite3 \
  "$ROOT_DIR"/Sources/DaikinAir/*.swift \
  -o "$X86_BIN"
lipo -create -output "$EXECUTABLE" "$ARM_BIN" "$X86_BIN"
rm -f "$ARM_BIN" "$X86_BIN"
for arch in arm64 x86_64; do
  flags=()
  if [[ "$arch" == x86_64 ]]; then flags=(${intel_flags[@]+"${intel_flags[@]}"}); fi
  swiftc -O ${mode_flags[@]+"${mode_flags[@]}"} -module-cache-path "$SWIFT_CACHE_DIR" \
    -target "$arch-apple-macosx$MIN_MACOS" ${flags[@]+"${flags[@]}"} \
    "$ROOT_DIR/Sources/DaikinAir/LidService.swift" "$ROOT_DIR/Sources/Helper/main.swift" \
    -o "$BUILD_DIR/Lid-$arch"
done
lipo -create -output "$HELPER_DST" "$BUILD_DIR/Lid-arm64" "$BUILD_DIR/Lid-x86_64"
rm -f "$BUILD_DIR/Lid-arm64" "$BUILD_DIR/Lid-x86_64"

widget="$STAGE_DIR/Contents/PlugIns/SkylightLive.appex"
widget_src="$ROOT_DIR/Sources/IslandWidget"
mkdir -p "$widget/Contents/MacOS"
cp "$widget_src/Info.plist" "$widget/Contents/Info.plist"
for key in CFBundleShortVersionString CFBundleVersion; do
  value="$(/usr/libexec/PlistBuddy -c "Print :$key" "$ROOT_DIR/Resources/Info.plist")"
  /usr/libexec/PlistBuddy -c "Add :$key string $value" "$widget/Contents/Info.plist"
done
for arch in arm64 x86_64; do
  swiftc -O -parse-as-library -application-extension -strict-concurrency=complete -warnings-as-errors \
    -module-cache-path "$SWIFT_CACHE_DIR" -target "$arch-apple-macosx27.3" \
    "$ROOT_DIR"/Sources/DaikinAir/Island{State,Details}.swift "$widget_src/IslandWidget.swift" \
    -o "$BUILD_DIR/SkylightLive-$arch"
done
lipo -create -output "$widget/Contents/MacOS/SkylightLive" "$BUILD_DIR"/SkylightLive-{arm64,x86_64}
rm -f "$BUILD_DIR"/SkylightLive-{arm64,x86_64}
codesign --force --options runtime --sign "$SIGN_ID" --entitlements "$widget_src/Sandbox.entitlements" "$widget"

clang -O2 -Wall -Wextra -mmacosx-version-min="$MIN_MACOS" \
  -arch arm64 -arch x86_64 \
  "$ROOT_DIR/Sources/Helper/skylight-pmset.c" \
  -o "$PMSET_DST"
chmod 755 "$PMSET_DST"

for binary in "$EXECUTABLE" "$HELPER_DST" "$PMSET_DST"; do
  archs=" $(lipo -archs "$binary") "
  [[ "$archs" == *" arm64 "* && "$archs" == *" x86_64 "* ]] || exit 1
done

cp "$ROOT_DIR/Resources/Info.plist" "$STAGE_DIR/Contents/Info.plist"
cp -R "$ROOT_DIR/Resources/CLI" "$RESOURCES_DIR/"
chmod 755 "$RESOURCES_DIR"/CLI/*.command
cp -R "$ROOT_DIR/Resources/Guide" "$RESOURCES_DIR/"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
cp "$ROOT_DIR"/Resources/AppIcon-{night,pearl,breeze,sunrise}.png "$RESOURCES_DIR/"
cp "$ROOT_DIR/Resources/Sponsor-Alipay.jpg" "$RESOURCES_DIR/Sponsor-Alipay.jpg"
cp "$ROOT_DIR/Resources/Sponsor-WeChat.jpg" "$RESOURCES_DIR/Sponsor-WeChat.jpg"

codesign --force --options runtime --sign "$SIGN_ID" --identifier "$LABEL" "$HELPER_DST"
codesign --force --options runtime --sign "$SIGN_ID" --identifier "local.daikin.air.ha-menu.pmset" "$PMSET_DST"
digest="$(shasum -a 256 "$HELPER_DST" | awk '{print $1}')"
pmset_digest="$(shasum -a 256 "$PMSET_DST" | awk '{print $1}')"
/usr/libexec/PlistBuddy -c "Add :SkylightHelperSHA256 string $digest" "$STAGE_DIR/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :SkylightPmsetSHA256 string $pmset_digest" "$STAGE_DIR/Contents/Info.plist"
codesign --force --options runtime --sign "$SIGN_ID" "$STAGE_DIR"
codesign --verify --strict --deep "$STAGE_DIR"
rm -rf "$APP_DIR"
mv "$STAGE_DIR" "$APP_DIR"
touch "$APP_DIR"

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [[ "${SKYLIGHT_REGISTER:-1}" == 1 && -x "$LSREGISTER" ]]; then
  "$LSREGISTER" -f "$APP_DIR" >/dev/null 2>&1 || true
fi

rm -f "$ZIP_PATH"
ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$ZIP_PATH"

echo "Built: $APP_DIR"
echo "Archive: $ZIP_PATH"
echo "Run with: open \"$APP_DIR\""

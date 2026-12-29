#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
name="Skylight-v$version"
build="${SKYLIGHT_BUILD_DIR:-build}"
archive="$build/$name-macOS-Universal.zip"
ditto -x -k "$archive" "$scratch"
app="$scratch/$name.app"
info="$app/Contents/Info.plist"
label=local.daikin.air.ha-menu.lid
daemon="$app/Contents/Library/LaunchDaemons/$label.plist"
plutil -lint "$info" "$daemon"
[[ "$(plutil -extract Label raw "$daemon")" == "$label" ]]
[[ "$(plutil -extract BundleProgram raw "$daemon")" == Contents/MacOS/SkylightLid ]]
/usr/libexec/PlistBuddy -c "Print :MachServices:$label" "$daemon" | grep -qx true
codesign -dv "$app/Contents/MacOS/SkylightLid" 2>&1 | grep -Fx "Identifier=$label"
[[ ! -e "$app/Contents/Resources/skylight-sleep-guard" ]]
codesign --verify --strict --deep --verbose=2 "$app"
for key in CFBundleShortVersionString CFBundleVersion LSMinimumSystemVersion CFBundleIdentifier; do
  expected="$(/usr/libexec/PlistBuddy -c "Print :$key" Resources/Info.plist)"
  [[ "$expected" == "$(/usr/libexec/PlistBuddy -c "Print :$key" "$info")" ]]
  echo "$key = $expected"
done
widget="$app/Contents/PlugIns/SkylightLive.appex"
wi="$widget/Contents/Info.plist"
plutil -lint "$wi"
[[ "$(plutil -extract NSSupportsLiveActivities raw "$info")" == true ]]
[[ "$(plutil -extract NSExtension.NSExtensionPointIdentifier raw "$wi")" == com.apple.widgetkit-extension ]]
[[ "$(plutil -extract CFBundleIdentifier raw "$wi")" == "$(plutil -extract CFBundleIdentifier raw "$info").live" ]]
for key in CFBundleShortVersionString CFBundleVersion; do
  [[ "$(plutil -extract "$key" raw "$wi")" == "$(plutil -extract "$key" raw "$info")" ]]
done
for arch in arm64 x86_64; do
  codesign -d --arch "$arch" --entitlements - --xml "$widget" > "$scratch/widget.plist"
  plutil -lint "$scratch/widget.plist"
  [[ "$(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.app-sandbox' "$scratch/widget.plist")" == true ]]
  otool -arch "$arch" -l "$app/Contents/MacOS/Skylight" > "$scratch/load-commands"
  grep -A2 'cmd LC_LOAD_WEAK_DYLIB' "$scratch/load-commands" | grep 'ActivityKit.framework'
done
for file in MacOS/Skylight MacOS/SkylightLid Resources/skylight-pmset PlugIns/SkylightLive.appex/Contents/MacOS/SkylightLive; do
  binary="$app/Contents/$file"
  cmp "$binary" "$build/$name.app/Contents/$file"
  archs=" $(lipo -archs "$binary") "
  echo "$file $archs"
  [[ "$archs" == *" arm64 "* && "$archs" == *" x86_64 "* ]]
  codesign --verify --all-architectures --strict "$binary"
done
expected="$(/usr/libexec/PlistBuddy -c 'Print :SkylightHelperSHA256' "$info")"
[[ "$expected" == "$(shasum -a 256 "$app/Contents/MacOS/SkylightLid" | awk '{print $1}')" ]]
expected_pmset="$(/usr/libexec/PlistBuddy -c 'Print :SkylightPmsetSHA256' "$info")"
[[ "$expected_pmset" == "$(shasum -a 256 "$app/Contents/Resources/skylight-pmset" | awk '{print $1}')" ]]
echo "Helper & pmset SHA-256 verified"
for icon in Resources/AppIcon.icns Resources/AppIcon-{night,pearl,breeze,sunrise}.png; do
  cmp "$icon" "$app/Contents/$icon"
done
echo "All app icon resources verified"
for item in Resources/Guide/{zh,en}-{air,quota,awake,traffic,window,trend,trend-point,awake-on}.png; do
  cmp "$item" "$app/Contents/$item"
done
echo "All guide resources verified"
for item in Resources/CLI/*.command; do
  cmp "$item" "$app/Contents/$item"
  [[ -x "$app/Contents/$item" ]]
  /bin/bash -n "$app/Contents/$item"
done
echo "All CLI installation commands verified"
shasum -a 256 "$archive"
# Capture all output before matching. With pipefail, grep -q can close the
# pipe while codesign is still writing and misclassify an ad-hoc build.
sig_info="$(codesign -dvv "$app" 2>&1)"
if grep -Fqx 'Signature=adhoc' <<<"$sig_info" && grep -Fqx 'TeamIdentifier=not set' <<<"$sig_info"; then
  echo "Ad-hoc package. Restricted helper (skylight-pmset + pipe guard) enabled."
else
  flags=()
  if [[ "${SKYLIGHT_LOCAL_DEVELOPMENT:-auto}" == 1 ]] || \
     ([[ "${SKYLIGHT_LOCAL_DEVELOPMENT:-auto}" == "auto" ]] && grep -q '^Authority=Apple Development:' <<<"$sig_info"); then
    flags=(-D SKYLIGHT_LOCAL_DEVELOPMENT)
  fi
  swiftc -module-cache-path "${TMPDIR:-/tmp}/skylight-v2-swift-module-cache" \
    ${flags[@]+"${flags[@]}"} -target "$(uname -m)-apple-macosx13.0" \
    Sources/DaikinAir/LidService.swift Tests/CheckLidSignatures.swift -o "$scratch/signatures"
  "$scratch/signatures" "$app"
fi

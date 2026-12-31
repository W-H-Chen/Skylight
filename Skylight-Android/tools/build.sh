#!/bin/bash
# JDK 11+ and the official Android SDK. No Gradle daemons, downloads or device commands.
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
sdk="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
tools="${AIR_BUILD_TOOLS:-$sdk/build-tools/36.0.0}"
platform="${AIR_ANDROID_JAR:-$sdk/platforms/android-36/android.jar}"
keys="${AIR_SIGNING_DIR:-$HOME/.android/skyline-air}"
src="app/src/main"
[[ -x "$tools/aapt2" && -f "$tools/lib/d8.jar" && -f "$platform" ]] || { echo '需要 Android SDK Platform 36 和 Build Tools 36.0.0'; exit 1; }
version=$(sed -n 's/.*android:versionName="\([^"]*\)".*/\1/p' "$src/AndroidManifest.xml")
out="dist/Skylight-Air-v$version-Android.apk"
job="$(mktemp -d "${TMPDIR:-/tmp}/skylight-build.XXXXXXXX")"
trap 'rm -rf -- "$job"' EXIT
mkdir -p "$job"/{assets,classes,gen,dex,res/drawable-nodpi}
cp -R "$src/res/." "$job/res/"
cp ../Skylight-HarmonyOS/AppScope/resources/base/media/skylight.png "$job/res/drawable-nodpi/air_icon.png"
node tools/pack.cjs "$job/assets"
"$tools/aapt2" compile --no-crunch --dir "$job/res" -o "$job/res.zip"
"$tools/aapt2" link -I "$platform" --manifest "$src/AndroidManifest.xml" \
    -A "$job/assets" --java "$job/gen" --auto-add-overlay -o "$job/base.apk" "$job/res.zip"
javac -J-Xmx384m -encoding UTF-8 -source 8 -target 8 -Xlint:all,-options -bootclasspath "$platform:$tools/core-lambda-stubs.jar" \
    -d "$job/classes" "$job/gen/com/skyline/daikinair/R.java" "$src"/java/com/skyline/daikinair/*.java
(cd "$job/classes" && zip -q -r "$job/program.jar" .)
java -Xmx512m -cp "$tools/lib/d8.jar" com.android.tools.r8.D8 --release --min-api 26 \
    --lib "$platform" --output "$job/dex" "$job/program.jar"
(cd "$job/dex" && zip -q "$job/base.apk" classes*.dex)
"$tools/zipalign" -f -p 4 "$job/base.apk" "$job/aligned.apk"
if [[ "${1:-}" == --check ]]; then
    echo "Android build OK (no signing)"
    exit 0
fi
if [[ ! -f "$keys/identity.p12" || ! -f "$keys/identity.password" ]]; then
    echo "缺少签名文件。首次创建请显式运行 bash tools/create-key.sh，后续版本需沿用同一份密钥。"
    exit 1
fi
signer="$tools/lib/apksigner.jar"
java -jar "$signer" sign --ks "$keys/identity.p12" --ks-type PKCS12 --ks-key-alias skylineair \
    --ks-pass "file:$keys/identity.password" --v4-signing-enabled false \
    --out "$job/final.apk" "$job/aligned.apk"
java -jar "$signer" verify --verbose --print-certs "$job/final.apk"
"$tools/zipalign" -c -p 4 "$job/final.apk"
unzip -tq "$job/final.apk"
"$tools/aapt2" dump badging "$job/final.apk" | grep -E '^(package:|application-label:|minSdkVersion:|targetSdkVersion:|launchable-activity:)'
mkdir -p dist
install -m 600 "$job/final.apk" "$out"
shasum -a 256 "$out"

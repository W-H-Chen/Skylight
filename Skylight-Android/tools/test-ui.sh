#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
libs="${AIR_TEST_LIBS:?Specify temporary test libraries}"
bash tools/test-core.sh
cp="$libs/android-json-0.0.20131108.vaadin1.jar:$libs/sqlite-jdbc-3.42.0.0.jar"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/air-browser.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
javac --release 8 -encoding UTF-8 -Xlint:all -cp "$cp" -d "$tmp" \
    app/src/main/java/com/skyline/daikinair/{Sensor,Lan,Settings,AirError,AirStore,WidgetState}.java tests/{CoreTest,Host}.java
node tests/browser.cjs "$tmp" "$cp" "${1:-dist/Skylight-Air-v1.0.1-Android.apk}"

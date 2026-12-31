#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
libs="${AIR_TEST_LIBS:?Specify the temporary test library directory}"
( cd "$libs" && shasum -a 256 -c - <<'HASH'
dfb7bae2f404cfe0b72b4d23944698cb716b7665171812a0a4d0f5926c0fac79  android-json-0.0.20131108.vaadin1.jar
53174d76087bb73cc29db9c02766fb921fd7fc652f7952f3609e0018e3dd5ded  sqlite-jdbc-3.42.0.0.jar
HASH
)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/air-test.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
cp="$libs/android-json-0.0.20131108.vaadin1.jar:$libs/sqlite-jdbc-3.42.0.0.jar"
javac --release 8 -encoding UTF-8 -Xlint:all -cp "$cp" -d "$tmp" \
    app/src/main/java/com/skyline/daikinair/{Sensor,Lan,Settings,AirError,AirStore,WidgetState}.java tests/CoreTest.java
java -Dorg.sqlite.tmpdir="$tmp" -cp "$tmp:$cp" com.skyline.daikinair.CoreTest

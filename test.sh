#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
swiftc -j 4 -module-cache-path "${TMPDIR:-/tmp}/skylight-v2-swift-module-cache" \
  -target "$(uname -m)-apple-macosx13.0" -parse-as-library -strict-concurrency=complete -D SKYLIGHT_TEST -lsqlite3 \
  Sources/DaikinAir/*.swift Tests/SkylightTests/*.swift -o "$scratch/tests"
"$scratch/tests"
swiftc -j 4 -module-cache-path "${TMPDIR:-/tmp}/skylight-v2-swift-module-cache" \
  -target "$(uname -m)-apple-macosx13.0" -parse-as-library -strict-concurrency=complete -D SKYLIGHT_TEST -D SKYLIGHT_LOCAL_DEVELOPMENT -lsqlite3 \
  Sources/DaikinAir/*.swift Tests/SkylightTests/*.swift -o "$scratch/tests-dev"
"$scratch/tests-dev"
bash Tests/test-sleep-guard.sh
python3 Tests/test-legacy-cleanup.py

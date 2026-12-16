#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
swiftc -module-cache-path "${TMPDIR:-/tmp}/skylight-v2-swift-module-cache" -target "$(uname -m)-apple-macosx13.0" \
  Sources/DaikinAir/LidService.swift Tests/GuardTests.swift -o "$tmp/guard"
"$tmp/guard"
swiftc -module-cache-path "${TMPDIR:-/tmp}/skylight-v2-swift-module-cache" -target "$(uname -m)-apple-macosx13.0" \
  Sources/DaikinAir/LidService.swift Tests/LidTransportTests.swift -o "$tmp/transport"
"$tmp/transport"

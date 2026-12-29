#!/bin/bash
(
tmp="$(/usr/bin/mktemp)" || exit 1
trap '/bin/rm -f "$tmp"' EXIT
/usr/bin/curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --max-time 90 --max-filesize 2097152 https://antigravity.google/cli/install.sh -o "$tmp" && /bin/bash "$tmp"
)

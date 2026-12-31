#!/bin/bash
# Explicit first creation only. Never regenerate a missing update key during a build.
set -euo pipefail
umask 077
keys="${AIR_SIGNING_DIR:-$HOME/.android/skyline-air}"
mkdir -p "$(dirname "$keys")"
mkdir -m 700 "$keys" || { echo '签名目录已经存在，已停止。'; exit 1; }
openssl rand -hex 32 > "$keys/identity.password"
keytool -genkeypair -keystore "$keys/identity.p12" -storetype PKCS12 \
    -alias skylineair -dname "CN=Skylight Air" -validity 12000 \
    -keyalg RSA -keysize 3072 -storepass:file "$keys/identity.password" -noprompt
chmod 600 "$keys/identity.p12" "$keys/identity.password"
echo '已创建本机独立更新签名。请保留受保护的签名目录。'

#!/bin/sh
# Read only. Do not start a daemon, contact a device, install dependencies or inspect signing files.
set -eu
cd "$(dirname "$0")/.."
printf 'Skylight · HarmonyOS 环境检查\n'
du -sh .
df -h . | head -2
for tool in node hvigorw ohpm hdc
do
  if command -v "$tool" >/dev/null 2>&1
  then
    printf '%s 已在 PATH 中\n' "$tool"
  else
    printf '%s 未在 PATH 中找到\n' "$tool"
  fi
done
for home in "/Applications/DevEco-Studio.app" "/Applications/DevEco Studio.app" "$HOME/Applications/DevEco-Studio.app" "$HOME/Applications/DevEco Studio.app"
do
  if test -d "$home"
  then
    printf '已找到 %s\n' "$home"
    if test -f "$home/Contents/tools/hvigor/bin/hvigorw"
    then
      printf '包含 hvigorw，可在 DevEco Studio 内构建。\n'
    fi
  fi
done
printf '未启动构建或连接设备。\n'

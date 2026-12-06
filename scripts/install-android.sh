#!/usr/bin/env bash
set -euo pipefail

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  printf '运行 %s [设备 ID]，构建并覆盖安装随拍外语到 Android ARM64 真机。\n' "$0"
  exit 0
fi
if [[ $# -gt 1 ]]; then
  printf '请只传一个设备 ID。运行 flutter devices 查看设备。\n' >&2
  exit 2
fi

cd "$(dirname "${BASH_SOURCE[0]}")/.."

device_id="$(flutter devices --machine | python3 -c '
import json
import sys

devices = [
    device for device in json.load(sys.stdin)
    if device.get("targetPlatform") == "android-arm64"
    and not device.get("emulator")
    and device.get("isSupported")
]
requested = sys.argv[1]
if requested:
    devices = [device for device in devices if device["id"] == requested]
if not devices:
    sys.exit("未找到匹配的 Android ARM64 真机。请开启 USB 调试并在手机上授权，运行 flutter devices 查看设备。")
if len(devices) > 1:
    ids = "\n".join("  " + device["id"] for device in devices)
    sys.exit("检测到多台 Android ARM64 真机。请传入以下设备 ID 之一：\n" + ids)
print(devices[0]["id"])
' "${1:-}")"

if ! adb_path="$(command -v adb)"; then
  project_sdk=''
  if [[ -f android/local.properties ]]; then
    project_sdk="$(sed -n 's/^sdk\.dir=//p' android/local.properties)"
  fi
  for sdk in "$project_sdk" "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" \
    "${HOME:-}/Library/Android/sdk" "${HOME:-}/Android/Sdk"; do
    if [[ -n "$sdk" && -x "$sdk/platform-tools/adb" ]]; then
      adb_path="$sdk/platform-tools/adb"
      break
    fi
  done
fi
if [[ -z "$adb_path" ]]; then
  printf '未找到 adb。请安装 Android SDK Platform-Tools，并把 platform-tools 加入 PATH。\n' >&2
  exit 1
fi

flutter build apk --release --target-platform android-arm64
exec "$adb_path" -s "$device_id" install -r build/app/outputs/flutter-apk/app-release.apk

#!/usr/bin/env bash
set -euo pipefail

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  printf '运行 %s [设备 ID]，构建并安装随拍外语到 iPhone。\n' "$0"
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
    if device.get("targetPlatform") == "ios"
    and not device.get("emulator")
    and device.get("isSupported")
]
requested = sys.argv[1]
if requested:
    devices = [device for device in devices if device["id"] == requested]
if not devices:
    sys.exit("未找到可用的 iOS 真机。请连接并解锁 iPhone，运行 flutter devices 查看设备。")
if len(devices) > 1:
    sys.exit("检测到多台 iOS 真机。请从 flutter devices 获取设备 ID，并传给本脚本。")
print(devices[0]["id"])
' "${1:-}")"

flutter build ios --release -d "$device_id"
exec xcrun devicectl device install app --device "$device_id" build/ios/iphoneos/Runner.app

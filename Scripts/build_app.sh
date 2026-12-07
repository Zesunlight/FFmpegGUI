#!/bin/bash
# 构建 FFmpegGUI.app：swift build → 组装 .app bundle → ad-hoc 签名
# 用法: ./Scripts/build_app.sh [release|debug]
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
echo "==> swift build -c $CONFIG"
swift build -c "$CONFIG"
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

APP="build/FFmpegGUI.app"
echo "==> 组装 $APP"
mkdir -p build
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/FFmpegGUI" "$APP/Contents/MacOS/FFmpegGUI"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [ -f Resources/AppIcon.icns ]; then
    cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
fi

echo "==> ad-hoc 签名"
codesign --force --sign - "$APP"

echo "==> 完成: $(pwd)/$APP"
echo "    运行: open build/FFmpegGUI.app"
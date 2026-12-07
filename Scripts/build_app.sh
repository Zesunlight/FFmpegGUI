#!/bin/bash
# 构建 FFmpegGUI.app：swift build → 组装 .app bundle → ad-hoc 签名
# 用法: ./Scripts/build_app.sh [release|debug] [arm64|x86_64|universal]
#   arm64     仅 Apple Silicon（默认，本机原生最快）
#   x86_64    仅 Intel Mac（交叉编译）
#   universal 通用二进制（Intel 与 Apple Silicon 同一个 app）
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
ARCH="${2:-arm64}"

case "$ARCH" in
    universal) BUILD_ARGS="--arch arm64 --arch x86_64" ;;
    arm64|x86_64) BUILD_ARGS="--arch $ARCH" ;;
    *) echo "!! 未知架构: $ARCH（可选 arm64 / x86_64 / universal）"; exit 1 ;;
esac

echo "==> swift build -c $CONFIG $BUILD_ARGS"
# shellcheck disable=SC2086
swift build -c "$CONFIG" $BUILD_ARGS
# shellcheck disable=SC2086
BIN_DIR="$(swift build -c "$CONFIG" $BUILD_ARGS --show-bin-path)"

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

echo "==> 架构: $(lipo -info "$APP/Contents/MacOS/FFmpegGUI" | sed 's/.*are: //')"
echo "==> 完成: $(pwd)/$APP"
echo "    运行: open build/FFmpegGUI.app"

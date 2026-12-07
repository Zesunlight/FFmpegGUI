#!/bin/bash
# 打包可分发的 FFmpegGUI DMG（内含 .app 与 Applications 快捷方式）
# 用法: ./Scripts/build_dmg.sh [version] [arm64|x86_64|universal|all]
#   version   省略时读取 Resources/Info.plist 的 CFBundleShortVersionString
#   arch      all 表示 Apple Silicon 与 Intel 各出一个包（默认 arm64）
set -euo pipefail
cd "$(dirname "$0")/.."

ARG1="${1:-}"
ARG2="${2:-}"

# 允许只传架构（如 ./Scripts/build_dmg.sh x86_64）
if [ "$ARG1" = "arm64" ] || [ "$ARG1" = "x86_64" ] || [ "$ARG1" = "universal" ] || [ "$ARG1" = "all" ]; then
    ARCH="$ARG1"
    VERSION="$ARG2"
else
    VERSION="$ARG1"
    ARCH="${ARG2:-arm64}"
fi
[ -z "$VERSION" ] && VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"

pack_one() {
    local arch="$1"
    ./Scripts/build_app.sh release "$arch"

    local APP="build/FFmpegGUI.app"
    local OUT="build/FFmpegGUI-${VERSION}-${arch}.dmg"

    echo "==> 准备 DMG 内容 ($arch)"
    local STAGE
    STAGE="$(mktemp -d)"
    cp -R "$APP" "$STAGE/"
    ln -s /Applications "$STAGE/Applications"

    echo "==> 生成 $OUT"
    rm -f "$OUT"
    hdiutil create -quiet -volname "FFmpegGUI ${VERSION} ${arch}" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$OUT"
    rm -rf "$STAGE"

    echo "==> 验证挂载"
    local MOUNT
    MOUNT="$(mktemp -d)"
    hdiutil attach -quiet -nobrowse -mountpoint "$MOUNT" "$OUT"
    test -d "$MOUNT/FFmpegGUI.app" || { echo "!! DMG 内缺少 FFmpegGUI.app"; exit 1; }
    test -L "$MOUNT/Applications" || { echo "!! DMG 内缺少 Applications 快捷方式"; exit 1; }
    codesign --verify --deep --strict "$MOUNT/FFmpegGUI.app"
    echo "    签名校验通过 · 架构 $(lipo -info "$MOUNT/FFmpegGUI.app/Contents/MacOS/FFmpegGUI" | sed 's/.*are: //')"
    hdiutil detach -quiet "$MOUNT"
    rmdir "$MOUNT"

    echo "==> 完成: $(pwd)/$OUT ($(du -h "$OUT" | cut -f1))"
    echo "    SHA256: $(shasum -a 256 "$OUT" | cut -d' ' -f1)"
}

case "$ARCH" in
    all) pack_one arm64; pack_one x86_64 ;;
    arm64|x86_64|universal) pack_one "$ARCH" ;;
    *) echo "!! 未知架构: $ARCH（可选 arm64 / x86_64 / universal / all）"; exit 1 ;;
esac

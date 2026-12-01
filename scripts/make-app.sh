#!/bin/zsh
# 测试 + 编译 + 组装「Don't sleep.app」到 build/ 目录
# 用法：scripts/make-app.sh            只编译本机芯片版本（自己用）
#      scripts/make-app.sh --universal 编译通用版（Apple 芯片 + Intel，用于发布）
set -euo pipefail
cd "$(dirname "$0")/.."

NAME="Don't sleep"
VERSION="2.0"
BUILD_NUMBER="2"
BUNDLE_ID="io.github.lliijun.dontsleep"
APP="build/$NAME.app"

ARCH_FLAGS=()
[[ "${1:-}" == "--universal" ]] && ARCH_FLAGS=(--arch arm64 --arch x86_64)

rm -rf build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# 1. 先跑自动测试，不通过就停止
swift test

# 2. 编译程序
swift build -c release "${ARCH_FLAGS[@]}"
cp "$(swift build -c release "${ARCH_FLAGS[@]}" --show-bin-path)/DontSleep" "$APP/Contents/MacOS/DontSleep"

# 3. 生成图标：画 1024px 原图 → 缩放出各尺寸 → 打包成 .icns
swift scripts/icon.swift build/icon_1024.png >/dev/null
ICONSET=build/AppIcon.iconset; mkdir -p $ICONSET
for s in 16 32 128 256 512; do
  sips -z $s $s build/icon_1024.png --out $ICONSET/icon_${s}x${s}.png >/dev/null
  sips -z $((s*2)) $((s*2)) build/icon_1024.png --out $ICONSET/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns $ICONSET -o "$APP/Contents/Resources/AppIcon.icns"

# 4. 程序信息
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundleDisplayName</key><string>$NAME</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key><string>DontSleep</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST

# 5. 签名（本地签名，没有经过苹果公证）
codesign --force --sign - "$APP"
echo "已生成 $APP（版本 $VERSION，芯片：$(lipo -archs "$APP/Contents/MacOS/DontSleep")）"

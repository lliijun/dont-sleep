#!/bin/zsh
# 编译「Don't sleep」（含图标）并安装到 ~/Applications
set -euo pipefail
cd "$(dirname "$0")"

NAME="Don't sleep"
APP="build/$NAME.app"
rm -rf build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# 1. 先跑自动测试，不通过就不安装
swift test

# 2. 编译程序
swift build -c release
cp "$(swift build -c release --show-bin-path)/DontSleep" "$APP/Contents/MacOS/DontSleep"

# 3. 生成图标：画 1024px 原图 → 缩放出各尺寸 → 打包成 .icns
swift scripts/icon.swift build/icon_1024.png >/dev/null
ICONSET=build/AppIcon.iconset; mkdir -p $ICONSET
for s in 16 32 128 256 512; do
  sips -z $s $s build/icon_1024.png --out $ICONSET/icon_${s}x${s}.png >/dev/null
  sips -z $((s*2)) $((s*2)) build/icon_1024.png --out $ICONSET/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns $ICONSET -o "$APP/Contents/Resources/AppIcon.icns"

# 4. 程序信息
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Don't sleep</string>
  <key>CFBundleDisplayName</key><string>Don't sleep</string>
  <key>CFBundleIdentifier</key><string>local.dontsleep.app</string>
  <key>CFBundleExecutable</key><string>DontSleep</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleVersion</key><string>2</string>
  <key>CFBundleShortVersionString</key><string>2.0</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST

codesign --force --sign - "$APP"

# 5. 安装（先停掉正在运行的版本，包括改名前的旧版「合盖熄屏」）
mkdir -p ~/Applications
pkill -x DontSleep 2>/dev/null || true
pkill -x LidOff 2>/dev/null || true
rm -rf ~/Applications/"$NAME.app" ~/Applications/合盖熄屏.app
cp -R "$APP" ~/Applications/
touch ~/Applications/"$NAME.app"   # 让访达刷新图标
echo "已安装到 ~/Applications/$NAME.app"

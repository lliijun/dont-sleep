#!/bin/zsh
# 制作发布用的 dmg 安装盘：通用版程序 + 「应用程序」快捷方式（拖进去即安装）
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/make-app.sh --universal

NAME="Don't sleep"
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "build/$NAME.app/Contents/Info.plist")
DMG="build/Dont-sleep-v$VERSION.dmg"
STAGE=build/dmg-stage

rm -rf "$STAGE" "$DMG" && mkdir -p "$STAGE"
cp -R "build/$NAME.app" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cp README-INSTALL.txt "$STAGE/安装说明.txt"

hdiutil create -volname "$NAME $VERSION" -srcfolder "$STAGE" -ov -format UDZO -fs HFS+ "$DMG" >/dev/null
hdiutil verify "$DMG" >/dev/null
shasum -a 256 "$DMG" | tee "$DMG.sha256"
echo "已生成 $DMG"

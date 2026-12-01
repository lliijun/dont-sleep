#!/bin/zsh
# 测试 + 编译「Don't sleep」并安装到 ~/Applications（自己用）
# 制作发布用的 dmg 安装盘请用 scripts/make-dmg.sh
set -euo pipefail
cd "$(dirname "$0")"

NAME="Don't sleep"
scripts/make-app.sh

# 安装（先停掉正在运行的版本，包括改名前的旧版「合盖熄屏」）
mkdir -p ~/Applications
pkill -x DontSleep 2>/dev/null || true
pkill -x LidOff 2>/dev/null || true
rm -rf ~/Applications/"$NAME.app" ~/Applications/合盖熄屏.app
cp -R "build/$NAME.app" ~/Applications/
touch ~/Applications/"$NAME.app"   # 让访达刷新图标
echo "已安装到 ~/Applications/$NAME.app"

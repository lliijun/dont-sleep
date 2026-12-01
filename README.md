<p align="center"><img src="icon_1024.png" width="160" alt="Don't sleep 图标"></p>

# Don't sleep

一个 macOS 菜单栏小工具：**插着电时合上 MacBook 盖子，电脑不睡、屏幕立刻熄灭；用电池时一切照常睡眠。**

适合需要电脑合盖后继续干活的场景，比如保持 VPN、远程控制、下载或后台任务不断线。

## 功能

| 场景 | 行为 |
|---|---|
| 插电 + 合盖 | 电脑保持唤醒，内置屏幕立即熄灭 |
| 用电池 + 合盖 | 恢复系统默认，正常睡眠 |
| 插拔电源 | 自动切换，无需手动操作 |
| 接了外接显示器 | 不关屏（正常的外接显示器模式） |
| 退出程序 / 关机 / 注销 | 自动恢复系统默认（合盖即睡眠） |

菜单栏图标：实心眼睛 = 插电保持唤醒中；空心眼睛 = 用电池；划掉的眼睛 = 功能全关。

菜单中可以单独开关「插电时合盖不睡」「合盖时立即熄屏」「熄屏只在插电时生效」「开机自动启动」，并可查看操作记录（`~/Library/Logs/Don't sleep.log`）。

## 下载安装

1. 到 [Releases 页面](https://github.com/lliijun/dont-sleep/releases/latest) 下载 `Dont-sleep-v2.0.dmg`（Apple 芯片和 Intel 芯片的 Mac 通用，需要 macOS 13 或更新版本）。
2. 打开 dmg，把「Don't sleep」拖到「Applications（应用程序）」文件夹。
3. 第一次打开时系统会提示无法验证开发者——本程序**没有经过苹果公证**（需要付费开发者账号）。请点「完成」，然后到「系统设置 → 隐私与安全性」，找到「已阻止使用 Don't sleep」，点「仍要打开」。之后就能正常使用。
4. 菜单栏出现眼睛图标即表示在运行，建议在菜单里勾选「开机自动启动」。

不放心的话，可以用 Releases 页面里的 SHA-256 校验值核对下载的文件，或者按下面的方法从源代码自己编译。

## 从源代码编译

需要 Xcode（运行自动测试需要 XCTest）。

```bash
./build.sh                    # 测试 + 编译本机版本 + 安装到 ~/Applications
open ~/Applications/"Don't sleep.app"

scripts/make-dmg.sh           # 测试 + 编译通用版 + 制作 dmg 安装盘（发布用）
```

两个脚本都会先跑自动测试，不通过就停止。不需要管理员密码。

## 测试

```bash
swift test
```

判断逻辑（什么时候合盖不睡、什么时候关屏、菜单栏图标）放在 `Sources/DontSleepCore`，和系统打交道的部分放在 `Sources/DontSleep`。`Tests/` 里的 13 个测试覆盖了插拔电源的切换顺序、外接显示器、防重复关屏等场景，其中包括曾经导致「合盖后电脑睡着」的那个错误。

## 目录

| 路径 | 内容 |
|---|---|
| `Sources/DontSleepCore/Policy.swift` | 判断逻辑（可测试） |
| `Sources/DontSleep/main.swift` | 菜单栏程序、系统接口调用 |
| `Tests/DontSleepCoreTests/` | 自动测试 |
| `scripts/icon.swift` | 绘制应用图标 |
| `scripts/make-app.sh` | 测试 + 编译 + 组装 .app |
| `scripts/make-dmg.sh` | 制作发布用的 dmg 安装盘 |
| `README-INSTALL.txt` | 放进 dmg 的安装说明 |
| `build.sh` | 本机编译并安装 |

## 原理

- **合盖不睡**：调用系统电源管理接口 `IOPMrootDomain` 的 `kPMSetClamshellSleepState`（选择子 12，见 xnu 源码 `iokit/IOKit/pwr_mgt/IOPMLibDefs.h`），与 Amphetamine 使用的是同一机制；另外持有一个 `PreventUserIdleSystemSleep` 断言，防止空闲睡眠。
- **合盖熄屏**：监听电源管理事件，并每 2 秒复查一次；盖子合上且内屏仍亮着时执行 `pmset displaysleepnow`。
- 系统无法可靠地读回「合盖不睡」开关的状态（`AppleClamshellCausesSleep` 属性不随它变化，已实测），且该开关可能被其他程序改掉，所以插电时每 2 秒重新设置一次。
- 启动时关闭 App Nap（系统对后台程序的节能降速），保证检查及时。

## 已知限制

- 程序**崩溃**时「合盖不睡」不会自动复原，要等下次启动时才会纠正。正常退出、关机、注销不受影响。
- 插电合盖时电脑会一直醒着，不要把它放进包里，以免过热。
- 不要和 Amphetamine 等同类工具同时运行，它们共用同一个系统开关，会互相干扰。

## 诊断

```bash
~/Applications/"Don't sleep.app"/Contents/MacOS/DontSleep --status        # 打印盖子、电源、屏幕状态（只读）
~/Applications/"Don't sleep.app"/Contents/MacOS/DontSleep --enable-login  # 登记为开机自动启动
```

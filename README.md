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

## 安装

需要 macOS 13 或更新版本、Apple 芯片的 Mac，以及 Xcode（运行自动测试需要 XCTest）。

```bash
./build.sh
open ~/Applications/"Don't sleep.app"
```

`build.sh` 会先跑自动测试（不通过就停止），再编译程序、生成图标，并安装到 `~/Applications`。不需要管理员密码。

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
| `build.sh` | 测试 + 编译 + 安装 |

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

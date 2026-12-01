// Don't sleep —— 菜单栏小程序（一个程序替代 Amphetamine 的「插电合盖不睡」）
//
// 功能一「插电时合盖不睡」：
//   插着电时，通过系统电源管理接口（IOPMrootDomain 的 kPMSetClamshellSleepState，
//   和 Amphetamine 用的是同一个）关闭「合盖即睡眠」，并阻止空闲睡眠。
//   拔掉电源 / 关掉此功能 / 退出程序时，立刻恢复系统默认（合盖就睡）。
// 功能二「合盖时立即熄屏」：
//   盖子合上而内置屏幕还亮着时，执行 `pmset displaysleepnow` 关屏。
//   接了外接显示器时不动作（那是正常的外接显示器模式）。
//
// 注意：「合盖不睡」这个系统开关在程序崩溃后不会自动复原，
//      所以程序每 2 秒都会按当前条件把它校正一遍；下次启动也会先校正。

import Cocoa
import IOKit
import IOKit.ps
import IOKit.pwr_mgt
import ServiceManagement
import DontSleepCore

// MARK: - 系统状态读取

enum SystemState {
    static let rootDomain: io_service_t =
        IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))

    private static func rootBool(_ key: String) -> Bool? {
        guard rootDomain != 0,
              let v = IORegistryEntryCreateCFProperty(rootDomain, key as CFString,
                                                      kCFAllocatorDefault, 0)?.takeRetainedValue()
        else { return nil }
        return v as? Bool
    }

    /// 盖子是否合上
    static func lidClosed() -> Bool { rootBool("AppleClamshellState") ?? false }

    /// 是否插着电源
    static func onACPower() -> Bool {
        guard let snap = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(snap)?.takeUnretainedValue()
        else { return true }
        return (type as String) == "AC Power"
    }

    static func onlineDisplays() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        CGGetOnlineDisplayList(0, nil, &count)
        guard count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetOnlineDisplayList(count, &ids, &count)
        return Array(ids.prefix(Int(count)))
    }

    /// 是否接了外接显示器
    static func hasExternalDisplay() -> Bool {
        onlineDisplays().contains { CGDisplayIsBuiltin($0) == 0 }
    }

    /// 内置屏幕是否还亮着（找不到内屏时返回 false）
    static func builtinDisplayOn() -> Bool {
        guard let id = onlineDisplays().first(where: { CGDisplayIsBuiltin($0) != 0 }) else { return false }
        return CGDisplayIsAsleep(id) == 0
    }
}

// MARK: - 「合盖不睡」控制

enum LidSleepControl {
    private static let kPMSetClamshellSleepState = Policy.clamshellSleepSelector
    private static var connection: io_connect_t = 0

    /// disable = true：合盖不睡；false：恢复合盖就睡。返回是否成功。
    @discardableResult
    static func setLidSleepDisabled(_ disable: Bool) -> Bool {
        if connection == 0 {
            guard SystemState.rootDomain != 0,
                  IOServiceOpen(SystemState.rootDomain, mach_task_self_, 0, &connection) == KERN_SUCCESS
            else { return false }
        }
        var input: [UInt64] = [disable ? 1 : 0]
        return IOConnectCallScalarMethod(connection, kPMSetClamshellSleepState, &input, 1, nil, nil)
            == KERN_SUCCESS
    }
}

/// 阻止「放着不动就睡」（空闲睡眠）
final class IdleSleepBlocker {
    private var id: IOPMAssertionID = 0
    var active: Bool { id != 0 }

    func set(_ on: Bool) {
        if on && id == 0 {
            IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                                        IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                        "Don't sleep: keep awake on AC power" as CFString, &id)
        } else if !on && id != 0 {
            IOPMAssertionRelease(id); id = 0
        }
    }
}

// MARK: - 关屏动作 + 日志

enum Action {
    static let logURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/Don't sleep.log")

    static func log(_ msg: String) {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let line = "\(f.string(from: Date())) \(msg)\n"
        if let h = try? FileHandle(forWritingTo: logURL) {
            h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close()
        } else {
            try? line.write(to: logURL, atomically: true, encoding: .utf8)
        }
    }

    @discardableResult
    static func displaySleepNow() -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        p.arguments = ["displaysleepnow"]
        do { try p.run(); p.waitUntilExit(); return p.terminationStatus == 0 }
        catch { return false }
    }
}

// MARK: - 菜单栏程序

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let menu = NSMenu()
    private let defaults = UserDefaults.standard
    private let idleBlocker = IdleSleepBlocker()
    private var notifyPort: IONotificationPortRef?
    private var notifier: io_object_t = 0
    private var timer: Timer?
    private var sigterm: DispatchSourceSignal?
    private var lastFire = Date.distantPast
    private var offCount = 0
    private var lastOff: Date?
    private var keepAwakeApplied: Bool?   // 上次实际生效的「合盖不睡」状态，用于只在变化时记日志

    // 功能二：合盖立即熄屏
    private var screenOff: Bool {
        get { defaults.object(forKey: "enabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "enabled") }
    }
    private var screenOffACOnly: Bool {
        get { defaults.object(forKey: "acOnly") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "acOnly") }
    }
    // 功能一：插电时合盖不睡
    private var keepAwakeOnAC: Bool {
        get { defaults.object(forKey: "keepAwakeOnAC") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "keepAwakeOnAC") }
    }

    private var activity: NSObjectProtocol?

    func applicationDidFinishLaunching(_ note: Notification) {
        // 关闭 App Nap（系统对后台程序的节能降频），否则 2 秒一次的检查可能被拖延很久
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical],
            reason: "Don't sleep 需要及时响应合盖和插拔电源")
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        menu.delegate = self
        statusItem.menu = menu
        listenForLidEvents()
        listenForPowerChanges()
        listenForTermination()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.tick() }
        Action.log("程序启动")
        tick()
    }

    func applicationWillTerminate(_ note: Notification) { releaseAll(reason: "程序退出") }

    /// 退出时把系统恢复成默认：合盖就睡
    private func releaseAll(reason: String) {
        idleBlocker.set(false)
        LidSleepControl.setLidSleepDisabled(false)
        Action.log("\(reason)，已恢复系统默认（合盖即睡眠）")
    }

    // MARK: 事件监听

    /// 合盖/开盖时系统会通知
    private func listenForLidEvents() {
        guard SystemState.rootDomain != 0 else { return }
        notifyPort = IONotificationPortCreate(kIOMainPortDefault)
        IONotificationPortSetDispatchQueue(notifyPort, .main)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOServiceAddInterestNotification(notifyPort, SystemState.rootDomain, kIOGeneralInterest,
            { refcon, _, _, _ in
                guard let refcon else { return }
                let me = Unmanaged<AppDelegate>.fromOpaque(refcon).takeUnretainedValue()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { me.tick() }
            }, ctx, &notifier)
    }

    /// 插拔电源时系统会通知，立刻切换「合盖不睡」
    private func listenForPowerChanges() {
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        if let src = IOPSNotificationCreateRunLoopSource({ refcon in
            guard let refcon else { return }
            Unmanaged<AppDelegate>.fromOpaque(refcon).takeUnretainedValue().tick()
        }, ctx)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), src, .defaultMode)
        }
    }

    /// 关机、注销时系统会发 SIGTERM，也要先恢复默认
    private func listenForTermination() {
        signal(SIGTERM, SIG_IGN)
        let s = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        s.setEventHandler { NSApp.terminate(nil) }
        s.resume()
        sigterm = s
    }

    // MARK: 核心逻辑（每 2 秒 + 每次事件触发都跑一遍）

    private func tick() {
        applyKeepAwake()
        checkScreenOff()
        updateIcon()
    }

    /// 功能一：按条件开/关「合盖不睡」
    /// 系统没有可靠的办法读回这个开关（AppleClamshellCausesSleep 属性不随它变化，已实测），
    /// 而它又和 Amphetamine 等程序共用——别的程序退出时可能把它关掉。
    /// 所以需要时每次都重新设置一遍（每 2 秒一次，开销极小），最多 2 秒就能纠正回来。
    private func applyKeepAwake() {
        let want = Policy.shouldKeepAwake(featureOn: keepAwakeOnAC, onAC: SystemState.onACPower())
        idleBlocker.set(want)
        guard Policy.needsApply(want: want, lastApplied: keepAwakeApplied) else { return }
        let ok = LidSleepControl.setLidSleepDisabled(want)
        if keepAwakeApplied != want || !ok {
            Action.log(want ? "插着电 → 已开启「合盖不睡」\(ok ? "" : "（失败）")"
                            : "\(keepAwakeOnAC ? "已拔电" : "功能已关闭") → 已恢复「合盖即睡眠」\(ok ? "" : "（失败）")")
        }
        keepAwakeApplied = ok ? want : nil
    }

    /// 功能二：盖子合上 + 内屏亮着 → 关屏
    private func checkScreenOff() {
        guard screenOff, SystemState.lidClosed() else { return }   // 盖子开着就不用再查别的
        let inputs = Policy.ScreenInputs(
            featureOn: screenOff, acOnly: screenOffACOnly, lidClosed: true,
            onAC: SystemState.onACPower(), externalDisplay: SystemState.hasExternalDisplay(),
            builtinDisplayOn: SystemState.builtinDisplayOn(),
            secondsSinceLastOff: Date().timeIntervalSince(lastFire))
        guard Policy.shouldTurnOffScreen(inputs) else { return }
        lastFire = Date()
        if Action.displaySleepNow() {
            offCount += 1; lastOff = Date()
            Action.log("检测到合盖且屏幕亮着 → 已关屏")
        } else {
            Action.log("关屏命令执行失败")
        }
    }

    // MARK: 界面

    private func updateIcon() {
        let awake = keepAwakeApplied == true
        let name = Policy.menuBarSymbol(screenOffOn: screenOff, keepAwakeOn: keepAwakeOnAC, awakeApplied: awake)
        let img = NSImage(systemSymbolName: name, accessibilityDescription: "Don't sleep")
        img?.isTemplate = true
        statusItem.button?.image = img
        statusItem.button?.toolTip = awake ? "Don't sleep：插电保持唤醒中" : "Don't sleep"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let title = NSMenuItem(title: "Don't sleep", action: nil, keyEquivalent: "")
        title.attributedTitle = NSAttributedString(string: "Don't sleep",
            attributes: [.font: NSFont.boldSystemFont(ofSize: 13)])
        menu.addItem(title)

        let ac = SystemState.onACPower()
        addInfo("电源：" + (ac ? "插电" : "电池") + "　盖子：" + (SystemState.lidClosed() ? "合上" : "打开"))
        if !keepAwakeOnAC {
            addInfo("合盖不睡：已关闭")
        } else if keepAwakeApplied == true {
            addInfo("合盖不睡：● 生效中")
        } else {
            addInfo(ac ? "合盖不睡：设置失败，请看记录" : "合盖不睡：用电池中，合盖会正常睡眠")
        }
        if SystemState.hasExternalDisplay() { addInfo("已接外接显示器：此时不会关屏") }
        if let t = lastOff {
            let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
            addInfo("本次已帮你关屏 \(offCount) 次，最近 \(f.string(from: t))")
        }

        menu.addItem(.separator())
        addToggle("插电时合盖不睡", on: keepAwakeOnAC, #selector(toggleKeepAwake))
        addToggle("合盖时立即熄屏", on: screenOff, #selector(toggleScreenOff))
        addToggle("熄屏只在插电时生效", on: screenOffACOnly, #selector(toggleACOnly))
        addToggle("开机自动启动", on: SMAppService.mainApp.status == .enabled, #selector(toggleLogin))

        menu.addItem(.separator())
        menu.addItem(item("现在就熄屏", #selector(sleepNow)))
        menu.addItem(item("查看记录", #selector(openLog)))
        menu.addItem(.separator())
        menu.addItem(item("退出（恢复合盖即睡眠）", #selector(quit), key: "q"))
    }

    private func addInfo(_ s: String) {
        let i = NSMenuItem(title: s, action: nil, keyEquivalent: ""); i.isEnabled = false; menu.addItem(i)
    }
    private func addToggle(_ s: String, on: Bool, _ sel: Selector) {
        let i = item(s, sel); i.state = on ? .on : .off; menu.addItem(i)
    }
    private func item(_ s: String, _ sel: Selector, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: s, action: sel, keyEquivalent: key); i.target = self; return i
    }

    @objc private func toggleKeepAwake() { keepAwakeOnAC.toggle(); tick() }
    @objc private func toggleScreenOff() { screenOff.toggle(); tick() }
    @objc private func toggleACOnly() { screenOffACOnly.toggle(); tick() }
    @objc private func sleepNow() { Action.displaySleepNow() }
    @objc private func openLog() { NSWorkspace.shared.open(Action.logURL) }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func toggleLogin() {
        let svc = SMAppService.mainApp
        do {
            if svc.status == .enabled { try svc.unregister() } else { try svc.register() }
            if svc.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch {
            let a = NSAlert()
            a.messageText = "设置开机启动失败"
            a.informativeText = "\(error.localizedDescription)\n可以在「系统设置 → 通用 → 登录项」里手动添加「Don't sleep」。"
            a.runModal()
        }
    }
}

// MARK: - 诊断模式：`DontSleep --status` 打印当前状态后退出（只读，不改任何设置）

// `DontSleep --enable-login`：把本程序登记为开机自动启动（和菜单里勾选「开机自动启动」效果相同）
if CommandLine.arguments.contains("--enable-login") {
    do { try SMAppService.mainApp.register(); print("开机自动启动：\(SMAppService.mainApp.status == .enabled ? "已开启" : "需要在系统设置里允许")") }
    catch { print("开机自动启动设置失败：\(error.localizedDescription)") }
    exit(0)
}

if CommandLine.arguments.contains("--status") {
    print("盖子合上: \(SystemState.lidClosed())")
    print("插着电源: \(SystemState.onACPower())")
    print("外接显示器: \(SystemState.hasExternalDisplay())")
    print("内屏亮着: \(SystemState.builtinDisplayOn())")
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)   // 只在菜单栏显示，不占 Dock
app.run()

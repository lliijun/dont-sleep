// Don't sleep 的判断逻辑：只做「该不该」的决定，不碰系统。
// 和系统打交道的部分（读盖子/电源/屏幕、调用电源管理接口）在 DontSleep/main.swift，
// 这样判断逻辑可以用自动测试完整覆盖。

import Foundation

public enum Policy {

    /// xnu 源码 iokit/IOKit/pwr_mgt/IOPMLibDefs.h 中的 kPMSetClamshellSleepState。
    /// 写错会调用到别的系统功能（比如 2 = 立即睡眠、5 = 关机），所以单独测试锁定。
    public static let clamshellSleepSelector: UInt32 = 12

    /// 两次自动关屏之间至少间隔多少秒（防止连续触发）
    public static let minSecondsBetweenScreenOff: TimeInterval = 5

    // MARK: 功能一：插电时合盖不睡

    /// 现在是否应该「合盖不睡」：功能打开且插着电
    public static func shouldKeepAwake(featureOn: Bool, onAC: Bool) -> Bool {
        featureOn && onAC
    }

    /// 这一轮是否需要去设置系统开关。
    /// - 需要保持唤醒时：每次都重设（这个开关读不回来，且可能被别的程序改掉）
    /// - 不需要时：只在「上次是开 / 状态未知」时恢复一次，避免反复覆盖别的程序的设置
    /// - Parameter lastApplied: 上次成功设置的值；nil 表示从没设置过或上次失败
    public static func needsApply(want: Bool, lastApplied: Bool?) -> Bool {
        want || lastApplied != false
    }

    // MARK: 功能二：合盖时立即熄屏

    public struct ScreenInputs: Equatable {
        public var featureOn: Bool          // 「合盖时立即熄屏」开关
        public var acOnly: Bool             // 「熄屏只在插电时生效」开关
        public var lidClosed: Bool
        public var onAC: Bool
        public var externalDisplay: Bool
        public var builtinDisplayOn: Bool
        public var secondsSinceLastOff: TimeInterval

        public init(featureOn: Bool, acOnly: Bool, lidClosed: Bool, onAC: Bool,
                    externalDisplay: Bool, builtinDisplayOn: Bool, secondsSinceLastOff: TimeInterval) {
            self.featureOn = featureOn; self.acOnly = acOnly; self.lidClosed = lidClosed; self.onAC = onAC
            self.externalDisplay = externalDisplay; self.builtinDisplayOn = builtinDisplayOn
            self.secondsSinceLastOff = secondsSinceLastOff
        }
    }

    /// 现在是否应该关掉内置屏幕
    public static func shouldTurnOffScreen(_ s: ScreenInputs) -> Bool {
        guard s.featureOn, s.lidClosed else { return false }
        if s.acOnly && !s.onAC { return false }
        if s.externalDisplay { return false }          // 外接显示器模式：关屏会把外接屏也关掉
        guard s.builtinDisplayOn else { return false } // 已经熄了，不用再关
        return s.secondsSinceLastOff > minSecondsBetweenScreenOff
    }

    // MARK: 菜单栏图标

    /// 实心眼睛 = 插电保持唤醒中；空心眼睛 = 功能开着但没在保持唤醒（用电池）；划掉的眼睛 = 功能全关
    public static func menuBarSymbol(screenOffOn: Bool, keepAwakeOn: Bool, awakeApplied: Bool) -> String {
        guard screenOffOn || keepAwakeOn else { return "eye.slash" }
        return awakeApplied ? "eye.fill" : "eye"
    }
}

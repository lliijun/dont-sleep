import XCTest
@testable import DontSleepCore

final class KeepAwakeTests: XCTestCase {

    func testKeepAwakeOnlyWhenFeatureOnAndPluggedIn() {
        XCTAssertTrue(Policy.shouldKeepAwake(featureOn: true, onAC: true))
        XCTAssertFalse(Policy.shouldKeepAwake(featureOn: true, onAC: false), "用电池时必须恢复正常睡眠")
        XCTAssertFalse(Policy.shouldKeepAwake(featureOn: false, onAC: true), "功能关闭时不能保持唤醒")
        XCTAssertFalse(Policy.shouldKeepAwake(featureOn: false, onAC: false))
    }

    func testReassertEveryTickWhileKeepingAwake() {
        // 开关读不回来且可能被别的程序改掉，所以保持唤醒期间每次都要重设
        // （实测：Amphetamine 退出时把开关关掉，旧逻辑没发现，电脑合盖睡着了）
        XCTAssertTrue(Policy.needsApply(want: true, lastApplied: true))
        XCTAssertTrue(Policy.needsApply(want: true, lastApplied: false))
        XCTAssertTrue(Policy.needsApply(want: true, lastApplied: nil))
    }

    func testRestoreSleepOnceWhenNoLongerNeeded() {
        XCTAssertTrue(Policy.needsApply(want: false, lastApplied: true), "拔电那一刻必须恢复合盖即睡眠")
        XCTAssertTrue(Policy.needsApply(want: false, lastApplied: nil), "启动时状态未知，要先恢复一次（清理崩溃残留）")
        XCTAssertFalse(Policy.needsApply(want: false, lastApplied: false), "已经恢复过就不再反复设置")
    }

    func testUnplugSequence() {
        // 模拟：插电 → 拔电 → 继续用电池 → 再插电
        var last: Bool? = nil
        var calls: [Bool] = []
        for onAC in [true, true, false, false, false, true] {
            let want = Policy.shouldKeepAwake(featureOn: true, onAC: onAC)
            if Policy.needsApply(want: want, lastApplied: last) {
                calls.append(want); last = want
            }
        }
        XCTAssertEqual(calls, [true, true, false, true], "插电每轮重设、拔电只恢复一次、再插电立即开启")
    }

    func testClamshellSelectorMatchesXnuHeader() {
        // IOPMLibDefs.h: kPMSleepSystem 2, kPMShutdownSystem 5, kPMRestartSystem 6, kPMSetClamshellSleepState 12
        XCTAssertEqual(Policy.clamshellSleepSelector, 12)
    }
}

final class ScreenOffTests: XCTestCase {

    /// 默认场景：插电、合盖、无外接屏、内屏亮着、很久没关过屏 → 应该关屏
    private func inputs(_ change: (inout Policy.ScreenInputs) -> Void = { _ in }) -> Policy.ScreenInputs {
        var s = Policy.ScreenInputs(featureOn: true, acOnly: true, lidClosed: true, onAC: true,
                                    externalDisplay: false, builtinDisplayOn: true, secondsSinceLastOff: 999)
        change(&s)
        return s
    }

    func testTurnsOffWhenLidClosedAndScreenOn() {
        XCTAssertTrue(Policy.shouldTurnOffScreen(inputs()))
    }

    func testDoesNothingWhenLidOpen() {
        XCTAssertFalse(Policy.shouldTurnOffScreen(inputs { $0.lidClosed = false }))
    }

    func testDoesNothingWhenFeatureOff() {
        XCTAssertFalse(Policy.shouldTurnOffScreen(inputs { $0.featureOn = false }))
    }

    func testBatteryRespectsAcOnlySetting() {
        XCTAssertFalse(Policy.shouldTurnOffScreen(inputs { $0.onAC = false }), "「只在插电时生效」开着，用电池不动作")
        XCTAssertTrue(Policy.shouldTurnOffScreen(inputs { $0.onAC = false; $0.acOnly = false }))
    }

    func testNeverTurnsOffWithExternalDisplay() {
        XCTAssertFalse(Policy.shouldTurnOffScreen(inputs { $0.externalDisplay = true }),
                       "外接显示器模式下关屏会把外接屏也关掉")
    }

    func testSkipsWhenScreenAlreadyOff() {
        XCTAssertFalse(Policy.shouldTurnOffScreen(inputs { $0.builtinDisplayOn = false }))
    }

    func testThrottlesRepeatedTurnOff() {
        XCTAssertFalse(Policy.shouldTurnOffScreen(inputs { $0.secondsSinceLastOff = 1 }))
        XCTAssertFalse(Policy.shouldTurnOffScreen(inputs { $0.secondsSinceLastOff = Policy.minSecondsBetweenScreenOff }))
        XCTAssertTrue(Policy.shouldTurnOffScreen(inputs { $0.secondsSinceLastOff = Policy.minSecondsBetweenScreenOff + 0.1 }))
    }
}

final class MenuBarIconTests: XCTestCase {

    func testIconReflectsState() {
        XCTAssertEqual(Policy.menuBarSymbol(screenOffOn: true, keepAwakeOn: true, awakeApplied: true), "eye.fill")
        XCTAssertEqual(Policy.menuBarSymbol(screenOffOn: true, keepAwakeOn: true, awakeApplied: false), "eye")
        XCTAssertEqual(Policy.menuBarSymbol(screenOffOn: false, keepAwakeOn: true, awakeApplied: true), "eye.fill")
        XCTAssertEqual(Policy.menuBarSymbol(screenOffOn: true, keepAwakeOn: false, awakeApplied: false), "eye")
        XCTAssertEqual(Policy.menuBarSymbol(screenOffOn: false, keepAwakeOn: false, awakeApplied: false), "eye.slash")
    }
}

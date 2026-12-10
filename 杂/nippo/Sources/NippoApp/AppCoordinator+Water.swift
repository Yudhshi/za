import Foundation
import NippoCore

/// 喝水提醒:勤務時間に 60 分ごと、左上の小窓で「喝口水」。面板の喝水の格を押しても 1 杯と数える
extension AppCoordinator {
    var waterDueAt: Date {
        WaterReminder.dueAt(lastDrinkAt: lastDrinkAt, snoozedUntil: waterSnoozedUntil)
    }

    func checkWater(now: Date, working: Bool) {
        guard settings.waterEnabled else {
            if waterPrompt { waterPrompt = false }
            return
        }
        let today = DayKey.key(for: now)
        let cups = settings.waterCups(today: today)
        if cups != waterCups { waterCups = cups }
        let events = postureEvents(now: now)
        let justEnded = lastBusyAt.map { now.timeIntervalSince($0) < BreakReminder.afterMeetingGrace } ?? false
        let busy = inCall || justEnded || BreakReminder.isInMeeting(events: events, now: now)
        // 出ている「喝口水」は会議に入ったら・勤務が終わったら閉じる(答えるまで出しておく)
        let ask = waterPrompt
            ? working && !busy && posturePrompt == nil
            : WaterReminder.shouldAsk(now: now, dueAt: waterDueAt, working: working, busy: busy,
                                      otherPrompt: posturePrompt != nil)
        if ask != waterPrompt {
            waterPrompt = ask
            if ask { AppLog.shared.log("water", "prompt") }
        }
    }

    /// 「喝了」・面板の喝水の格:1 杯数えて、次は 60 分後
    func drinkWater() {
        let now = Date()
        waterCups += 1
        settings.setWaterCups(waterCups, today: DayKey.key(for: now))
        lastDrinkAt = now
        waterSnoozedUntil = nil
        waterPrompt = false
        AppLog.shared.log("water", "cup \(waterCups)")
    }

    /// 押し間違えた 1 杯を戻す(面板の喝水の格の右クリック)
    func undoWater() {
        guard waterCups > 0 else { return }
        waterCups -= 1
        settings.setWaterCups(waterCups, today: DayKey.key(for: Date()))
    }

    /// 「20 分钟后」
    func snoozeWater() {
        waterSnoozedUntil = Date().addingTimeInterval(TimeInterval(WaterReminder.snoozeMinutes * 60))
        waterPrompt = false
    }
}

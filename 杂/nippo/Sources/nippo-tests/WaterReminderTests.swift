import Foundation
import NippoCore

func runWaterReminderTests() {
    print("WaterReminder")
    let drank = tokyoDate(2026, 12, 15, 13, 0)

    T.run("due an hour after the last cup, or after the snooze if later") {
        T.expectEqual(WaterReminder.dueAt(lastDrinkAt: drank, snoozedUntil: nil), tokyoDate(2026, 12, 15, 14, 0))
        T.expectEqual(WaterReminder.dueAt(lastDrinkAt: drank, snoozedUntil: tokyoDate(2026, 12, 15, 14, 20)),
                      tokyoDate(2026, 12, 15, 14, 20))
        T.expectEqual(WaterReminder.dueAt(lastDrinkAt: drank, snoozedUntil: tokyoDate(2026, 12, 15, 13, 20)),
                      tokyoDate(2026, 12, 15, 14, 0), "an old snooze does not pull the reminder earlier")
    }

    T.run("asks only at work, when free and no other popup is up") {
        let due = tokyoDate(2026, 12, 15, 14, 0)
        let at = tokyoDate(2026, 12, 15, 14, 1)
        T.expect(WaterReminder.shouldAsk(now: at, dueAt: due, working: true, busy: false, otherPrompt: false), "due")
        T.expect(!WaterReminder.shouldAsk(now: tokyoDate(2026, 12, 15, 13, 59), dueAt: due,
                                          working: true, busy: false, otherPrompt: false), "not yet")
        T.expect(!WaterReminder.shouldAsk(now: at, dueAt: due, working: false, busy: false, otherPrompt: false), "off hours")
        T.expect(!WaterReminder.shouldAsk(now: at, dueAt: due, working: true, busy: true, otherPrompt: false), "in a meeting")
        T.expect(!WaterReminder.shouldAsk(now: at, dueAt: due, working: true, busy: false, otherPrompt: true),
                 "the posture popup wins")
    }

    T.run("cups count only for the saved day") {
        T.expectEqual(WaterReminder.cups(savedDay: "2026-12-15", savedCups: 3, today: "2026-12-15"), 3)
        T.expectEqual(WaterReminder.cups(savedDay: "2026-12-14", savedCups: 7, today: "2026-12-15"), 0)
        T.expectEqual(WaterReminder.cups(savedDay: nil, savedCups: 0, today: "2026-12-15"), 0)
    }
}

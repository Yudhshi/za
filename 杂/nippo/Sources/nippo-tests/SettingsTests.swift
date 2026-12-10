import Foundation
import NippoCore

func runSettingsTests() {
    T.run("defaults and roundtrip") {
        let suite = "nippo-test-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        defer { d.removePersistentDomain(forName: suite) }
        let s = AppSettings(defaults: d)

        T.expectEqual(s.reminderLeadMinutes, 5)
        T.expect(s.reportsRoot.hasSuffix("Documents/日報"), "default root, got \(s.reportsRoot)")

        s.reminderLeadMinutes = 10
        T.expectEqual(AppSettings(defaults: d).reminderLeadMinutes, 10)

        T.expectEqual(s.workStartTime, "09:00")
        T.expectEqual(s.workEndTime, "18:00")
        T.expect(s.isWithinWorkHours(tokyoDate(2026, 10, 1, 9, 0), calendar: tokyoCalendar), "start inclusive")
        T.expect(!s.isWithinWorkHours(tokyoDate(2026, 10, 1, 18, 0), calendar: tokyoCalendar), "end exclusive")
        s.workStartTime = "8:45"
        T.expect(s.isWithinWorkHours(tokyoDate(2026, 10, 1, 8, 50), calendar: tokyoCalendar), "custom start")
        s.workEndTime = "junk"
        T.expect(!s.isWithinWorkHours(tokyoDate(2026, 10, 1, 18, 30), calendar: tokyoCalendar), "bad end falls back to 18:00")

        T.expectEqual(s.loginItemMovedToYudh, false)

        T.expectEqual(s.postureEnabled, true)
        T.expectEqual(s.sitMinutes, 30, "the sit / stand plan is fixed")
        T.expectEqual(s.standMinutes, 30)
        d.set(40, forKey: "sitMinutes")
        T.expectEqual(AppSettings(defaults: d).sitMinutes, 30, "a value saved by an older version is ignored")
        T.expectEqual(s.meetingStandAsk, true, "asks to stand for meetings by default")
        T.expectEqual(s.callDetection, true, "mic / camera in use counts as a meeting by default")
        s.callDetection = false
        T.expectEqual(AppSettings(defaults: d).callDetection, false)
        s.meetingStandAsk = false
        T.expectEqual(AppSettings(defaults: d).meetingStandAsk, false, "the stand-for-meeting toggle survives a restart")
    }

    T.run("migration: settings of retired features are removed, once") {
        let suite = "nippo-test-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        defer { d.removePersistentDomain(forName: suite) }
        d.set(1, forKey: "settingsVersion")
        d.set("事例公開", forKey: "taskMemo")
        d.set("08:53", forKey: "workBeganTime")
        d.set("社長研修", forKey: "shachokenKeywords")
        d.set("转肩\n向后转 10 次", forKey: "stretches")
        d.set(["2026-10-01": 1], forKey: "breathLog")
        d.set("/tmp/sync", forKey: "syncRoot")
        d.set([640.0, 1100.0], forKey: "postureTopLeft")
        d.set([12.0, 860.0], forKey: "panelVisibleTopLeft")
        d.set(false, forKey: "meetingStandAsk")
        _ = AppSettings(defaults: d)
        for key in ["taskMemo", "workBeganTime", "shachokenKeywords", "stretches", "breathLog", "syncRoot",
                    "postureTopLeft", "panelVisibleTopLeft"] {
            T.expect(d.object(forKey: key) == nil, "\(key) removed")
        }
        T.expectEqual(AppSettings(defaults: d).meetingStandAsk, false, "settings still in use are kept")
        d.set("again", forKey: "taskMemo")
        _ = AppSettings(defaults: d)
        T.expectEqual(d.string(forKey: "taskMemo"), "again", "migrates only once")

        let fresh = "nippo-test-\(UUID().uuidString)"
        let e = UserDefaults(suiteName: fresh)!
        defer { e.removePersistentDomain(forName: fresh) }
        let t = AppSettings(defaults: e)
        T.expectEqual(t.waterEnabled, true, "water reminder is on by default")
        T.expectEqual(t.waterCups(today: "2026-12-15"), 0)
        t.setWaterCups(3, today: "2026-12-15")
        T.expectEqual(AppSettings(defaults: e).waterCups(today: "2026-12-15"), 3, "cups survive a restart")
        T.expectEqual(AppSettings(defaults: e).waterCups(today: "2026-12-16"), 0, "a new day starts from zero")
        t.setWaterCups(-2, today: "2026-12-16")
        T.expectEqual(t.waterCups(today: "2026-12-16"), 0, "never below zero")
    }

    T.run("time parsing with fallback") {
        let suite = "nippo-test-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        defer { d.removePersistentDomain(forName: suite) }
        let s = AppSettings(defaults: d)
        var t = s.timeComponents("21:00", fallback: (21, 0))
        T.expectEqual(t.hour, 21); T.expectEqual(t.minute, 0)
        t = s.timeComponents("9:05", fallback: (21, 0))
        T.expectEqual(t.hour, 9); T.expectEqual(t.minute, 5)
        t = s.timeComponents("junk", fallback: (21, 0))
        T.expectEqual(t.hour, 21); T.expectEqual(t.minute, 0)
        t = s.timeComponents("24:00", fallback: (21, 0))
        T.expectEqual(t.hour, 21, "out-of-range hour falls back")
    }
}

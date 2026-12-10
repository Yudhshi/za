import Foundation

/// 喝水提醒:勤務時間に、最後に飲んでから 60 分たったら小窓で「喝口水」と聞く。
/// 会議の最中・直前・通話中と、ほかの小窓(坐站)が出ているあいだは聞かない。「20 分钟后」で後回し
public enum WaterReminder {
    /// 次に聞くまでの間隔
    public static let interval: TimeInterval = 60 * 60
    /// 「20 分钟后」
    public static let snoozeMinutes = 20
    /// 一日の目標(杯)
    public static let goal = 8

    /// 次に聞く時刻:最後に飲んだ(勤務の始まり)から interval 後。後回ししていればその時刻のほうが遅ければそちら
    public static func dueAt(lastDrinkAt: Date, snoozedUntil: Date?) -> Date {
        max(lastDrinkAt.addingTimeInterval(interval), snoozedUntil ?? .distantPast)
    }

    /// いま「喝口水」を出すか。busy = 会議の最中・直前・通話中・終わってすぐ。otherPrompt = 坐站の小窓が出ている
    public static func shouldAsk(now: Date, dueAt: Date, working: Bool, busy: Bool, otherPrompt: Bool) -> Bool {
        working && !busy && !otherPrompt && now >= dueAt
    }

    /// 今日の杯数(保存した日が今日でなければ 0)
    public static func cups(savedDay: String?, savedCups: Int, today: String) -> Int {
        savedDay == today ? max(0, savedCups) : 0
    }
}

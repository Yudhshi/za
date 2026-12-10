import Foundation

/// メニューバータイトル用の「次の会議」選定と表示文字列。
public enum NextEventPolicy {
    /// パネルのヒーローカード用:開催中を含む「いまの/次の」会議。
    /// メニューバーの statusTitle(次の未開始のみ)とは意図的に別基準。
    public static func currentOrNext(events: [MeetingEvent], now: Date) -> MeetingEvent? {
        events
            .filter { !$0.isAllDay && $0.end > now }
            .min(by: { $0.start < $1.start })
    }

    public static func nextUpcoming(events: [MeetingEvent], now: Date) -> MeetingEvent? {
        events
            .filter { !$0.isAllDay && $0.start > now }
            .min(by: { $0.start < $1.start })
    }

    /// 「定例MTGまで 5分」/ 60分以上は「定例MTGまで 1:23」。次の会議がなければ nil。
    /// 分は切り上げ(残り 4:30 → 「まで 5分」)。タイトルは maxTitleLength で省略。
    public static func statusTitle(events: [MeetingEvent], now: Date,
                                   maxTitleLength: Int = 10) -> String? {
        guard let next = nextUpcoming(events: events, now: now) else { return nil }
        let minutes = max(1, Int(ceil(next.start.timeIntervalSince(now) / 60)))
        let countdown: String
        if minutes < 60 {
            countdown = "\(minutes)分钟"
        } else {
            countdown = String(format: "%d:%02d", minutes / 60, minutes % 60)
        }
        var title = next.title
        if title.count > maxTitleLength {
            title = String(title.prefix(maxTitleLength)) + "…"
        }
        return "\(title) 还有\(countdown)"
    }
}

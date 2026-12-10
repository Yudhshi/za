import Foundation

/// 昇降デスクの座り/立ちの切り替えリマインド(判定だけ。通知・アイドル検出はアプリ側)。
/// 会議中と会議の直前は出さない:予定が終わったあとの tick で出る。
public enum BreakReminder {
    /// 机の高さは測れないので、ユーザーの「立った/座った」で切り替える
    public enum Posture: String, Sendable {
        case sitting, standing
    }

    /// 会議とみなす予定:Google Meet のリンクがあるものだけ(ユーザー指定。
    /// Meet の無い予定は、参加者がいても Zoom 等でも会議扱いしない)
    static func isMeeting(_ e: MeetingEvent) -> Bool {
        !e.isAllDay && e.joinURL?.host?.lowercased() == "meet.google.com"
    }

    /// 会議中、または開始 lead 秒前から開始まで(参加直前に割り込まない)
    public static func isInMeeting(events: [MeetingEvent], now: Date,
                                   lead: TimeInterval = 5 * 60) -> Bool {
        events.contains { e in
            isMeeting(e) && e.start.addingTimeInterval(-lead) <= now && now < e.end
        }
    }

    /// 画面上部に出す小窓の状態
    public enum Prompt: Equatable, Sendable {
        case askStand   // 「立ちましたか?」
        case askSit     // 「座りましたか?」
    }

    /// 30 秒ごとの判定:いま出すべき小窓(nil = 出さない)。
    /// Meet の会議中・直前は何も出さない。切り替え時刻を過ぎたら姿勢に応じて尋ねる
    public static func desiredPrompt(posture: Posture, now: Date,
                                     dueAt: Date, inMeeting: Bool) -> Prompt? {
        if inMeeting { return nil }
        if now >= dueAt { return posture == .sitting ? .askStand : .askSit }
        return nil
    }

    /// 今の姿勢になってから interval 分以上たったか
    public static func isDue(now: Date, since: Date, intervalMinutes: Int) -> Bool {
        now.timeIntervalSince(since) >= TimeInterval(intervalMinutes * 60)
    }
}

import Foundation

/// 昇降デスクの座り/立ちの切り替えリマインド(判定だけ。通知・アイドル検出・通話の検出はアプリ側)。
/// 会議中と会議の直前・通話中(マイクかカメラが使われている)は出さない:終わって 1 分たってから出る。
/// 座っていて会議が近づいたら「站着开会？」と聞く(立って会議に出るのが好き、というユーザーの希望)。
public enum BreakReminder {
    /// 机の高さは測れないので、ユーザーの「立った/座った」で切り替える
    public enum Posture: String, Sendable {
        case sitting, standing
    }

    /// 坐站の計画(ユーザーが決めなくていいように固定):坐 30 → 站 30 の繰り返し。
    /// 8 時間で約 4 時間立つ(Buckley 2015 の専門家声明:立つ・軽く動く時間を 1 日 2 時間から 4 時間へ)。
    /// 立つのが好きな人なので上の目標から。同じ姿勢を 30 分より長く続けない
    public static let planSitMinutes = 30
    public static let planStandMinutes = 30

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

    /// 会前に「站着开会？」と聞く時間:開始の 10 分前から開始まで
    public static let meetingAskWindow: TimeInterval = 10 * 60
    /// 座ってからこれより短ければ会前に聞かない(立ち終えて座った直後に、また立つか聞かない)
    public static let meetingAskMinimumSitting: TimeInterval = 10 * 60
    /// 会議・通話が終わってから小窓を出すまで待つ時間(会議が延びた・すぐ次の通話に入る)
    public static let afterMeetingGrace: TimeInterval = 60
    /// 「开完会了」と添えるのは、5 分以上続いた会議・通話が終わって 10 分以内(音声入力や短い通話には添えない)
    public static let afterMeetingMinimum: TimeInterval = 5 * 60
    public static let afterMeetingWording: TimeInterval = 10 * 60
    /// 水を持って入るほど長い会議
    public static let longMeeting: TimeInterval = 45 * 60

    /// 予定より早く終わった会議を除く:その会議の通話(開始の 5 分前より後に始まり、5 分以上続いた)が
    /// 終わっていれば(いまは通話していない前提)、その会議は終わったとみなし、予定の終わりまで待たずに聞く。
    /// 短いマイク(音声入力など)では終わらせない(電話で出ている会議の最中に音声入力しても、会議は続いている)。
    /// 前の会議の通話が次の会議の開始に食い込んだだけなら、次の会議は終わらせない(連続した会議)。
    /// 通話を見張っていないときは lastCall = nil
    public static func excludingEndedEarly(_ events: [MeetingEvent], now: Date,
                                           lastCall: DateInterval?) -> [MeetingEvent] {
        guard let call = lastCall, call.end <= now, call.duration >= afterMeetingMinimum else { return events }
        return events.filter { e in
            !(call.start >= e.start.addingTimeInterval(-5 * 60) && e.start < call.end && now < e.end)
        }
    }

    /// 問いに「开完会了」と添えるか:busySince〜lastBusyAt の会議・通話が 5 分以上続き、終わって 10 分以内
    public static func saysAfterMeeting(now: Date, busySince: Date?, lastBusyAt: Date?) -> Bool {
        guard let since = busySince, let last = lastBusyAt else { return false }
        return last.timeIntervalSince(since) >= afterMeetingMinimum
            && now.timeIntervalSince(last) < afterMeetingWording
    }

    public static func isLong(_ meeting: MeetingEvent) -> Bool {
        meeting.end.timeIntervalSince(meeting.start) >= longMeeting
    }

    /// これから始まる会議のうち、いちばん近いもの(開始の window 秒前から開始まで。始まったものは含まない)
    public static func upcomingMeeting(events: [MeetingEvent], now: Date,
                                       window: TimeInterval = meetingAskWindow) -> MeetingEvent? {
        events
            .filter { isMeeting($0) && $0.start > now && $0.start.timeIntervalSince(now) <= window }
            .min { $0.start < $1.start }
    }

    /// 「站着开会？」と聞く会議(nil = 聞かない):座っていて(10 分以上)、10 分以内に会議が始まり、
    /// その会議にまだ答えていないとき。別の会議の最中は聞かない(連続した会議は前の会議が終わってから)
    public static func meetingStandAsk(events: [MeetingEvent], now: Date, posture: Posture,
                                       sittingSince: Date, answered: Set<String>) -> MeetingEvent? {
        guard posture == .sitting,
              now.timeIntervalSince(sittingSince) >= meetingAskMinimumSitting,
              !isInMeeting(events: events, now: now, lead: 0),
              let next = upcomingMeeting(events: events, now: now),
              !answered.contains(next.id) else { return nil }
        return next
    }

    /// 離席の判定に使う無操作の秒数:会議・通話のあいだの無操作は数えない
    /// (聞いているだけで操作しない。終わった瞬間に「3 分以上操作なし = 離席」と数えて座った時間を消さないように)
    public static func awayIdle(idle: TimeInterval, now: Date, lastBusyAt: Date?) -> TimeInterval {
        guard let lastBusyAt else { return idle }
        return min(idle, max(0, now.timeIntervalSince(lastBusyAt)))
    }

    /// 画面上部に出す小窓の状態
    public enum Prompt: Equatable, Sendable {
        case askStand   // 「立ちましたか?」
        case askSit     // 「座りましたか?」
        case standForMeeting   // 会前:「站着开会？」
    }

    /// 30 秒ごとの判定:いま出すべき小窓(nil = 出さない)。
    /// 通話中は何も出さない。座っていて会議が近ければ「站着开会？」(開始前 5 分の中でも聞く:会議の話なので割り込みではない)。
    /// Meet の会議中・直前と、会議・通話が終わって quietUntil までは出さない。
    /// 切り替え時刻を過ぎたら姿勢に応じて尋ねる
    public static func desiredPrompt(posture: Posture, now: Date,
                                     dueAt: Date, inMeeting: Bool,
                                     inCall: Bool = false, standForMeeting: Bool = false,
                                     quietUntil: Date? = nil) -> Prompt? {
        if inCall { return nil }
        if standForMeeting, posture == .sitting { return .standForMeeting }
        if inMeeting { return nil }
        if let quietUntil, now < quietUntil { return nil }
        if now >= dueAt { return posture == .sitting ? .askStand : .askSit }
        return nil
    }
}

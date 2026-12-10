import Foundation
import Combine

public final class AppSettings: ObservableObject {
    private let d: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.d = defaults
        migrate()
    }

    /// 設定の版(保存が無い = 0:前の版)。片付けを一度だけにするため
    static let settingsVersion = 3

    /// 2026-12-10 に廃止した機能と、使わなくなった窓の位置(出勤時刻・いまのタスク・シャチョケン・拉伸・腹式呼吸・日课・英語の同期)の保存値を消す(一度だけ)
    static let retiredKeys = [
        "workBeganTime", "workBeganDay", "taskMemo", "shachokenKeywords",
        "fixedStretches", "stretches", "lastStretchIndex", "breathHabit", "breathLog",
        "ritualVideos", "ritualStretches", "ritualStrength", "ritualFloor", "ritualStrengthOn",
        "ritualStrengthLog", "ritualLog", "syncRoot", "agendaExport", "libraryExport",
        "habitsWrittenPath", "deviceName",
        // 2026-12-10 v13.5:面板と小窓は左上に固定(動かした位置は使わない)
        "postureTopLeft", "panelVisibleTopLeft", "panelTopLeft",
    ]

    private func migrate() {
        guard d.integer(forKey: "settingsVersion") < Self.settingsVersion else { return }
        Self.retiredKeys.forEach { d.removeObject(forKey: $0) }
        d.set(Self.settingsVersion, forKey: "settingsVersion")
    }

    public var reminderLeadMinutes: Int {
        get { d.object(forKey: "reminderLeadMinutes") as? Int ?? 5 }
        set { d.set(newValue, forKey: "reminderLeadMinutes"); objectWillChange.send() }
    }

    /// データ保存先(DB・ログ)。既存データのためパス名は据え置き
    public var reportsRoot: String {
        get {
            d.string(forKey: "reportsRoot")
                ?? ("~/Documents/日報" as NSString).expandingTildeInPath
        }
        set { d.set(newValue, forKey: "reportsRoot"); objectWillChange.send() }
    }

    /// ログイン項目の自動登録を一度だけ行うためのフラグ
    public var autoLaunchApplied: Bool {
        get { d.bool(forKey: "autoLaunchApplied") }
        set { d.set(newValue, forKey: "autoLaunchApplied"); objectWillChange.send() }
    }

    /// Nippo.app → Yudh.app の改名後に、ログイン項目を新しい場所で登録し直したか
    public var loginItemMovedToYudh: Bool {
        get { d.bool(forKey: "loginItemMovedToYudh") }
        set { d.set(newValue, forKey: "loginItemMovedToYudh"); objectWillChange.send() }
    }

    /// 勤務時間("HH:mm")。立ち作業リマインドはこの時間帯だけ動く
    public var workStartTime: String {
        get { d.string(forKey: "workStartTime") ?? "09:00" }
        set { d.set(newValue, forKey: "workStartTime"); objectWillChange.send() }
    }

    public var workEndTime: String {
        get { d.string(forKey: "workEndTime") ?? "18:00" }
        set { d.set(newValue, forKey: "workEndTime"); objectWillChange.send() }
    }

    /// 勤務時間内か(開始 ≦ 今 < 終了。不正な値は 9:00–18:00 とみなす)
    public func isWithinWorkHours(_ date: Date, calendar: Calendar = .current) -> Bool {
        let start = timeComponents(workStartTime, fallback: (9, 0))
        let end = timeComponents(workEndTime, fallback: (18, 0))
        let c = calendar.dateComponents([.hour, .minute], from: date)
        let now = c.hour! * 60 + c.minute!
        let s = start.hour * 60 + start.minute, e = end.hour * 60 + end.minute
        if s == e { return false }
        // 終了が開始より早ければ深夜をまたぐ時間帯(22:00–06:00)
        return s < e ? (now >= s && now < e) : (now >= s || now < e)
    }

    /// 昇降デスクの座り/立ち切り替えリマインド
    public var postureEnabled: Bool {
        get { d.object(forKey: "postureEnabled") as? Bool ?? true }
        set { d.set(newValue, forKey: "postureEnabled"); objectWillChange.send() }
    }

    /// 坐る / 立つ分数は計画で固定(設定には出さない。前の版で保存した値は使わない)
    public var sitMinutes: Int { BreakReminder.planSitMinutes }

    public var standMinutes: Int { BreakReminder.planStandMinutes }

    /// 喝水提醒(勤務時間に 60 分ごと「喝口水」)
    public var waterEnabled: Bool {
        get { d.object(forKey: "waterEnabled") as? Bool ?? true }
        set { d.set(newValue, forKey: "waterEnabled"); objectWillChange.send() }
    }

    /// 今日飲んだ杯数(waterDay の日の分。日付が変わったら 0 から)
    public func waterCups(today: String) -> Int {
        WaterReminder.cups(savedDay: d.string(forKey: "waterDay"), savedCups: d.integer(forKey: "waterCups"), today: today)
    }

    public func setWaterCups(_ cups: Int, today: String) {
        d.set(today, forKey: "waterDay")
        d.set(max(0, cups), forKey: "waterCups")
    }

    /// 座っていて 10 分以内に会議が始まるとき「站着开会？」と聞く(立って会議に出るのが好み)
    public var meetingStandAsk: Bool {
        get { d.object(forKey: "meetingStandAsk") as? Bool ?? true }
        set { d.set(newValue, forKey: "meetingStandAsk"); objectWillChange.send() }
    }

    /// マイクかカメラが使われていたら通話中とみなす(小窓を出さない・無操作を離席と数えない)。日历に無い会議にも効く
    public var callDetection: Bool {
        get { d.object(forKey: "callDetection") as? Bool ?? true }
        set { d.set(newValue, forKey: "callDetection"); objectWillChange.send() }
    }

    public func timeComponents(_ value: String,
                               fallback: (hour: Int, minute: Int)) -> (hour: Int, minute: Int) {
        let parts = value.split(separator: ":")
        if parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]),
           (0...23).contains(h), (0...59).contains(m) {
            return (h, m)
        }
        return fallback
    }
}

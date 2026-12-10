import Foundation
import AppKit
import ServiceManagement
import NippoCore

@MainActor
final class AppCoordinator: ObservableObject {
    let settings = AppSettings()
    let db: AppDatabase
    let quietDays: QuietDayChecker

    @Published var todayEvents: [MeetingEvent] = []
    @Published var statusBarTitle: String?
    // 座り/立ちの切り替え(AppCoordinator+Posture.swift)。extension は stored property を持てないのでここに置く
    @Published var posture: BreakReminder.Posture = .sitting
    @Published var postureSince = Date()
    var postureRemindAt: Date?
    private var wasWorking = false
    /// 画面上部の小窓(nil で閉じる)。変わるたびに小窓を出し入れ・サイズ調整する
    @Published var posturePrompt: BreakReminder.Prompt? {
        didSet { posturePanel.update() }
    }
    lazy var posturePanel = PosturePanelController(coordinator: self)

    let calendarProvider: CalendarProviding = EventKitCalendar()
    private var timer: Timer?
    @Published var calendarAuthorized = false

    init() {
        let dbPath = (settings.reportsRoot as NSString)
            .appendingPathComponent("nippo.sqlite")
        do {
            db = try AppDatabase(path: dbPath)
        } catch {
            fatalError("DB 初期化失敗: \(error)")
        }
        AppLog.shared.configure(root: URL(fileURLWithPath: settings.reportsRoot))
        AppLog.shared.log("app", "起動 v1.1")
        quietDays = QuietDayChecker(db: db)

        // 初回起動時にログイン項目を自動登録(ユーザーがシステム設定で外したら再登録しない)
        if Bundle.main.bundleIdentifier != nil, !settings.autoLaunchApplied {
            try? SMAppService.mainApp.register()
            settings.autoLaunchApplied = true
        }

        NotificationService.shared.requestPermission()
        // 打刻機能は 2026-09-29 に廃止。旧版が OS に予約した退勤リマインドを掃除する
        NotificationService.shared.cancelPending(prefix: "nippo-punch")
        // 出勤時刻・いまのタスク・次のシャチョケン・ストレッチは 2026-12-10 に廃止。残った設定値を消す
        for key in ["workBeganTime", "workBeganDay", "taskMemo", "shachokenKeywords",
                    "stretches", "lastStretchIndex"] {
            UserDefaults.standard.removeObject(forKey: key)
        }
        Task { [weak self] in
            let ok = await self?.calendarProvider.requestAccess() ?? false
            await MainActor.run {
                self?.calendarAuthorized = ok
                self?.refreshTodayEvents()
            }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    func tick() {
        let now = Date()

        // 勤務時間に入ったら(毎朝・再起動時)座り作業として計り始める
        let working = isWorkingNow
        if working && !wasWorking {
            posture = .sitting
            resetPostureTimer(now: now)
        }
        wasWorking = working

        // メニューの会議一覧はお休みの日でも更新する。
        // 会議リマインドは OS 予約制(scheduleMeetingReminders):スリープで時刻を跨いでも届く
        refreshTodayEvents()

        // 座り/立ちの切り替え(勤務日の勤務時間のみ・会議中は後回し)
        checkPosture(now: now)
    }

    private var eventsRefreshInFlight = false

    func refreshTodayEvents() {
        guard calendarAuthorized, !eventsRefreshInFlight else { return }
        eventsRefreshInFlight = true
        let provider = calendarProvider
        // EventKit の同期フェッチをメインスレッドから追い出す(終極監査 major の修正)
        Task.detached(priority: .utility) { [weak self] in
            let events = provider.events(on: Date())
            await MainActor.run {
                guard let self else { return }
                self.eventsRefreshInFlight = false
                self.todayEvents = events
                self.statusBarTitle = NextEventPolicy.statusTitle(events: events, now: Date())
                self.scheduleMeetingReminders(for: events)
            }
        }
    }

    /// 予約済みの会議リマインド(ID → 内容)。30 秒ごとの再計算で同じ予約を積み直さない
    /// (毎回 add+ログしていたため nippo.log が 1 日数千行になり、数日でローテートして履歴が消えていた)
    private var scheduledMeetingReminders: [String: String] = [:]

    /// 今日の残り会議のリマインドを OS に事前予約する(30 秒ポーリング撤廃・スリープ耐性)。
    /// お休みの日(週末・祝日・休暇日)は予約せず取消す。変更・削除された予定の予約も reconcile で取消す。
    func scheduleMeetingReminders(for events: [MeetingEvent]) {
        guard isWorkday else {
            scheduledMeetingReminders.removeAll()
            NotificationService.shared.reconcileMeetingReminders(validIDs: [])
            return
        }
        let lead = settings.reminderLeadMinutes
        var next: [String: String] = [:]
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        for e in events where !e.isAllDay {
            let fireDate = e.start.addingTimeInterval(TimeInterval(-lead * 60))
            guard fireDate.timeIntervalSinceNow > 1 else { continue }
            let id = "nippo-meet-\(e.id)-\(Int(e.start.timeIntervalSince1970))-\(lead)"
            let title = "まもなく会議: \(e.title)"
            let body = "\(f.string(from: e.start)) 開始"
                + (e.joinURL != nil ? "。クリックで参加" : "")
            let signature = [title, body, e.joinURL?.absoluteString ?? ""]
                .joined(separator: "\n")
            next[id] = signature
            // 同じ ID・同じ内容で予約済みなら積み直さない(件名や参加リンクの変更時だけ差し替え)
            guard scheduledMeetingReminders[id] != signature else { continue }
            NotificationService.shared.scheduleMeetingReminder(
                identifier: id, title: title, body: body,
                joinURL: e.joinURL, fireDate: fireDate)
        }
        scheduledMeetingReminders = next
        NotificationService.shared.reconcileMeetingReminders(validIDs: Set(next.keys))
    }

    /// お休みの日の理由(週末/祝日/設定の休暇日)。勤務日なら nil。カレンダーの予定は見ない
    var quietReasonToday: String? {
        (try? quietDays.reason(for: Date()))?.rawValue
    }

    /// 勤務日か(会議リマインドを出す日)
    var isWorkday: Bool { quietReasonToday == nil }

    /// 勤務日の勤務時間内か(立ち作業リマインドを出す時間)
    var isWorkingNow: Bool {
        isWorkday && settings.isWithinWorkHours(Date())
    }
}

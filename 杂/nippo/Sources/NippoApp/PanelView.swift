import AppKit
import SwiftUI
import NippoCore

/// 左上の面板(v13.5「Dark」)。一目で分かるものだけ:
/// 曜日 / 次の会議(件名・倒计时・加入)/ 坐站と喝水の圆环 / そのあとの会議(時刻と件名)
struct PanelView: View {
    @ObservedObject var coordinator: AppCoordinator

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { context in
            content(now: max(context.date, Date()))
        }
        .frame(width: Look.panelWidth)
        .panelGlass()
        .yudhEnvironment()
        .onAppear { coordinator.refreshTodayEvents() }
    }

    private func content(now: Date) -> some View {
        let events = coordinator.todayEvents
        let current = NextEventPolicy.currentOrNext(events: events, now: now)
        return VStack(alignment: .leading, spacing: Look.gap) {
            PanelHeader(coordinator: coordinator, now: now)
            hero(current: current, events: events, now: now)
            tiles(now: now)
            if let current {
                LaterMeetings(events: events.filter { !$0.isAllDay && $0.start > current.start && $0.end > now }
                                            .sorted { $0.start < $1.start })
            }
        }
        .padding(Look.padding)
    }

    @ViewBuilder
    private func hero(current: MeetingEvent?, events: [MeetingEvent], now: Date) -> some View {
        if !coordinator.calendarAuthorized {
            CalendarAccessCard()
        } else if let current {
            MeetingCard(event: current, now: now) { coordinator.mainPanel?.hide() }
        } else {
            // 日付が変わって読み直す前は、昨日読んだ「明日」を見せない
            let fresh = coordinator.eventsDay == DayKey.key(for: now)
            let tomorrow = fresh ? NextEventPolicy.currentOrNext(events: coordinator.tomorrowEvents, now: now) : nil
            DayDoneCard(title: events.contains { !$0.isAllDay } ? "今天的会都结束了" : "今天没有会议",
                        tomorrow: tomorrow)
        }
    }

    @ViewBuilder
    private func tiles(now: Date) -> some View {
        let posture = coordinator.settings.postureEnabled && coordinator.isWorkingNow
        let water = coordinator.settings.waterEnabled
        if posture || water {
            HStack(spacing: Look.gap) {
                if posture { PostureTile(coordinator: coordinator, now: now) }
                if water { WaterTile(coordinator: coordinator) }
            }
        }
    }
}

// MARK: - 曜日と电源

private struct PanelHeader: View {
    @ObservedObject var coordinator: AppCoordinator
    let now: Date

    var body: some View {
        HStack(spacing: 8) {
            Text(now.formatted(.dateTime.weekday(.wide).locale(Theme.weekdayLocale)))
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.primary)
            if let reason = coordinator.quietReasonToday {
                Text(reason)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .help("今天不提醒会议和站立")
            }
            Spacer(minLength: 0)
            // 設定は ⌘,、⌘Q はすぐ終了(ボタンは置かない)
            Group {
                Button("设置") { coordinator.openSettings() }
                    .keyboardShortcut(",", modifiers: .command)
                Button("退出") { NSApp.terminate(nil) }
                    .keyboardShortcut("q", modifiers: .command)
            }
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
            PowerButton()
        }
        .frame(height: 30)
        .padding(.leading, 8)
        .padding(.trailing, 2)
    }
}

/// 电源(退出)。按两下才退出(误点后会议提醒和站立提醒都停掉)
private struct PowerButton: View {
    @State private var armed = false
    @State private var hovering = false

    var body: some View {
        Button {
            if armed { NSApp.terminate(nil) } else { armed = true }
        } label: {
            Image(systemName: "power")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(armed ? Color.white : (hovering ? Color.secondary : Color(nsColor: .tertiaryLabelColor)))
                .frame(width: 28, height: 28)
                .background {
                    if armed { Circle().fill(Color(nsColor: .systemRed)) }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        // 3 秒で解除
        .task(id: armed) {
            guard armed else { return }
            try? await Task.sleep(for: .seconds(3))
            armed = false
        }
        .help(armed ? "再按一次退出" : "退出 Yudh（按两下，或 ⌘Q）。设置：⌘,")
        .accessibilityLabel(armed ? "再按一次退出" : "退出 Yudh")
    }
}

// MARK: - 主角卡

/// 次の会議:件名・倒计时・加入。会前 10 分から淡い緑、到点(始まって 1 分)は実心の緑
private struct MeetingCard: View {
    let event: MeetingEvent
    let now: Date
    let joined: () -> Void
    static let time = Date.FormatStyle(date: .omitted, time: .shortened, locale: Theme.locale)

    var body: some View {
        let phase = HeroPolicy.phase(for: event, now: now)
        let display = HeroPolicy.display(for: event, now: now)
        let zero = phase == .zero
        let fill: Color = zero ? Look.green.opacity(0.92) : (phase == .event ? Look.green.opacity(0.22) : Look.card)
        let main: Color = zero ? Color.black.opacity(0.88) : .primary
        let sub: Color = zero ? Color.black.opacity(0.55) : .secondary
        let range = "\(event.start.formatted(Self.time)) – \(event.end.formatted(Self.time))"

        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(event.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(sub)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .typesetting(for: event.title)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Self.value(display))
                        .font(.system(size: Self.isClock(display) ? 44 : 56, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(main)
                        .contentTransition(.numericText(countsDown: true))
                    Text(Self.unit(display.unit))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(sub)
                }
            }
            Spacer(minLength: 0)
            if let url = event.joinURL {
                Button {
                    NSWorkspace.shared.open(url)
                    joined()
                } label: {
                    Image(systemName: "video.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(zero ? Look.green : Color.black)
                        .frame(width: 48, height: 48)
                        .background(zero ? Color.black.opacity(0.86) : Look.green, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
                .help("\(event.start <= now ? "回到会议" : "加入会议")：\(url.host ?? "")（⏎）")
                .accessibilityLabel(event.start <= now ? "回到会议" : "加入会议")
            }
        }
        .padding(EdgeInsets(top: 16, leading: 20, bottom: 16, trailing: 16))
        .card(fill)
        .animation(.smooth, value: phase)
        .help("\(range)  \(event.title)")
        .accessibilityElement(children: .combine)
    }

    /// 分は先頭の 0 を落とす(04 → 4、00 → 0)。時刻(16:30)はそのまま
    static func value(_ display: HeroPolicy.Display) -> String {
        if isClock(display) { return display.value }
        return Int(display.value).map(String.init) ?? display.value
    }

    static func isClock(_ display: HeroPolicy.Display) -> Bool {
        display.unit == .startsAt || display.unit == .endsAt
    }

    static func unit(_ unit: HeroPolicy.Unit) -> String {
        switch unit {
        case .minutesUntil: return "分钟"
        case .startsAt: return "开始"
        case .minutesLeft: return "分钟后结束"
        case .endsAt: return "结束"
        case .zero: return "现在"
        case .ended: return "已结束"
        }
    }
}

/// 今日の会議がもう無い。明日の最初の会議があれば一行
private struct DayDoneCard: View {
    let title: String
    let tomorrow: MeetingEvent?
    static let time = Date.FormatStyle(date: .omitted, time: .shortened, locale: Theme.locale)

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.secondary)
            if let tomorrow {
                Text("明天 \(tomorrow.start.formatted(Self.time)) · \(tomorrow.title)")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .typesetting(for: tomorrow.title)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(EdgeInsets(top: 16, leading: 18, bottom: 16, trailing: 18))
        .card()
    }
}

private struct CalendarAccessCard: View {
    var body: some View {
        HStack(spacing: 12) {
            Text("需要日历权限")
                .font(.system(size: 15, weight: .semibold))
            Spacer(minLength: 0)
            Button("打开设置") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                    NSWorkspace.shared.open(url)
                }
            }
            .buttonStyle(CapsuleButtonStyle(fill: Look.green, text: .black))
        }
        .padding(EdgeInsets(top: 14, leading: 18, bottom: 14, trailing: 14))
        .card()
        .help("用来显示会议和提前提醒")
    }
}

// MARK: - 坐站・喝水

private struct PostureTile: View {
    @ObservedObject var coordinator: AppCoordinator
    let now: Date
    static let time = Date.FormatStyle(date: .omitted, time: .shortened, locale: Theme.locale)

    var body: some View {
        let standing = coordinator.posture == .standing
        let minutes = max(0, Int(now.timeIntervalSince(coordinator.postureSince) / 60))
        let limit = standing ? coordinator.settings.standMinutes : coordinator.settings.sitMinutes
        let dueAt = coordinator.postureDueAt.formatted(Self.time)
        let call: String = coordinator.inCall ? "通话中，挂断 1 分钟后再提醒。" : ""
        let state: String = standing ? "已站 \(minutes) 分钟，\(dueAt) 坐下" : "已坐 \(minutes) 分钟，\(dueAt) 站起来"
        Button {
            coordinator.openPosturePrompt()
        } label: {
            Tile(ring: ProgressRing(progress: Double(minutes) / Double(max(1, limit)),
                                    color: coordinator.inCall ? Color(nsColor: .systemGray) : Look.green,
                                    symbol: standing ? "figure.stand" : "chair.fill"),
                 value: "\(minutes)", unit: "分")
        }
        .buttonStyle(.plain)
        .help(call + state + "。点一下打开小窗")
        .accessibilityLabel(state)
    }
}

private struct WaterTile: View {
    @ObservedObject var coordinator: AppCoordinator

    var body: some View {
        let cups = coordinator.waterCups
        let goal = WaterReminder.goal
        Button {
            coordinator.drinkWater()
        } label: {
            Tile(ring: ProgressRing(progress: Double(cups) / Double(goal), color: Look.cyan,
                                    symbol: "drop.fill", symbolSize: 15),
                 value: "\(cups)", unit: "/\(goal)")
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("撤销一杯") { coordinator.undoWater() }
                .disabled(cups == 0)
        }
        .help("今天喝了 \(cups) 杯。点一下记一杯（右键撤销）")
        .accessibilityLabel("喝了一杯，今天 \(cups) / \(goal) 杯")
    }
}

/// 矮い一行の格:圆环 + 数字
private struct Tile: View {
    let ring: ProgressRing
    let value: String
    let unit: String

    var body: some View {
        HStack(spacing: 12) {
            ring
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .contentTransition(.numericText())
                Text(unit)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity)
        .frame(height: 68)
        .card()
        .contentShape(.rect(cornerRadius: Look.cardRadius))
    }
}

// MARK: - そのあとの会議

private struct LaterMeetings: View {
    let events: [MeetingEvent]
    static let time = Date.FormatStyle(date: .omitted, time: .shortened, locale: Theme.locale)

    var body: some View {
        if !events.isEmpty {
            VStack(spacing: 0) {
                ForEach(events) { event in
                    HStack(spacing: 12) {
                        Text(event.start.formatted(Self.time))
                            .font(.system(size: 13, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 40, alignment: .leading)
                        Text(event.title)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .typesetting(for: event.title)
                        Spacer(minLength: 0)
                    }
                    .frame(height: 36)
                    .padding(.horizontal, 8)
                }
            }
            .padding(EdgeInsets(top: 2, leading: 8, bottom: 4, trailing: 8))
        }
    }
}

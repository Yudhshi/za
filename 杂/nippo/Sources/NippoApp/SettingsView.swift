import SwiftUI
import NippoCore

struct SettingsView: View {
    @ObservedObject var coordinator: AppCoordinator
    @ObservedObject var settings: AppSettings
    @State private var newVacation = Date()
    @State private var vacations: [String] = []

    var body: some View {
        Form {
            Section("会议提醒") {
                Stepper("开始前 \(settings.reminderLeadMinutes) 分钟提醒",
                        value: binding(\.reminderLeadMinutes), in: 1...30)
            }

            Section("工作时间") {
                DatePicker("开始", selection: timeBinding(\.workStartTime),
                           displayedComponents: .hourAndMinute)
                DatePicker("结束", selection: timeBinding(\.workEndTime),
                           displayedComponents: .hourAndMinute)
                Text("站立提醒只在这个时间段内工作。会议提醒在工作日也会提醒时间段外的日程")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("站立提醒（升降桌）") {
                Toggle("提醒我切换坐姿和站姿", isOn: binding(\.postureEnabled))
                Text("计划已经定好：坐 \(settings.sitMinutes) 分钟 → 站 \(settings.standMinutes) 分钟，一直循环（一天 8 小时大约站 4 小时；每 30 分钟换一次姿势，也避免站太久）")
                Text("到点后在屏幕左上角弹出小窗「站一下」，站满时间后再问「坐一下」。Google Meet 会议中和开始前 5 分钟不问站坐，会议结束 1 分钟后再问（没有 Meet 链接的日程不算会议）。坐着时 3 分钟以上没有操作，就当作离开座位，重新计时（开会时不动不算；小窗弹出后 10 分钟没回应也没操作，同样算离开）")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Toggle("开会前问要不要站着开", isOn: binding(\.meetingStandAsk))
                    .disabled(!settings.postureEnabled)
                Text("坐了 10 分钟以上、10 分钟内有 Meet 会议时，小窗问「站着开会？」（开始前 5 分钟内、上一个会刚结束时也会问；会议开始或接通后自动关掉）。选「站着开」就从这时算站立时间，会议中不打扰，开完再问坐不坐；选「坐着开」就等开完再提醒站起来")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Toggle("麦克风或摄像头在用时当作在开会", isOn: binding(\.callDetection))
                Text("连续 30 秒以上在用才算通话，连续 30 秒以上没在用才算挂断（语音输入一下、通话中断一下都不算）。日历里没有的会（临时拉的会、Slack 通话、Zoom）和超时的会也不打扰，挂断 1 分钟后再问；会提前结束的话也不用等到日历上的结束时间。只看麦克风和摄像头有没有在被使用，不录音也不需要授权")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("喝水提醒") {
                Toggle("提醒我喝水", isOn: binding(\.waterEnabled))
                Text("工作时间内，距离上次喝水 \(Int(WaterReminder.interval / 60)) 分钟就在左上角弹出「喝口水」（开会、通话时不打扰）。点面板上的水滴也算喝了一杯，右键可以撤销。目标一天 \(WaterReminder.goal) 杯")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("休息日（暂停会议提醒和站立提醒）") {
                Text("周末和日本节假日（含调休、国民休息日）会自动判断。公司休息日或年假请在下面添加。不会参考日历里的全天日程")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack {
                    DatePicker("日期", selection: $newVacation, displayedComponents: .date)
                    Button("添加") {
                        try? coordinator.quietDays.addVacation(DayKey.key(for: newVacation))
                        reloadVacations()
                    }
                }
                ForEach(vacations, id: \.self) { day in
                    HStack {
                        Text(day)
                        Spacer()
                        Button("删除") {
                            try? coordinator.quietDays.removeVacation(day)
                            reloadVacations()
                        }
                    }
                }
            }

            Section("通用") {
                TextField("保存位置", text: binding(\.reportsRoot))
                Text("数据库和日志的保存位置。修改后需重启 app 才能完全生效")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("登录时总会自动启动")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 560)
        .environment(\.locale, Theme.locale)
        .typesettingLanguage(Theme.language)
        .onAppear { reloadVacations() }
    }

    private func reloadVacations() {
        vacations = (try? coordinator.quietDays.vacations()) ?? []
    }

    /// "HH:mm" の設定値を時刻ピッカー用の Date に相互変換する
    private func timeBinding(_ keyPath: ReferenceWritableKeyPath<AppSettings, String>) -> Binding<Date> {
        Binding(
            get: {
                let (h, m) = settings.timeComponents(settings[keyPath: keyPath], fallback: (9, 0))
                return Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                settings[keyPath: keyPath] = String(format: "%02d:%02d", c.hour ?? 9, c.minute ?? 0)
            })
    }

    private func binding<V>(_ keyPath: ReferenceWritableKeyPath<AppSettings, V>) -> Binding<V> {
        Binding(get: { settings[keyPath: keyPath] },
                set: { settings[keyPath: keyPath] = $0 })
    }
}

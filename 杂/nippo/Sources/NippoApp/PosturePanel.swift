import AppKit
import SwiftUI
import NippoCore

/// 坐站・喝水の小窓。左上に固定:面板が開いていればその下、閉じていれば面板の位置(メニューバーの下)。
/// フォーカスを奪わない(打鍵中のアプリはそのまま)・全スペースとフルスクリーンの上にも出る。動かせない
@MainActor
final class PosturePanelController {
    private var panel: PromptPanel?
    private unowned let coordinator: AppCoordinator

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    var window: NSWindow? { panel }

    private var isWanted: Bool { coordinator.posturePrompt != nil || coordinator.waterPrompt }

    /// 小窓の出し入れ。内容が変わったら大きさと位置を合わせ直す
    func update() {
        guard isWanted else {
            panel?.orderOut(nil)
            return
        }
        let panel = self.panel ?? makePanel()
        self.panel = panel
        // SwiftUI の再レイアウト後に測る
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isWanted else { return }
            self.layout()
            panel.orderFrontRegardless()
        }
    }

    /// 面板が開いた・閉じた・伸び縮みしたら並べ直す
    func layout() {
        guard let panel, isWanted, let host = panel.contentView, let anchor = Look.anchor() else { return }
        let size = host.fittingSize
        let top = coordinator.mainPanel?.visibleFrame.map { $0.minY - Look.stackGap } ?? anchor.y
        panel.setFrame(NSRect(x: anchor.x, y: top - size.height, width: size.width, height: size.height),
                       display: true)
    }

    private func makePanel() -> PromptPanel {
        let panel = PromptPanel(contentRect: NSRect(x: 0, y: 0, width: Look.panelWidth, height: 68),
                                styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        // 押したのがボタンなら key にならない(打鍵中のアプリからキーボードを奪わない)
        panel.becomesKeyOnlyIfNeeded = true
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.hidesOnDeactivate = false    // 常駐アプリは普段非アクティブなので必須
        panel.isReleasedWhenClosed = false
        panel.isMovable = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: PromptView(coordinator: coordinator))
        return panel
    }
}

/// ボタンを押せるように key にはなれるが、アプリはアクティブにしない
final class PromptPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

// MARK: - 小窓の中身

/// 一行:圆环 + 一言 + 次ボタン + 主ボタン。坐站の問いが先、なければ「喝口水」
struct PromptView: View {
    @ObservedObject var coordinator: AppCoordinator

    var body: some View {
        Group {
            if let prompt = coordinator.posturePrompt {
                posture(prompt)
            } else if coordinator.waterPrompt {
                row(ring: ProgressRing(progress: Double(coordinator.waterCups) / Double(WaterReminder.goal),
                                       color: Look.cyan, symbol: "drop.fill", size: 44, symbolSize: 17),
                    title: "喝口水", help: "今天喝了 \(coordinator.waterCups) / \(WaterReminder.goal) 杯",
                    later: ("\(WaterReminder.snoozeMinutes) 分钟后", coordinator.snoozeWater),
                    main: ("喝了", Look.cyan, coordinator.drinkWater))
            }
        }
        .yudhEnvironment()
    }

    @ViewBuilder
    private func posture(_ prompt: BreakReminder.Prompt) -> some View {
        let minutes = max(0, Int(Date().timeIntervalSince(coordinator.postureSince) / 60))
        let after = coordinator.promptAfterMeeting ? "开完会，" : ""
        switch prompt {
        case .askStand:
            row(ring: ProgressRing(progress: 1, color: Look.green, symbol: "chair.fill", size: 44, symbolSize: 18),
                title: "站一下", help: "\(after)已经坐了 \(minutes) 分钟",
                later: ("15 分钟后", { coordinator.snoozePosture(minutes: 15) }),
                main: ("站起来了", Look.green, coordinator.confirmStood))
        case .askSit:
            row(ring: ProgressRing(progress: 1, color: Look.green, symbol: "figure.stand", size: 44, symbolSize: 18),
                title: "坐一下", help: "\(after)已经站了 \(minutes) 分钟",
                later: ("再站 5 分钟", { coordinator.snoozePosture(minutes: 5) }),
                main: ("坐下了", Look.green, coordinator.confirmSat))
        case .standForMeeting:
            let meeting = coordinator.meetingAsk
            row(ring: ProgressRing(progress: 1, color: Look.green, symbol: "video.fill", size: 44, symbolSize: 16),
                title: "站着开会？", help: (meeting?.title ?? "马上开会") + "，已经坐了 \(minutes) 分钟",
                later: ("坐着开", coordinator.sitForMeeting),
                main: ("站着开", Look.green, coordinator.standForMeeting))
        }
    }

    private func row(ring: ProgressRing, title: String, help: String,
                     later: (String, () -> Void), main: (String, Color, () -> Void)) -> some View {
        HStack(spacing: 12) {
            ring
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(later.0, action: later.1)
                .buttonStyle(CapsuleButtonStyle(fill: Color(nsColor: .systemGray).opacity(0.3), text: .secondary))
            Button(main.0, action: main.2)
                .buttonStyle(CapsuleButtonStyle(fill: main.1, text: .black))
        }
        .padding(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 12))
        .frame(width: Look.panelWidth)
        .panelGlass()
        .help(help)
    }
}

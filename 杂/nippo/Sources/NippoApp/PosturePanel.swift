import AppKit
import SwiftUI
import NippoCore

/// 画面上部中央に出す、座り/立ちの小窓。
/// フォーカスを奪わない(打鍵中のアプリはそのまま)・全スペースとフルスクリーンの上にも出る
@MainActor
final class PosturePanelController {
    private var panel: NSPanel?
    private unowned let coordinator: AppCoordinator

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    /// posturePrompt に合わせて出し入れ。内容が変わったら高さを合わせる(上端は固定)
    func update() {
        guard coordinator.posturePrompt != nil else {
            panel?.orderOut(nil)
            return
        }
        let panel = self.panel ?? makePanel()
        self.panel = panel
        // SwiftUI の再レイアウト後に測る
        DispatchQueue.main.async {
            guard let host = panel.contentView,
                  let screen = NSScreen.main?.visibleFrame else { return }
            let size = host.fittingSize
            panel.setFrame(NSRect(x: screen.midX - size.width / 2,
                                  y: screen.maxY - size.height - 12,
                                  width: size.width, height: size.height),
                           display: true)
            panel.orderFrontRegardless()
        }
    }

    private func makePanel() -> NSPanel {
        let panel = PromptPanel(contentRect: NSRect(x: 0, y: 0, width: 400, height: 200),
                                styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false            // 影は SwiftUI 側で固い影を描く
        panel.hidesOnDeactivate = false    // 常駐アプリは普段非アクティブなので必須
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: PosturePromptView(coordinator: coordinator))
        return panel
    }
}

/// ボタンを押せるように key にはなれるが、アプリはアクティブにしない
private final class PromptPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

// MARK: - 小窓の中身

/// デスクトップの上に浮くガラスのカード。角からネオンのインクがはみ出す
struct PosturePromptView: View {
    @ObservedObject var coordinator: AppCoordinator

    private var accent: Color {
        switch coordinator.posturePrompt {
        case .askStand: return Theme.lime
        default: return Theme.pink
        }
    }

    var body: some View {
        Group {
            switch coordinator.posturePrompt {
            case .askStand: askStand
            case .askSit: askSit
            case nil: EmptyView()
            }
        }
        .frame(width: 380)
        .background(alignment: .topLeading) {
            InkSplat(seed: 51, lobes: 9, drops: 5, drip: false)
                .fill(accent)
                .frame(width: 120, height: 120)
                .offset(x: -34, y: -34)
        }
        .background(alignment: .bottomTrailing) {
            InkSplat(seed: 57, lobes: 8, drops: 4, drip: true)
                .fill(Theme.purple)
                .frame(width: 100, height: 100)
                .offset(x: 30, y: 34)
        }
        .padding(36)   // はみ出したインクが窓の中に収まるように
        .environment(\.locale, Theme.locale)
    }

    private var sittingMinutes: Int {
        max(0, Int(Date().timeIntervalSince(coordinator.postureSince) / 60))
    }

    private var askStand: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardHeader(symbol: "figure.stand", color: Theme.lime,
                       title: "立ち作業の時間です",
                       subtitle: "座って \(sittingMinutes) 分", seed: 61)
            Text("立ちましたか?")
                .font(.system(size: 30, weight: .black))
            HStack(spacing: 10) {
                Button {
                    coordinator.confirmStood()
                } label: {
                    Text("立った!").frame(maxWidth: .infinity)
                }
                .buttonStyle(.splat(Theme.lime, minHeight: 46))
                Button("15分後") { coordinator.snoozePosture(minutes: 15) }
                    .buttonStyle(.splat(Theme.white, minHeight: 46))
            }
        }
        .glassCard()
    }

    private var askSit: some View {
        let standing = max(0, Int(Date().timeIntervalSince(coordinator.postureSince) / 60))
        return VStack(alignment: .leading, spacing: 14) {
            CardHeader(symbol: "chair.fill", color: Theme.pink,
                       title: "座り作業の時間です",
                       subtitle: "立って \(standing) 分", seed: 67)
            Text("座りましたか?")
                .font(.system(size: 30, weight: .black))
            HStack(spacing: 10) {
                Button {
                    coordinator.confirmSat()
                } label: {
                    Text("座った").frame(maxWidth: .infinity)
                }
                .buttonStyle(.splat(Theme.pink, minHeight: 46))
                Button("あと5分") { coordinator.snoozePosture(minutes: 5) }
                    .buttonStyle(.splat(Theme.white, minHeight: 46))
            }
        }
        .glassCard()
    }
}

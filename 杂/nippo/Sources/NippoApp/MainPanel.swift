import AppKit
import SwiftUI

/// 面板の窓:状態バーの項目を押すと画面の左上(メニューバーの下)に出る。動かせない。
/// 外を押すか Esc、または状態バーの項目をもう一度押すと閉じる。坐站・喝水の小窓はこの下に並ぶ。
/// アプリをアクティブにしない(打鍵中のアプリはそのまま)が、窓自体は key になるのでショートカットは効く
@MainActor
final class MainPanelController: NSObject {
    private unowned let coordinator: AppCoordinator
    private let panel: NSPanel
    private var monitors: [Any] = []
    /// この窓の中の mouseDown は「外を押した」扱いにしない(状態バーの項目)
    weak var ignoredWindow: NSWindow?

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        panel = KeyablePanel(contentRect: NSRect(x: 0, y: 0, width: Look.panelWidth, height: 340),
                             styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                             backing: .buffered, defer: false)
        super.init()
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovable = false
        panel.isMovableByWindowBackground = false
        panel.animationBehavior = .utilityWindow
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    var isVisible: Bool { panel.isVisible }

    /// 見えている面板の枠(閉じていれば nil)。小窓はこの下に置く
    var visibleFrame: NSRect? { panel.isVisible ? panel.frame : nil }

    func toggle() {
        if isVisible { hide() } else { show() }
    }

    func show() {
        // 開くたびに中身を作り直す(onAppear で日程を読み直す)
        let root = PanelRoot(coordinator: coordinator) { [weak self] size in
            self?.place(size: size)
        }
        let host = NSHostingView(rootView: root)
        // 初回の大きさは intrinsic で測り、その後は PanelRoot が知らせる高さで決める
        host.sizingOptions = [.intrinsicContentSize]
        let initial = host.intrinsicContentSize
        host.sizingOptions = []
        panel.contentView = host
        place(size: initial.width > 0 && initial.height > 0 ? initial : CGSize(width: Look.panelWidth, height: 340),
              force: true)
        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()
        installMonitors()
        coordinator.posturePanel.layout()
    }

    func hide() {
        guard panel.isVisible else { return }
        removeMonitors()
        panel.orderOut(nil)
        panel.contentView = nil
        coordinator.posturePanel.layout()
    }

    /// 左上に置く。中身の高さが変わったら上端を固定して伸び縮みする
    private func place(size: CGSize, force: Bool = false) {
        guard size.width > 0, size.height > 0, let anchor = Look.anchor() else { return }
        guard force || (panel.isVisible && panel.frame.size != size) else { return }
        panel.setFrame(NSRect(x: anchor.x, y: anchor.y - size.height, width: size.width, height: size.height),
                       display: true)
        if !force { coordinator.posturePanel.layout() }
    }

    // MARK: 外を押したら閉じる・Esc で閉じる

    private func installMonitors() {
        removeMonitors()
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        // ほかのアプリを押した
        if let global = NSEvent.addGlobalMonitorForEvents(matching: clicks, handler: { [weak self] _ in
            Task { @MainActor in self?.hide() }
        }) {
            monitors.append(global)
        }
        // 自分の窓の外を押した(小窓・状態バー以外)。Esc で閉じる
        if let local = NSEvent.addLocalMonitorForEvents(matching: clicks.union(.keyDown), handler: { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown {
                if event.keyCode == 53, event.window === self.panel {   // Esc
                    Task { @MainActor in self.hide() }
                    return nil
                }
                return event
            }
            let mine = event.window === self.panel || event.window === self.ignoredWindow
                || event.window === self.coordinator.posturePanel.window
                // 右クリックのメニュー(喝水の「撤销一杯」)
                || event.window?.level == .popUpMenu
            if !mine {
                Task { @MainActor in self.hide() }
            }
            return event
        }) {
            monitors.append(local)
        }
    }

    private func removeMonitors() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors.removeAll()
    }
}

/// アプリをアクティブにしないまま key になれる(ショートカット用)
private final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// 窓の中身。自分の大きさを窓に知らせる
private struct PanelRoot: View {
    let coordinator: AppCoordinator
    let sizeChanged: (CGSize) -> Void

    var body: some View {
        PanelView(coordinator: coordinator)
            .fixedSize()
            .background(GeometryReader { geo in
                Color.clear.preference(key: PanelSizeKey.self, value: geo.size)
            })
            // perform は @Sendable のことがあるので、閉包は外で捕まえておく(self を跨がない)
            .onPreferenceChange(PanelSizeKey.self) { [sizeChanged = self.sizeChanged] size in sizeChanged(size) }
    }
}

private struct PanelSizeKey: PreferenceKey {
    static let defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) { value = nextValue() }
}

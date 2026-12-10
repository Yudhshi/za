import AppKit
import SwiftUI
import NippoCore

/// 画面上部中央に出す、座り/立ちの小窓(混凝土に貼った牛皮纸 + 縁を留める胶带)。胶带を掴んで動かせる(動かした位置は次からも使う)。
/// フォーカスを奪わない(打鍵中のアプリはそのまま)・全スペースとフルスクリーンの上にも出る
@MainActor
final class PosturePanelController {
    private var panel: NSPanel?
    private unowned let coordinator: AppCoordinator
    /// 自分で動かした位置(左上)。nil なら画面上部の中央。設定に覚えて、再起動しても同じ所に出す
    private var movedTopLeft: CGPoint?
    private var programmaticMove = false
    private var moveObserver: NSObjectProtocol?

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        movedTopLeft = coordinator.settings.postureTopLeft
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
        DispatchQueue.main.async { [weak self] in
            // 出すと決めたあとに閉じられていたら、空の窓を出し直さない
            guard let self, self.coordinator.posturePrompt != nil else { return }
            guard let host = panel.contentView else { return }
            let size = host.fittingSize
            let frame: NSRect
            // 動かした所が載っている画面(メニューバーにぴったり付けた所 = 見える範囲の上の縁も、その画面とみなす)
            if let topLeft = self.movedTopLeft,
               let screen = NSScreen.screens.first(where: { $0.frame.insetBy(dx: -1, dy: -1).contains(topLeft) })?
                   .visibleFrame {
                // 動かした所に。画面からはみ出さないように寄せる(メニューバーの下まで)
                let x = max(screen.minX, min(topLeft.x, screen.maxX - size.width))
                let y = max(screen.minY, min(topLeft.y - size.height, screen.maxY - size.height))
                frame = NSRect(x: x, y: y, width: size.width, height: size.height)
            } else {
                // マウスのある画面の上部中央(外部ディスプレイで作業中に内蔵画面へ出さない)。無ければ主画面
                let mouse = NSEvent.mouseLocation
                let target = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
                guard let screen = target?.visibleFrame else { return }
                frame = NSRect(x: screen.midX - size.width / 2, y: screen.maxY - size.height - 12,
                               width: size.width, height: size.height)
            }
            self.programmaticMove = true
            panel.setFrame(frame, display: true)
            self.programmaticMove = false
            panel.orderFrontRegardless()
        }
    }

    private func makePanel() -> NSPanel {
        let panel = PromptPanel(contentRect: NSRect(x: 0, y: 0, width: 400, height: 200),
                                styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        // 押したのがボタンなら key にならない(打鍵中のアプリからキーボードを奪わない)
        panel.becomesKeyOnlyIfNeeded = true
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        // 牛皮纸の接地影は素材の bleed に焼いてある(窓はその分広げてある)。素材が無いときだけシステムの影
        panel.hasShadow = !Self.shadowIsBaked()
        panel.hidesOnDeactivate = false    // 常駐アプリは普段非アクティブなので必須
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        // 胶带を掴んで動かせる。動かした位置を覚える
        panel.isMovableByWindowBackground = true
        moveObserver = NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification,
                                                              object: panel, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.programmaticMove, let frame = self.panel?.frame else { return }
                let topLeft = CGPoint(x: frame.minX, y: frame.maxY)
                self.movedTopLeft = topLeft
                self.coordinator.settings.postureTopLeft = topLeft
            }
        }
        panel.contentView = NSHostingView(rootView: PosturePromptView(coordinator: coordinator))
        return panel
    }

    /// 牛皮纸の素材に bleed(焼いた影・飛沫)があれば、システムの影は重ねない
    private static func shadowIsBaked() -> Bool {
        let id = PostureMetrics.sheetAsset
        guard Baked.has(id), let b = Baked.asset(id)?.bleedInsets else { return false }
        return b.top > 0 || b.leading > 0 || b.bottom > 0 || b.trailing > 0
    }
}

/// ボタンを押せるように key にはなれるが、アプリはアクティブにしない
private final class PromptPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

// MARK: - 小窓の中身

/// 小窓の寸法(pt)。tokens の size.popup* と posture-v3 の実寸から
private enum PostureMetrics {
    /// 胶带(tape-handle-night の配置の枠は 26pt)と、紙の上端からはみ出す分
    static let tapeHeight: CGFloat = 26
    static let tapeOverhang: CGFloat = 12
    /// 問いの姿勢(pose-<name> はこの大きさで焼く)
    static let questionPose: CGFloat = 132
    /// 数字の札(chip-black-kraft / tag-orange-kraft は 100 × 32 で焼いてある)
    static let chip: CGFloat = 32
    /// 次ボタン(15 分钟后 / 再站 5 分钟 / 坐着开)の幅。主ボタンは残り(169)
    static let secondaryWidth: CGFloat = 135
    /// 段の区切り(kraft-score は 8pt の帯)とその上下
    static let ruleHeight: CGFloat = 8
    static let ruleGap: CGFloat = 11
    static let buttonGap: CGFloat = Turf.xxl
    /// 牛皮纸の角(素材に焼いてある)と、神兽の残影の位置(紙の上から)
    static let sheetRadius: CGFloat = 10
    static let ghostTop: CGFloat = 84
    /// 敷く台紙の素材(360×400)。窓の余白(bleed)と影はこの素材で測る
    static let sheetAsset = "kraft-sheet-night"
}

/// デスクトップの上に浮く小窓(v12.1「Stencil Turf」夜):牛皮纸の台紙 1 枚を混凝土に貼り、上端を皱纹纸胶带で留める。
/// 胶带に STAND UP / SIT DOWN / MEETING、紙には黒漆の剪影 + 本物の黒い文字 + 青の主ボタン + 白漆枠の次ボタン。
/// 拉伸などの手順は出さない(問いと答えだけ)。今日の神兽がうっすら残る(彩蛋。名前は出さない)
struct PosturePromptView: View {
    @ObservedObject var coordinator: AppCoordinator

    var body: some View {
        Group {
            if let prompt = coordinator.posturePrompt {
                sheet(prompt)
            }
        }
        .environment(\.colorScheme, .dark)
        .environment(\.locale, Theme.locale)
        .typesettingLanguage(Theme.language)
    }

    /// 牛皮纸(幅 360)+ 上端の胶带。焼いた影と胶带のはみ出しが窓で切れないように外側を広げる。
    /// 神兽の残影は紙の上・文字の下。素材の指定どおり(台紙の (0, 84)、台紙で切る)にここで置く
    private func sheet(_ prompt: BreakReminder.Prompt) -> some View {
        ZStack(alignment: .top) {
            content(prompt)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Turf.popupPadding)
                .frame(width: Turf.popupWidth)
                .background {
                    PostureGhost(id: Myth.ghostCreature(for: Date()))
                }
                .kraftSurface()
                .padding(.top, PostureMetrics.tapeOverhang)
            PostureTape(title: Self.tapeTitle(prompt))
        }
        .padding(Self.outerInsets())
    }

    @ViewBuilder
    private func content(_ prompt: BreakReminder.Prompt) -> some View {
        switch prompt {
        case .askStand: askStand
        case .askSit: askSit
        case .standForMeeting: askStandForMeeting
        }
    }

    private static func tapeTitle(_ prompt: BreakReminder.Prompt) -> String {
        switch prompt {
        case .askStand: return "STAND UP"
        case .askSit: return "SIT DOWN"
        case .standForMeeting: return "MEETING"
        }
    }

    /// 窓の余白 = 牛皮纸の素材の bleed(焼いた影)。上は胶带のはみ出しと胶带自身の bleed も見る
    @MainActor
    private static func outerInsets() -> EdgeInsets {
        let sheet = Baked.asset(PostureMetrics.sheetAsset)?.bleedInsets ?? EdgeInsets()
        let tape = Baked.asset("tape-handle-night")?.bleedInsets ?? EdgeInsets()
        return EdgeInsets(top: max(0, sheet.top - PostureMetrics.tapeOverhang, tape.top),
                          leading: sheet.leading, bottom: sheet.bottom, trailing: sheet.trailing)
    }

    private static func minutes(since start: Date, now: Date) -> Int {
        max(0, Int(now.timeIntervalSince(start) / 60))
    }

    // MARK: 09 站起来了吗？

    /// 立つ人の剪影 + 問い + 座った分(ここ全体が持ち手)。指令 2 つ
    private var askStand: some View {
        // 分の数字は 30 秒ごとに読み直す
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let sitting = Self.minutes(since: coordinator.postureSince, now: context.date)
            VStack(alignment: .leading, spacing: 0) {
                PostureQuestion(pose: "stand-up", symbol: "figure.stand",
                                title: "站起来\n了吗？", spoken: "站起来了吗？") {
                    PostureMinutesLine(prefix: coordinator.promptAfterMeeting ? "开完会，已坐" : "已经坐了",
                                       minutes: sitting)
                }
                HStack(spacing: 12) {
                    Button {
                        coordinator.confirmStood()
                    } label: {
                        Text("站起来了")
                    }
                    .buttonStyle(SprayButtonStyle(kind: .teal, height: Turf.popupButton, wide: true))
                    Button {
                        coordinator.snoozePosture(minutes: 15)
                    } label: {
                        Text("15 分钟后")
                    }
                    .buttonStyle(FrameButtonStyle(height: Turf.popupButton, wide: true, onKraft: true))
                    .frame(width: PostureMetrics.secondaryWidth)
                    .help("15 分钟后再提醒")
                }
                .padding(.top, PostureMetrics.buttonGap)
            }
        }
    }

    // MARK: 会前 站着开会？

    /// 会議の 10 分前から(座って 10 分以上のとき):立つ人の剪影 + 「站着开会？」+ 何時から何分。
    /// 折り目の下:会議名と已坐の札。指令 2 つ(站着开 / 坐着开)。会議が始まれば自然に閉じる
    @ViewBuilder
    private var askStandForMeeting: some View {
        let meeting = coordinator.meetingAsk
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let sitting = Self.minutes(since: coordinator.postureSince, now: context.date)
            VStack(alignment: .leading, spacing: 0) {
                PostureQuestion(pose: "stand-up", symbol: "figure.stand",
                                title: "站着\n开会？", spoken: "站着开会？") {
                    // 数字は等幅(ほかの小窓の分数と同じ)
                    PostureNumbers(text: meeting.map { Self.meetingLine($0) } ?? "会议马上开始",
                                   color: Palette.kraftTextSecondary,
                                   digits: Typeface.mono(14, weight: 700),
                                   words: Typeface.cjk(13, weight: .semibold))
                }
                PostureRule()
                    .padding(.vertical, PostureMetrics.ruleGap)
                VStack(alignment: .leading, spacing: 10) {
                    if let title = meeting?.title {
                        Text(title)
                            .font(Typeface.mixed(18, weight: 900, japanese: Typeface.isJapanese(title)))
                            .typesetting(for: title)
                            .foregroundStyle(Palette.kraftText)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    PostureChip(asset: "tag-orange-kraft", fallback: Palette.orange) {
                        PostureNumbers(text: "已坐 \(sitting) 分钟", color: Palette.black)
                    }
                    .help("已经坐了 \(sitting) 分钟")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 12) {
                    Button {
                        coordinator.standForMeeting()
                    } label: {
                        Text("站着开")
                    }
                    .buttonStyle(SprayButtonStyle(kind: .teal, height: Turf.popupButton, wide: true))
                    Button {
                        coordinator.sitForMeeting()
                    } label: {
                        Text("坐着开")
                    }
                    .buttonStyle(FrameButtonStyle(height: Turf.popupButton, wide: true, onKraft: true))
                    .frame(width: PostureMetrics.secondaryWidth)
                    .help("这个会坐着开，开完再提醒站起来")
                }
                .padding(.top, PostureMetrics.buttonGap)
            }
        }
    }

    /// 「10:30 开始 · 60 分钟」
    private static func meetingLine(_ meeting: MeetingEvent) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm"
        let minutes = max(1, Int((meeting.end.timeIntervalSince(meeting.start) / 60).rounded()))
        return "\(f.string(from: meeting.start)) 开始 · \(minutes) 分钟"
    }

    // MARK: 11 坐下了吗？

    /// 座る人の剪影 + 問い + 立った分(ここ全体が持ち手)。指令 2 つ
    private var askSit: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let standing = Self.minutes(since: coordinator.postureSince, now: context.date)
            VStack(alignment: .leading, spacing: 0) {
                PostureQuestion(pose: "sit-down", symbol: "figure.seated.side",
                                title: "坐下了\n吗？", spoken: "坐下了吗？") {
                    PostureMinutesLine(prefix: coordinator.promptAfterMeeting ? "开完会，已站" : "已经站了",
                                       minutes: standing)
                }
                HStack(spacing: 12) {
                    Button {
                        coordinator.confirmSat()
                    } label: {
                        Text("坐下了")
                    }
                    .buttonStyle(SprayButtonStyle(kind: .teal, height: Turf.popupButton, wide: true))
                    Button {
                        coordinator.snoozePosture(minutes: 5)
                    } label: {
                        Text("再站 5 分钟")
                    }
                    .buttonStyle(FrameButtonStyle(height: Turf.popupButton, wide: true, onKraft: true))
                    .frame(width: PostureMetrics.secondaryWidth)
                    .help("再站 5 分钟")
                }
                .padding(.top, PostureMetrics.buttonGap)
            }
        }
    }
}

// MARK: - 部品

/// 上端の胶带(掴むと窓が動く)。英字は TypeRole.tape、大文字、字間 0.18em、少し傾ける
private struct PostureTape: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(TypeRole.tape)
            .tracking(12 * 0.18)
            .foregroundStyle(Palette.kraftText)
            .lineLimit(1)
            .fixedSize()
            // 字間は最後の字の後ろにも付くので、左にも同じだけ足して真ん中に
            .padding(.leading, 12 * 0.18)
            .rotationEffect(.degrees(-1.2))
            .padding(.horizontal, 20)
            .frame(height: PostureMetrics.tapeHeight)
            .background(WindowDragArea())   // 胶带を掴むと窓が動く
            .background { BakedSlice(id: "tape-handle-night", fallback: Palette.tape) }
            .accessibilityAddTraits(.isHeader)
    }
}

/// 問いの段:左に姿勢の剪影(132pt)、右に問い(2 行)と一行の補足。段ぜんぶが窓の持ち手(胶带だけでは小さい)
private struct PostureQuestion<Detail: View>: View {
    let pose: String
    let symbol: String
    /// 改行入りの問い(読み上げは spoken)
    let title: String
    let spoken: String
    @ViewBuilder var detail: () -> Detail

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            PosturePose(name: pose, height: PostureMetrics.questionPose, symbol: symbol)
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(TypeRole.titleZh)
                    .tracking(30 * 0.02)
                    .foregroundStyle(Palette.kraftText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(spoken)
                    .accessibilityAddTraits(.isHeader)
                detail()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(WindowDragArea())
    }
}

/// 姿勢の剪影。表示の大きさで焼いた素材をほぼ 1 倍で置く(pose-<name> = 132pt)。素材が無ければ SF Symbols の人形
struct PosturePose: View {
    let name: String
    let height: CGFloat
    var symbol = "figure.stand"

    var body: some View {
        if Baked.has("pose-\(name)") {
            BakedSprite.height("pose-\(name)", height)
        } else {
            Image(systemName: symbol)
                .font(.system(size: height * 0.55, weight: .regular))
                .frame(width: height, height: height)
                .foregroundStyle(Palette.kraftText)
                .accessibilityHidden(true)
        }
    }
}

/// 「已经坐了 47 分钟」:文字は次要色、数字だけ黒の等幅
private struct PostureMinutesLine: View {
    let prefix: String
    let minutes: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(prefix)
                .lineLimit(1)
            Text("\(minutes)")
                .font(Typeface.mono(14, weight: 700))
                .foregroundStyle(Palette.kraftText)
            Text("分钟")
        }
        .font(Typeface.cjk(13, weight: .semibold))
        .foregroundStyle(Palette.kraftTextSecondary)
        .accessibilityElement(children: .combine)
    }
}

/// 数の入った短い札の文(已站 32 分钟 / 5 秒 · 10 次 / 90°)。空白で区切り、数字で始まる語は JetBrains Mono、ほかは中文
private struct PostureNumbers: View {
    let text: String
    let color: Color
    var digits: Font = Typeface.mono(16, weight: 700)
    var words: Font = Typeface.cjk(13, weight: .bold)

    var body: some View {
        let tokens = text.split(separator: " ").map(String.init)
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            ForEach(Array(tokens.enumerated()), id: \.offset) { _, token in
                Text(token)
                    .font(token.first?.isNumber == true ? digits : words)
            }
        }
        .foregroundStyle(color)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

/// 牛皮纸の上の焼いた札(黒漆 chip-black-kraft / 橙 tag-orange-kraft、どちらも 100 × 32)。高さ 32、幅は中身なり。
/// 焼いた幅の 0.8 倍より狭い札(90° など)は中央を縮めずに敷き詰める(漆の粒が横に潰れない)
private struct PostureChip<Content: View>: View {
    let asset: String
    let fallback: Color
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(height: PostureMetrics.chip)
            .background {
                GeometryReader { geo in
                    let baked = Baked.asset(asset)?.layoutSize.width ?? 0
                    BakedSlice(id: asset, fallback: fallback, tile: geo.size.width < baked * 0.8)
                }
            }
            .fixedSize()
    }
}

/// 段の区切り:牛皮纸の折り目(焼いた kraft-score を横に伸ばす。無ければ細い線)
private struct PostureRule: View {
    var body: some View {
        Group {
            if Baked.has("kraft-score") {
                BakedSlice(id: "kraft-score")
            } else {
                Rectangle()
                    .fill(Palette.kraftRule)
                    .frame(height: 1)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: PostureMetrics.ruleHeight)
        .accessibilityHidden(true)
    }
}

/// 神兽の残影(彩蛋):配置の枠 360 × 300 を紙の (0, 84) に置き、紙の形で切る。名前は出さない
private struct PostureGhost: View {
    let id: String

    var body: some View {
        if Baked.has(id) {
            Color.clear
                .overlay(alignment: .topLeading) {
                    BakedSprite(id: id)
                        .offset(y: PostureMetrics.ghostTop)
                }
                .clipShape(RoundedRectangle(cornerRadius: PostureMetrics.sheetRadius, style: .continuous))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

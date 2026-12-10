import NippoCore
import SwiftUI

// MARK: - 墙(面板)と牛皮纸

/// 面板 = 浇筑した混凝土の墙:安静な平铺(±3%)を 20pt の角丸で切り、左右の縁に纹理、
/// いちばん上に縁の九宮格(対拉孔・欠け・接地影は bleed に焼いてある)。
/// 開くとき:その日の最初の 1 回は遮盖纸を揭がして(520ms、漆はあとから淡く出る)、ほかは漆が 120ms で淡く出るだけ
struct PanelSurface: ViewModifier {
    @State private var opening = PanelOpening.current()

    func body(content: Content) -> some View {
        MotionPlayer(trigger: 0, durationMs: opening.durationMs, playOnAppear: true) { progress in
            content
                .opacity(opening.paintOpacity(progress))
                .background {
                    ZStack {
                        BakedTile(id: "concrete-night")
                        if Baked.has("concrete-edge-night") {
                            // 両端の帯だけ焼いてあり中央は透明。面板いっぱいに敷き、縦は 512pt で繰り返す
                            BakedSlice(id: "concrete-edge-night", fallback: .clear, tile: true)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: Turf.panelRadius, style: .continuous))
                }
                .overlay { BakedSlice(id: "panel-frame-night") }
                .overlay {
                    if opening == .cover && progress < 1 {
                        PanelCoverSheet(progress: progress)
                    }
                }
        }
    }
}

/// 面板の開き方(その日の最初の 1 回だけ遮盖纸。決めた日は覚えておく)
enum PanelOpening: Equatable {
    case fade, cover

    static func current() -> PanelOpening {
        let today = DayKey.key(for: Date())
        let defaults = UserDefaults.standard
        guard defaults.string(forKey: "panelCoverDay") != today else { return .fade }
        defaults.set(today, forKey: "panelCoverDay")
        return .cover
    }

    var durationMs: Double { self == .cover ? 520 : 120 }

    /// 漆(中身)の不透明度:遮盖纸のときは紙が飛んだあと 320–520ms で、ふだんは 0–120ms で出る
    func paintOpacity(_ progress: Double) -> Double {
        switch self {
        case .fade: return progress
        case .cover: return motionPhase(progress, totalMs: 520, from: 320, to: 520)
        }
    }
}

/// 遮盖纸:右上の角が掀起(100–160ms で掀起した絵へ溶けながら 0.96 → 1)、左下を軸に甩って(160–320ms)、
/// 窓の外へ出る前に消える(180–260ms)
private struct PanelCoverSheet: View {
    let progress: Double

    var body: some View {
        let total: Double = 520
        let peel = motionPhase(progress, totalMs: total, from: 100, to: 160)
        let fling = motionPhase(progress, totalMs: total, from: 160, to: 320)
        let fade = motionPhase(progress, totalMs: total, from: 180, to: 260)
        ZStack {
            BakedSlice(id: "cover-sheet-night", fallback: .clear, tile: true)
                .opacity(1 - peel)
            if Baked.has("cover-sheet-corner-night") {
                BakedSlice(id: "cover-sheet-corner-night", fallback: .clear, tile: true)
                    .scaleEffect(0.96 + 0.04 * peel)
                    .opacity(peel)
            }
        }
        .rotationEffect(.degrees(6 * fling), anchor: .bottomLeading)
        .offset(x: 60 * fling, y: -90 * fling)
        .opacity(1 - fade)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 区画のあいだの模板の継ぎ目(面板の端から端まで。字や卡を横切らない、隙間にだけ置く)
struct ConcreteSeam: View {
    var body: some View {
        let height = Baked.asset("concrete-seam-night")?.layoutSize.height ?? 0
        if height > 0 && Baked.has("concrete-seam-night") {
            Color.clear
                .frame(height: height)
                .overlay { BakedSprite(id: "concrete-seam-night") }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// 坐站の小窓:牛皮纸の台紙(九宮格、角 10pt は焼いてある)。神兽の残影は小窓の側で台紙の上に置く
struct KraftSurface: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background {
                if Baked.has("kraft-sheet-night") {
                    BakedSlice(id: "kraft-sheet-night")
                } else {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Palette.kraft)
                }
            }
    }
}

extension View {
    func panelSurface() -> some View { modifier(PanelSurface()) }
    func kraftSurface() -> some View { modifier(KraftSurface()) }

    /// 盤面の後ろの纹理の帯(気孔・骨材。両端は混凝土に溶ける)。配置には影響しない
    func boardBand() -> some View {
        background {
            Color.clear.overlay { BakedSprite(id: "concrete-band-night") }
                .allowsHitTesting(false)
        }
    }
}

// MARK: - ボタン

/// 主ボタン = 焼いた喷漆块 + 黒い中文(00 の黒い块だけ白字)。押すと 2pt 下がる。ホバーは素材の上に薄い白
struct SprayButtonStyle: ButtonStyle {
    enum Kind {
        /// 橙(面板)/ 小さな橙(高さ 34)/ 青(坐站の小窓)/ 黒い輪付きの橙(青い主角卡の上)/ 黒(到点の橙の上)
        case orange, orangeSmall, teal, orangeRinged, blackOnOrange

        @MainActor var asset: String {
            switch self {
            case .orange: return "button-orange-night"
            case .orangeSmall: return Baked.has("button-orange-small-night") ? "button-orange-small-night" : "button-orange-night"
            case .teal: return "button-teal-night"
            case .orangeRinged: return "button-orange-ringed-night"
            case .blackOnOrange: return Baked.has("button-black-zero") ? "button-black-zero" : "plate-black-night"
            }
        }

        var fallback: Color {
            switch self {
            case .orange, .orangeSmall, .orangeRinged: return Palette.orange
            case .teal: return Palette.teal
            case .blackOnOrange: return Palette.black
            }
        }

        var foreground: Color { self == .blackOnOrange ? Palette.white : Palette.black }
    }

    var kind: Kind = .orange
    var height: CGFloat = Turf.primaryButton
    var wide = false
    /// 決まった幅(主角卡の 120pt など)
    var width: CGFloat?
    var padding: CGFloat = 18

    func makeBody(configuration: Configuration) -> some View {
        SprayButtonBody(configuration: configuration, kind: kind, height: height, wide: wide, width: width,
                        padding: padding)
    }
}

private struct SprayButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let kind: SprayButtonStyle.Kind
    let height: CGFloat
    let wide: Bool
    let width: CGFloat?
    let padding: CGFloat
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    var body: some View {
        let pressed = configuration.isPressed
        // 短い文字でも焼いた块を 0.8 倍より細くしない(喷粒が横に潰れる)
        let minWidth = width == nil ? (Baked.asset(kind.asset)?.layoutSize.width ?? 0) * 0.8 : nil
        configuration.label
            .font(height < 40 ? Typeface.mixed(14, weight: 900) : TypeRole.button)
            .tracking(height < 40 ? 0.4 : 0.68)
            .foregroundStyle(kind.foreground)
            .lineLimit(1)
            .padding(.horizontal, width == nil ? padding : 0)
            .frame(width: width, height: height)
            .frame(minWidth: minWidth, maxWidth: wide ? .infinity : nil)
            .background {
                BakedSlice(id: kind.asset, fallback: kind.fallback)
                    // 閉包にして View の blendMode に決める(ShapeStyle 版と取り合わない)
                    .overlay { Palette.white.opacity(hovering && !pressed ? 0.08 : 0).blendMode(.screen) }
            }
            .contentShape(Rectangle())
            .offset(y: pressed ? 2 : 0)
            .opacity(isEnabled ? 1 : 0.4)
            .onHover { hovering = $0 }
    }
}

/// 次ボタン = 焼いた 2pt の白漆の遮喷枠 + 文字(混凝土の上は白、牛皮纸の上は黒)。ホバーは枠の中に遮喷の薄い块
struct FrameButtonStyle: ButtonStyle {
    var height: CGFloat = Turf.primaryButton
    var wide = false
    var width: CGFloat?
    /// 牛皮纸の上(枠は白漆のまま、文字は黒)
    var onKraft = false

    func makeBody(configuration: Configuration) -> some View {
        FrameButtonBody(configuration: configuration, height: height, wide: wide, width: width, onKraft: onKraft)
    }
}

private struct FrameButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let height: CGFloat
    let wide: Bool
    let width: CGFloat?
    let onKraft: Bool
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    var body: some View {
        let pressed = configuration.isPressed
        // 牛皮纸の上は牛皮纸に焼いた白漆の枠(地面の違う素材を流用しない)
        let frame = onKraft && Baked.has("frame-white-kraft") ? "frame-white-kraft" : "frame-white-night"
        let minWidth = width == nil ? (Baked.asset(frame)?.layoutSize.width ?? 0) * 0.8 : nil
        configuration.label
            .font(height < 40 ? Typeface.mixed(14, weight: 900) : TypeRole.button)
            .tracking(height < 40 ? 0.4 : 0.68)
            .foregroundStyle(onKraft ? Palette.kraftText : Palette.text)
            .lineLimit(1)
            .padding(.horizontal, width == nil ? 18 : 0)
            .frame(width: width, height: height)
            .frame(minWidth: minWidth, maxWidth: wide ? .infinity : nil)
            .background {
                // 悬停は枠の白漆が少し明るくなるだけ(枠の中に矩形を敷かない)
                Group {
                    if Baked.has(frame) {
                        BakedSlice(id: frame)
                    } else {
                        Rectangle().strokeBorder(Palette.white, lineWidth: 2)
                    }
                }
                .brightness(hovering && !pressed && isEnabled ? 0.08 : 0)
            }
            .contentShape(Rectangle())
            .offset(y: pressed ? 2 : 0)
            .opacity(isEnabled ? (onKraft && hovering ? 0.85 : 1) : 0.4)
            .onHover { hovering = $0 }
    }
}

/// 悬停:遮喷の薄い块がふっと出る(混凝土の上の行・文字ボタン)。素材が無ければ何も出さない(単色の矩形は使わない)。
/// 行の幅と高さに合わせて焼いた块を選ぶ:title = 面板幅で高さ 24、small = 120×24、ふだん = 472×40
struct HoverPlate: View {
    let active: Bool
    var small = false
    var title = false

    var body: some View {
        let id = title ? Baked.first(["row-hover-title-night", "row-hover-night"])
            : (small ? Baked.first(["row-hover-small-night", "row-hover-night"]) : "row-hover-night")
        BakedSlice(id: id ?? "row-hover-night")
            .opacity(active ? 1 : 0)
            .animation(.easeOut(duration: 0.12), value: active)
            .allowsHitTesting(false)
    }
}

// MARK: - 小さな部品

/// 遮喷の小さな札(橙の「到点了」、青の CLEAR など)。文字は本物:欧文だけなら Archivo 900 幅広、中文は直立
struct PaintTag: View {
    let text: String
    var asset = "tag-orange-night"
    var fallback: Color = Palette.orange
    var foreground: Color = Palette.black
    var height: CGFloat = 24

    var body: some View {
        let latin = text.unicodeScalars.allSatisfy { $0.isASCII }
        let minWidth = (Baked.asset(asset)?.layoutSize.width ?? 0) * 0.8
        Text(text)
            .font(latin ? TypeRole.tagLatin : Typeface.mixed(12.5, weight: 900))
            .tracking(latin ? 0.8 : 0.2)
            .foregroundStyle(foreground)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .frame(minWidth: minWidth)
            .frame(height: height)
            .background { BakedSlice(id: asset, fallback: fallback) }
    }
}

/// 盤面・時長の格(既定 10.5 × 20pt。幅は盤面の格数で少し変わる)。素材がなければ単色で代える
struct TurfCell: View {
    enum Kind: String {
        case empty, past, meeting, meetingPast = "meeting-past", teal, tealDots = "teal-dots", black,
             blackDots = "black-dots", outline
    }

    let kind: Kind
    var width: CGFloat = 10.5
    var height: CGFloat = 20

    var body: some View {
        // 30 分の盤面の太い格(約 18pt)は、それ用に焼いた格
        let narrow = "cell-\(kind.rawValue)-night"
        let id = width > 14 ? (Baked.first(["cell-\(kind.rawValue)-wide-night", narrow]) ?? narrow) : narrow
        Group {
            if Baked.has(id) {
                BakedSlice(id: id)
            } else {
                fallback
            }
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var fallback: some View {
        switch kind {
        case .empty: Rectangle().strokeBorder(Palette.cellEmptyStroke, lineWidth: 1.5)
        case .past: Rectangle().fill(Palette.cellPastFill)
        case .meeting: Rectangle().fill(Palette.meetingGrey)
        case .meetingPast: Rectangle().fill(Palette.meetingCellPast)
        case .teal: Rectangle().fill(Palette.teal)
        case .tealDots: Rectangle().strokeBorder(Palette.teal.opacity(0.6), lineWidth: 1.5)
        case .black: Rectangle().fill(Palette.black)
        case .blackDots: Rectangle().strokeBorder(Palette.black.opacity(0.6), lineWidth: 1.5)
        case .outline: Rectangle().strokeBorder(Palette.white.opacity(0.7), lineWidth: 1.5)
        }
    }
}

/// 喷块の下縁から垂れる漆(動の主角卡・答えた直後の白卡。卡 1 枚に 3 本まで。静では出さない)。
/// xs は卡の幅に対する割合、seed で素材を選ぶ。maxLength より長い垂れは選ばない(下の格・ボタンに届かない)。
/// grow = 垂れが伸びる途中(0…1、焼いた drip-grow の遮罩)
struct Drips: View {
    enum Paint: String { case teal, black, orange, white }

    let paint: Paint
    var xs: [CGFloat] = [0.24, 0.81]
    var seed: Int = 0
    var maxLength: CGFloat = 40
    var grow: Double = 1

    var body: some View {
        GeometryReader { geo in
            let ids = Self.choose(paint: paint, count: min(3, xs.count), seed: seed, maxLength: maxLength)
            ForEach(Array(ids.enumerated()), id: \.offset) { index, id in
                if let asset = Baked.asset(id) {
                    // 素材の anchor(画像の座標)を卡の下縁の x に合わせる。position は配置の枠(bleed を除く)の中心
                    let anchor = (asset.anchor?.count ?? 0) >= 2 ? (asset.anchor ?? []) : [asset.width / 2, 0]
                    let bleed = asset.bleedInsets
                    BakedSprite(id: id)
                        .fixedSize()
                        .mask(alignment: .top) { growMask(asset) }
                        .position(x: geo.size.width * xs[index] - anchor[0] + bleed.leading + asset.layoutSize.width / 2,
                                  y: geo.size.height - anchor[1] + bleed.top + asset.layoutSize.height / 2 - 1)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func growMask(_ asset: BakedManifest.Asset) -> some View {
        if grow >= 1 {
            Rectangle()
        } else if Baked.hasFrames("drip-grow-", count: 4) {
            BakedFrame(prefix: "drip-grow-", count: 4, progress: grow)
                .frame(width: asset.width, height: asset.height)
        } else {
            Rectangle().frame(height: asset.height * grow)
        }
    }

    /// 長さが maxLength 以下の素材から、seed で決まった順に count 本(足りなければ短いものを繰り返す)
    static func choose(paint: Paint, count: Int, seed: Int, maxLength: CGFloat) -> [String] {
        let all = (1...6).map { "drip-\(paint.rawValue)-\($0)" }
        let fitting = all.filter { (Baked.asset($0)?.layoutSize.height ?? .infinity) <= maxLength }
        let pool = fitting.isEmpty ? Array(all.prefix(1)) : fitting
        guard count > 0, !pool.isEmpty else { return [] }
        return (0..<count).map { pool[(seed + $0 * 2) % pool.count] }
    }
}

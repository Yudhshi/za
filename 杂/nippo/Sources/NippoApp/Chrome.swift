import AppKit
import SwiftUI

/// 言葉の設定
enum Theme {
    /// 時刻(14:00)は中国語の 24 時間制。曜日だけ英語
    static let locale = Locale(identifier: "zh_CN")
    static let weekdayLocale = Locale(identifier: "en_US")
    /// 漢字の字形を中国語(簡体字)にそろえる(日本語の件名だけ ja)
    static let language = Locale.Language(identifier: "zh-Hans")
    static let japanese = Locale.Language(identifier: "ja")

    /// 仮名を含むか(日本語の件名)
    static func isJapanese(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x3040...0x30FF, 0x31F0...0x31FF, 0xFF66...0xFF9F: return true
            default: return false
            }
        }
    }
}

/// v13.5「Dark」:深色の液態玻璃の面板と小窓。数字は SF Pro Rounded、色はシステム色だけ
enum Look {
    static let panelWidth: CGFloat = 340
    static let padding: CGFloat = 12
    static let gap: CGFloat = 8
    /// 同心の角:卡片 20 = 面板 32 − 内側の余白 12
    static let panelRadius: CGFloat = 32
    static let cardRadius: CGFloat = 20
    /// 画面の左端と、メニューバーの下からの距離。小窓は面板の下に同じ間隔で並ぶ
    static let screenInset: CGFloat = 12
    static let menuBarGap: CGFloat = 10
    static let stackGap: CGFloat = 10

    static let green = Color(nsColor: .systemGreen)
    static let cyan = Color(nsColor: .systemCyan)
    static let card = Color.white.opacity(0.07)
    static let track = Color(nsColor: .systemGray).opacity(0.32)

    /// 面板・小窓を置く画面(メニューバーのある画面)の、見える範囲の左上
    @MainActor
    static func anchor() -> CGPoint? {
        guard let visible = (NSScreen.screens.first ?? NSScreen.main)?.visibleFrame else { return nil }
        return CGPoint(x: visible.minX + screenInset, y: visible.maxY - menuBarGap)
    }
}

extension View {
    /// 日本語(仮名を含む)なら ja、それ以外は zh-Hans で組む(漢字の字形を言語に合わせる)
    func typesetting(for text: String) -> some View {
        typesettingLanguage(Theme.isJapanese(text) ? Theme.japanese : Theme.language)
    }

    /// 面板・小窓の台:深色の液態玻璃
    func panelGlass() -> some View {
        glassEffect(.regular.tint(Color.black.opacity(0.35)), in: .rect(cornerRadius: Look.panelRadius))
    }

    /// 面板の中の卡片(玻璃の上に玻璃は重ねない。薄い白と縁の光だけ)
    func card(_ fill: Color = Look.card) -> some View {
        background(fill, in: .rect(cornerRadius: Look.cardRadius))
            .overlay {
                RoundedRectangle(cornerRadius: Look.cardRadius)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
            }
    }

    /// 深色・中国語でそろえる
    func yudhEnvironment() -> some View {
        environment(\.colorScheme, .dark)
            .environment(\.locale, Theme.locale)
            .typesettingLanguage(Theme.language)
    }
}

/// 健身の圆环のような進み具合 + 真ん中に SF Symbol
struct ProgressRing: View {
    let progress: Double
    let color: Color
    let symbol: String
    var size: CGFloat = 40
    var line: CGFloat = 5
    var symbolSize: CGFloat = 17

    var body: some View {
        ZStack {
            Circle()
                .inset(by: line / 2)
                .stroke(Look.track, lineWidth: line)
            Circle()
                .inset(by: line / 2)
                .trim(from: 0, to: max(0, min(1, progress)))
                .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: symbol)
                .font(.system(size: symbolSize, weight: .semibold))
                .foregroundStyle(color)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 胶囊の按钮(小窓)。主 = 色の地に黒い字、次 = 灰の地
struct CapsuleButtonStyle: ButtonStyle {
    var fill: Color
    var text: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(text)
            .padding(.horizontal, 13)
            .frame(height: 36)
            .background(fill, in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Capsule())
    }
}

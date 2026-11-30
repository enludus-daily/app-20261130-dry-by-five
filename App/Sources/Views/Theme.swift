import SwiftUI

/// よく晴れた昼のベランダ：空色・お日さまの黄・木の洗濯ばさみ・原色の服。
/// 見出しは丸ゴシックの太字、数字は等幅。文字は白い札（洗濯表示のタグ）の上に置き、明るい空に小さい灰色の文字を直に置かない
enum Theme {
    // 空
    static let skyTop = Color(hex: 0x3F9BE0)
    static let skyBottom = Color(hex: 0xBFE6FF)
    static let eveningTop = Color(hex: 0x4E6FBF)
    static let eveningBottom = Color(hex: 0xFFB27A)
    static let cloud = Color(hex: 0xFFFFFF)
    static let rainCloud = Color(hex: 0x7F8EA2)
    static let rain = Color(hex: 0x3F78C2)

    // お日さま（光＝お金のかわり）
    static let sun = Color(hex: 0xFFC93C)
    static let sunDeep = Color(hex: 0xE39A00)
    static let sunSoft = Color(hex: 0xFFF1C4)

    // 木（洗濯ばさみ・道具の列）
    static let wood = Color(hex: 0xE0A86A)
    static let woodDeep = Color(hex: 0x8E5B2E)
    static let woodSoft = Color(hex: 0xF6DDBB)

    // 文字と札
    static let ink = Color(hex: 0x163150)
    static let inkSoft = Color(hex: 0x3A5878)
    static let tag = Color(hex: 0xFFFDF6)
    static let tagLine = Color(hex: 0xE2D7C0)

    // 状態
    static let good = Color(hex: 0x2E9E62)
    static let bad = Color(hex: 0xD9483B)
    static let pollen = Color(hex: 0xF2D23B)

    // 服（くつした・シャツ・タオル・シーツ・ズボン）
    static func garment(_ g: Garment) -> Color {
        switch g {
        case .socks: Color(hex: 0xE5533D)
        case .shirt: Color(hex: 0x3D7BD9)
        case .towel: Color(hex: 0xF4C430)
        case .sheet: Color(hex: 0xF6F4EC)
        case .pants: Color(hex: 0x3BAA6B)
        }
    }

    static let radiusS: CGFloat = 10
    static let radiusM: CGFloat = 16
    static let radiusL: CGFloat = 26

    static func title(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .rounded) }
    static func label(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font { .system(size: size, weight: weight, design: .rounded) }
    static func digits(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight, design: .rounded).monospacedDigit()
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

/// 洗濯表示のタグの形の札（左上にひもの穴）
struct TagShape: Shape {
    var radius: CGFloat = Theme.radiusM
    func path(in r: CGRect) -> Path {
        var p = Path(roundedRect: r, cornerRadius: radius)
        let hole = CGRect(x: r.minX + 12, y: r.minY + 10, width: 9, height: 9)
        p.addEllipse(in: hole)
        return p
    }
}

/// 札の見た目（白い地・薄い縁・ひもの穴）
struct TagCard: ViewModifier {
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                TagShape().fill(Theme.tag, style: FillStyle(eoFill: true))
                    .overlay(TagShape().stroke(Theme.tagLine, lineWidth: 1.2))
                    .shadow(color: Theme.ink.opacity(0.14), radius: 0, x: 0, y: 3)
            )
    }
}

extension View {
    func tagCard(padding: CGFloat = 16) -> some View { modifier(TagCard(padding: padding)) }
}

/// お日さまの大きなボタン（黄色の丸い札、下に濃い黄の厚み）
struct SunButtonStyle: ButtonStyle {
    var tint: Color = Theme.sun
    var deep: Color = Theme.sunDeep
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.title(19))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(
                ZStack {
                    Capsule().fill(deep).offset(y: configuration.isPressed ? 1 : 4)
                    Capsule().fill(tint).offset(y: configuration.isPressed ? 1 : 0)
                }
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// 小さい丸いボタン（白い札）
struct ChipButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.label(15))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(
                ZStack {
                    Capsule().fill(Theme.tagLine).offset(y: configuration.isPressed ? 1 : 3)
                    Capsule().fill(Theme.tag).offset(y: configuration.isPressed ? 1 : 0)
                }
            )
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
    }
}

/// お日さまの光の数（コインのかわり）
struct SunCount: View {
    var value: Int
    var body: some View {
        HStack(spacing: 5) {
            SunIcon().frame(width: 20, height: 20)
            Text("\(value)").font(Theme.digits(18)).foregroundStyle(Theme.ink)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 10)
        .frame(height: 34)
        .background(Capsule().fill(Theme.sunSoft))
        .overlay(Capsule().stroke(Theme.sunDeep.opacity(0.5), lineWidth: 1))
    }
}

struct SunIcon: View {
    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = min(size.width, size.height) * 0.27
            for i in 0..<8 {
                let a = Double(i) * .pi / 4
                var p = Path()
                p.move(to: CGPoint(x: c.x + cos(a) * r * 1.35, y: c.y + sin(a) * r * 1.35))
                p.addLine(to: CGPoint(x: c.x + cos(a) * r * 1.85, y: c.y + sin(a) * r * 1.85))
                ctx.stroke(p, with: .color(Theme.sunDeep), style: StrokeStyle(lineWidth: max(1.5, r * 0.32), lineCap: .round))
            }
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(Theme.sun))
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(Theme.sunDeep), lineWidth: 1.2)
        }
        .accessibilityHidden(true)
    }
}

/// 星（0〜3）
struct Stars: View {
    var count: Int
    var size: CGFloat = 18
    var body: some View {
        HStack(spacing: size * 0.2) {
            ForEach(0..<3, id: \.self) { i in
                Image(systemName: i < count ? "star.fill" : "star")
                    .font(.system(size: size, weight: .bold))
                    .foregroundStyle(i < count ? Theme.sunDeep : Theme.tagLine)
            }
        }
        .accessibilityLabel(trf("星 %d", "%d stars", count))
    }
}

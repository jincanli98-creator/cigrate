import SwiftUI

/// 界面的颜色和几个常用部件。整个 App 只有深色（Info.plist 里也写死了）：烟和火在黑底上才好看。
/// 颜色都偏暖，跟「抽一根」的画面是一个色系：近黑的深棕底，烟纸一样的米白字，火头的橙红和琥珀色。
enum Theme {
    static let background = Color(hex: 0x0D0A08)
    /// 卡片、按钮的底。
    static let card = Color(hex: 0x1A140F)
    static let line = Color(hex: 0x372B21)
    static let text = Color(hex: 0xF1E8D8)
    static let secondary = Color(hex: 0xA5998B)
    /// 火头的橙红色，也是强调色。
    static let ember = Color(hex: 0xFF6A2B)
    /// 琥珀色：比火头柔一点，记录页的数字、图表用。
    static let amber = Color(hex: 0xE8A654)

    /// 大数字和标题用的衬线字（系统自带的 New York）：比默认的字暖一点、有点像写在本子上的，跟夜里的天台搭。
    /// 说明文字、按钮还用默认的字。
    static func serif(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }
}

extension Color {
    /// 0xRRGGBB。
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

/// 橙红色的胶囊按钮：每个画面最主要的那个动作，比如「点火」。
struct EmberButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.background)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Theme.ember, in: Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// 深底细边的胶囊按钮：次要的动作，比如「弹灰」「掐灭」。
struct OutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.text)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Theme.card, in: Capsule())
            .overlay(Capsule().stroke(Theme.line))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

extension View {
    /// 深色圆角卡片：边上一道很细的光，上亮下暗。
    func card() -> some View {
        let edge = LinearGradient(colors: [Color.white.opacity(0.13), Color.white.opacity(0.02)],
                                  startPoint: .top, endPoint: .bottom)
        return background(Theme.card.opacity(0.94), in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(edge, lineWidth: 1))
    }
}

import SwiftUI

/// 界面的颜色和几个常用部件。整个 App 只有深色（Info.plist 里也写死了）：烟和火在黑底上才好看。
/// 现在是占位的配色，正式的视觉等动效原型定了再细调。
enum Theme {
    static let background = Color(hex: 0x0E0E10)
    /// 卡片、按钮的底。
    static let card = Color(hex: 0x1B1B1F)
    static let line = Color(hex: 0x303036)
    static let text = Color(hex: 0xF2F0EA)
    static let secondary = Color(hex: 0x9A978F)
    /// 火头的橙红色，也是强调色。
    static let ember = Color(hex: 0xFF6A2B)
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
    /// 深色圆角卡片。
    func card() -> some View {
        background(Theme.card, in: RoundedRectangle(cornerRadius: 20))
    }
}

import SwiftUI

/// 「窗边」画面上的字：直接写在画面上，没有底板，所以颜色偏暖、带一圈黑影，压在亮的窗上也看得清。
/// 样子照小样（prototype/close/index.html）：宋体，字距松一点，淡进淡出。
enum Ink {
    /// 那一行字。
    static let line = Color(red: 1, green: 0.953, blue: 0.886)
    static let plain = Color(hex: 0xF1E8D8)
    static let soft = Color(hex: 0xCDBFA9)
    static let amber = Color(hex: 0xE8A654)

    /// 中文的字距松一点，英文照平常的排。
    static func tracking(_ size: CGFloat, _ share: CGFloat = 0.14) -> CGFloat {
        AppLanguage.current == .english ? size * 0.01 : size * share
    }
}

/// 画面角上的小字：「记录」「换一款」「掐灭」。看着只是一行淡字，点得中的地方有一指宽。
struct CornerButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.serif(15, .regular))
            .tracking(Ink.tracking(15))
            .foregroundStyle(Ink.line.opacity(configuration.isPressed ? 0.95 : 0.66))
            .shadow(color: .black.opacity(0.7), radius: 9)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(minWidth: 52, minHeight: 44)
            .contentShape(Rectangle())
    }
}

/// 卡片、面板上的胶囊按钮：半透明的深底、琥珀色的细边。
struct StageButtonStyle: ButtonStyle {
    enum Kind {
        /// 最主要的动作：实心的琥珀色。
        case primary
        case normal
        /// 不那么显眼的：灰边。
        case quiet
    }

    var kind = Kind.normal
    var height: CGFloat = 46

    func makeBody(configuration: Configuration) -> some View {
        StageButtonLabel(configuration: configuration, kind: kind, height: height)
    }
}

/// 按钮能不能点要从环境里读，ButtonStyle 自己读不到，所以单独放一个视图。
private struct StageButtonLabel: View {
    let configuration: ButtonStyleConfiguration
    let kind: StageButtonStyle.Kind
    let height: CGFloat
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(.system(size: 15, weight: kind == .primary ? .semibold : .regular))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(foreground)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .background(background, in: Capsule())
            .overlay(Capsule().stroke(border, lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(isEnabled ? 1 : 0.28)
    }

    private var foreground: Color {
        switch kind {
        case .primary: Color(hex: 0x1B120A)
        case .normal: Color(hex: 0xF3E2C2)
        case .quiet: Color(hex: 0xCFC5B6)
        }
    }

    private var background: Color {
        if kind == .primary {
            return Ink.amber.opacity(configuration.isPressed ? 0.8 : 1)
        }
        return configuration.isPressed ? Ink.amber.opacity(0.25) : Color(hex: 0x160F0A).opacity(0.55)
    }

    private var border: Color {
        switch kind {
        case .primary: Ink.amber
        case .normal: Ink.amber.opacity(0.45)
        case .quiet: Color.white.opacity(0.2)
        }
    }
}

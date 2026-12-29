import SwiftUI

// 选款、自己做的那两页上用的几样小东西：小胶囊、开关、拖的条、一行颜色。
// 都是自己画的，不用系统的分段选择、Slider：底下的画面一直在动，那几样跟着重画的话，手指正按着的那一下会作废
// （0.1 (13) 用户碰上过，飞机怎么点都选不上）。

/// 几样里挑一样的小胶囊。
struct ChoiceChip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button {
            action()
            Haptics.select()
        } label: {
            Text(title)
                .font(.system(size: 14, weight: isOn ? .semibold : .regular))
                .foregroundStyle(isOn ? Color(hex: 0x1B120A) : Ink.plain.opacity(0.85))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 34, maxHeight: 34)
                .background(isOn ? Ink.amber : Color.white.opacity(0.08), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// 开关：前面一行字，后面一个小拨杆。
struct StageToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
            Haptics.select()
        } label: {
            HStack(spacing: 10) {
                configuration.label
                    .font(.system(size: 14))
                    .foregroundStyle(Ink.plain.opacity(0.9))
                Capsule()
                    .fill(configuration.isOn ? Ink.amber : Color.white.opacity(0.16))
                    .frame(width: 42, height: 25)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle()
                            .fill(configuration.isOn ? Color(hex: 0x1B120A) : Ink.soft)
                            .padding(3.5)
                    }
            }
            .frame(minHeight: 40)
            .contentShape(Rectangle())
            .animation(.easeOut(duration: 0.15), value: configuration.isOn)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
                .toggleStyle(.switch)
        }
    }
}

/// 拖的条：前面一行字，后面一根细线上一个圆点。
struct DragBar: View {
    let title: String
    let range: ClosedRange<Double>
    /// 一格多大：免得拖一下改几十次。
    let step: Double
    @Binding var value: Double

    init(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>, step: Double) {
        self.title = title
        self.range = range
        self.step = step
        _value = value
    }

    /// 圆点多大。
    private static let knob: CGFloat = 22

    var body: some View {
        HStack(spacing: 12) {
            RowTitle(title)
            GeometryReader { proxy in
                let wide: CGFloat = max(proxy.size.width - Self.knob, 1)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.16))
                        .frame(height: 3)
                    Capsule()
                        .fill(Ink.amber.opacity(0.85))
                        .frame(width: Self.knob / 2 + wide * share, height: 3)
                    Circle()
                        .fill(Ink.plain)
                        .frame(width: Self.knob, height: Self.knob)
                        .offset(x: wide * share)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                    let x: CGFloat = (drag.location.x - Self.knob / 2) / wide
                    set(range.lowerBound + Double(min(max(x, 0), 1)) * (range.upperBound - range.lowerBound))
                })
            }
            .frame(height: 40)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(Double(share).formatted(.percent.precision(.fractionLength(0))))
        .accessibilityAdjustableAction { direction in
            let one: Double = (range.upperBound - range.lowerBound) / 10
            set(min(range.upperBound, max(range.lowerBound, value + (direction == .increment ? one : -one))))
        }
    }

    /// 拖到了几成。
    private var share: CGFloat {
        CGFloat(min(1, max(0, (value - range.lowerBound) / (range.upperBound - range.lowerBound))))
    }

    private func set(_ raw: Double) {
        let next = min(range.upperBound, max(range.lowerBound, (raw / step).rounded() * step))
        if abs(next - value) > step / 4 {
            value = next
        }
    }
}

/// 面板顶上的一个标签：几个字，选中的底下一小道亮。
struct StageTab: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button {
            action()
            Haptics.select()
        } label: {
            Text(title)
                .font(Theme.serif(16, isOn ? .semibold : .regular))
                .foregroundStyle(Ink.line.opacity(isOn ? 0.96 : 0.52))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 9)
                .frame(minHeight: 44)
                .overlay(alignment: .bottom) {
                    Capsule()
                        .fill(isOn ? Ink.amber : Color.clear)
                        .frame(width: 16, height: 2)
                        .padding(.bottom, 6)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// 每一行前头的那几个字。
struct RowTitle: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.system(size: 14))
            .foregroundStyle(Ink.soft)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: 58, alignment: .leading)
            .accessibilityHidden(true)
    }
}

/// 一行颜色：横着滑着挑，最后那个能自己调。
struct ColorRow: View {
    let title: String
    let colors: [UInt32]
    /// 现在是什么颜色；没有（没有金圈、不镶边）是 nil。
    let chosen: UInt32?
    /// 头一个是「不要」。
    var allowsNone = false
    let pick: (UInt32?) -> Void
    @Environment(\.self) private var environment

    var body: some View {
        HStack(spacing: 12) {
            RowTitle(title)
            ScrollView(.horizontal) {
                HStack(spacing: 7) {
                    if allowsNone {
                        dot(isOn: chosen == nil, name: tr("不要")) {
                            pick(nil)
                        } inside: {
                            Image(systemName: "nosign")
                                .font(.system(size: 17))
                                .foregroundStyle(Ink.soft)
                        }
                    }
                    ForEach(colors.indices, id: \.self) { index in
                        let color = colors[index]
                        dot(isOn: chosen == color, name: title + " " + String(index + 1)) {
                            pick(color)
                        } inside: {
                            Circle()
                                .fill(Color(hex: color))
                                .overlay(Circle().stroke(Color.white.opacity(0.22), lineWidth: 1))
                        }
                    }
                    ColorPicker(tr("自己调"), selection: custom, supportsOpacity: false)
                        .labelsHidden()
                        .padding(.leading, 3)
                }
                .padding(.trailing, 24)
            }
            .scrollIndicators(.hidden)
        }
        .frame(height: 40)
    }

    private func dot(isOn: Bool, name: String, action: @escaping () -> Void,
                     @ViewBuilder inside: () -> some View) -> some View {
        let picture = inside()
        return Button {
            action()
            Haptics.select()
        } label: {
            picture
                .frame(width: 26, height: 26)
                .padding(4)
                .overlay(Circle().strokeBorder(isOn ? Ink.amber : Color.clear, lineWidth: 2))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var custom: Binding<Color> {
        Binding(get: { Color(hex: chosen ?? colors.first ?? 0xFFFFFF) },
                set: { pick(hex($0)) })
    }

    private func hex(_ color: Color) -> UInt32 {
        let made = color.resolve(in: environment)
        func one(_ part: Float) -> UInt32 {
            UInt32((min(max(part, 0), 1) * 255).rounded())
        }
        return one(made.red) << 16 | one(made.green) << 8 | one(made.blue)
    }
}

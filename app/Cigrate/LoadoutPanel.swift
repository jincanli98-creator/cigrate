import SwiftUI

/// 「抽一根」上面的选款面板：哪种烟、要不要爆珠、打火机用哪个外壳、在哪抽。
/// 选了马上换，底下的画面就是预览；选的东西记在 Store 里，下次打开还是这一套。
struct LoadoutPanel: View {
    @Environment(Store.self) private var store

    var body: some View {
        let loadout = store.loadout
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                caption(tr("烟"))
                HStack(spacing: 6) {
                    ForEach(CigaretteKind.allCases, id: \.self) { kind in
                        KindChip(title: kind.title, isOn: loadout.kind == kind) {
                            pick(kind: kind)
                        }
                    }
                }
            }

            Toggle(isOn: capsule) {
                Text(tr("爆珠"))
                    .font(.subheadline)
                    .foregroundStyle(panelInk)
            }
            .tint(Theme.ember)
            .disabled(!loadout.kind.allowsCapsule)
            .opacity(loadout.kind.allowsCapsule ? 1 : 0.4)

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    caption(tr("打火机"))
                    Spacer(minLength: 8)
                    Text(loadout.skin.title)
                        .font(.footnote)
                        .foregroundStyle(panelInk)
                }
                HStack(spacing: 0) {
                    ForEach(LighterSkin.allCases, id: \.self) { skin in
                        SkinSwatch(look: skin.look, isOn: loadout.skin == skin) {
                            pick(skin: skin)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(skin.title)
                    }
                }
            }

            // 在路上的时候窗外就是车窗、舷窗，到站了才换回选的地方
            if store.journal.activeTrip == nil {
                VStack(alignment: .leading, spacing: 8) {
                    caption(tr("在哪抽"))
                    HStack(spacing: 6) {
                        ForEach(Backdrop.places, id: \.self) { backdrop in
                            KindChip(title: backdrop.title, isOn: loadout.backdrop == backdrop) {
                                pick(backdrop: backdrop)
                            }
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(Color(hex: 0x14100C).opacity(0.86), in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(panelAmber.opacity(0.3), lineWidth: 1))
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(panelSoftInk)
    }

    private var capsule: Binding<Bool> {
        Binding(get: { store.loadout.capsule && store.loadout.kind.allowsCapsule },
                set: { newValue in
                    var next = store.loadout
                    next.capsule = newValue
                    store.setLoadout(next)
                    Haptics.select()
                })
    }

    private func pick(kind: CigaretteKind) {
        var next = store.loadout
        next.kind = kind
        store.setLoadout(next)
        Haptics.select()
    }

    private func pick(skin: LighterSkin) {
        var next = store.loadout
        next.skin = skin
        store.setLoadout(next)
        Haptics.select()
    }

    private func pick(backdrop: Backdrop) {
        var next = store.loadout
        next.backdrop = backdrop
        store.setLoadout(next)
        Haptics.select()
    }
}

extension Backdrop {
    var title: String {
        switch self {
        case .dark: tr("暗处")
        case .rooftop: tr("天台")
        case .rain: tr("雨夜")
        case .sea: tr("海边")
        case .train: tr("高铁上")
        case .plane: tr("飞机上")
        }
    }
}

extension CigaretteKind {
    var title: String {
        switch self {
        case .regular: tr("普通")
        case .slim: tr("细支")
        case .wide: tr("粗支")
        case .cigar: tr("雪茄")
        }
    }
}

extension LighterSkin {
    var title: String {
        switch self {
        case .chrome: tr("拉丝银")
        case .brass: tr("黄铜")
        case .black: tr("哑光黑")
        case .burgundy: tr("酒红")
        case .midnight: tr("午夜蓝")
        case .chromeFlame: tr("银色火焰")
        case .blackDiamonds: tr("黑色菱格")
        case .brassStripes: tr("黄铜条纹")
        }
    }
}

// 面板上的颜色，跟「抽一根」画面上的文字一个色系。
private let panelInk = Color(hex: 0xF1E8D8)
private let panelSoftInk = Color(hex: 0xCDBFA9)
private let panelAmber = Color(hex: 0xE8A654)

/// 选哪种烟的小胶囊：选中的是实心的琥珀色。
private struct KindChip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: isOn ? .semibold : .regular))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(isOn ? Color(hex: 0x1B120A) : panelInk)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(isOn ? panelAmber : Color.white.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// 一个打火机外壳的小样：一小块带明暗的金属，有花纹的上面有个小记号；选中的外面套一圈。
private struct SkinSwatch: View {
    let look: LighterLook
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            RoundedRectangle(cornerRadius: 6)
                .fill(LinearGradient(colors: look.metal.map { Color(hex: $0) }, startPoint: .leading,
                                     endPoint: .trailing))
                .frame(width: 24, height: 32)
                .overlay { mark }
                .padding(4)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(isOn ? panelAmber : Color.clear, lineWidth: 2))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    @ViewBuilder
    private var mark: some View {
        let ink = Color(hex: look.ink)
        switch look.pattern {
        case .plain:
            EmptyView()
        case .flame:
            Image(systemName: "flame")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(ink)
        case .diamonds:
            Image(systemName: "suit.diamond.fill")
                .font(.system(size: 10))
                .foregroundStyle(ink)
        case .stripes:
            HStack(spacing: 3) {
                ForEach(0..<4, id: \.self) { _ in
                    Rectangle()
                        .fill(ink.opacity(0.7))
                        .frame(width: 1, height: 26)
                }
            }
        }
    }
}

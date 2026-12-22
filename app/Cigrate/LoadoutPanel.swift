import SwiftUI

/// 「抽一根」上面的选款面板，分四页：烟（哪种、烟雾什么颜色、要不要爆珠）、打火机（哪一类、哪个外壳）、
/// 火（颜色、大小，旁边一个点着的小样）、在哪抽。
/// 选了马上换，底下的画面就是预览；选的东西记在 Store 里，下次打开还是这一套。
struct LoadoutPanel: View {
    @Environment(Store.self) private var store
    /// 现在看的是哪一页。云端截图时可以用启动参数「-loadoutPage flame」直接打开某一页。
    @State private var page = Page.initial

    enum Page: String, CaseIterable {
        case cigarette, lighter, flame, place

        static var initial: Page {
            Page(rawValue: UserDefaults.standard.string(forKey: "loadoutPage") ?? "") ?? .lighter
        }

        var title: String {
            switch self {
            case .cigarette: tr("烟")
            case .lighter: tr("打火机")
            case .flame: tr("火苗")
            case .place: tr("在哪抽")
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                ForEach(pages, id: \.self) { shown in
                    KindChip(title: shown.title, isOn: page == shown, height: 32) {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            page = shown
                        }
                    }
                }
            }
            switch page {
            case .cigarette: cigarettePage
            case .lighter: lighterPage
            case .flame: flamePage
            case .place: placePage
            }
        }
        .padding(16)
        // 不透：早先是 0.86，天台的月亮正好透在「火苗」那个标签上，像一个卡住的指印，烟头也戳进最底下那一行；
        // 调到 0.96 月亮还是隐约看得见，干脆不透
        .background(Color(hex: 0x14100C), in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(panelAmber.opacity(0.3), lineWidth: 1))
    }

    /// 在路上的时候窗外就是车窗、舷窗，到站了才换回选的地方：没有「在哪抽」那一页。
    private var pages: [Page] {
        store.journal.activeTrip == nil ? Page.allCases : Page.allCases.filter { $0 != .place }
    }

    // MARK: - 每一页

    /// 烟：几种烟竖着排成一排（画的就是它们的样子，按同一个比例缩，看得出长短粗细），底下挑烟雾的颜色、要不要爆珠。
    private var cigarettePage: some View {
        let loadout = store.loadout
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 2) {
                ForEach(CigaretteKind.allCases, id: \.self) { kind in
                    let isOn = loadout.kind == kind
                    Button {
                        pick(kind: kind)
                    } label: {
                        VStack(spacing: 4) {
                            CigaretteThumb(tuning: recipe(with: kind))
                                .frame(height: 92)
                            Text(kind.title)
                                .font(.system(size: 11, weight: isOn ? .semibold : .regular))
                                .foregroundStyle(isOn ? panelAmber : panelSoftInk)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity)
                        .background(isOn ? Color.white.opacity(0.07) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10)
                            .stroke(isOn ? panelAmber.opacity(0.8) : Color.clear, lineWidth: 1.5))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(kind.title)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            HStack(alignment: .firstTextBaseline) {
                caption(tr("烟雾"))
                Spacer(minLength: 8)
                Text(loadout.smokeTint.title)
                    .font(.footnote)
                    .foregroundStyle(panelInk)
            }
            HStack(spacing: 0) {
                ForEach(SmokeTint.allCases, id: \.self) { tint in
                    SmokeDot(tint: tint, isOn: loadout.smokeTint == tint) {
                        pick(smoke: tint)
                    }
                    .accessibilityLabel(tint.title)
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
        }
    }

    /// 打火机：五类摆成一排（画的就是它们的样子），底下是选中的那一类有哪几种外壳。
    private var lighterPage: some View {
        let loadout = store.loadout
        let kind = loadout.skin.kind
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 4) {
                ForEach(LighterKind.allCases, id: \.self) { shown in
                    let skin = shown == kind ? loadout.skin : shown.skins[0]
                    Button {
                        pick(lighter: shown)
                    } label: {
                        VStack(spacing: 4) {
                            LighterThumb(tuning: recipe(with: skin), lit: false)
                                .frame(height: 70)
                            Text(shown.title)
                                .font(.system(size: 12, weight: shown == kind ? .semibold : .regular))
                                .foregroundStyle(shown == kind ? panelAmber : panelSoftInk)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity)
                        .background(shown == kind ? Color.white.opacity(0.07) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12)
                            .stroke(shown == kind ? panelAmber.opacity(0.8) : Color.clear, lineWidth: 1.5))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(shown.title)
                    .accessibilityAddTraits(shown == kind ? .isSelected : [])
                }
            }
            HStack(alignment: .firstTextBaseline) {
                caption(tr("外壳"))
                Spacer(minLength: 8)
                Text(loadout.skin.title)
                    .font(.footnote)
                    .foregroundStyle(panelInk)
            }
            let swatchWidth: CGFloat = kind.skins.count > 4 ? .infinity : 52
            HStack(spacing: 0) {
                ForEach(kind.skins, id: \.self) { skin in
                    SkinSwatch(look: skin.look, isOn: loadout.skin == skin) {
                        pick(skin: skin)
                    }
                    .frame(maxWidth: swatchWidth)
                    .accessibilityLabel(skin.title)
                }
                if kind.skins.count <= 4 {
                    Spacer(minLength: 0)
                }
            }
        }
    }

    /// 火：左边一个点着的小样（一直在动），右边挑颜色、拖大小。
    private var flamePage: some View {
        let loadout = store.loadout
        return HStack(alignment: .center, spacing: 14) {
            LighterThumb(tuning: store.recipe, lit: true)
                .frame(width: 104, height: 150)
                .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 14))
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    caption(tr("颜色"))
                    Spacer(minLength: 8)
                    Text(loadout.flameTint.title)
                        .font(.footnote)
                        .foregroundStyle(panelInk)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                    ForEach(FlameTint.allCases, id: \.self) { tint in
                        TintDot(tint: tint, style: loadout.skin.kind.spec.flame, isOn: loadout.flameTint == tint) {
                            pick(tint: tint)
                        }
                        .accessibilityLabel(tint.title)
                    }
                }
                caption(tr("大小"))
                HStack(spacing: 8) {
                    Image(systemName: "flame")
                        .font(.system(size: 11))
                        .foregroundStyle(panelSoftInk)
                    Slider(value: flameSize, in: Loadout.flameSizes)
                        .tint(panelAmber)
                        .accessibilityLabel(tr("火苗大小"))
                    Image(systemName: "flame.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(panelSoftInk)
                }
            }
        }
    }

    private var placePage: some View {
        let loadout = store.loadout
        return HStack(spacing: 6) {
            ForEach(Backdrop.places, id: \.self) { backdrop in
                KindChip(title: backdrop.title, isOn: loadout.backdrop == backdrop) {
                    pick(backdrop: backdrop)
                }
            }
        }
    }

    // MARK: - 小工具

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(panelSoftInk)
    }

    /// 换成这种烟以后的配方（画小样用）。
    private func recipe(with kind: CigaretteKind) -> Tuning {
        var next = store.loadout
        next.kind = kind
        return next.recipe(from: store.tuning)
    }

    /// 换上这个外壳以后的配方（画小样用）。
    private func recipe(with skin: LighterSkin) -> Tuning {
        var next = store.loadout
        next.skin = skin
        return next.recipe(from: store.tuning)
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

    private var flameSize: Binding<Double> {
        Binding(get: { store.loadout.flameSize },
                set: { newValue in
                    var next = store.loadout
                    // 一格一格地走（0.05），免得拖一下存几十次
                    next.flameSize = (newValue * 20).rounded() / 20
                    store.setLoadout(next)
                })
    }

    private func pick(kind: CigaretteKind) {
        var next = store.loadout
        next.kind = kind
        store.setLoadout(next)
        Haptics.select()
    }

    /// 换一类打火机：用这一类的第一种外壳（本来就是这一类的话不动）。
    private func pick(lighter kind: LighterKind) {
        guard store.loadout.skin.kind != kind else { return }
        pick(skin: kind.skins[0])
    }

    private func pick(skin: LighterSkin) {
        var next = store.loadout
        next.skin = skin
        store.setLoadout(next)
        Haptics.select()
    }

    private func pick(tint: FlameTint) {
        var next = store.loadout
        next.flameTint = tint
        store.setLoadout(next)
        Haptics.select()
    }

    private func pick(smoke tint: SmokeTint) {
        var next = store.loadout
        next.smokeTint = tint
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

/// 一个打火机的小样：照「抽一根」的画法画（LighterPainter），缩到格子里。
/// lit 是点着的样子：盖子打开、火着着，火苗一直在动（选火的颜色、大小的时候看）。
struct LighterThumb: View {
    let tuning: Tuning
    let lit: Bool

    var body: some View {
        if lit {
            TimelineView(.animation) { timeline in
                canvas(time: timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1000))
            }
        } else {
            canvas(time: 0)
        }
    }

    private func canvas(time: Double) -> some View {
        let spec = tuning.lighter
        let lighter = LighterThumb.lighter(spec: spec, tuning: tuning, lit: lit)
        return Canvas { context, size in
            var area = LighterPainter.bounds(for: spec)
            if lit {
                // 留出上面火苗的地方
                let flameTop: Double = spec.flame == .arc
                    ? spec.flameRoot.y - 30
                    : spec.flameRoot.y - tuning.flameHeight * 1.2 - 8
                let top: Double = min(Double(area.minY), lighter.y - LighterThumb.origin.y + flameTop)
                let bottom = Double(area.maxY)
                area = CGRect(x: Double(area.minX), y: top, width: Double(area.width), height: bottom - top)
            }
            let scale: Double = min(Double(size.width) / Double(area.width), Double(size.height) / Double(area.height))
            var c = context
            c.translateBy(x: size.width / 2 - CGFloat(Double(area.midX) * scale),
                          y: size.height / 2 - CGFloat(Double(area.midY) * scale))
            c.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
            c.translateBy(x: -LighterThumb.origin.x, y: -LighterThumb.origin.y)
            let painter = LighterPainter(lighter: lighter, tuning: tuning, time: time, dock: LighterThumb.origin)
            painter.drawBody(c)
            if lit {
                painter.drawFlame(c)
            }
        }
    }

    /// 小样里机身（火柴盒）摆在哪。随便一个点，画的时候平移回来。
    private static let origin = Vec(x: 200, y: 400)

    /// 摆一个打火机：合着的，或者盖子开到底、火着得正旺（打着那一下的闪光已经退了）的。
    private static func lighter(spec: LighterSpec, tuning: Tuning, lit: Bool) -> Lighter {
        var rest = Vec(x: origin.x + spec.restOffset.x, y: origin.y + spec.restOffset.y)
        if lit, spec.body == .matchbox {
            // 火柴拿出来举着
            rest = Vec(x: rest.x + 10, y: rest.y - 30)
        }
        var lighter = Lighter(at: rest, spec: spec)
        guard lit else { return lighter }
        _ = lighter.setLid(open: true)
        let frame = 1.0 / 30
        for _ in 0..<30 {
            lighter.update(seconds: frame, rest: rest, held: true)
        }
        var sure = tuning
        sure.igniteChance = 1
        var random = SeededRandom(seed: 7)
        _ = lighter.strike(now: 1, tuning: sure, random: &random)
        for _ in 0..<36 {
            lighter.update(seconds: frame, rest: rest, held: true)
        }
        return lighter
    }
}

/// 一根烟的小样：照「抽一根」的画法画（ScenePainter），竖着放在格子正中间。
/// 几个小样按同一个比例缩（reach 那么长的烟正好占满格子的高），长短粗细比得出来。
struct CigaretteThumb: View {
    let tuning: Tuning

    /// 按多长的烟来缩（原型画面的单位）。最长的一种（极细、细支）三百一左右，留一点边。
    static let reach = 340.0

    var body: some View {
        Canvas { context, size in
            let scene = RitualScene(tuning: tuning, seed: 1)
            CigaretteThumb.draw(scene, tuning: tuning, in: context, size: size,
                                scale: Double(size.height) / CigaretteThumb.reach)
        }
    }

    /// 把 scene 里的那根烟竖着画在 size 的正中间（烟在画面上本来是斜的，这里转正），scale 是缩放。
    /// 点着了的连火星的光晕、烟灰一起画。
    static func draw(_ scene: RitualScene, tuning: Tuning, in context: GraphicsContext, size: CGSize,
                     scale: Double) {
        let painter = ScenePainter(scene: scene, tuning: tuning)
        let cigarette = scene.cigarette
        let length: Double = cigarette.remainingLength + (cigarette.isLit
            ? Cigarette.emberHeight + cigarette.ashLength : 0)
        var c = context
        c.translateBy(x: size.width / 2, y: size.height / 2)
        c.scaleBy(x: scale, y: scale)
        c.translateBy(x: 0, y: length / 2)
        c.rotate(by: .radians(-RitualScene.angle))
        c.translateBy(x: -scene.base.x, y: -scene.base.y)
        painter.drawCigarette(c)
        painter.drawEmberHalo(c)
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
        case .superslim: tr("极细")
        case .wide: tr("粗支")
        case .black: tr("黑纸")
        case .rolled: tr("手卷")
        case .cigarillo: tr("小雪茄")
        case .cigar: tr("雪茄")
        }
    }
}

extension SmokeTint {
    var title: String {
        switch self {
        case .natural: tr("本色")
        case .ice: tr("冰蓝")
        case .violet: tr("紫")
        case .rose: tr("粉")
        case .gold: tr("金")
        case .rainbow: tr("彩虹")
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
        case .plasticRed: tr("透红")
        case .plasticBlue: tr("透蓝")
        case .plasticSmoke: tr("烟灰")
        case .torchGunmetal: tr("枪灰")
        case .torchBlackGold: tr("黑金")
        case .torchTitanium: tr("钛色")
        case .arcBlack: tr("曜黑")
        case .arcWhite: tr("瓷白")
        case .arcRose: tr("玫瑰金")
        case .matchRed: tr("红盒")
        case .matchBlack: tr("黑盒")
        case .matchKraft: tr("牛皮纸")
        }
    }
}

extension LighterKind {
    var title: String {
        switch self {
        case .flip: tr("翻盖")
        case .plastic: tr("塑料")
        case .torch: tr("防风")
        case .arc: tr("电弧")
        case .match: tr("火柴")
        }
    }
}

extension FlameTint {
    var title: String {
        switch self {
        case .natural: tr("本色")
        case .ice: tr("冰蓝")
        case .emerald: tr("翠绿")
        case .violet: tr("紫")
        case .crimson: tr("绯红")
        case .rainbow: tr("彩虹")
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
    var height: CGFloat = 36
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: isOn ? .semibold : .regular))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(isOn ? Color(hex: 0x1B120A) : panelInk)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: height)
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

/// 一种烟雾的颜色：一小团软软的烟，中间浓、边上散开；彩虹的是一圈彩色。选中的外面套一圈。
private struct SmokeDot: View {
    let tint: SmokeTint
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            puff
                .frame(width: 26, height: 26)
                .padding(4)
                .overlay(Circle().stroke(isOn ? panelAmber : Color.clear, lineWidth: 2))
                .frame(maxWidth: .infinity, minHeight: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    @ViewBuilder
    private var puff: some View {
        let colors = tint.shades.map { Color(.sRGB, red: $0.r / 255, green: $0.g / 255, blue: $0.b / 255) }
        if colors.count > 1 {
            Circle()
                .fill(AngularGradient(colors: colors + [colors[0]], center: .center))
                .mask(Circle().fill(RadialGradient(colors: [.white, .white.opacity(0.75), .clear], center: .center,
                                                   startRadius: 0, endRadius: 13)))
        } else {
            let color = colors.first ?? .white
            Circle()
                .fill(RadialGradient(colors: [color, color.opacity(0.7), color.opacity(0)], center: .center,
                                     startRadius: 0, endRadius: 13))
        }
    }
}

/// 一种火的颜色：一个小圆，中间亮、边上是这种颜色；彩虹的是一圈彩色。选中的外面套一圈。
private struct TintDot: View {
    let tint: FlameTint
    /// 现在这一类打火机是哪种火（「本色」的颜色跟着它：火苗橙黄、喷火蓝、电弧紫）。
    let style: LighterSpec.Flame
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            dot
                .frame(width: 26, height: 26)
                .padding(4)
                .overlay(Circle().stroke(isOn ? panelAmber : Color.clear, lineWidth: 2))
                .frame(maxWidth: .infinity, minHeight: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    @ViewBuilder
    private var dot: some View {
        if tint == .rainbow {
            Circle()
                .fill(AngularGradient(colors: [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .red],
                                      center: .center))
                .overlay(Circle().fill(RadialGradient(colors: [.white.opacity(0.85), .clear], center: .center,
                                                      startRadius: 0, endRadius: 9)))
        } else {
            let colors = tint.colors(for: style, time: 0)
            Circle()
                .fill(RadialGradient(colors: [shade(colors.core), shade(colors.mid), shade(colors.root, 1)],
                                     center: .center, startRadius: 0, endRadius: 14))
        }
    }

    private func shade(_ value: FlameColors.Shade, _ alpha: Double? = nil) -> Color {
        Color(.sRGB, red: value.r / 255, green: value.g / 255, blue: value.b / 255, opacity: alpha ?? max(0.6, value.a))
    }
}

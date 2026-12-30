import SwiftUI

/// 「换一款」：从底下升上来半截面板，上半截就是真的画面。挑烟的时候烟举到眼前，挑打火机的时候打火机举到眼前，
/// 手指拨着转、点一下打着；挑火的颜色就一直着着，挑在哪抽就把手放下，看得见整个窗外。
/// 分四页：烟（哪一种、烟雾什么颜色、要不要爆珠）、打火机（哪一类、哪个外壳）、火苗（颜色、大小）、在哪抽。
/// 烟和打火机都能自己做（OwnEditor），排在现成的前面。选了马上换，下次打开还是这一套。
struct LoadoutPanel: View {
    @Environment(Store.self) private var store
    let model: CloseModel
    let screen: Screen
    @State private var page = Page.initial
    /// 挑烟雾颜色的时候，举着的那根冒着烟。
    @State private var isSmoking = false
    /// 正在做的那一样；没在做是 nil。
    @State private var making: OwnThing?
    @State private var isNew = false
    /// 要删的那一样：先问一句。
    @State private var dropping: OwnThing?

    /// 云端截图的时候可以用启动参数「-loadoutPage flame」直接打开某一页。
    enum Page: String, CaseIterable {
        case cigarette, lighter, flame, place

        static var initial: Page {
            Page(rawValue: UserDefaults.standard.string(forKey: "loadoutPage") ?? "") ?? .cigarette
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

    /// 标签下面那一块多高（几页都一样，换页的时候面板不跳）。
    static let pageHeight: CGFloat = 244
    /// 面板从画面里慢慢暗下去的那一段。
    private static let fade: CGFloat = 24

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            Group {
                if let making {
                    OwnEditor(making, isNew: isNew, model: model) { self.making = nil }
                } else {
                    VStack(spacing: 0) {
                        tabs
                        shownPage
                            .frame(height: Self.pageHeight, alignment: .top)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, Self.fade)
            .frame(height: height, alignment: .top)
            .frame(maxWidth: .infinity)
            .background { floor }
        }
        .onChange(of: stand, initial: true) { _, new in
            model.raise(new)
        }
        .onAppear {
            if PreviewScreen.requested == .own {
                if page == .lighter {
                    making = store.own.lighters.first.map { OwnThing.lighter($0) }
                } else {
                    making = store.own.cigarettes.first.map { OwnThing.cigarette($0) }
                }
            }
        }
        .alert(tr("删掉它？"), isPresented: isDropping, presenting: dropping) { thing in
            Button(tr("删掉"), role: .destructive) { store.drop(thing.id) }
            Button(tr("取消"), role: .cancel) {}
        } message: { _ in
            Text(tr("删了就找不回来了。"))
        }
    }

    // MARK: - 多高、举着什么

    private var height: CGFloat {
        Self.fade + 44 + Self.pageHeight + max(screen.bottom - 6, 12)
    }

    /// 面板没盖住的那一截有多高（画面的单位）：举着的东西摆在那正中。
    private var room: Double {
        K.height * Double((screen.size.height - height + 8) / max(screen.size.height, 1))
    }

    /// 这一页举着什么看。
    private var stand: CloseScene.Stand? {
        switch making {
        case .cigarette: return CloseScene.Stand(item: .cigarette, room: room)
        case .lighter: return CloseScene.Stand(item: .lighter, room: room)
        case nil: break
        }
        switch page {
        case .cigarette: return CloseScene.Stand(item: .cigarette, isBurning: isSmoking, room: room)
        case .lighter: return CloseScene.Stand(item: .lighter, room: room)
        case .flame: return CloseScene.Stand(item: .lighter, isBurning: true, room: room)
        case .place: return nil
        }
    }

    /// 面板的底：没有边框，从画面里慢慢暗下去。
    private var floor: some View {
        let dark = Color(hex: 0x0B0806)
        let start: CGFloat = (Self.fade + 6) / height
        return LinearGradient(stops: [.init(color: dark.opacity(0), location: 0),
                                      .init(color: dark.opacity(0.9), location: start),
                                      .init(color: dark.opacity(0.97), location: 1)],
                              startPoint: .top, endPoint: .bottom)
    }

    private func close() {
        model.raise(nil)
        model.isPicking = false
    }

    // MARK: - 标签

    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(pages, id: \.self) { shown in
                StageTab(title: shown.title, isOn: page == shown) {
                    page = shown
                    isSmoking = false
                }
            }
            Spacer(minLength: 0)
            Button(tr("好")) { close() }
                .buttonStyle(CornerButtonStyle())
        }
        .padding(.leading, -9)
        .padding(.trailing, -10)
    }

    /// 在路上的时候窗外就是车窗、舷窗，到站了才换回选的地方：没有「在哪抽」那一页。
    private var pages: [Page] {
        store.journal.activeTrip == nil ? Page.allCases : Page.allCases.filter { $0 != .place }
    }

    @ViewBuilder private var shownPage: some View {
        switch page {
        case .cigarette: cigarettePage
        case .lighter: lighterPage
        case .flame: flamePage
        case .place: placePage
        }
    }

    // MARK: - 烟

    private var cigarettePage: some View {
        let loadout = store.loadout, made = store.own.cigarettes
        let mine = made.first { $0.id == loadout.ownCigarette }
        return VStack(alignment: .leading, spacing: 6) {
            strip(selected: mine?.id.uuidString ?? loadout.kind.rawValue) {
                if made.count < OwnThings.limit {
                    maker(CGSize(width: 40, height: 112)) {
                        // 照着手上这一根接着改
                        start(.cigarette(OwnCigarette(shape: store.kit.cigarette, date: .now)))
                    }
                }
                ForEach(made) { one in
                    cell(one.id.uuidString, name(one.name), .cigarette(one.shape), isOn: one.id == mine?.id) {
                        pick { $0.ownCigarette = one.id }
                    }
                }
                ForEach(CigaretteKind.allCases, id: \.rawValue) { kind in
                    cell(kind.rawValue, kind.title, .cigarette(kind.shape), isOn: mine == nil && loadout.kind == kind) {
                        pick {
                            $0.ownCigarette = nil
                            $0.kind = kind
                        }
                    }
                }
            }
            HStack(spacing: 12) {
                RowTitle(tr("烟雾"))
                HStack(spacing: 3) {
                    ForEach(SmokeTint.allCases, id: \.self) { tint in
                        smokeDot(tint, isOn: loadout.smokeTint == tint)
                    }
                }
                Spacer(minLength: 0)
                Text(loadout.smokeTint.title)
                    .font(.system(size: 12))
                    .foregroundStyle(Ink.soft)
                    .accessibilityHidden(true)
            }
            .frame(height: 40)
            if let mine {
                ownRow(.cigarette(mine))
            } else if loadout.kind.allowsCapsule {
                Toggle(tr("爆珠"), isOn: Binding(get: { store.loadout.capsule }, set: { on in pick { $0.capsule = on } }))
                    .toggleStyle(StageToggleStyle())
            }
        }
    }

    private func smokeDot(_ tint: SmokeTint, isOn: Bool) -> some View {
        Button {
            pick { $0.smokeTint = tint }
            Haptics.select()
            // 举着的那根冒起烟来，看得见是什么颜色
            isSmoking = true
            model.raise(CloseScene.Stand(item: .cigarette, isBurning: true, room: room))
        } label: {
            Circle()
                .fill(Self.paint(tint))
                .frame(width: 24, height: 24)
                .padding(4)
                .overlay(Circle().strokeBorder(isOn ? Ink.amber : Color.clear, lineWidth: 2))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tint.title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// 烟雾是什么颜色：照 core 里的数，彩虹的转一圈。
    private static func paint(_ tint: SmokeTint) -> AnyShapeStyle {
        guard tint != .rainbow else {
            let around = stride(from: 0.0, through: 1, by: 0.125).map { Color(hue: $0, saturation: 0.45, brightness: 0.92) }
            return AnyShapeStyle(AngularGradient(colors: around, center: .center))
        }
        let c = tint.tone
        return AnyShapeStyle(Color(red: min(1, c.x * 0.76), green: min(1, c.y * 0.76), blue: min(1, c.z * 0.78)))
    }

    // MARK: - 打火机

    private var lighterPage: some View {
        let loadout = store.loadout, made = store.own.lighters, kind = store.kit.lighter.kind
        let mine = made.first { $0.id == loadout.ownLighter }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ForEach(LighterKind.allCases, id: \.self) { shown in
                    ChoiceChip(title: shown.title, isOn: shown == kind) {
                        // 换一类：用这一类的第一种外壳（本来就是这一类的话不动）
                        guard shown != kind else { return }
                        pick {
                            $0.ownLighter = nil
                            $0.skin = shown.skins[0]
                        }
                    }
                }
            }
            strip(selected: mine?.id.uuidString ?? loadout.skin.rawValue) {
                if made.count < OwnThings.limit {
                    maker(CGSize(width: 60, height: 100)) {
                        start(.lighter(OwnLighter(shape: store.kit.lighter, date: .now)))
                    }
                }
                ForEach(made.filter { $0.shape.kind == kind }) { one in
                    cell(one.id.uuidString, name(one.name), .lighter(one.shape), isOn: one.id == mine?.id) {
                        pick { $0.ownLighter = one.id }
                    }
                }
                ForEach(kind.skins, id: \.rawValue) { skin in
                    cell(skin.rawValue, skin.title, .lighter(skin.shape), isOn: mine == nil && loadout.skin == skin) {
                        pick {
                            $0.ownLighter = nil
                            $0.skin = skin
                        }
                    }
                }
            }
            .id(kind)
            if let mine {
                ownRow(.lighter(mine))
            } else {
                note(tr("点一下打火机，打着看看；手指拨着转。"))
            }
        }
    }

    // MARK: - 火苗

    private var flamePage: some View {
        let loadout = store.loadout, fire = store.kit.lighter.kind.build.fire
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 0) {
                ForEach(FlameTint.allCases, id: \.self) { tint in
                    let isOn = loadout.flameTint == tint
                    Button {
                        pick { $0.flameTint = tint }
                        Haptics.select()
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: fire == .arc ? "bolt.fill" : "flame.fill")
                                .font(.system(size: 28))
                                .foregroundStyle(LinearGradient(colors: Self.layers(tint, fire), startPoint: .bottom,
                                                                endPoint: .top))
                                .frame(height: 38)
                            Text(tint.title)
                                .font(.system(size: 11, weight: isOn ? .semibold : .regular))
                                .foregroundStyle(isOn ? Ink.amber : Ink.soft)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity)
                        .background(isOn ? Color.white.opacity(0.09) : Color.clear, in: RoundedRectangle(cornerRadius: 12))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tint.title)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            DragBar(tr("大小"), value: Binding(get: { store.loadout.flameSize }, set: { size in pick { $0.flameSize = size } }),
                    in: Loadout.flameSizes, step: 0.05)
            note(tr("选好的颜色和大小，每一个打火机都用。"))
        }
    }

    /// 火的几层颜色，从根上到尖上。彩虹的把它转过的几种颜色都摆出来。
    private static func layers(_ tint: FlameTint, _ fire: Fire) -> [Color] {
        func shown(_ c: V3) -> Color {
            Color(red: pow(K.clamp(c.x), 1 / 2.2), green: pow(K.clamp(c.y), 1 / 2.2), blue: pow(K.clamp(c.z), 1 / 2.2))
        }
        if tint == .rainbow {
            return [0.0, 1.6, 3.2, 4.8, 6.4].map { shown(tint.fire(fire, time: $0).outer) }
        }
        let c = tint.fire(fire, time: 0)
        return [shown(c.root), shown(c.inner), shown(c.outer)]
    }

    // MARK: - 在哪抽

    private var placePage: some View {
        let place = store.loadout.backdrop, seat = store.loadout.seat(at: place)
        return VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 8) {
                ForEach(Backdrop.places, id: \.self) { one in
                    ChoiceChip(title: one.title, isOn: one == place) {
                        pick { $0.backdrop = one }
                    }
                }
            }
            if place.seats.count > 1 {
                HStack(spacing: 6) {
                    RowTitle(tr("视角"))
                        .padding(.trailing, 4)
                    ForEach(place.seats, id: \.self) { one in
                        ChoiceChip(title: one.title(in: place), isOn: one == seat) {
                            pick { $0.sit(one, at: place) }
                        }
                    }
                }
            }
            Text(place.about(from: seat))
                .font(Theme.serif(15, .regular))
                .foregroundStyle(Ink.plain.opacity(0.85))
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
            if place == .train || place == .plane {
                note(tr("真的在路上，从顶上的「出发」走：会记着离到站还有多久，手机也不出声。"))
            }
        }
        .padding(.top, 8)
    }

    // MARK: - 小工具

    /// 横着排的一排，选中的那一个滑到中间。
    private func strip(selected: String, @ViewBuilder cells: () -> some View) -> some View {
        let row = cells()
        return ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(alignment: .bottom, spacing: 2) { row }
                    .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
            .onAppear {
                reader.scrollTo(selected, anchor: .center)
            }
            .onChange(of: selected) { _, now in
                withAnimation(.easeOut(duration: 0.25)) {
                    reader.scrollTo(now, anchor: .center)
                }
            }
        }
        .padding(.horizontal, -16)
    }

    private func cell(_ key: String, _ title: String, _ item: Thumbs.Item, isOn: Bool,
                      action: @escaping () -> Void) -> some View {
        Button {
            action()
            Haptics.select()
            isSmoking = false
        } label: {
            VStack(spacing: 5) {
                Thumb(model: model, key: key, item: item)
                Text(title)
                    .font(.system(size: 11, weight: isOn ? .semibold : .regular))
                    .foregroundStyle(isOn ? Ink.amber : Ink.soft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
            .frame(width: item.size.width + 12)
            .padding(.vertical, 6)
            .background(isOn ? Color.white.opacity(0.09) : Color.clear, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id(key)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// 「自己做」的那一格。
    private func maker(_ size: CGSize, action: @escaping () -> Void) -> some View {
        Button {
            action()
            Haptics.select()
        } label: {
            VStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Ink.amber.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .overlay {
                        Image(systemName: "plus")
                            .font(.system(size: 18, weight: .light))
                            .foregroundStyle(Ink.amber)
                    }
                    .frame(width: size.width, height: size.height - 6)
                    .padding(.vertical, 3)
                Text(tr("自己做"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Ink.amber)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
            .frame(width: size.width + 12)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// 选中的是自己做的：能改、能删。
    private func ownRow(_ thing: OwnThing) -> some View {
        HStack(spacing: 10) {
            Button(tr("改一改")) {
                isNew = false
                making = thing
            }
            .buttonStyle(StageButtonStyle(height: 38))
            Button(tr("删掉")) { dropping = thing }
                .buttonStyle(StageButtonStyle(kind: .quiet, height: 38))
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundStyle(Ink.soft.opacity(0.85))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 4)
    }

    private func name(_ given: String) -> String {
        given.isEmpty ? tr("自己做的") : given
    }

    private func start(_ thing: OwnThing) {
        isNew = true
        isSmoking = false
        making = thing
    }

    private var isDropping: Binding<Bool> {
        Binding(get: { dropping != nil }, set: { shown in
            if !shown {
                dropping = nil
            }
        })
    }

    private func pick(_ change: (inout Loadout) -> Void) {
        var next = store.loadout
        change(&next)
        store.setLoadout(next)
    }
}

private extension Backdrop {
    /// 选的时候说一句这儿是什么样；高铁、飞机照坐在哪个位子说。
    func about(from seat: Seat) -> String {
        switch self {
        case .rooftop: tr("江对岸就是那座城。没抽真烟的日子一天天过去，天会亮；你的那些窗都在里面。")
        case .rain: tr("同一扇窗，下着大雨。玻璃上起了雾，手指一划就擦开，也能写写画画；隔一阵，远处打一道闪电。")
        case .sea: tr("夜里的海边，风一直往一边吹，浪一阵一阵地来。")
        case .dark: tr("什么都没有，只剩手里这一点光。")
        case .train:
            switch seat {
            case .front: tr("坐在司机后头那张座位上，铁轨迎面过来，那座城越来越近。")
            case .back: tr("坐在最后头往回看，铁轨和灯都越走越远。")
            case .window, .below: tr("夜里的车窗，远远近近的灯往后退。对面来车、进隧道、过江，都会碰上。")
            }
        case .plane:
            switch seat {
            case .front: tr("坐在驾驶舱后头那张座位上，云迎面过来；快到的时候，前面亮起一条跑道。")
            case .below: tr("贴着舷窗往下看，一座一座的城从脚底下过去。")
            case .window, .back: tr("舷窗外是云海，翼尖一盏灯一明一灭。运气好的话，能碰上极光。")
            }
        }
    }
}

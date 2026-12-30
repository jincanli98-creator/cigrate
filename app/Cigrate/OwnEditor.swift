import PhotosUI
import SwiftUI

/// 自己做的那一样：一根烟，或者一个打火机。
enum OwnThing: Equatable {
    case cigarette(OwnCigarette)
    case lighter(OwnLighter)

    var id: UUID {
        switch self {
        case .cigarette(let made): made.id
        case .lighter(let made): made.id
        }
    }

    var name: String {
        get {
            switch self {
            case .cigarette(let made): made.name
            case .lighter(let made): made.name
            }
        }
        set {
            switch self {
            case .cigarette(var made):
                made.name = newValue
                self = .cigarette(made)
            case .lighter(var made):
                made.name = newValue
                self = .lighter(made)
            }
        }
    }

    /// 印在上面的：花纹、字、照片。
    var print: Print {
        get {
            switch self {
            case .cigarette(let made): made.shape.print
            case .lighter(let made): made.shape.print
            }
        }
        set {
            switch self {
            case .cigarette(var made):
                made.shape.print = newValue
                self = .cigarette(made)
            case .lighter(var made):
                made.shape.print = newValue
                self = .lighter(made)
            }
        }
    }

    /// 底色：纸的颜色，或者外壳的颜色。
    var base: UInt32 {
        switch self {
        case .cigarette(let made): made.shape.paper
        case .lighter(let made): made.shape.base
        }
    }
}

/// 自己做一根烟、一个打火机：上半截举着真的那一样，改一下它就变一下，手指拨着转着看；底下分五页挑。
/// 存下来就换上它。在 LoadoutPanel 里，盖住底下半截。
struct OwnEditor: View {
    @Environment(Store.self) private var store
    let model: CloseModel
    /// 头一回做的；不是的话是改以前做的。
    let isNew: Bool
    let done: () -> Void
    @State private var thing: OwnThing
    @State private var page = Page.initial
    /// 字的颜色是自己挑的：换底色的时候不再替人换。
    @State private var choseInk: Bool
    @State private var asksName = false
    @State private var asksText = false
    @State private var typed = ""
    @State private var picked: PhotosPickerItem?
    @State private var isBadPhoto = false

    /// 云端截图的时候可以用启动参数「-ownPage pattern」直接打开某一页。
    enum Page: String, CaseIterable {
        case shape, color, pattern, text, photo

        static var initial: Page {
            Page(rawValue: UserDefaults.standard.string(forKey: "ownPage") ?? "") ?? .shape
        }

        var title: String {
            switch self {
            case .shape: tr("样子")
            case .color: tr("颜色")
            case .pattern: tr("花纹")
            case .text: tr("写字")
            case .photo: tr("照片")
            }
        }
    }

    init(_ thing: OwnThing, isNew: Bool, model: CloseModel, done: @escaping () -> Void) {
        self.model = model
        self.isNew = isNew
        self.done = done
        _thing = State(initialValue: thing)
        _choseInk = State(initialValue: !thing.print.text.isEmpty)
    }

    var body: some View {
        VStack(spacing: 0) {
            top
            HStack(spacing: 0) {
                ForEach(Page.allCases, id: \.self) { shown in
                    StageTab(title: shown.title, isOn: page == shown) { page = shown }
                        .frame(maxWidth: .infinity)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                switch page {
                case .shape: shapePage
                case .color: colorPage
                case .pattern: patternPage
                case .text: textPage
                case .photo: photoPage
                }
            }
            .padding(.top, 4)
            .frame(height: Self.pageHeight, alignment: .top)
        }
        .onAppear { model.wear(kit) }
        .onChange(of: thing) { _, _ in model.wear(kit) }
        .onChange(of: picked) { _, item in
            if let item {
                bring(item)
            }
        }
        .alert(tr("起个名字"), isPresented: $asksName) {
            TextField(tr("自己做的"), text: $typed)
            Button(tr("好")) { thing.name = String(tidy(typed).prefix(Self.longestName)) }
            Button(tr("取消"), role: .cancel) {}
        }
        .alert(tr("写几个字"), isPresented: $asksText) {
            TextField(tr("最多 12 个字"), text: $typed)
            Button(tr("好")) { write(typed) }
            Button(tr("取消"), role: .cancel) {}
        } message: {
            Text(tr("不想要字，就把它清空。"))
        }
        .alert(tr("这张照片打不开，换一张试试。"), isPresented: $isBadPhoto) {
            Button(tr("好"), role: .cancel) {}
        }
    }

    /// 五页都这么高，换页的时候不跳；加上顶上一行、一排标签（各 44）。
    private static let pageHeight: CGFloat = 200
    static let height: CGFloat = 44 + 44 + pageHeight

    /// 名字最多几个字。
    private static let longestName = 16

    // MARK: - 顶上一行

    private var top: some View {
        HStack(spacing: 0) {
            Button(tr("取消")) {
                // 手上换回原来那一套；挑了又没存的照片清掉
                model.wear(store.kit)
                store.cleanPhotos()
                done()
            }
            .buttonStyle(CornerButtonStyle())
            Spacer(minLength: 4)
            Button {
                typed = thing.name
                asksName = true
            } label: {
                HStack(spacing: 6) {
                    Text(thing.name.isEmpty ? tr("起个名字") : thing.name)
                        .font(Theme.serif(17))
                        .foregroundStyle(Ink.plain.opacity(thing.name.isEmpty ? 0.6 : 0.95))
                        .lineLimit(1)
                    Image(systemName: "pencil")
                        .font(.system(size: 12))
                        .foregroundStyle(Ink.amber)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Spacer(minLength: 4)
            // 挑中的照片还在路上（存在 iCloud 里的要等几秒）：先别存，不然存下来的那份没有照片
            Button(tr("存下来")) { keep() }
                .disabled(picked != nil)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Ink.amber.opacity(picked == nil ? 1 : 0.35))
                .buttonStyle(.plain)
                .frame(minWidth: 64, minHeight: 44)
        }
        .padding(.horizontal, -10)
    }

    // MARK: - 样子

    @ViewBuilder private var shapePage: some View {
        switch thing {
        case .cigarette(let made): cigaretteShape(made.shape)
        case .lighter(let made): lighterShape(made.shape)
        }
    }

    @ViewBuilder private func cigaretteShape(_ shape: CigaretteShape) -> some View {
        DragBar(tr("粗细"), value: Binding(get: { shape.radius }, set: { radius in
            changeCigarette {
                $0.radius = radius
                $0.feelLikeItsSize()
            }
        }), in: CigaretteShape.radii, step: 0.01)
        DragBar(tr("长短"), value: Binding(get: { shape.length }, set: { long in changeCigarette { $0.length = long } }),
                in: CigaretteShape.lengths, step: 0.1)
        HStack(spacing: 6) {
            RowTitle(tr("滤嘴"))
            ChoiceChip(title: tr("软木"), isOn: shape.filter == .cork) { fit(.cork) }
            ChoiceChip(title: tr("纸的"), isOn: shape.filter == .paper) { fit(.paper) }
            ChoiceChip(title: tr("茄衣，没有滤嘴"), isOn: shape.filter == .leaf) { fit(.leaf) }
        }
        .frame(height: 40)
        if !shape.isLeaf {
            Toggle(tr("爆珠"), isOn: Binding(get: { shape.hasCapsule }, set: { on in changeCigarette { $0.hasCapsule = on } }))
                .toggleStyle(StageToggleStyle())
        }
    }

    @ViewBuilder private func lighterShape(_ shape: LighterShape) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
            ForEach(LighterStuff.allCases, id: \.self) { stuff in
                ChoiceChip(title: stuff.title, isOn: stuff == shape.stuff) { become(stuff) }
            }
        }
        .padding(.top, 4)
        if shape.stuff == .plain {
            HStack(spacing: 6) {
                RowTitle(tr("表面"))
                ForEach(Finish.allCases, id: \.self) { finish in
                    ChoiceChip(title: finish.title, isOn: Finish(shape) == finish) {
                        changeLighter {
                            $0.metal = finish.metal
                            $0.matte = finish.matte
                        }
                    }
                }
            }
            .frame(height: 40)
        }
    }

    /// 光面的那一种，表面是什么：亮的金属、磨砂的金属、漆。
    private enum Finish: CaseIterable {
        case shiny, matte, paint

        init(_ shape: LighterShape) {
            self = shape.metal < 0.5 ? .paint : shape.matte > 0.5 ? .matte : .shiny
        }

        var title: String {
            switch self {
            case .shiny: tr("亮面")
            case .matte: tr("磨砂")
            case .paint: tr("漆")
            }
        }

        var metal: Double {
            self == .paint ? 0.08 : 1
        }

        var matte: Double {
            self == .matte ? 1 : 0
        }
    }

    // MARK: - 颜色

    @ViewBuilder private var colorPage: some View {
        switch thing {
        case .cigarette(let made): cigaretteColors(made.shape)
        case .lighter(let made): lighterColors(made.shape)
        }
    }

    @ViewBuilder private func cigaretteColors(_ shape: CigaretteShape) -> some View {
        ColorRow(title: shape.isLeaf ? tr("茄衣") : tr("纸"), colors: shape.isLeaf ? Palette.leaves : Palette.all,
                 chosen: shape.paper) { color in
            changeCigarette { $0.paper = color ?? $0.paper }
            matchInk()
        }
        if shape.filter == .paper {
            ColorRow(title: tr("滤嘴"), colors: Palette.all, chosen: shape.filterColor) { color in
                changeCigarette { $0.filterColor = color ?? $0.filterColor }
            }
        }
        if shape.isLeaf {
            ColorRow(title: tr("纸圈"), colors: Palette.all, chosen: shape.band, allowsNone: true) { color in
                changeCigarette { $0.band = color }
            }
        } else {
            ColorRow(title: tr("接缝"), colors: Palette.metals, chosen: shape.trim, allowsNone: true) { color in
                changeCigarette { $0.trim = color }
            }
        }
    }

    /// 料子有几样颜色就摆几排；光面的只有一样。
    @ViewBuilder private func lighterColors(_ shape: LighterShape) -> some View {
        ColorRow(title: tr("主色"), colors: Palette.all, chosen: shape.base) { color in
            changeLighter { $0.base = color ?? $0.base }
            matchInk()
        }
        if shape.stuff.colors > 1 {
            ColorRow(title: tr("配色"), colors: Palette.all, chosen: shape.second) { color in
                changeLighter { $0.second = color ?? $0.second }
            }
        }
        if shape.stuff.colors > 2 {
            ColorRow(title: tr("点缀"), colors: Palette.all, chosen: shape.third) { color in
                changeLighter { $0.third = color ?? $0.third }
            }
        }
    }

    // MARK: - 花纹、字、照片

    @ViewBuilder private var patternPage: some View {
        let print = thing.print
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
            ForEach(motifs, id: \.self) { motif in
                ChoiceChip(title: motif.title, isOn: print.motif == motif) { thing.print.motif = motif }
            }
        }
        .padding(.bottom, 4)
        if print.motif != .plain {
            ColorRow(title: tr("颜色"), colors: Palette.metals + Palette.all, chosen: print.color) { color in
                thing.print.color = color ?? thing.print.color
            }
            foil
        }
    }

    /// 能印的几种花纹。渐变是整个底色在变，只有光面的打火机才看得见。
    private var motifs: [Motif] {
        if case .lighter(let made) = thing, made.shape.stuff != .plain {
            return Motif.allCases.filter { $0 != .fade }
        }
        return Motif.allCases
    }

    @ViewBuilder private var textPage: some View {
        let print = thing.print
        Button {
            typed = print.text
            asksText = true
        } label: {
            HStack(spacing: 10) {
                Text(print.text.isEmpty ? tr("写几个字") : print.text)
                    .font(Theme.serif(17))
                    .foregroundStyle(Ink.plain.opacity(print.text.isEmpty ? 0.6 : 0.95))
                    .lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "pencil")
                    .font(.system(size: 14))
                    .foregroundStyle(Ink.amber)
            }
            .padding(.horizontal, 16)
            .frame(height: 46)
            .background(Color.white.opacity(0.08), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .padding(.bottom, 4)
        if !print.text.isEmpty {
            ColorRow(title: tr("颜色"), colors: Palette.inks + Palette.all, chosen: print.ink) { color in
                thing.print.ink = color ?? thing.print.ink
                choseInk = true
            }
            foil
        } else {
            Text(isCigarette ? tr("印在滤嘴和烟草相接的那一圈，横着排，像真的烟上印牌子的地方。") : tr("印在机身的正面。"))
                .font(.system(size: 13))
                .foregroundStyle(Ink.soft.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
    }

    private var isCigarette: Bool {
        if case .cigarette = thing { return true }
        return false
    }

    /// 花纹和字是不是烫上去的金属。
    private var foil: some View {
        Toggle(tr("烫金，会反光"), isOn: Binding(get: { thing.print.isFoil }, set: { on in thing.print.isFoil = on }))
            .toggleStyle(StageToggleStyle())
    }

    @ViewBuilder private var photoPage: some View {
        let hasPhoto = thing.print.photo != nil, isFetching = picked != nil
        HStack(spacing: 10) {
            PhotosPicker(selection: $picked, matching: .images) {
                Text(hasPhoto ? tr("换一张") : tr("挑一张照片"))
                    .opacity(isFetching ? 0 : 1)
                    .overlay {
                        if isFetching {
                            ProgressView()
                                .tint(Ink.plain)
                        }
                    }
            }
            .buttonStyle(StageButtonStyle(height: 40))
            .disabled(isFetching)
            if isFetching {
                // 存在 iCloud 里、又没有网的，可能一直下不来：能不等
                Button(tr("取消")) { picked = nil }
                    .buttonStyle(StageButtonStyle(kind: .quiet, height: 40))
            } else if hasPhoto {
                Button(tr("不要照片")) { thing.print.photo = nil }
                    .buttonStyle(StageButtonStyle(kind: .quiet, height: 40))
            }
        }
        if hasPhoto {
            DragBar(tr("大小"), value: $thing.print.zoom, in: 1...4, step: 0.05)
            DragBar(tr("左右"), value: $thing.print.cx, in: 0...1, step: 0.02)
            DragBar(tr("上下"), value: $thing.print.cy, in: 0...1, step: 0.02)
        } else {
            Text(tr("印在外皮上，盖住花纹。照片只存在这台手机上，不上传。"))
                .font(.system(size: 13))
                .foregroundStyle(Ink.soft.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
    }

    // MARK: - 改

    /// 手上这一套，换上正在做的这一样。
    private var kit: Kit {
        var kit = store.kit
        switch thing {
        case .cigarette(let made): kit.cigarette = made.shape
        case .lighter(let made):
            // 手上是火柴的，做打火机的时候举着的是正在做的这一个
            kit.lighter = made.shape
            kit.isMatch = false
        }
        return kit
    }

    private func changeCigarette(_ edit: (inout CigaretteShape) -> Void) {
        guard case .cigarette(var made) = thing else { return }
        edit(&made.shape)
        thing = .cigarette(made)
    }

    private func changeLighter(_ edit: (inout LighterShape) -> Void) {
        guard case .lighter(var made) = thing else { return }
        edit(&made.shape)
        thing = .lighter(made)
    }

    /// 换一种滤嘴。茄衣卷的整根是烟叶的颜色，套一圈纸；换回来的时候纸还是白的。
    private func fit(_ filter: CigaretteShape.Filter) {
        changeCigarette {
            guard $0.filter != filter else { return }
            let wasLeaf = $0.isLeaf
            $0.filter = filter
            if filter == .leaf {
                $0.paper = Palette.leaves[0]
                $0.band = 0xA3221E
                $0.trim = nil
                $0.hasCapsule = false
                $0.isPerforated = false
                $0.isRolled = false
            } else {
                $0.band = nil
                if wasLeaf {
                    $0.paper = 0xF0EDE4
                }
                $0.isPerforated = filter == .cork
                $0.filterColor = filter == .cork ? 0xC59B65 : 0xF6F3EC
            }
        }
        matchInk()
    }

    /// 换一种料子：颜色用这种料子平常的，印的东西留着。
    private func become(_ stuff: LighterStuff) {
        changeLighter {
            guard $0.stuff != stuff else { return }
            var usual = LighterSkin.allCases.map(\.shape).first { $0.stuff == stuff } ?? LighterShape()
            usual.print = $0.print
            if stuff != .plain, usual.print.motif == .fade {
                usual.print.motif = .plain
            }
            $0 = usual
        }
        matchInk()
    }

    private func write(_ text: String) {
        thing.print.text = String(tidy(text).prefix(Print.longest))
        matchInk()
    }

    private func tidy(_ text: String) -> String {
        text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
    }

    /// 印的字跟底色拉开：深底上是浅字，浅底上是深字。自己挑过颜色的不动。
    private func matchInk() {
        guard !choseInk else { return }
        let c = K.linear(thing.base), bright: Double = 0.2126 * c.x + 0.7152 * c.y + 0.0722 * c.z
        thing.print.ink = bright > 0.24 ? Palette.inks[0] : Palette.inks[1]
    }

    /// 挑中的那一张：缩小了存一份，印上去。
    private func bring(_ item: PhotosPickerItem) {
        Task {
            let data = try? await item.loadTransferable(type: Data.self)
            let name = await Task.detached(priority: .userInitiated) { data.flatMap { Photos.save($0) } }.value
            // 等的时候说不要了：这一张就算了
            guard picked == item else { return }
            picked = nil
            guard let name else {
                isBadPhoto = true
                return
            }
            thing.print.photo = name
            thing.print.zoom = 1
            thing.print.cx = 0.5
            thing.print.cy = 0.5
        }
    }

    private func keep() {
        switch thing {
        case .cigarette(let made): store.keep(made)
        case .lighter(let made): store.keep(made)
        }
        Haptics.select()
        done()
    }
}

/// 自己做的时候摆出来的几种颜色；别的颜色自己调。
enum Palette {
    static let all: [UInt32] = [
        0xF0EDE4, 0xE4D8BF, 0xB9BBBE, 0x55585F, 0x16171A, 0xB3261F, 0x6E1B2B, 0xE8833A, 0xF2C94C, 0xF2B8C6,
        0x9CCFB4, 0x3EBF8E, 0x1F4D3A, 0x8EC5F0, 0x3E6FD9, 0x1D2A4C, 0xC9B6E4, 0x7C5CC4, 0xD9AE56, 0x5B3C1E,
    ]
    /// 金、银、玫瑰金、铜、枪灰。
    static let metals: [UInt32] = [0xD9B45F, 0xD6D5D0, 0xDDA58E, 0x9C6B3C, 0x4A4D54]
    /// 烟叶的几种颜色。
    static let leaves: [UInt32] = [0x6B4426, 0x4B2F1C, 0x8A5C34, 0x2E1D12, 0xA47A48]
    /// 字的两种：深的、浅的。
    static let inks: [UInt32] = [0x2A2A2E, 0xF4EFE4]
}

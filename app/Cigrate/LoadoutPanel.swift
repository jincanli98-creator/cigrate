import CoreText
import SwiftUI
import UIKit

/// 「换一款」。照 prototype/loadout 的效果图排的（2026-12-30 用户看了说「就按这个改」）：**改样子先改那里，给他看过再动这边**。
/// 上半截就是真的画面，挑什么举什么：挑烟，烟举到眼前；挑打火机，打火机举着、打着火；挑在哪抽，手里的都放下去，只看窗外
/// （往下看一点，海、远处的灯才不让面板挡住：Outside.glance；暗处没有窗外，举一根点着的）。
/// 手指拨着转，点一下打着，再点一下灭。画面上只有一个大名字、一句短话，挑的东西全是真的样子：
/// - 烟：一根一根立在架子上，长短粗细一眼比得出来，选中的提起来一点、脚下一片金光。底下是烟雾的颜色、要不要爆珠。
/// - 打火机：上面一排火的颜色和三种大小；底下一格一个，往下滚。火柴也在里头，排在头一个。
/// - 在哪抽：一张一张真的窗外，高铁、飞机的几个位子直接就是几张图。
/// 烟和打火机的头一格都是「自己做」（OwnEditor）。选了马上换，下次打开还是这一套。
/// 尺寸都照效果图写（390 宽、844 高），乘上 unit 就是这台手机上的大小。
struct LoadoutPanel: View {
    @Environment(Store.self) private var store
    @Environment(Shop.self) private var shop
    let model: CloseModel
    let screen: Screen
    @State private var page = Page.initial
    /// 打开面板的时候手上的那一套：挑了没买的又不买，要钱的那几样换回它上面的。
    @State private var before: Loadout?
    /// 购买「全套」那一层开着。云端截图的时候可以用启动参数「-fullSetOffer YES」一打开就开着。
    @State private var isBuying = LoadoutPanel.opensOffer
    /// 那一层是点右下角的勾出来的：买了、不买，接着都是收起面板。
    @State private var isLeaving = false
    @State private var showsPrivacy = false
    /// 挑过烟雾的颜色：举着的那根冒着烟。
    @State private var isSmoking = false
    /// 正在做的那一样；没在做是 nil。
    @State private var making: OwnThing?
    @State private var isNew = false
    /// 要删的那一样：先问一句。
    @State private var dropping: OwnThing?

    /// 云端截图的时候可以用启动参数「-loadoutPage lighter」直接打开某一页。
    enum Page: String, CaseIterable {
        case cigarette, lighter, place

        static var initial: Page {
            Page(rawValue: UserDefaults.standard.string(forKey: "loadoutPage") ?? "") ?? .cigarette
        }

        var title: String {
            switch self {
            case .cigarette: tr("烟")
            case .lighter: tr("打火机")
            case .place: tr("在哪抽")
            }
        }
    }

    private static var opensOffer: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "fullSetOffer")
        #else
        return false
        #endif
    }

    /// 底下那块的夜色：画面往下慢慢暗成它。
    static let night = Color(hex: 0x080C19)

    var body: some View {
        ZStack(alignment: .bottom) {
            if let making {
                editor(making)
            } else {
                chooser
            }
        }
        .frame(width: screen.size.width, height: screen.size.height, alignment: .bottom)
        .onChange(of: stand, initial: true) { _, new in
            model.raise(new)
        }
        .onAppear {
            before = store.loadout
            if !pages.contains(page) {
                page = .cigarette
            }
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
        .sheet(isPresented: $showsPrivacy) {
            NavigationStack {
                PrivacyView()
            }
        }
    }

    // MARK: - 多大、举着什么

    /// 效果图放到这台手机上要放大几倍：宽和高哪个紧照哪个。
    private var unit: CGFloat {
        min(screen.size.width / 390, screen.size.height / 844)
    }

    /// 横着排的照宽来：又矮又宽的手机，两边不空着。
    private var wide: CGFloat {
        screen.size.width / 390
    }

    /// 字和底下那一条不跟着缩得太小。
    private var letter: CGFloat {
        max(unit, 0.9)
    }

    /// 挑东西的那一块从哪开始（离屏幕底边多高）。
    private var pageHeight: CGFloat {
        446 * unit
    }

    /// 底下那一条离屏幕底边多高：没有横条的手机低一点。
    private var foot: CGFloat {
        screen.bottom > 0 ? 26 * unit : 14
    }

    /// 上半截空着多高（画面的单位）：举着的东西摆在那正中，底下留一截给名字。
    private var room: Double {
        K.height * Double(1 - pageHeight / max(screen.size.height, 1)) - 48
    }

    /// 这一页举着什么看。
    private var stand: CloseScene.Stand {
        switch making {
        case .cigarette: return CloseScene.Stand(item: .cigarette, room: editorRoom)
        case .lighter: return CloseScene.Stand(item: .lighter, room: editorRoom)
        case nil: break
        }
        switch page {
        case .cigarette: return CloseScene.Stand(item: .cigarette, isBurning: isSmoking, room: room)
        case .lighter: return CloseScene.Stand(item: .lighter, isBurning: true, room: room)
        case .place:
            // 暗处没有窗外可看，只剩手里这一点光：举一根点着的
            let isDark = store.loadout.backdrop == .dark
            return CloseScene.Stand(item: isDark ? .cigarette : .nothing, isBurning: isDark, room: room)
        }
    }

    /// 挑了火的颜色、大小：打火机合着的话，重新打着给人看。
    private func relight() {
        model.raise(CloseScene.Stand(item: .lighter, isBurning: true, room: room))
    }

    /// 右下角的勾。挑着没买的（FullSet）：先出购买那一层，买了才带得走。
    private func close() {
        if isLocked, store.loadout.needsFullSet {
            isLeaving = true
            isBuying = true
            return
        }
        leave()
    }

    private func leave() {
        model.raise(nil)
        model.isPicking = false
    }

    // MARK: - 全套

    /// 没买全套：要钱的款式角上有锁，能拿起来看，带不走。
    private var isLocked: Bool {
        !shop.hasFullSet
    }

    /// 这一页挑着的是不是要钱的：是的话名字右边多一颗「解锁全套」。
    private var picksPaid: Bool {
        let loadout = store.loadout
        switch page {
        case .cigarette: return myCigarette != nil || !loadout.kind.isFree || !loadout.smokeTint.isFree
        case .lighter: return myLighter != nil || !loadout.skin.isFree || !loadout.flameTint.isFree
        case .place: return !loadout.backdrop.isFree(seat: loadout.seat(at: loadout.backdrop))
        }
    }

    /// 点了「解锁全套」、点了带锁的「自己做」：出购买那一层，关了还留在面板上。
    private func offer() {
        Haptics.select()
        isLeaving = false
        isBuying = true
    }

    /// 买成了（或者恢复出来了）：锁都没了；是点勾出来的就接着收起面板。
    private func bought() {
        isBuying = false
        if isLeaving {
            isLeaving = false
            leave()
        }
    }

    /// 那一层右上角的叉。是点勾出来的：要钱的那几样换回原来手上的，收起面板；不是的话只关掉这一层，接着看。
    private func decline() {
        isBuying = false
        guard isLeaving else { return }
        isLeaving = false
        store.setLoadout(store.loadout.withoutFullSet(backTo: before ?? FullSet.plain))
        leave()
    }

    /// 购买那一层：画在同一页上，上面还举着刚挑的那一样（版式在 prototype/paid）。
    private var buying: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                FullSetOffer(showPrivacy: { showsPrivacy = true }, done: bought) {
                    samples
                }
                .padding(.horizontal, 22 * wide)
                .padding(.top, 16)
                .padding(.bottom, max(screen.bottom, 14) + 12)
                .background { ground }
            }
            Button(action: decline) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(PageLook.ink)
                    .frame(width: 36, height: 36)
                    .background(Color(hex: 0x141828).opacity(0.5), in: Circle())
                    .overlay { Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 1) }
                    .padding(8)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("先不了"))
            .padding(.top, screen.top + 6)
            .padding(.trailing, 10 * wide)
        }
    }

    /// 购买那一层里摆的一排：全套里的几个打火机、几根烟、几处窗外，都是真的样子（小样跟格子里的是同一张，不另画）。
    private var samples: some View {
        let loadout = store.loadout
        return HStack(alignment: .bottom, spacing: 0) {
            HStack(alignment: .bottom, spacing: -9) {
                ForEach([LighterSkin.spectrum, .moss, .resin, .lava, .brass], id: \.rawValue) { skin in
                    Thumb(model: model, key: skin.rawValue, item: .lighter(skin.shape), width: 42)
                }
            }
            Spacer(minLength: 4)
            HStack(alignment: .bottom, spacing: -2) {
                ForEach([CigaretteKind.superslim, .black, .rolled, .cigar], id: \.rawValue) { kind in
                    let hasCapsule = loadout.capsule && kind.allowsCapsule
                    Thumb(model: model, key: kind.rawValue + (hasCapsule ? "+" : ""), item: .cigarette(shape(kind, hasCapsule)),
                          width: 13)
                }
            }
            Spacer(minLength: 4)
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(["place-rain", "place-sea", "place-plane-front"], id: \.self) { name in
                    let edge = RoundedRectangle(cornerRadius: 10, style: .continuous)
                    Color.clear
                        .frame(width: 40, height: 62)
                        .overlay {
                            Image(name)
                                .resizable()
                                .scaledToFill()
                        }
                        .clipShape(edge)
                        .overlay { edge.strokeBorder(Color.white.opacity(0.12), lineWidth: 1) }
                }
            }
        }
        .frame(height: 84, alignment: .bottom)
        .accessibilityHidden(true)
    }

    /// 没买的那一样角上的小锁；买了、本来就不花钱的没有。
    @ViewBuilder private func lock(_ isPaid: Bool, _ size: CGFloat = 19) -> some View {
        if isPaid, isLocked {
            LockBadge(size: size * unit)
        }
    }

    /// 旁白念的：没买的多一句「在全套里」。
    private func spoken(_ title: String, _ isPaid: Bool) -> String {
        isPaid && isLocked ? title + ", " + tr("在全套里") : title
    }

    /// 在路上的时候窗外就是车窗、舷窗，到站了才换回选的地方：没有「在哪抽」那一页。
    private var pages: [Page] {
        store.journal.activeTrip == nil ? Page.allCases : [.cigarette, .lighter]
    }

    // MARK: - 架子

    private var chooser: some View {
        ZStack(alignment: .bottom) {
            if page == .place {
                blink
            }
            shade
            if isBuying {
                buying
                    .transition(.opacity)
            } else {
                VStack(spacing: 20 * unit) {
                    caption
                    ZStack(alignment: .top) {
                        ground
                        shownPage
                    }
                    .frame(height: pageHeight, alignment: .top)
                }
                .transition(.opacity)
                hush
                bar
            }
        }
        .animation(.easeOut(duration: 0.2), value: page)
        .animation(.easeOut(duration: 0.25), value: isBuying)
    }

    @ViewBuilder private var shownPage: some View {
        switch page {
        case .cigarette: cigarettePage
        case .lighter: lighterPage
        case .place: placePage
        }
    }

    /// 换了个地方，窗外整个换掉：先黑一下再亮起来。
    private var blink: some View {
        Self.night
            .keyframeAnimator(initialValue: 0.0, trigger: spot) { cover, dark in
                cover.opacity(dark)
            } keyframes: { _ in
                KeyframeTrack {
                    MoveKeyframe(0.9)
                    CubicKeyframe(0, duration: 0.55)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// 顶上稍微压暗一点；从名字那儿往下，画面慢慢暗成夜色。
    private var shade: some View {
        let top = Color(hex: 0x060912), night = Self.night
        return LinearGradient(stops: [
            .init(color: top.opacity(0.42), location: 0),
            .init(color: top.opacity(0), location: 0.12),
            .init(color: night.opacity(0), location: 0.34),
            .init(color: night.opacity(0.62), location: 0.45),
            .init(color: night.opacity(0.87), location: 0.49),
            .init(color: night.opacity(0.99), location: 0.53),
            .init(color: night, location: 0.56),
        ], startPoint: .top, endPoint: .bottom)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// 挑东西的那一块底下垫着的一层：按在格子当中空着的地方，不会漏到底下的画面上去。
    private var ground: some View {
        Self.night.opacity(0.01)
            .contentShape(Rectangle())
            .onTapGesture {}
            .accessibilityHidden(true)
    }

    /// 滚到底下那一条后面的东西淡下去。
    private var hush: some View {
        let night = Self.night
        return LinearGradient(stops: [
            .init(color: night.opacity(0), location: 0),
            .init(color: night.opacity(0.86), location: 0.52),
            .init(color: night, location: 1),
        ], startPoint: .top, endPoint: .bottom)
            .frame(height: (page == .place ? 100 : 132) * unit)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// 最底下：跟系统的底栏一个样子，当中三页，右边一个金色的勾。
    private var bar: some View {
        HStack(spacing: 10 * letter) {
            HStack(spacing: 0) {
                ForEach(pages, id: \.self) { tab($0) }
            }
            .padding(6 * letter)
            .background { glass }
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isTabBar)
            Button { close() } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 21 * letter, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x22150A))
                    .frame(width: 58 * letter, height: 58 * letter)
                    .background(LinearGradient(colors: [Color(hex: 0xFFD08A), Color(hex: 0xE9A24B)],
                                               startPoint: .top, endPoint: .bottom), in: Circle())
                    .shadow(color: Color(hex: 0xE9A24B).opacity(0.35), radius: 14, y: 10)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("好"))
        }
        .padding(.bottom, foot)
    }

    private func tab(_ shown: Page) -> some View {
        let isOn = page == shown
        return Button {
            page = shown
            isSmoking = false
            Haptics.select()
        } label: {
            Text(shown.title)
                .font(.system(size: 15 * letter, weight: isOn ? .semibold : .regular))
                .tracking(Ink.tracking(15 * letter, 0.08))
                .foregroundStyle(isOn ? PageLook.glow : PageLook.ink.opacity(0.7))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 4)
                .frame(width: 80 * letter, height: 46 * letter)
                .background(Color.white.opacity(isOn ? 0.12 : 0), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var glass: some View {
        Capsule()
            .fill(.ultraThinMaterial)
            .overlay {
                // 系统的材质自己带一层灰，这里比效果图上写的再蓝一点，合起来才是那个颜色
                Capsule().fill(LinearGradient(colors: [Color(hex: 0x313A6C).opacity(0.52), Color(hex: 0x10162F).opacity(0.7)],
                                              startPoint: .top, endPoint: .bottom))
            }
            .overlay { Capsule().strokeBorder(Color.white.opacity(0.13), lineWidth: 1) }
            .shadow(color: .black.opacity(0.45), radius: 17, y: 14)
    }

    // MARK: - 名字

    /// 写在画面上的一个大名字、一句短话。字不挡手指：按在上面，照样拨得动举着的那样。
    /// 选中的是自己做的，右边能改、能删。
    private var caption: some View {
        let words = self.words, title = laidOut(words.name)
        return HStack(alignment: .bottom, spacing: 8) {
            VStack(alignment: .leading, spacing: 7 * unit) {
                Text(title.text)
                    .font(TitleFont.font(for: words.name, size: 32 * letter))
                    .tracking(Ink.tracking(32 * letter, 0.06))
                    .foregroundStyle(PageLook.ink)
                    .shadow(color: .black.opacity(0.6), radius: 9, y: 2)
                    // 自己起的名字最长 16 个字，缩到一半两行正好放得下
                    .minimumScaleFactor(0.5)
                    .lineLimit(title.lines)
                    .frame(maxWidth: page == .lighter ? 140 * wide : nil, alignment: .leading)
                    .accessibilityLabel(words.name)
                    .accessibilityAddTraits(.isHeader)
                Text(words.line)
                    .font(.system(size: 13 * letter))
                    .tracking(Ink.tracking(13 * letter, 0.04))
                    .foregroundStyle(PageLook.ink.opacity(0.74))
                    .shadow(color: .black.opacity(0.7), radius: 5, y: 1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .contentTransition(.opacity)
            .animation(.easeOut(duration: 0.2), value: words.name + words.line)
            .allowsHitTesting(false)
            Spacer(minLength: 0)
            if isLocked, picksPaid {
                // 挑着没买的：拿着看可以，要带走先解锁
                Button(action: offer) {
                    HStack(spacing: 7) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 11 * letter, weight: .semibold))
                        Text(tr("解锁全套"))
                            .font(.system(size: 14 * letter, weight: .semibold))
                            .tracking(Ink.tracking(14 * letter, 0.08))
                            .lineLimit(1)
                    }
                    .foregroundStyle(FullSetLook.dark)
                    .padding(.leading, 12 * letter)
                    .padding(.trailing, 15 * letter)
                    .frame(height: 38 * letter)
                    .background(FullSetLook.goldFill, in: Capsule())
                    .shadow(color: Color(hex: 0xE9A24B).opacity(0.32), radius: 11, y: 8)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .padding(.bottom, 3)
            } else if let mine {
                HStack(spacing: 8) {
                    Button(tr("改一改")) {
                        isNew = false
                        making = mine
                    }
                    .buttonStyle(CaptionButtonStyle())
                    Button { dropping = mine } label: { Image(systemName: "trash") }
                        .buttonStyle(CaptionButtonStyle(isRound: true))
                        .accessibilityLabel(tr("删掉"))
                }
                // 跟那句短话排在一条线上，不压着机身
                .offset(y: 14)
            }
        }
        .padding(.leading, 22 * wide)
        .padding(.trailing, 18 * wide)
    }

    /// 大名字怎么排。打火机那一页右边就是机身，名字只有它左边那一块地方：长的折成两行，再放不下整个缩小一点。
    /// 英文先照词断好：不然一个长的词会从当中折断。
    private func laidOut(_ name: String) -> (text: String, lines: Int) {
        guard page == .lighter else { return (name, 1) }
        let parts = name.split(separator: " ")
        guard name.allSatisfy(\.isASCII), parts.count < 3 else { return (name, 2) }
        return (parts.joined(separator: "\n"), max(1, parts.count))
    }

    private var words: (name: String, line: String) {
        switch page {
        case .cigarette:
            guard let made = myCigarette else { return (store.loadout.kind.title, store.loadout.kind.line) }
            return (name(made.name), made.name.isEmpty ? tr("手指拨着，转着看") : tr("自己做的"))
        case .lighter:
            return (myLighter.map { name($0.name) } ?? store.loadout.skin.title, lighterLine)
        case .place:
            return (spot.title, spot.line)
        }
    }

    /// 打火机是合上、打着，火柴是甩灭、划着。
    private var lighterLine: String {
        if store.kit.isMatch {
            return model.isShownBurning ? tr("点一下甩灭，手指拨着转") : tr("点一下划着，手指拨着转")
        }
        return model.isShownBurning ? tr("点一下合上，手指拨着转") : tr("点一下打着，手指拨着转")
    }

    private var myCigarette: OwnCigarette? {
        store.own.cigarettes.first { $0.id == store.loadout.ownCigarette }
    }

    private var myLighter: OwnLighter? {
        store.own.lighters.first { $0.id == store.loadout.ownLighter }
    }

    /// 这一页选中的是自己做的哪一样；现成的是 nil。
    private var mine: OwnThing? {
        switch page {
        case .cigarette: myCigarette.map { OwnThing.cigarette($0) }
        case .lighter: myLighter.map { OwnThing.lighter($0) }
        case .place: nil
        }
    }

    // MARK: - 烟

    private var cigarettePage: some View {
        ZStack(alignment: .top) {
            shelf
                .padding(.top, 2 * unit)
            boardLine
                .padding(.top, 244 * unit)
            HStack(spacing: 0) {
                HStack(spacing: wide) {
                    ForEach(SmokeTint.allCases, id: \.self) { puff($0) }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(tr("烟雾"))
                Spacer(minLength: 0)
                if myCigarette == nil, store.loadout.kind.allowsCapsule {
                    bead
                }
            }
            .frame(height: 50 * unit)
            .padding(.leading, 14 * wide)
            .padding(.trailing, 18 * wide)
            .padding(.top, 292 * unit)
        }
    }

    /// 一根一根立着。没有自己做的，九格正好铺满；多了就横着滑，选中的滑到中间。
    private var shelf: some View {
        let made = store.own.cigarettes, mine = myCigarette, loadout = store.loadout
        let slot: CGFloat = (screen.size.width - 28 * wide) / 9
        let selected = mine?.id.uuidString ?? loadout.kind.rawValue
        return ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    if made.count < OwnThings.limit {
                        cigaretteMaker(slot)
                    }
                    ForEach(made) { one in
                        let id = one.id.uuidString
                        stick(id, name(one.name), picture: id, one.shape, isOn: id == selected, isPaid: true, slot: slot) {
                            $0.ownCigarette = one.id
                        }
                    }
                    ForEach(CigaretteKind.allCases, id: \.rawValue) { kind in
                        let hasCapsule = loadout.capsule && kind.allowsCapsule
                        stick(kind.rawValue, kind.title, picture: kind.rawValue + (hasCapsule ? "+" : ""),
                              shape(kind, hasCapsule), isOn: kind.rawValue == selected, isPaid: !kind.isFree, slot: slot) {
                            $0.ownCigarette = nil
                            $0.kind = kind
                        }
                    }
                }
                .padding(.horizontal, 14 * wide)
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .onAppear {
                // 头九格一打开就看得见，不用动（「自己做」也露着）；排在后头的滑到中间来
                if order(of: selected, own: made.map(\.id), ready: CigaretteKind.allCases.map(\.rawValue)) > 8 {
                    reader.scrollTo(selected, anchor: .center)
                }
            }
            .onChange(of: selected) { _, now in
                withAnimation(.easeOut(duration: 0.25)) {
                    reader.scrollTo(now, anchor: .center)
                }
            }
        }
        .frame(height: 256 * unit)
    }

    /// 排在第几格（从 0 数）：头一格是「自己做」（做满了就没有），再是自己做的，再是现成的。
    private func order(of id: String, own: [UUID], ready: [String]) -> Int {
        let all = (own.count < OwnThings.limit ? [""] : []) + own.map(\.uuidString) + ready
        return all.firstIndex(of: id) ?? 0
    }

    /// 爆珠画在滤嘴上：开着、关着是两张小样。
    private func shape(_ kind: CigaretteKind, _ hasCapsule: Bool) -> CigaretteShape {
        var shape = kind.shape
        shape.hasCapsule = hasCapsule
        return shape
    }

    private func stick(_ id: String, _ title: String, picture: String, _ shape: CigaretteShape, isOn: Bool, isPaid: Bool,
                       slot: CGFloat, change: @escaping (inout Loadout) -> Void) -> some View {
        Button {
            isSmoking = false
            choose(change)
        } label: {
            Thumb(model: model, key: picture, item: .cigarette(shape), width: 38 * unit, reflects: !isOn)
                .shadow(color: Color(hex: 0xFFC470).opacity(isOn ? 0.55 : 0), radius: 6 * unit)
                .padding(.bottom, (isOn ? 32 : 14) * unit)
                .frame(width: slot, height: 256 * unit)
                .background(alignment: .bottom) {
                    if isOn {
                        pool
                    }
                }
                .contentShape(Rectangle())
                .animation(.easeOut(duration: 0.25), value: isOn)
        }
        .buttonStyle(.plain)
        // 锁在架子的边底下，一排齐
        .overlay(alignment: .bottom) {
            lock(isPaid)
                .offset(y: 21 * unit)
                .allowsHitTesting(false)
        }
        .id(id)
        .accessibilityLabel(spoken(title, isPaid))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// 选中的那根脚下的一片金光。
    private var pool: some View {
        EllipticalGradient(stops: [
            .init(color: Color(hex: 0xFFD28C).opacity(0.95), location: 0),
            .init(color: Color(hex: 0xF3AA5A).opacity(0.38), location: 0.45),
            .init(color: Color(hex: 0xF3AA5A).opacity(0), location: 1),
        ], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
            .frame(width: 74 * unit, height: 20 * unit)
            .padding(.bottom, 4 * unit)
            .transition(.opacity)
    }

    /// 架子的边：一道细的金线，两头淡掉。
    private var boardLine: some View {
        let line = PageLook.glow
        return LinearGradient(stops: [
            .init(color: line.opacity(0), location: 0),
            .init(color: line.opacity(0.34), location: 0.2),
            .init(color: line.opacity(0.34), location: 0.8),
            .init(color: line.opacity(0), location: 1),
        ], startPoint: .leading, endPoint: .trailing)
            .frame(height: 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// 「自己做」的那一格：虚线画的一根，照着手上这一根接着改。
    private func cigaretteMaker(_ slot: CGFloat) -> some View {
        Button {
            if isLocked {
                offer()
            } else {
                start(.cigarette(OwnCigarette(shape: store.kit.cigarette, date: .now)))
            }
        } label: {
            Dashed(radius: 5 * unit, seam: 148 * unit)
                .overlay(alignment: .top) {
                    plus(15 * unit)
                        .padding(.top, 90 * unit)
                }
                .frame(width: 21 * unit, height: 214 * unit)
                .padding(.bottom, 14 * unit)
                .frame(width: slot, height: 256 * unit, alignment: .bottom)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) {
            lock(true)
                .offset(y: 21 * unit)
                .allowsHitTesting(false)
        }
        .accessibilityLabel(spoken(tr("自己做"), true))
    }

    /// 一小团烟，点了举着的那根就冒起这种颜色的烟。
    private func puff(_ tint: SmokeTint) -> some View {
        let isOn = store.loadout.smokeTint == tint
        return Button {
            choose { $0.smokeTint = tint }
            isSmoking = true
            model.raise(CloseScene.Stand(item: .cigarette, isBurning: true, room: room))
        } label: {
            Image("smoke-" + tint.rawValue)
                .resizable()
                .frame(width: 41 * unit, height: 41 * unit)
                .frame(width: 41 * wide, height: 50 * unit)
                .modifier(PickedRing(isOn: isOn, radius: 15 * unit))
                .overlay(alignment: .bottomTrailing) {
                    lock(!tint.isFree, 15)
                        .padding(1)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken(tint.title, !tint.isFree))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// 要不要爆珠：一颗薄荷色的珠子，不要的时候是空心的。
    private var bead: some View {
        let isOn = store.loadout.capsule
        let mint = Color(hex: 0x7EE0C0)
        return Button {
            choose { $0.capsule.toggle() }
        } label: {
            HStack(spacing: 8 * unit) {
                Bead(isOn: isOn, size: 20 * unit)
                Text(tr("爆珠"))
                    .font(.system(size: 14 * letter))
                    .tracking(Ink.tracking(14 * letter, 0.06))
                    .foregroundStyle(PageLook.ink.opacity(isOn ? 1 : 0.6))
                    .lineLimit(1)
            }
            .padding(.leading, 11 * unit)
            .padding(.trailing, 15 * unit)
            .frame(height: 46 * unit)
            .background(Color(hex: 0x6ECEB0).opacity(isOn ? 0.13 : 0.04), in: Capsule())
            .overlay { Capsule().strokeBorder(mint.opacity(isOn ? 0.55 : 0.22), lineWidth: 1.5) }
            .contentShape(Capsule())
            .animation(.easeOut(duration: 0.2), value: isOn)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(tr("爆珠"), isOn: Binding(get: { store.loadout.capsule }, set: { on in choose { $0.capsule = on } }))
                .toggleStyle(.switch)
        }
    }

    // MARK: - 打火机

    private var lighterPage: some View {
        ZStack(alignment: .top) {
            rack
                .padding(.top, 52 * unit)
            fires
                .padding(.top, 2 * unit)
        }
    }

    /// 一格一个，往下滚。
    private var rack: some View {
        let made = store.own.lighters, mine = myLighter, loadout = store.loadout
        let selected = mine?.id.uuidString ?? loadout.skin.rawValue
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8 * wide), count: 3)
        let night = Self.night
        return ScrollViewReader { reader in
            ScrollView {
                LazyVGrid(columns: columns, spacing: 10 * unit) {
                    if made.count < OwnThings.limit {
                        lighterMaker
                    }
                    ForEach(made) { one in
                        let id = one.id.uuidString
                        tile(id, name(one.name), .lighter(one.shape), isOn: id == selected, isPaid: true) {
                            $0.ownLighter = one.id
                        }
                    }
                    ForEach(LighterSkin.rack, id: \.rawValue) { skin in
                        tile(skin.rawValue, skin.title, skin == .match ? .match : .lighter(skin.shape),
                             isOn: skin.rawValue == selected, isPaid: !skin.isFree) {
                            $0.ownLighter = nil
                            $0.skin = skin
                        }
                    }
                }
                .padding(.top, 10 * unit)
                .padding(.horizontal, 14 * wide)
                .padding(.bottom, foot + 58 * letter + 18 * unit)
            }
            .scrollIndicators(.hidden)
            .onAppear {
                // 头两行一打开就看得见，不用动；排在后头的滚到中间来
                if order(of: selected, own: made.map(\.id), ready: LighterSkin.rack.map(\.rawValue)) >= 6 {
                    reader.scrollTo(selected, anchor: .center)
                }
            }
            .onChange(of: selected) { _, now in
                withAnimation(.easeOut(duration: 0.25)) {
                    reader.scrollTo(now, anchor: .center)
                }
            }
        }
        .overlay(alignment: .top) {
            // 往上滚的，到火苗那一排底下淡掉
            LinearGradient(colors: [night, night.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 10 * unit)
                .allowsHitTesting(false)
        }
    }

    private func tile(_ id: String, _ title: String, _ item: Thumbs.Item, isOn: Bool, isPaid: Bool,
                      change: @escaping (inout Loadout) -> Void) -> some View {
        let edge = RoundedRectangle(cornerRadius: 20 * unit, style: .continuous)
        return Button {
            choose(change)
        } label: {
            Thumb(model: model, key: id, item: item, width: 112 * unit)
                .frame(maxWidth: .infinity)
                .frame(height: 162 * unit)
                .background {
                    if isOn {
                        // 选中的：背后一团暖光、一圈金边
                        edge.fill(EllipticalGradient(colors: [Color(hex: 0xFFBE6E).opacity(0.24), Color(hex: 0xFFBE6E).opacity(0.05)],
                                                     center: UnitPoint(x: 0.5, y: 0.6), startRadiusFraction: 0,
                                                     endRadiusFraction: 0.72))
                            .overlay {
                                edge.strokeBorder(PageLook.gold, lineWidth: 1.6)
                                    .shadow(color: PageLook.gold.opacity(0.3), radius: 9)
                            }
                            .transition(.opacity)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    lock(isPaid)
                        .padding(10 * unit)
                }
                .contentShape(edge)
                .animation(.easeOut(duration: 0.2), value: isOn)
        }
        .buttonStyle(.plain)
        .id(id)
        .accessibilityLabel(spoken(title, isPaid))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// 「自己做」的那一格：虚线画的一个打火机，照着手上这一个接着改。
    private var lighterMaker: some View {
        Button {
            if isLocked {
                offer()
            } else {
                start(.lighter(OwnLighter(shape: store.kit.lighter, date: .now)))
            }
        } label: {
            Dashed(radius: 12 * unit, seam: 47 * unit)
                .overlay(alignment: .top) {
                    VStack(spacing: 10 * unit) {
                        plus(17 * unit)
                        Text(tr("自己做"))
                            .font(.system(size: 13 * letter))
                            .tracking(Ink.tracking(13 * letter, 0.08))
                            .foregroundStyle(PageLook.glow)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .padding(.horizontal, 6)
                    }
                    .padding(.top, 66 * unit)
                }
                .frame(width: 92 * unit, height: 134 * unit)
                .frame(maxWidth: .infinity)
                .frame(height: 162 * unit)
                .overlay(alignment: .topTrailing) {
                    lock(true)
                        .padding(10 * unit)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken(tr("自己做"), true))
    }

    /// 火：六种颜色、三种大小。形状是真打着了截下来的。
    private var fires: some View {
        let loadout = store.loadout
        return HStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(FlameTint.allCases, id: \.self) { tint in
                    fire(tint, tall: 45, slot: 38, title: tint.title, isOn: loadout.flameTint == tint, isPaid: !tint.isFree) {
                        $0.flameTint = tint
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(tr("火苗"))
            Spacer(minLength: 0)
            Rectangle()
                .fill(Color.white.opacity(0.14))
                .frame(width: 1, height: 26 * unit)
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                ForEach(Loadout.flameSteps.indices, id: \.self) { step in
                    fire(loadout.flameTint, tall: Self.flameHeights[step], slot: 31, title: Self.flameNames[step],
                         isOn: loadout.flameStep == step) {
                        $0.flameSize = Loadout.flameSteps[step]
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(tr("大小"))
        }
        .frame(height: 50 * unit)
        .padding(.leading, 14 * wide)
        .padding(.trailing, 16 * wide)
    }

    /// 三种大小的火，图画多高、念什么。
    private static let flameHeights: [CGFloat] = [25, 35, 47]
    private static var flameNames: [String] {
        [tr("小火"), tr("中火"), tr("大火")]
    }

    private func fire(_ tint: FlameTint, tall: CGFloat, slot: CGFloat, title: String, isOn: Bool, isPaid: Bool = false,
                      change: @escaping (inout Loadout) -> Void) -> some View {
        Button {
            choose(change)
            relight()
        } label: {
            Image("flame-" + tint.rawValue)
                .resizable()
                .scaledToFit()
                .frame(height: tall * unit)
                .padding(.bottom, 2 * unit)
                .frame(width: slot * wide, height: 50 * unit, alignment: .bottom)
                .modifier(PickedRing(isOn: isOn, radius: 15 * unit))
                .overlay(alignment: .bottomTrailing) {
                    lock(isPaid, 15)
                        .padding(1)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken(title, isPaid))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    // MARK: - 在哪抽

    private var placePage: some View {
        VStack(spacing: 8 * unit) {
            ForEach(Spot.rows, id: \.self) { row in
                HStack(spacing: 8 * wide) {
                    ForEach(row, id: \.self) { wall($0, tall: (row.count > 3 ? 116 : 103) * unit) }
                }
            }
        }
        .padding(.horizontal, 14 * wide)
    }

    private func wall(_ shown: Spot, tall: CGFloat) -> some View {
        let isOn = shown == spot, isPaid = !shown.place.isFree(seat: shown.seat)
        let edge = RoundedRectangle(cornerRadius: 17 * unit, style: .continuous)
        let dark = Color(hex: 0x050810)
        return Button {
            choose {
                $0.backdrop = shown.place
                $0.sit(shown.seat, at: shown.place)
            }
        } label: {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: tall)
                .background {
                    Image(shown.picture)
                        .resizable()
                        .scaledToFill()
                }
                .overlay {
                    LinearGradient(stops: [.init(color: dark.opacity(0), location: 0.52), .init(color: dark.opacity(0.74), location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
                .overlay(alignment: .bottomLeading) {
                    Text(shown.title)
                        .font(.system(size: 13 * letter, weight: .medium))
                        .tracking(Ink.tracking(13 * letter, 0.05))
                        .foregroundStyle(isOn ? PageLook.glow : PageLook.ink)
                        .shadow(color: .black.opacity(0.8), radius: 3, y: 1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .padding(.horizontal, 10 * unit)
                        .padding(.bottom, 7 * unit)
                }
                .clipShape(edge)
                .overlay {
                    edge.strokeBorder(isOn ? PageLook.gold : Color.white.opacity(0.12), lineWidth: isOn ? 2.4 : 1)
                }
                .overlay(alignment: .topTrailing) {
                    lock(isPaid)
                        .padding(7 * unit)
                }
                .contentShape(edge)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken(shown.title, isPaid))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// 现在选着哪一张。
    private var spot: Spot {
        Spot(place: store.loadout.backdrop, seat: store.loadout.seat(at: store.loadout.backdrop))
    }

    /// 「在哪抽」里的一张：一个地方，高铁、飞机的一个位子算一张。
    private struct Spot: Hashable {
        let place: Backdrop
        let seat: Seat

        /// 只有一个角度的几处排一排，高铁、飞机各排一排。
        static let rows: [[Spot]] = {
            let alone = Backdrop.places.filter { $0.seats.count == 1 }.map { Spot(place: $0, seat: .window) }
            let rides = Backdrop.places.filter { $0.seats.count > 1 }
            return [alone] + rides.map { place in place.seats.map { Spot(place: place, seat: $0) } }
        }()

        /// 图在 Assets.xcassets/Loadout：「窗边」真画出来的，截一块。
        var picture: String {
            seat == .window ? "place-" + place.rawValue : "place-" + place.rawValue + "-" + seat.rawValue
        }

        var title: String {
            guard seat == .window else { return seat.title(in: place) }
            return switch place {
            case .train: tr("高铁")
            case .plane: tr("飞机")
            case .dark, .rooftop, .rain, .sea: place.title
            }
        }

        /// 一句短话：这儿看见的是什么。
        var line: String {
            switch (place, seat) {
            case (.rooftop, _): tr("江对岸，就是那座城")
            case (.rain, _): tr("同一扇窗，下着大雨")
            case (.sea, _): tr("浪一阵一阵地来")
            case (.dark, _): tr("只剩手里这一点光")
            case (.train, .front): tr("坐在司机后头，城越来越近")
            case (.train, .back): tr("往回看，灯越走越远")
            case (.train, _): tr("远远近近的灯，往后退")
            case (.plane, .front): tr("坐在机长后头，云迎面过来")
            case (.plane, .below): tr("一座一座的城，从脚底下过去")
            case (.plane, _): tr("舷窗外是云海")
            }
        }
    }

    // MARK: - 自己做

    /// 自己做的那一页（OwnEditor）：上半截举着正在做的那一样，底下还是半截面板，从画面里慢慢暗下去。
    private func editor(_ thing: OwnThing) -> some View {
        let night = Self.night
        let start: CGFloat = (Self.editorFade + 6) / editorHeight
        return OwnEditor(thing, isNew: isNew, model: model) { making = nil }
            .padding(.horizontal, 16)
            .padding(.top, Self.editorFade)
            .frame(height: editorHeight, alignment: .top)
            .frame(maxWidth: .infinity)
            .background {
                LinearGradient(stops: [.init(color: night.opacity(0), location: 0), .init(color: night.opacity(0.9), location: start),
                                       .init(color: night.opacity(0.97), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
    }

    private static let editorFade: CGFloat = 24

    private var editorHeight: CGFloat {
        Self.editorFade + OwnEditor.height + max(screen.bottom - 6, 12)
    }

    private var editorRoom: Double {
        K.height * Double((screen.size.height - editorHeight + 8) / max(screen.size.height, 1))
    }

    private func start(_ thing: OwnThing) {
        Haptics.select()
        isNew = true
        isSmoking = false
        making = thing
    }

    // MARK: - 小工具

    private func plus(_ size: CGFloat) -> some View {
        Image(systemName: "plus")
            .font(.system(size: size, weight: .light))
            .foregroundStyle(PageLook.glow)
    }

    private func name(_ given: String) -> String {
        given.isEmpty ? tr("自己做的") : given
    }

    private var isDropping: Binding<Bool> {
        Binding(get: { dropping != nil }, set: { shown in
            if !shown {
                dropping = nil
            }
        })
    }

    private func choose(_ change: (inout Loadout) -> Void) {
        var next = store.loadout
        change(&next)
        store.setLoadout(next)
        Haptics.select()
    }
}

// MARK: - 面板上的几样小东西

/// 没买的那一样角上的小金锁（收法见 AGENTS.md「收费」；哪些要钱在 core 的 FullSet）。
private struct LockBadge: View {
    let size: CGFloat

    var body: some View {
        Image(systemName: "lock.fill")
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundStyle(PageLook.glow)
            .frame(width: size, height: size)
            .background(Color(hex: 0x080C19).opacity(0.66), in: Circle())
            .overlay { Circle().strokeBorder(PageLook.gold.opacity(0.42), lineWidth: 1) }
            .accessibilityHidden(true)
    }
}

/// 「自己做」那一格的虚线框，当中一道细线：烟是滤嘴接着纸的地方，打火机是盖子的缝。
private struct Dashed: View {
    let radius: CGFloat
    /// 那道线离顶上多高。
    let seam: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .strokeBorder(PageLook.gold.opacity(0.62), style: StrokeStyle(lineWidth: 1.3, dash: [4, 3.4]))
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(PageLook.gold.opacity(0.5))
                    .frame(height: 1)
                    .padding(.top, seam)
            }
    }
}

/// 烟雾、火苗那两排里选中的一个：淡淡的底，一圈金边。
private struct PickedRing: ViewModifier {
    let isOn: Bool
    let radius: CGFloat

    func body(content: Content) -> some View {
        let edge = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(Color.white.opacity(isOn ? 0.09 : 0), in: edge)
            .overlay { edge.strokeBorder(PageLook.gold.opacity(isOn ? 1 : 0), lineWidth: 1.5) }
            .contentShape(Rectangle())
    }
}

/// 爆珠那颗珠子。
private struct Bead: View {
    let isOn: Bool
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(Color(hex: 0x7EE0C0).opacity(0.5), lineWidth: 1.5)
                .opacity(isOn ? 0 : 1)
            Circle()
                .fill(RadialGradient(stops: [
                    .init(color: Color(hex: 0xE9FFF7), location: 0), .init(color: Color(hex: 0x7FE3C4), location: 0.38),
                    .init(color: Color(hex: 0x2F9C7E), location: 0.78), .init(color: Color(hex: 0x1B6B56), location: 1),
                ], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: size * 0.95))
                .shadow(color: Color(hex: 0x6EDCB8).opacity(0.6), radius: 6)
                .opacity(isOn ? 1 : 0)
        }
        .frame(width: size, height: size)
    }
}

/// 名字右边的两个小按钮：「改一改」、删掉。
private struct CaptionButtonStyle: ButtonStyle {
    var isRound = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14))
            .foregroundStyle(isRound ? PageLook.ink.opacity(0.74) : PageLook.glow)
            .lineLimit(1)
            .padding(.horizontal, isRound ? 0 : 14)
            .frame(minWidth: 36, minHeight: 36, maxHeight: 36)
            .background(Color(hex: 0x2A3050).opacity(configuration.isPressed ? 0.9 : 0.6), in: Capsule())
            .overlay { Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1) }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
    }
}

/// 上半截那个大名字用什么字。中文是宋体：iPhone 没有自带的，gen_title_font.py 从思源宋体里抠了名字用得着的那几十个字。
/// 英文、自己起的名字（什么字都可能有）还用系统的衬线字。购买那一层的「全套」两个字也用它（FullSetView）。
@MainActor
enum TitleFont {
    private static let face: CTFontDescriptor? = {
        guard let data = NSDataAsset(name: "TitleFont")?.data else { return nil }
        return CTFontManagerCreateFontDescriptorFromData(data as CFData)
    }()

    static func font(for text: String, size: CGFloat) -> Font {
        let plain = Theme.serif(size, .semibold)
        guard let face, !text.isEmpty else { return plain }
        let font = CTFontCreateWithFontDescriptor(face, size, nil)
        // 有一个字不在里面，整个名字都用系统的：一个名字里不掺两种字
        let letters = Array(text.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: letters.count)
        return CTFontGetGlyphsForCharacters(font, letters, &glyphs, letters.count) ? Font(font) : plain
    }
}

private extension CigaretteKind {
    /// 一句短话：长什么样。只说样子，不说味道、浓淡。
    var line: String {
        switch self {
        case .regular: tr("软木滤嘴，纸上一行小字")
        case .slim: tr("细一圈，也长一截")
        case .superslim: tr("最细，也最长，一道玫瑰金")
        case .wide: tr("粗一圈，短一截")
        case .black: tr("黑纸黑滤嘴，一道金线")
        case .rolled: tr("薄纸里透出烟丝")
        case .cigarillo: tr("茄衣卷的，没有滤嘴")
        case .cigar: tr("很粗，烟灰挂得久")
        }
    }
}

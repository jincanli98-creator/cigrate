import StoreKit
import SwiftUI

/// 购买「全套」那一层里的东西：名字、一句话、一排真的样子、两种买法并排、一个按钮、一行小字、三个链接。
/// 版式在 prototype/paid（用户看过说「照这个做」）。放在两处：设置里点进去的那一页（FullSetPage），
/// 和「换一款」里挑着没买的点勾出来的那一层（画在画面上，上面还举着刚挑的那一样）。
/// 后一处底下的画面一直在动，所以这里只用普通的 Button，不用系统的分段选择那一类（见 AGENTS.md）。
///
/// 订阅的规矩（苹果的要求）：买以前写明是什么、多久、多少钱，自动续费要说，能恢复购买，使用条款和隐私说明点得开。
/// 改这一页的时候这几样不能少。
struct FullSetOffer<Strip: View>: View {
    /// 苹果的标准使用条款（没有自己另写一份；商店页上也要放这个链接）。
    private static var terms: URL? { URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/") }
    /// 系统里管订阅的那一页。
    private static var subscriptions: URL? { URL(string: "https://apps.apple.com/account/subscriptions") }

    @Environment(Shop.self) private var shop
    @Environment(\.purchase) private var purchase
    @Environment(\.openURL) private var openURL
    /// 选着哪一种买法。一打开选着永久：只付一次的那种。
    @State private var plan = FullSetOffer.firstPlan
    /// 按钮底下那行字这会儿说的话（没买成、等家长同意、没找到买过的）；nil 是平常那一句。
    @State private var word: String?

    /// 点了「隐私说明」：怎么打开由外面定（设置里是推一页，画面上是弹一层）。
    let showPrivacy: () -> Void
    /// 买成了，或者恢复出来了。
    var done: () -> Void = {}
    /// 全套里有什么：拿真的样子摆一排。
    @ViewBuilder let strip: Strip

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 跟「换一款」上那个大名字一个字体（中文是宋体）：从「龙鳞」换到这一层，字不跟着变
            Text(tr("全套"))
                .font(TitleFont.font(for: tr("全套"), size: 34))
                .tracking(Ink.tracking(34, 0.1))
                .foregroundStyle(PageLook.ink)
                .accessibilityAddTraits(.isHeader)
            Text(tr("所有的烟、打火机、颜色和窗外，再加自己做。"))
                .font(.system(size: 14))
                .foregroundStyle(PageLook.ink.opacity(0.78))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            strip
                .padding(.top, 20)
            if shop.hasFullSet {
                owned
                    .padding(.top, 22)
            } else {
                HStack(spacing: 10) {
                    tile(.year)
                    tile(.forever)
                }
                .padding(.top, 22)
                Button(action: buy) {
                    Text(tr("解锁全套"))
                        .font(.system(size: 17, weight: .semibold))
                        .tracking(Ink.tracking(17, 0.14))
                        .foregroundStyle(FullSetLook.dark)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(FullSetLook.goldFill, in: Capsule())
                        .shadow(color: Color(hex: 0xE9A24B).opacity(0.3), radius: 14, y: 10)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!canBuy)
                .opacity(canBuy ? 1 : 0.45)
                .padding(.top, 16)
                Text(word ?? fine)
                    .font(.system(size: 12.5))
                    .foregroundStyle(PageLook.ink.opacity(0.58))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 13)
            }
            links
                .padding(.top, 26)
        }
        .task {
            // 刚才没网、价钱没取到的，打开这一层的时候再取一次
            await shop.loadPrices()
        }
    }

    // MARK: - 两种买法

    /// 一种买法：多久、整个的价钱（最大的字）、一句短话。选中的一圈金边、右上角一个勾。
    private func tile(_ one: Shop.Plan) -> some View {
        let isOn = plan == one
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return Button {
            plan = one
            word = nil
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(FullSetOffer.name(one))
                    .font(.system(size: 14))
                    .tracking(Ink.tracking(14, 0.1))
                    .foregroundStyle(isOn ? PageLook.glow : PageLook.ink.opacity(0.78))
                Text(shop.prices[one]?.whole ?? "—")
                    .font(Theme.serif(33, .semibold))
                    .foregroundStyle(PageLook.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.top, 3)
                Text(small(one))
                    .font(.system(size: 12.5))
                    .foregroundStyle(isOn ? PageLook.glow : PageLook.ink.opacity(0.6))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 15)
            .padding(.bottom, 14)
            .background {
                if isOn {
                    shape.fill(RadialGradient(colors: [Color(hex: 0xFFBE6E).opacity(0.26), Color(hex: 0xFFBE6E).opacity(0.06)],
                                              center: .top, startRadius: 0, endRadius: 150))
                    shape.strokeBorder(PageLook.gold, lineWidth: 1.8)
                } else {
                    GlassPane(radius: 22)
                }
            }
            .overlay(alignment: .topTrailing) {
                if isOn {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(FullSetLook.dark)
                        .frame(width: 20, height: 20)
                        .background(FullSetLook.goldFill, in: Circle())
                        .padding(13)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }

    private static func name(_ plan: Shop.Plan) -> String {
        plan == .year ? tr("一年") : tr("永久")
    }

    /// 价钱底下那句短话：一年的是合一个月多少，永久的是买一次一直用。
    private func small(_ one: Shop.Plan) -> String {
        switch one {
        case .year: shop.prices[.year]?.monthly.map { tr("一个月 %@", $0) } ?? tr("到期自己续")
        case .forever: tr("买一次，一直用")
        }
    }

    /// 按钮底下平常的那一句：一年的要说清楚会自动续费、怎么停。
    /// 测试版里先演一遍的时候（Shop.isRehearsal）底下多一行，说明白没有真的付钱。
    private var fine: String {
        if shop.prices[plan] == nil {
            return tr("现在连不上 App Store，过一会儿再试。")
        }
        let line = plan == .year ? tr("一年后自动续费，随时能在系统设置里取消。") : tr("只付这一次，不会续费。记录、小组件一直免费。")
        return shop.isRehearsal ? line + "\n" + tr("测试版：商店里还没有这两样，点了不花钱，当作买了。") : line
    }

    private var canBuy: Bool {
        !shop.isBusy && shop.prices[plan] != nil
    }

    private func buy() {
        let chosen = plan
        word = nil
        Task {
            switch await shop.buy(chosen, with: { try await purchase($0) }) {
            case .bought: done()
            case .cancelled: break
            case .pending: word = tr("等那边同意了，全套自己就有了。")
            case .failed: word = tr("没买成，过一会儿再试。")
            }
        }
    }

    // MARK: - 已经有了

    /// 已经有全套的人看到的：是哪一种、到哪天续；订着的多一个去系统里管订阅的按钮。
    private var owned: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(holdingName)
                .font(Theme.serif(30, .semibold))
                .foregroundStyle(PageLook.ink)
            Text(holdingLine)
                .font(.system(size: 14))
                .foregroundStyle(PageLook.glow)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 5)
            if case .year = shop.holding {
                Button(tr("管理订阅")) {
                    if let url = FullSetOffer.subscriptions {
                        openURL(url)
                    }
                }
                .buttonStyle(GlassButtonStyle())
                .padding(.top, 16)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 18)
        .background(GlassPane(radius: 22))
    }

    private var holdingName: String {
        switch shop.holding {
        case .year: tr("一年")
        case .forever: tr("永久")
        case .none: tr("测试版")
        }
    }

    private var holdingLine: String {
        switch shop.holding {
        case .year(let until?): tr("全套已经是你的了，到 %@ 自己续。", FullSetOffer.day(until))
        case .year, .forever: tr("全套已经是你的了。")
        case .none: tr("当作买了全套。")
        }
    }

    private static func day(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .long, time: .omitted, locale: AppLanguage.locale))
    }

    // MARK: - 最底下三个链接

    private var links: some View {
        HStack(spacing: 22) {
            Button(tr("恢复购买")) {
                word = nil
                Task {
                    if await shop.restore() {
                        done()
                    } else {
                        word = tr("没找到买过的记录。")
                    }
                }
            }
            .disabled(shop.isBusy)
            Button(tr("使用条款")) {
                if let url = FullSetOffer.terms {
                    openURL(url)
                }
            }
            Button(tr("隐私说明"), action: showPrivacy)
        }
        .buttonStyle(.plain)
        .font(.system(size: 13))
        .foregroundStyle(PageLook.ink.opacity(0.62))
        .frame(maxWidth: .infinity)
    }

    /// 一打开选着哪一种。云端截图时能当启动参数传（「-fullSetPlan year」）。
    private static var firstPlan: Shop.Plan {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "fullSetPlan") == Shop.Plan.year.rawValue {
            return .year
        }
        #endif
        return .forever
    }
}

/// 购买那一层用的两样颜色。
enum FullSetLook {
    /// 金色按钮上的字。
    static let dark = Color(hex: 0x22150A)
    /// 金色的按钮、选中的勾。
    static var goldFill: LinearGradient {
        LinearGradient(colors: [Color(hex: 0xFFD08A), Color(hex: 0xE9A24B)], startPoint: .top, endPoint: .bottom)
    }
}

/// 全套里的那几处窗外：六张真的图，两排，每张左下角写着是哪儿（设置里那一页用；「换一款」里那一层另摆烟和打火机）。
/// 跟「换一款」里「在哪抽」那一页的格子一个样子。
struct FullSetPlaces: View {
    /// 图的名字（Assets 里 Loadout 那一组）、底下写的字。每次画的时候现取，换了语言跟着换。
    private var places: [(picture: String, title: String)] {
        [("rain", tr("雨夜")), ("sea", tr("海边")), ("train-front", tr("司机位")),
         ("train-back", tr("车尾")), ("plane-front", tr("驾驶舱")), ("plane-below", tr("往下看"))]
    }

    var body: some View {
        let places = self.places
        VStack(spacing: 8) {
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(0..<3, id: \.self) { column in
                        tile(places[row * 3 + column])
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(places.map { $0.title }.joined(separator: ", "))
    }

    private func tile(_ place: (picture: String, title: String)) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: 98)
            .overlay {
                Image("place-" + place.picture)
                    .resizable()
                    .scaledToFill()
            }
            .overlay {
                LinearGradient(colors: [PageLook.night.opacity(0), PageLook.night.opacity(0.74)],
                               startPoint: UnitPoint(x: 0.5, y: 0.52), endPoint: .bottom)
            }
            .overlay(alignment: .bottomLeading) {
                Text(place.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(PageLook.ink)
                    .shadow(color: .black.opacity(0.8), radius: 3, y: 1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.leading, 10)
                    .padding(.trailing, 6)
                    .padding(.bottom, 7)
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
    }
}

/// 设置里点进去的「全套」那一页：后面是那座虚掉的城，跟设置页一样。
struct FullSetPage: View {
    @Environment(Store.self) private var store
    @State private var showsPrivacy = false

    var body: some View {
        PageFrame(scenery: store.journal.scenery(place: .rooftop, now: .now), shade: 0.2, isScrolled: false) { space in
            ScrollView {
                FullSetOffer(showPrivacy: { showsPrivacy = true }) {
                    FullSetPlaces()
                }
                .padding(.horizontal, 22)
                .padding(.top, space.top + 14)
                .padding(.bottom, space.bottomRoom)
            }
            .scrollIndicators(.hidden)
        }
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showsPrivacy) {
            PrivacyView()
        }
    }
}

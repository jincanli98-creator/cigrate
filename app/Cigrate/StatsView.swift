import SwiftUI

/// 「记录」：把真烟记下来，看着它变少、看省下多少钱。真烟有两种记法（Journal.logStyle，自己挑，设置里能换；2026-12-31 改的）：
/// - 买烟的时候记：买一包点一下。写在城上最大的字是一共省下多少钱，底下露着一块「这一包」撑了多久（PackTile）；
/// - 抽一根记一根：最大的字是今天抽了几根真烟，底下露着「离上一根真烟」多久了（SinceTile），多「这七天」和「身体在恢复」两块。
/// 两种都是一打开大半屏那座城：天色跟着「比以前少了多少」走（Journal.reduction：少一半月亮出来，少八成天边变白，
/// 一根不抽日出），亮着的窗是点过的空烟（你点亮的那些窗点开能看是哪一晚），右边是今天点了几根空的。
/// 往上划，城虚成后面的一片光，上面是一块块玻璃：省下的钱（SavingsTile）、这个月（一天一格的月历）、一天里什么时候抽、
/// 点完一根空的还想不想抽、见闻和不对劲的事（各半块，点开看全部）。
/// 早先拿「以前一天抽几根」来比，用户说没意思，「应该设计成买了多少烟」，两种都给；再早先最大的字是「没抽真烟的日子」。
/// 样子还是 2026-12-30 的第二版（见 PageStyle）。版式在 prototype/pages/packs.html（买烟的时候记）、next.html（抽一根记一根）。
struct StatsView: View {
    @Environment(Store.self) private var store
    @AppStorage(AppSettings.currency) private var currency = ""
    /// 往上滚了没有：滚了，状态栏那一截盖上。
    @State private var isScrolled = false
    /// 正在补记、正在改的那一笔买烟；开着面板的时候才有。
    @State private var draft: PurchaseDraft?
    /// 还没挑过真烟怎么记（更新上来的人）：先问一次。
    @State private var asksStyle = false
    /// 见闻、不对劲的事点开了哪一样（云端截最底下那一张的时候开着见闻）。
    @State private var shelf: Shelf? = PreviewScreen.requested == .statsMore ? .sightings : nil

    var body: some View {
        let journal = store.journal
        let now = Date.now
        PageFrame(scenery: journal.skyline(now: now), isScrolled: isScrolled) { space in
            ScrollView {
                VStack(spacing: 0) {
                    NightHero(journal: journal, now: now, currency: currency, height: space.heroHeight)
                    VStack(spacing: PageLook.gap) {
                        tiles(journal, now: now)
                    }
                    .padding(.horizontal, PageLook.side)
                    .padding(.top, 14)
                    .padding(.bottom, space.bottomRoom)
                }
                .background(alignment: .top) {
                    ScrollMark(isScrolled: $isScrolled)
                }
            }
            .scrollIndicators(.hidden)
            .coordinateSpace(.named(PageLook.space))
            // 云端截中间、截下半截的时候，一打开就停在那里
            .defaultScrollAnchor(StatsView.previewAnchor)
        }
        .sheet(item: $draft) { draft in
            PurchaseSheet(draft, currency: currency)
        }
        .fullScreenCover(isPresented: $asksStyle) {
            LogStyleView(style: .packs) {
                asksStyle = false
            }
            .environment(\.locale, AppLanguage.locale)
        }
        .onAppear {
            if PreviewScreen.requested == nil {
                asksStyle = !store.journal.hasChosenLogStyle && !UserDefaults.standard.bool(forKey: "tour")
            } else {
                draft = StatsView.previewDraft(journal)
            }
        }
    }

    /// 城底下那一块块玻璃。
    @ViewBuilder
    private func tiles(_ journal: Journal, now: Date) -> some View {
        let isPacks = journal.logStyle == .packs
        if isPacks {
            PackTile(journal: journal, currency: currency) { count in
                store.buy(count)
            } undo: {
                store.undoPurchase()
            } fix: { one in
                draft = one
            }
        } else {
            SinceTile(journal: journal) {
                store.addRealSmoke()
            } undo: {
                store.undoRealSmoke()
            }
            WeekTile(journal: journal, now: now, currency: currency) { one in
                draft = one
            }
        }
        // 本来会花的减去真的花了的，跟点了多少根空的没关系
        SavingsTile(journal: journal, now: now, currency: currency)
        MonthTile(journal: journal, now: now, currency: currency) { one in
            draft = one
        }
        // 买烟的时候记的看不出几点抽的：钟面上只有空烟
        let real = isPacks ? [] : journal.realByHour()
        if journal.resistedCount + real.reduce(0, +) > 0 {
            ClockTile(real: real.isEmpty ? [Int](repeating: 0, count: 24) : real, empty: journal.resistedByHour(),
                      realPeak: isPacks ? nil : journal.realPeakHour(), emptyPeak: journal.peakHour())
        }
        if let rate = journal.reliefRate {
            // 「现在还想抽吗」攒下来的回答：点一根空的到底有没有用，看这个
            CravingTile(counts: journal.cravingCounts, rate: rate)
        }
        Shelves(journal: journal, open: $shelf)
        if !isPacks {
            // 身体恢复从上一根真烟数起：只记买烟的，不知道上一根是什么时候
            RecoveryTile(elapsed: journal.sinceLastSmoke(now: now))
        }
    }

    /// 小地方的钱数：整的、过了一百的不带小数（零头不要紧）。
    fileprivate nonisolated static func money(_ amount: Double, _ currency: String) -> String {
        Money.text(amount, currency, isWhole: amount >= 100 || Money.isWhole([amount]))
    }

    /// 云端截图时一打开就开着面板：「-fixing new」是补记一笔，「-fixing edit」是改最近的那一笔。
    private static func previewDraft(_ journal: Journal) -> PurchaseDraft? {
        guard PreviewScreen.requested == .stats else { return nil }
        switch UserDefaults.standard.string(forKey: "fixing") {
        case "new": return PurchaseDraft(date: .now, price: journal.profile.nextPrice, isNew: true)
        case "edit": return (journal.packs ?? []).last.map { PurchaseDraft($0) }
        default: return nil
        }
    }

    /// 云端截图时「这七天」和月历里先点好一天，看底下那一行：「-previewScreen stats -statsPick 4」是四天前（写 YES 也是四天前）。
    fileprivate nonisolated static var previewPick: Int? {
        guard PreviewScreen.requested == .stats, UserDefaults.standard.object(forKey: "statsPick") != nil else { return nil }
        let ago = UserDefaults.standard.integer(forKey: "statsPick")
        return ago > 0 ? ago : 4
    }

    /// 云端截图时月历一打开是什么样：「-calendar year」看一整年，「-calendar next」翻到了下个月。
    fileprivate nonisolated static var previewCalendar: String? {
        PreviewScreen.requested == .stats ? UserDefaults.standard.string(forKey: "calendar") : nil
    }

    /// 云端截图时这一页一打开停在哪：平时是 nil（从顶上开始）。
    /// 「-previewScreen stats -statsAt 0.3」是停在从上往下三成的地方。
    private static var previewAnchor: UnitPoint? {
        switch PreviewScreen.requested {
        case .stats:
            let at = UserDefaults.standard.double(forKey: "statsAt")
            return at > 0 ? UnitPoint(x: 0.5, y: min(at, 1)) : nil
        case .statsMiddle: return UnitPoint.center
        case .statsMore: return UnitPoint.bottom
        default: return nil
        }
    }
}

/// 收着的那两样：点开一样，底下出来全部。
private enum Shelf {
    case sightings, oddities
}

/// 一段时间怎么写。
enum Lapse {
    /// 大字用的：最多两截，数字和单位分开。不到一小时是「13 分」，不到一天是「2 小时 13 分」，再往上是「3 天 4 小时」。
    static func parts(_ seconds: TimeInterval) -> [(number: String, unit: String)] {
        let minutes = Int(max(0, seconds) / 60)
        let hours = minutes / 60
        let days = hours / 24
        if days > 0 {
            return [(String(days), tr("天")), (String(hours % 24), tr("小时"))]
        }
        if hours > 0 {
            return [(String(hours), tr("小时")), (String(minutes % 60), tr("分"))]
        }
        return [(String(minutes), tr("分"))]
    }

    /// 一句话里用的：「20 分钟」「9 小时 47 分」「13 天」「8 个月」「4 年」。
    static func text(_ seconds: TimeInterval) -> String {
        let minutes = Int((max(0, seconds) / 60).rounded(.up))
        let hours = minutes / 60
        let days = hours / 24
        if days >= 730 {
            return tr("%@ 年", String(days / 365))
        }
        if days >= 60 {
            return tr("%@ 个月", String(days / 30))
        }
        if days >= 2 {
            return tr("%@ 天", String(days))
        }
        if hours > 0 {
            return tr("%@ 小时 %@ 分", String(hours), String(minutes % 60))
        }
        return tr("%@ 分钟", String(minutes))
    }

    /// 一包撑了多久，说到小时为止：「50 分钟」「15 小时」「2 天 13 小时」，十天往上只说几天。
    static func span(_ seconds: TimeInterval) -> String {
        let minutes = Int((max(0, seconds) / 60).rounded())
        if minutes < 60 {
            return tr("%@ 分钟", String(minutes))
        }
        let hours = Int((max(0, seconds) / 3600).rounded())
        if hours <= 24 {
            return tr("%@ 小时", String(hours))
        }
        let days = hours / 24, rest = hours % 24
        return rest == 0 || days >= 10 ? tr("%@ 天", String(days)) : tr("%@ 天 %@ 小时", String(days), String(rest))
    }

    /// 记了多久：「12 天」「7 个月」「1 年 3 个月」「2 年」。
    static func since(days: Double) -> String {
        guard days >= 60 else {
            return days < 2 ? tr("1 天") : tr("%@ 天", String(Int(days)))
        }
        // 一个月平均三十天半
        let months = Int((days / 30.44).rounded())
        if months <= 12 {
            return tr("%@ 个月", String(months))
        }
        return months % 12 == 0 ? tr("%@ 年", String(months / 12))
            : tr("%@ 年 %@ 个月", String(months / 12), String(months % 12))
    }
}

/// 过了多久的那个大钟：数字大、单位小。
struct LapseClock: View {
    let seconds: TimeInterval

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            ForEach(Array(Lapse.parts(seconds).enumerated()), id: \.offset) { _, part in
                Text(part.number)
                    .font(Theme.serif(50, .regular))
                    .monospacedDigit()
                    .foregroundStyle(PageLook.glow)
                    .shadow(color: PageLook.gold.opacity(0.35), radius: 13)
                Text(part.unit)
                    .font(.subheadline)
                    .foregroundStyle(PageLook.dim)
                    .padding(.trailing, 6)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 顶上那座城

/// 顶上的全景：窗边看出去的那座城（跟「窗边」是同一座，横着看得宽一点），铺满屏幕的宽，从屏幕最顶上画起，
/// 底下一点点化进后面那片虚的光里。
/// 天色跟着比以前少了多少走（Journal.reduction）；亮着的窗是点过的空烟。
/// 写在城上的：左下是这一页最大的字（买烟的时候记的是一共省下多少钱，抽一根记一根的是今天抽了几根真烟），
/// 右下是今天点了几根空的（点它看最近的一根），底下一条线是天色走到哪了（SkyTrack），再底下一行小字说天色是照什么算的。
/// 你点亮的那些窗（每点一根空的一扇）点一下，城底下出来那一根留下的几行（WindowNote）：哪一晚、在哪、什么风、
/// 几口、碰上了什么；还能一根一根往前翻。
private struct NightHero: View {
    let journal: Journal
    let now: Date
    /// 钱算哪一种（见 Money）。
    let currency: String
    /// 那座城占多高。
    let height: CGFloat
    /// 点开的是第几扇你的窗。
    @State private var picked: Int?

    var body: some View {
        let scenery = journal.skyline(now: now)
        // 有窗可以点开的有几根
        let lit = min(journal.resistedCount, MyWindows.count)
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                city(scenery)
                foot(lit: lit)
            }
            .frame(height: height)
            if let picked, let smoke = journal.resist(lighting: picked) {
                WindowNote(smoke: smoke, hasOlder: picked > 0, hasNewer: picked + 1 < lit) { step in
                    withAnimation(.easeInOut(duration: 0.25)) {
                        self.picked = picked + step
                    }
                }
                .padding(.horizontal, PageLook.side)
                .padding(.top, 14)
                .transition(.opacity)
            }
        }
        .onAppear {
            if PreviewScreen.requested == .statsWindow {
                picked = lit > 0 ? lit - 1 : nil
            }
        }
        .onDisappear {
            // 离开这一页就收起来（点天上、再点一下那扇窗也收）：回来先看到的还是那个数字
            picked = nil
        }
    }

    /// 那个大数字多大：矮的手机上跟着小。
    private var numeral: CGFloat {
        height >= 500 ? 132 : (height >= 420 ? 108 : 88)
    }

    /// 那座城：顶上压暗一点（状态栏的字看得清），下半截也压一点（上面要写字），最底下淡出去。
    private func city(_ scenery: Scenery) -> some View {
        SkylineView(scenery: scenery, highlight: picked) { window in
            withAnimation(.easeInOut(duration: 0.25)) {
                picked = window == picked ? nil : window
            }
        }
        .overlay {
            LinearGradient(stops: [
                .init(color: PageLook.night.opacity(0.62), location: 0),
                .init(color: PageLook.night.opacity(0.12), location: 0.17),
                .init(color: PageLook.night.opacity(0), location: 0.34),
                .init(color: PageLook.night.opacity(0.3), location: 0.68),
                .init(color: PageLook.night.opacity(0.46), location: 1),
            ], startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
        }
        .mask {
            LinearGradient(stops: [
                .init(color: .black, location: 0),
                .init(color: .black, location: 0.6),
                .init(color: .clear, location: 1),
            ], startPoint: .top, endPoint: .bottom)
        }
    }

    /// 写在城上面的：左边最大的那个数、右边点了几根空的，底下那条线，最底下一行小字。
    /// 两个角上也有你的窗：除了右下那个数能点，别的都让手指穿过去，点得到底下的窗。
    private func foot(lit: Int) -> some View {
        let lately = journal.lately(now: now)
        return VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 12) {
                Group {
                    if journal.logStyle == .packs {
                        savings
                    } else {
                        smoked
                    }
                }
                .accessibilityElement(children: .combine)
                .allowsHitTesting(false)
                Spacer(minLength: 0)
                blanks(journal.resistedCount(on: now), lit: lit)
                    .fixedSize()
            }
            SkyTrack(gone: lately.gone)
                .padding(.top, 16)
                .allowsHitTesting(false)
            caption(lately)
        }
        // 点开一扇的时候数字淡下去，圈出来的那扇才看得见
        .opacity(picked == nil ? 1 : 0.3)
        .shadow(color: .black.opacity(0.55), radius: 10, y: 1)
        .padding(.horizontal, 24)
        .padding(.bottom, 10)
    }

    /// 今天抽了几根真烟（抽一根记一根的）。
    private var smoked: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(journal.realCount(on: now)))
                .font(Theme.serif(numeral, .regular))
                .monospacedDigit()
                .foregroundStyle(PageLook.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                // 这么大的字上下自带一截空，收掉一点，说明才挨得上
                .padding(.top, -numeral * 0.18)
                .padding(.bottom, -numeral * 0.14)
            Text(tr("今天抽的真烟"))
                .font(.subheadline)
                .foregroundStyle(PageLook.ink.opacity(0.92))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 一共省下多少钱（买烟的时候记的）：钱的符号小一号，靠着数字的上沿。不写负的：没省下来的时候是 0，底下那句说明白。
    private var savings: some View {
        let bill = journal.bill(.all, now: now)
        let money = Money.parts(max(0, bill.savedCost), currency)
        let size = numeral * 0.7
        // 「CHF」这样三个字母的再小一点
        let small = size * (money.head.count > 2 || money.tail.count > 2 ? 0.3 : 0.42)
        let head = Text(verbatim: money.head.isEmpty ? "" : money.head + "\u{2009}")
            .font(Theme.serif(small, .regular))
            .baselineOffset((size - small) * 0.66)
            .foregroundStyle(PageLook.glow)
        let number = Text(verbatim: money.number)
            .font(Theme.serif(size, .regular))
            .tracking(-size * 0.02)
            .foregroundStyle(PageLook.ink)
        let tail = Text(verbatim: money.tail.isEmpty ? "" : "\u{2009}" + money.tail)
            .font(Theme.serif(small, .regular))
            .foregroundStyle(PageLook.glow)
        return VStack(alignment: .leading, spacing: 0) {
            (head + number + tail)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .padding(.top, -size * 0.18)
                // 逗号的小尾巴伸在底下，说明离远一点，不碰着它
                .padding(.bottom, -size * 0.02)
            Text(NightHero.words(bill))
                .font(.subheadline)
                .foregroundStyle(PageLook.ink.opacity(0.92))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 省下的钱底下那一句：多久省下的、少买了几包。
    private static func words(_ bill: SavingsBill) -> String {
        guard bill.days >= 1 else { return tr("省下多少，从现在数起") }
        let since = Lapse.since(days: bill.days)
        if bill.savedCost >= 0.5 {
            // 包数没少、钱省下来了：换了便宜的
            return bill.saved > 0 ? tr("%@省下的，少买了 %@", since, PackCount.text(bill.saved, isExact: true))
                : tr("%@省下的", since)
        }
        if bill.saved > 0 {
            return tr("少买了 %@，可买的更贵了", PackCount.text(bill.saved, isExact: true))
        }
        return bill.saved < 0 ? tr("比以前多买了 %@", PackCount.text(-bill.saved, isExact: true)) : tr("跟以前买得一样多")
    }

    /// 右下角：今天点了几根空的。有窗可看的时候点它，从最近的一根看起（窗很小，不想找的话走这里）；再点一下收起来。
    @ViewBuilder
    private func blanks(_ count: Int, lit: Int) -> some View {
        let face = VStack(alignment: .trailing, spacing: 4) {
            Text(String(count))
                .font(Theme.serif(40, .regular))
                .monospacedDigit()
                .foregroundStyle(PageLook.glow)
                .shadow(color: PageLook.gold.opacity(0.45), radius: 11)
            HStack(spacing: 3) {
                Text(tr("今天点的空烟"))
                if lit > 0 {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                }
            }
            .font(.footnote)
            .foregroundStyle(PageLook.ink.opacity(0.72))
        }
        if lit > 0 {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) {
                    picked = picked == nil ? lit - 1 : nil
                }
            } label: {
                face
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint(tr("看最近的一根"))
        } else {
            face
                .accessibilityElement(children: .combine)
                .allowsHitTesting(false)
        }
    }

    /// 最底下那一行：天色是照什么算的（Journal.lately：抽一根记一根的看七天，买烟的时候记的看三十天上下）。
    /// 开始记还没那么多天，没开始记的那些天照以前的量算，说一声。
    private func caption(_ lately: Lately) -> some View {
        let words: String
        if lately.missing > 0 {
            words = tr("头 %@ 天还没过完，没记的日子照以前算", String(lately.span))
        } else if journal.logStyle == .packs {
            words = tr("最近 %@ 天买了 %@；以前要 %@", String(lately.span), PackCount.text(lately.packs),
                       PackCount.text(lately.usual))
        } else {
            let size = Double(journal.profile.packSize)
            words = tr("最近七天 %@ 根；以前一个星期 %@ 根", String(Int((lately.packs * size).rounded())),
                       String(Int((lately.usual * size).rounded())))
        }
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(words)
                .foregroundStyle(PageLook.dim)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if lately.gone >= 0.005 {
                Text(tr("少了 %@", String(Int((lately.gone * 100).rounded())) + "%"))
                    .foregroundStyle(PageLook.gold)
                    .fixedSize()
            }
        }
        .font(.footnote)
        .padding(.top, 12)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }
}

/// 天色走到哪了的那条线：左头是跟以前抽得一样多（下雨），右头是一根不抽（日出）。走过的那一段亮着，走到哪是一个光点；
/// 线上四个小记号是天色变的那几处：下雨、月亮出来（少一半）、天边变白（少八成）、日出（一根不抽）。
/// 只是给眼睛看的：少了百分之几底下写着。
private struct SkyTrack: View {
    /// 比以前少抽了几成，0...1。
    let gone: Double

    /// 记号：少了几成的地方、画哪个。
    private static let marks: [(at: Double, icon: String)] = [
        (0, "cloud.rain"), (Scenery.moonAt, "moon"), (Scenery.glowAt, "sunrise"), (1, "sun.max"),
    ]

    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width
            // 线在哪一行
            let rail: CGFloat = proxy.size.height - 6
            let part = min(max(gone, 0), 1)
            let at: CGFloat = wide * CGFloat(part)
            ZStack {
                Capsule()
                    .fill(Color.white.opacity(0.16))
                    .frame(width: wide, height: 2)
                    .position(x: wide / 2, y: rail)
                Capsule()
                    .fill(LinearGradient(colors: [Color(hex: 0x7E90BE), Color(hex: 0xC9A985), PageLook.gold],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(at, 2), height: 2)
                    .position(x: max(at, 2) / 2, y: rail)
                ForEach(SkyTrack.marks, id: \.at) { mark in
                    icon(mark.icon, isPast: part >= mark.at)
                        .position(x: min(max(wide * CGFloat(mark.at), 8), wide - 8), y: rail - 15)
                }
                Circle()
                    .fill(Color(hex: 0xFFE8BE))
                    .frame(width: 10, height: 10)
                    .shadow(color: Color(hex: 0xFFC470).opacity(0.85), radius: 6)
                    .position(x: min(max(at, 5), wide - 5), y: rail)
            }
        }
        .frame(height: 36)
        .accessibilityHidden(true)
    }

    private func icon(_ name: String, isPast: Bool) -> some View {
        Image(systemName: name)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(isPast ? PageLook.gold : Color.white.opacity(0.42))
    }
}

// MARK: - 离上一根真烟

/// 头一块：离上一根真烟多久了（一直在走），旁边一个小环是离身体恢复的下一步走了多少；底下「记一根真烟」，
/// 点一下就记上，不弹框确认（早先要翻到数字底下、再确认一次：真要一根一根记，那样记不下去）。
/// 刚记的那一根十分钟里旁边多一个「撤销」。
/// 这里不写身体恢复到了哪一步、是什么：那些话只在「身体在恢复」那一块里说，那里写着来源（审核 1.4.1）。
private struct SinceTile: View {
    let journal: Journal
    let log: () -> Void
    let undo: () -> Void

    var body: some View {
        // 一分钟叫一次重画；过了多久一律拿现在的钟点去算
        TimelineView(.everyMinute) { _ in
            face(now: Date.now)
        }
    }

    private func face(now: Date) -> some View {
        let elapsed = journal.sinceLastSmoke(now: now)
        let next = Recovery.next(elapsed: elapsed)
        // 一根都没记过、刚从买烟的时候记换过来：从开始这样记的时候算
        let isReal = journal.lastSmoke.isReal
        return VStack(alignment: .leading, spacing: 0) {
            PageLabel(isReal ? tr("离上一根真烟") : tr("从开始记到现在"))
            HStack(alignment: .center, spacing: 12) {
                LapseClock(seconds: elapsed)
                Spacer(minLength: 8)
                if let next {
                    GoldRing(share: next.progress(elapsed: elapsed), width: 5)
                        .frame(width: 58, height: 58)
                }
            }
            .padding(.top, 2)
            if let next {
                Text(tr("离身体恢复的下一步，还有 %@", Lapse.text(next.after - elapsed)))
                    .font(.footnote)
                    .foregroundStyle(PageLook.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
            buttons(now: now)
                .padding(.top, 14)
        }
        .pageCard()
    }

    /// 记一根真烟；刚记的那一根还能撤的时候，旁边多一个「撤销」。
    private func buttons(now: Date) -> some View {
        HStack(spacing: 10) {
            Button {
                Haptics.select()
                log()
            } label: {
                HStack(spacing: 10) {
                    CigaretteMark()
                    Text(tr("记一根真烟"))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(LogButtonStyle())
            if journal.undoableRealSmoke(now: now) != nil {
                Button(tr("撤销")) {
                    undo()
                }
                .buttonStyle(LogButtonStyle(isQuiet: true))
                .fixedSize()
            }
        }
    }
}

/// 一根小小的烟：白的一截、烧着的一头。
private struct CigaretteMark: View {
    var body: some View {
        HStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 1.2, style: .continuous)
                .strokeBorder(PageLook.ink.opacity(0.75), lineWidth: 1.2)
                .frame(width: 19, height: 6)
            RoundedRectangle(cornerRadius: 1.2, style: .continuous)
                .fill(Color(hex: 0xFF7A45))
                .frame(width: 5, height: 6)
        }
        .accessibilityHidden(true)
    }
}

/// 「记一根真烟」「买了一包」那颗按钮：一条亮一点的玻璃。isQuiet 是旁边那个小的（撤销）。
struct LogButtonStyle: ButtonStyle {
    var isQuiet = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body)
            .foregroundStyle(isQuiet ? PageLook.gold : PageLook.ink)
            .padding(.horizontal, isQuiet ? 22 : 12)
            .frame(height: 50)
            .background {
                Capsule()
                    .fill(LinearGradient(colors: [Color.white.opacity(isQuiet ? 0.06 : 0.13),
                                                  Color.white.opacity(isQuiet ? 0.03 : 0.05)],
                                         startPoint: .top, endPoint: .bottom))
            }
            .overlay {
                Capsule()
                    .strokeBorder(Color.white.opacity(isQuiet ? 0.12 : 0.2), lineWidth: 1)
            }
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

// MARK: - 抽完以后的回答

/// 一个金色的圆环：走了几成亮几成，带一圈淡淡的光。
struct GoldRing: View {
    /// 0...1。
    let share: Double
    var width: CGFloat = 9

    var body: some View {
        let part = CGFloat(min(max(share, 0), 1))
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.1), lineWidth: width)
            Circle()
                .trim(from: 0, to: part)
                .stroke(PageLook.gold.opacity(0.16), style: StrokeStyle(lineWidth: width + 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Circle()
                .trim(from: 0, to: part)
                .stroke(LinearGradient(colors: [Color(hex: 0xFFE3AE), Color(hex: 0xEFA94F)], startPoint: .topLeading,
                                       endPoint: .bottomTrailing),
                        style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding((width + 9) / 2)
        .accessibilityHidden(true)
    }
}

/// 点完一根空的以后的回答：没那么想抽了的占几成（一个圆环，当中是百分数），旁边是三种回答各几次。
private struct CravingTile: View {
    /// 不想了、好一点了、还是想各几次。
    let counts: [Int]
    /// 不想了和好一点了占多少。
    let rate: Double

    private static let colors = [PageLook.gold, PageLook.gold.opacity(0.5), Color.white.opacity(0.22)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PageLabel(tr("点完一根空的，没那么想抽了"))
            HStack(spacing: 18) {
                GoldRing(share: rate)
                    .frame(width: 116, height: 116)
                    .overlay {
                        percent
                    }
                VStack(spacing: 0) {
                    row(0, tr("不想了"))
                    PageRule()
                    row(1, tr("好一点了"))
                    PageRule()
                    row(2, tr("还是想"))
                }
            }
        }
        .pageCard()
    }

    /// 圆环当中的百分数。百分号小一点：两种界面语言都是数字在前。
    private var percent: some View {
        (Text(String(Int((rate * 100).rounded()))).font(Theme.serif(30, .regular))
            + Text(verbatim: "%").font(Theme.serif(16, .regular)).foregroundStyle(PageLook.dim))
            .monospacedDigit()
            .foregroundStyle(PageLook.ink)
            .fixedSize()
            .accessibilityLabel(String(Int((rate * 100).rounded())) + "%")
    }

    private func count(_ index: Int) -> Int {
        index < counts.count ? counts[index] : 0
    }

    private func row(_ index: Int, _ title: String) -> some View {
        HStack(spacing: 9) {
            Circle()
                .fill(CravingTile.colors[index])
                .frame(width: 8, height: 8)
            Text(title)
                .font(.subheadline)
                .foregroundStyle(PageLook.dim)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 6)
            Text(String(count(index)))
                .font(Theme.serif(19, .regular))
                .monospacedDigit()
                .foregroundStyle(PageLook.ink)
        }
        .frame(minHeight: 36)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 这七天

/// 一天的那一行：是哪天，那天抽了几根真的、点了几根空的。
/// 买烟的时候记的那些天不写几根真的：买过烟的，底下一笔一行，点「改」能改、能删；没买的，后头有个「补记」（忘了记的多半是翻到这里才想起来）。
private struct DayLine: View {
    let day: DayRecord
    /// 那天买过的烟。
    var purchases: [PackPurchase] = []
    /// 钱算哪一种（见 Money）、补记的时候一包先填多少钱。
    var currency = ""
    var price = 0.0
    /// 真烟还没记起来的那些天，能不能补一笔买烟（买烟的时候记的才能）。
    var canAdd = false
    /// 打开面板，改一笔、补一笔。
    var fix: (PurchaseDraft) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(day.date.formatted(.dateTime.month(.abbreviated).day().weekday(.abbreviated)
                                            .locale(AppLanguage.locale)))
                    .font(Theme.serif(17, .regular))
                    .foregroundStyle(PageLook.ink)
                Spacer(minLength: 8)
                if !day.isTracked {
                    Text(tr("还没开始"))
                        .font(.caption)
                        .foregroundStyle(PageLook.dim)
                } else if !day.isLogged {
                    // 开始用了、真烟还没记起来：只有点的空烟是准的
                    Text(tr("那时候还没开始记"))
                        .font(.caption)
                        .foregroundStyle(PageLook.dim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    count(tr("空的"), day.resisted, PageLook.gold)
                    if canAdd {
                        add
                    }
                } else if day.light == nil {
                    count(tr("真的"), day.realSmokes, PageLook.ink)
                    count(tr("空的"), day.resisted, PageLook.gold)
                } else {
                    if day.realSmokes > 0 {
                        // 换记法的那天：换以前一根一根记过的
                        count(tr("真的"), day.realSmokes, PageLook.ink)
                    } else if purchases.isEmpty {
                        Text(tr("没买烟"))
                            .font(.caption)
                            .foregroundStyle(PageLook.dim)
                    }
                    count(tr("空的"), day.resisted, PageLook.gold)
                    if purchases.isEmpty {
                        add
                    }
                }
            }
            ForEach(purchases) { purchase in
                bought(purchase)
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// 「补记」：给这一天补一笔买烟。
    private var add: some View {
        small(tr("补记")) {
            fix(PurchaseDraft(date: day.date, price: price, isNew: true))
        }
    }

    /// 买过的一笔。
    private func bought(_ purchase: PackPurchase) -> some View {
        HStack(alignment: .center, spacing: 10) {
            PackMark(width: 11, color: PageLook.ink.opacity(0.7))
            Text(tr("买了 %@", PackCount.text(purchase.count)))
                .foregroundStyle(PageLook.ink)
            Text(StatsView.money(purchase.cost, currency))
                .foregroundStyle(PageLook.dim)
            Spacer(minLength: 8)
            small(tr("改")) {
                fix(PurchaseDraft(purchase))
            }
        }
        .font(.subheadline)
        .frame(minHeight: 40)
        .padding(.bottom, -8)
    }

    /// 一行里的小金字按钮。
    private func small(_ title: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(PageLook.gold)
                .padding(.vertical, 12)
                .padding(.horizontal, 8)
                .contentShape(Rectangle())
                .padding(.vertical, -12)
                .padding(.horizontal, -8)
        }
        .buttonStyle(.plain)
    }

    private func count(_ title: String, _ value: Int, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(title)
                .font(.caption)
                .foregroundStyle(PageLook.dim)
            Text(String(value))
                .font(Theme.serif(17, .regular))
                .monospacedDigit()
                .foregroundStyle(color)
        }
    }
}

/// 这七天（抽一根记一根的才有）：一天一栋小楼，最右边是今天。两扇窗一层，从下往上先是那天抽的真烟（暗的窗），
/// 再是点的空烟（亮的窗）。楼底下写着星期几、那天几根真的。
/// 右上角是比再往前的七天少了几根（开始用不到十四天没得比，不写）。点一栋，底下写那一天。
/// 早先上面还有一条虚线「以前一天几根」：不是每天都抽得一样多，用户说没意思，2026-12-31 拿掉了。
private struct WeekTile: View {
    let journal: Journal
    let now: Date
    /// 钱算哪一种（见 Money）。
    let currency: String
    /// 换记法以前、还是买烟的时候记的那几天：打开面板，改一笔、补一笔。
    let fix: (PurchaseDraft) -> Void
    /// 点了哪一天（从早到晚第几个）。
    @State private var picked: Int? = StatsView.previewPick.flatMap { $0 < 7 ? 6 - $0 : nil }

    private static let real = Color(hex: 0xD6684A).opacity(0.62)
    private static let blank = Color(hex: 0xFFD58E)
    private static let wall = Color(hex: 0x0A0A14).opacity(0.55)

    var body: some View {
        // 最近七天，从早到晚，最后一个是今天
        let days = journal.recentDays(7, now: now)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                PageLabel(tr("这七天"))
                Spacer(minLength: 8)
                // 比再往前的七天少了几根（多了是负的）；没得比的不写
                if let change = journal.weekChange(now: now) {
                    Text(WeekTile.words(change))
                        .font(.footnote)
                        .foregroundStyle(change > 0 ? PageLook.gold : PageLook.dim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            GeometryReader { proxy in
                Canvas { context, size in
                    draw(days, context, size: size)
                }
                .contentShape(Rectangle())
                .onTapGesture { location in
                    let index = Int(location.x / (proxy.size.width / CGFloat(max(days.count, 1))))
                    if days.indices.contains(index) {
                        picked = picked == index ? nil : index
                        Haptics.select()
                    }
                }
            }
            .frame(height: 132)
            .accessibilityHidden(true)
            HStack(spacing: 0) {
                ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                    column(day, isToday: index == days.count - 1)
                        .frame(maxWidth: .infinity)
                }
            }
            if let picked, days.indices.contains(picked) {
                DayLine(day: days[picked], purchases: journal.purchases(on: days[picked].date), currency: currency,
                        price: journal.profile.nextPrice, fix: fix)
            } else {
                legend
            }
        }
        .pageCard()
    }

    /// 右上角那一句。
    private static func words(_ change: Int) -> String {
        if change > 0 {
            return tr("比前七天少了 %@ 根", String(change))
        }
        return change < 0 ? tr("比前七天多了 %@ 根", String(-change)) : tr("跟前七天一样多")
    }

    /// 楼底下：星期几、那天几根真的。还没记起来的、买烟的时候记的那些天不知道抽了几根，写一道杠，不写 0。
    private func column(_ day: DayRecord, isToday: Bool) -> some View {
        let isKnown = day.isTracked && day.isLogged && (day.light == nil || day.realSmokes > 0)
        return VStack(spacing: 3) {
            Text(isToday ? tr("今天") : day.date.formatted(.dateTime.weekday(.abbreviated).locale(AppLanguage.locale)))
                .font(.caption2)
                .foregroundStyle(isToday ? PageLook.gold : PageLook.faint)
            Text(isKnown ? String(day.realSmokes) : "–")
                .font(Theme.serif(16, .regular))
                .monospacedDigit()
                .foregroundStyle(isToday ? PageLook.glow : PageLook.ink)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }

    /// 最底下：哪种窗是哪种烟。
    private var legend: some View {
        HStack(spacing: 14) {
            key(WeekTile.real, tr("真的"))
            key(WeekTile.blank, tr("空的"))
            Spacer(minLength: 8)
            PageNote(tr("点一栋，看那一天"))
                .fixedSize()
        }
    }

    private func key(_ color: Color, _ title: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(color)
                .frame(width: 10, height: 8)
            Text(title)
                .font(.caption)
                .foregroundStyle(PageLook.dim)
        }
    }

    private func draw(_ days: [DayRecord], _ context: GraphicsContext, size: CGSize) {
        let ground: CGFloat = size.height - 3
        // 最高的那栋有几层：这七天里最多的那天
        let most = max(days.map { $0.realSmokes + $0.resisted }.max() ?? 0, 2)
        let rows = CGFloat((most + 1) / 2)
        // 一层多高：平常 11，抽得多的人楼太高，就压矮
        let floor: CGFloat = min(11, (ground - 14) / rows)
        let wide: CGFloat = 11
        let gap: CGFloat = 3
        let slot: CGFloat = size.width / CGFloat(max(days.count, 1))
        // 亮着的窗带一点光晕，跟顶上那座城里的窗是一个样子
        var lights = context
        lights.addFilter(.shadow(color: Color(hex: 0xFFC470).opacity(0.8), radius: 2.5))

        context.fill(Path(CGRect(x: 0, y: ground + 2, width: size.width, height: 1)), with: .color(Color.white.opacity(0.14)))

        for (index, day) in days.enumerated() {
            let middle: CGFloat = slot * (CGFloat(index) + 0.5)
            let left: CGFloat = middle - wide - gap / 2
            let across: CGFloat = wide * 2 + gap + 8
            guard day.isTracked else {
                // 开始用以前：只有个架子
                let frame = CGRect(x: left - 4, y: ground - 2 * floor - 3, width: across, height: 2 * floor + 5)
                context.stroke(Path(roundedRect: frame.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 3),
                               with: .color(Color.white.opacity(0.14)), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                continue
            }
            let total = day.realSmokes + day.resisted
            let top: CGFloat = ground - CGFloat((total + 1) / 2) * floor
            let block = CGRect(x: left - 4, y: top - 3, width: across, height: ground - top + 5)
            if total > 0 {
                context.fill(Path(roundedRect: block, cornerRadius: 3), with: .color(WeekTile.wall))
            }
            for number in 0..<total {
                let x: CGFloat = left + CGFloat(number % 2) * (wide + gap)
                let y: CGFloat = ground - CGFloat(number / 2 + 1) * floor + floor * 0.16
                let pane = Path(roundedRect: CGRect(x: x, y: y, width: wide, height: floor * 0.68), cornerRadius: 1.6)
                if number < day.realSmokes {
                    context.fill(pane, with: .color(WeekTile.real))
                } else {
                    lights.fill(pane, with: .color(WeekTile.blank))
                }
            }
            if index == picked {
                context.stroke(Path(roundedRect: block.insetBy(dx: -2, dy: -2), cornerRadius: 4),
                               with: .color(Color.white.opacity(0.85)), lineWidth: 1)
            }
        }
    }
}

// MARK: - 这个月

/// 一个月的月历：一天一格，一格像一扇窗，灯从底下亮起来（DayPane）。今天套一圈白；开始用以前的、还没到的日子只有一个淡淡的日期。
/// 抽一根记一根的那些天：格子里的大字是那天抽了几根真烟，左上角的小字是几号；抽得越少，灯亮得越高。
/// 买烟的时候记的那些天：买了烟的那天暗着、画一个小烟盒（不发红：不罚老实记的人）；没买的日子亮着，隔得越久越亮（PackBalance.light）。
/// 点一格，底下写那一天（买烟的在这里改、补）。最底下三个数是这个月的：买了几包（抽的真烟）、花在烟上的钱
/// （照记下的实算，不是估的）、点的空烟。
/// 换月份：顶上两个箭头、在格子上左右划；点标题看一整年，十二栋小楼，点哪栋进哪个月；翻远了有一句「回到今天」。
/// 2026-12-30 改的：早先最早只能翻到开始用的那个月，刚装上的人两个箭头都是灰的，用户说「日历上面只有12月」。
private struct MonthTile: View {
    let journal: Journal
    let now: Date
    /// 钱算哪一种（见 Money）。
    let currency: String
    /// 打开面板，改一笔买烟、补一笔。
    let fix: (PurchaseDraft) -> Void
    /// 翻到了哪个月（那个月的 1 号）。没翻过是 nil，看的就是这个月。
    @State private var turned: Date? = StatsView.previewCalendar == "next"
        ? Calendar.current.date(byAdding: .month, value: 1, to: .now) : nil
    /// 点开了标题，看一整年。
    @State private var showsYear = StatsView.previewCalendar == "year"
    /// 点了哪一天（那天的零点）。
    @State private var picked: Date? = StatsView.previewPick.flatMap {
        Calendar.current.date(byAdding: .day, value: -$0, to: Calendar.current.startOfDay(for: .now))
    }

    var body: some View {
        let calendar = Calendar.current
        let span = journal.monthSpan(now: now, calendar: calendar)
        let this = MonthTile.first(of: now, calendar)
        let shown = min(max(turned.map { MonthTile.first(of: $0, calendar) } ?? this, span.lowerBound), span.upperBound)
        VStack(alignment: .leading, spacing: 0) {
            head(shown, in: span, calendar)
            if showsYear {
                year(shown, in: span, this: this, calendar)
                    .transition(.opacity)
            } else {
                month(shown, in: span, calendar)
                    .transition(.opacity)
            }
            if !calendar.isDate(shown, equalTo: this, toGranularity: showsYear ? .year : .month) {
                Button(tr("回到今天")) {
                    turn(to: nil)
                }
                .buttonStyle(.plain)
                .font(.footnote)
                .foregroundStyle(PageLook.gold)
                .frame(maxWidth: .infinity, minHeight: 40)
                .padding(.bottom, -10)
            }
        }
        .pageCard()
    }

    /// 那个月的 1 号零点。
    private static func first(of date: Date, _ calendar: Calendar) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
    }

    /// 换到那个月（nil 是这个月）。
    private func turn(to month: Date?) {
        withAnimation(.easeInOut(duration: 0.2)) {
            turned = month
            picked = nil
        }
        Haptics.select()
    }

    /// 往前（-1）、往后（1）翻一个月，看着一整年的时候翻一年。翻不过去了是 nil。
    private func next(_ step: Int, from shown: Date, in span: ClosedRange<Date>, _ calendar: Calendar) -> Date? {
        guard let to = calendar.date(byAdding: showsYear ? .year : .month, value: step, to: shown) else { return nil }
        if showsYear {
            // 那一年只要有一个月翻得到就行，落在翻得到的那一头
            let near = min(max(to, span.lowerBound), span.upperBound)
            return calendar.isDate(near, equalTo: to, toGranularity: .year) ? near : nil
        }
        return span.contains(to) ? to : nil
    }

    /// 顶上：两边两个箭头，当中是哪年哪月；点它看一整年，再点一下回来。
    private func head(_ shown: Date, in span: ClosedRange<Date>, _ calendar: Calendar) -> some View {
        let format = showsYear ? Date.FormatStyle.dateTime.year() : Date.FormatStyle.dateTime.year().month(.wide)
        return HStack(spacing: 0) {
            arrow("chevron.left", showsYear ? tr("上一年") : tr("上个月"), to: next(-1, from: shown, in: span, calendar))
            Button {
                withAnimation(.easeInOut(duration: 0.25)) {
                    showsYear.toggle()
                    picked = nil
                }
                Haptics.select()
            } label: {
                HStack(spacing: 8) {
                    Text(shown.formatted(format.locale(AppLanguage.locale)))
                        .font(Theme.serif(20, .regular))
                        .tracking(Ink.tracking(20, 0.04))
                        .monospacedDigit()
                        .foregroundStyle(PageLook.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(PageLook.gold)
                        .rotationEffect(.degrees(showsYear ? 180 : 0))
                }
                .frame(maxWidth: .infinity, minHeight: 36)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(showsYear ? tr("回到一个月") : tr("看一整年"))
            arrow("chevron.right", showsYear ? tr("下一年") : tr("下个月"), to: next(1, from: shown, in: span, calendar))
        }
        .padding(.horizontal, -4)
        .padding(.top, -2)
    }

    private func arrow(_ name: String, _ title: String, to month: Date?) -> some View {
        Button {
            turn(to: month)
        } label: {
            Image(systemName: name)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(PageLook.ink)
                .frame(width: 36, height: 36)
                .background(Color.white.opacity(0.07), in: Circle())
                .overlay {
                    Circle().strokeBorder(Color.white.opacity(0.1), lineWidth: 1)
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .opacity(month == nil ? 0.3 : 1)
        .disabled(month == nil)
        .accessibilityLabel(title)
    }

    /// 一个月：星期几、一格一格的日子、点中那一天的一行、三个数。在上面左右划也能换月份。
    private func month(_ shown: Date, in span: ClosedRange<Date>, _ calendar: Calendar) -> some View {
        let days = journal.month(containing: shown, now: now, calendar: calendar)
        return VStack(alignment: .leading, spacing: 0) {
            weekdays(calendar)
                .padding(.top, 12)
            grid(days, calendar: calendar)
                .padding(.top, 8)
            if let picked, let day = days.first(where: { $0.date == picked }) {
                DayLine(day: day, purchases: journal.purchases(on: picked, calendar: calendar), currency: currency,
                        price: journal.profile.nextPrice, canAdd: journal.logStyle == .packs, fix: fix)
                    .padding(.top, 14)
            }
            PageRule()
                .padding(.top, 16)
            if days.contains(where: \.isTracked) {
                totals(days)
                    .padding(.top, 14)
            } else {
                // 一天都没记的月份：没有数可写，说一声为什么是空的
                Text(shown > now ? tr("还没到这个月") : tr("那时候还没开始记"))
                    .font(.footnote)
                    .foregroundStyle(PageLook.dim)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 16)
            }
        }
        .contentShape(Rectangle())
        // 横着划才算；竖着的还是滚这一页
        .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { drag in
            let x = drag.translation.width, y = drag.translation.height
            guard abs(x) > 60, abs(x) > abs(y) * 2,
                  let to = next(x > 0 ? -1 : 1, from: shown, in: span, calendar) else { return }
            turn(to: to)
        })
    }

    /// 一整年：十二栋小楼，一天一扇窗，抽得越少越亮。点一栋进那个月。
    private func year(_ shown: Date, in span: ClosedRange<Date>, this: Date, _ calendar: Calendar) -> some View {
        let months = journal.year(containing: shown, now: now, calendar: calendar)
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)
        let all = months.flatMap { $0 }
        return VStack(alignment: .leading, spacing: 0) {
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(months.indices, id: \.self) { index in
                    let first = months[index].first?.date ?? shown
                    let title = first.formatted(.dateTime.month(.wide).locale(AppLanguage.locale))
                    Button {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            showsYear = false
                        }
                        turn(to: first)
                    } label: {
                        MonthBlock(title: title, days: months[index], lead: MonthTile.lead(first, calendar),
                                   usual: usual, isNow: first == this)
                    }
                    .buttonStyle(.plain)
                    .disabled(!span.contains(first))
                    .accessibilityLabel(title)
                    .accessibilityValue(MonthTile.sum(months[index]))
                }
            }
            .padding(.top, 16)
            PageRule()
                .padding(.top, 16)
            totals(all)
                .padding(.top, 14)
        }
    }

    /// 以前平均一天几根（以前一个星期买几包折过来的）：抽一根记一根的那些天，灯亮多高对着它。
    private var usual: Double {
        max(1, journal.profile.rate * Double(journal.profile.packSize))
    }

    /// 念给旁白听的：这个月买了几包，或者抽了几根。
    private static func sum(_ days: [DayRecord]) -> String {
        let bought = days.reduce(0) { $0 + $1.bought }
        return bought > 0 ? tr("买了 %@", PackCount.text(bought))
            : tr("真的") + " " + String(days.reduce(0) { $0 + $1.realSmokes })
    }

    /// 1 号前面空几格。
    private static func lead(_ first: Date, _ calendar: Calendar) -> Int {
        (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
    }

    /// 星期几那一行：从手机上设的一周头一天排起。
    private func weekdays(_ calendar: Calendar) -> some View {
        var named = calendar
        named.locale = AppLanguage.locale
        let symbols = named.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { index in
                Text(symbols.isEmpty ? "" : symbols[(first + index + 7) % symbols.count])
                    .font(.caption2)
                    .foregroundStyle(PageLook.faint)
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private func grid(_ days: [DayRecord], calendar: Calendar) -> some View {
        let lead = days.first.map { MonthTile.lead($0.date, calendar) } ?? 0
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
        return LazyVGrid(columns: columns, spacing: 7) {
            ForEach(0..<lead, id: \.self) { _ in
                Color.clear
                    .frame(height: 40)
            }
            ForEach(days, id: \.date) { day in
                cell(day, calendar: calendar)
            }
        }
    }

    @ViewBuilder
    private func cell(_ day: DayRecord, calendar: Calendar) -> some View {
        let number = calendar.component(.day, from: day.date)
        if day.isTracked {
            let isToday = calendar.isDate(day.date, inSameDayAs: now)
            Button {
                picked = picked == day.date ? nil : day.date
                Haptics.select()
            } label: {
                Group {
                    if let light = day.light {
                        shopped(day, number: number, light: light)
                    } else {
                        smoked(day, number: number)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .overlay {
                    if isToday || picked == day.date {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.white.opacity(isToday ? 0.9 : 0.5), lineWidth: 1.5)
                            .padding(-3)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(day.date.formatted(.dateTime.month().day().locale(AppLanguage.locale)))
            .accessibilityValue(!day.isLogged ? tr("那时候还没开始记")
                : day.light != nil && day.bought == 0 ? tr("没买烟") : MonthTile.sum([day]))
        } else {
            Text(String(number))
                .font(.caption)
                .foregroundStyle(PageLook.ink.opacity(0.2))
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .accessibilityHidden(true)
        }
    }

    /// 抽一根记一根的那天：抽了几根真烟，左上角是几号。
    private func smoked(_ day: DayRecord, number: Int) -> some View {
        // 比以前少了几成：灯亮多高看它。亮到一定程度，字换成深色才看得清
        let less: Double = 1 - min(1, Double(day.realSmokes) / usual)
        let isLit = less > 0.75
        return ZStack {
            Text(String(day.realSmokes))
                .font(Theme.serif(17, .regular))
                .monospacedDigit()
                .foregroundStyle(isLit ? Color(hex: 0x2A1C0C) : PageLook.ink.opacity(less > 0.4 ? 1 : 0.78))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.top, 8)
            corner(number, isLit ? Color(hex: 0x2A1C0C).opacity(0.62) : PageLook.ink.opacity(0.42))
        }
        .background {
            DayPane(less: less)
        }
    }

    /// 买烟的时候记的那天。买了烟：暗着，一个小烟盒（几包的写个数）；没买：亮着，当中是几号。
    private func shopped(_ day: DayRecord, number: Int, light: Double) -> some View {
        ZStack {
            if day.bought > 0 {
                HStack(alignment: .center, spacing: 2) {
                    PackMark(width: day.bought > 1 ? 12 : 13.5, color: PageLook.ink.opacity(0.74))
                    if day.bought > 1 {
                        Text(String(day.bought))
                            .font(Theme.serif(13, .regular))
                            .foregroundStyle(PageLook.ink.opacity(0.8))
                    }
                }
                .padding(.top, 8)
                corner(number, PageLook.ink.opacity(0.7))
            } else {
                Text(String(number))
                    .font(.system(size: 12))
                    .foregroundStyle(light > 0.6 ? Color(hex: 0x3A260E) : Color(hex: 0xFFF0D6).opacity(0.9))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background {
            if day.bought > 0 {
                let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
                shape
                    .fill(Color(hex: 0x0A0A14).opacity(0.34))
                    .overlay {
                        shape.strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                    }
            } else {
                DayPane(less: light)
            }
        }
    }

    /// 一格左上角的小字：几号。
    private func corner(_ number: Int, _ color: Color) -> some View {
        Text(String(number))
            .font(.system(size: 9))
            .foregroundStyle(color)
            .padding(.leading, 6)
            .padding(.top, 3)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// 最底下三个数：这个月（这一年）买了几包（或者抽的真烟）、花在烟上的钱、点的空烟。
    /// 两种记法都用过的那一段，跟「省下的钱」那张单子写同一个数（Journal.outlay）。
    private func totals(_ days: [DayRecord]) -> some View {
        let blank = days.reduce(0) { $0 + $1.resisted }
        let from = days.first?.date ?? now, last = days.last?.date ?? now
        let end = Calendar.current.date(byAdding: .day, value: 1, to: last) ?? last
        let outlay = journal.outlay(from: from, to: end, now: now)
        let items: [(String, String)] = [
            (outlay.style == .packs ? tr("买了几包") : tr("抽的真烟"), PackCount.exact(outlay.count)),
            (tr("花在烟上的钱"), StatsView.money(outlay.cost, currency)),
            (tr("点的空烟"), String(blank)),
        ]
        return HStack(alignment: .top, spacing: 10) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.1)
                        .font(Theme.serif(24, .regular))
                        .monospacedDigit()
                        .foregroundStyle(PageLook.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                    Text(item.0)
                        .font(.caption)
                        .foregroundStyle(PageLook.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// 一年里的一个月：一栋小楼，一天一扇窗，抽得越少（隔得越久没买）越亮；没记的日子是暗的。这个月套一圈白。
private struct MonthBlock: View {
    let title: String
    let days: [DayRecord]
    /// 1 号前面空几格。
    let lead: Int
    /// 以前平均一天几根。
    let usual: Double
    let isNow: Bool

    var body: some View {
        let isBlank = !days.contains(where: \.isTracked)
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(Theme.serif(14, .regular))
                .foregroundStyle(isBlank ? PageLook.faint : PageLook.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Canvas { context, size in
                let across: CGFloat = size.width / 7, down: CGFloat = size.height / 6, gap: CGFloat = 2.6
                for (index, day) in days.enumerated() {
                    let slot = lead + index
                    let pane = CGRect(x: CGFloat(slot % 7) * across + gap / 2, y: CGFloat(slot / 7) * down + gap / 2,
                                      width: across - gap, height: down - gap)
                    guard day.isTracked else {
                        context.fill(Path(roundedRect: pane, cornerRadius: 1.8), with: .color(.white.opacity(0.055)))
                        continue
                    }
                    let less: Double = if let light = day.light {
                        day.bought > 0 ? 0 : light
                    } else {
                        1 - min(1, Double(day.realSmokes) / usual)
                    }
                    if less > 0.5 {
                        // 亮着的，外面一圈光
                        let halo: Double = 0.22 * (less - 0.4)
                        for reach in [CGFloat(2.6), 1.3] {
                            context.fill(Path(roundedRect: pane.insetBy(dx: -reach, dy: -reach), cornerRadius: 1.8 + reach),
                                         with: .color(Color(hex: 0xFFBE69).opacity(halo)))
                        }
                    }
                    context.fill(Path(roundedRect: pane, cornerRadius: 1.8),
                                 with: .color(Color(hex: 0xFFD28C).opacity(0.13 + 0.87 * less)))
                }
            }
            .aspectRatio(84 / 57, contentMode: .fit)
        }
        .padding(9)
        .background {
            shape.fill(Color(hex: 0x0A0A14).opacity(isBlank ? 0 : 0.22))
        }
        .overlay {
            shape.strokeBorder(Color.white.opacity(isNow ? 0.75 : isBlank ? 0.05 : 0.08), lineWidth: 1)
        }
        .contentShape(shape)
    }
}

/// 月历上的一格：一扇窗。抽得越少（隔得越久没去买烟），灯从底下亮得越高、越亮；跟以前抽得一样多的那天只是暗着，不发红
/// （不罚老实记的人）。less 是那天比以前少了几成（买烟的时候记的是 PackBalance.light），0...1。
private struct DayPane: View {
    let less: Double

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        let much = 0.15 + 0.85 * less
        // 光照到多高（占这一格的几成；过了 1 就是照出了头，顶上也是亮的）
        let high = 0.3 + 1.1 * less
        let top: Double = high > 1 ? much * 0.6 * (high - 1) / (high * 0.4) : 0
        let glow: Double = less > 0.55 ? less - 0.45 : 0
        shape
            .fill(Color(hex: 0x787EAA).opacity(0.17))
            .overlay {
                shape.fill(LinearGradient(stops: [
                    .init(color: Color(hex: 0xFFD696).opacity(much), location: 0),
                    .init(color: Color(hex: 0xFABA64).opacity(much * 0.6), location: CGFloat(high * 0.6)),
                    .init(color: Color(hex: 0xFABA64).opacity(top), location: CGFloat(min(1, high))),
                ], startPoint: .bottom, endPoint: .top))
            }
            .shadow(color: Color(hex: 0xFFBE69).opacity(0.9 * glow), radius: CGFloat(11 * glow))
    }
}

// MARK: - 见闻、不对劲的事

/// 见闻和不对劲的事：平时各收成半块（一个数、几个小牌子），点一下，底下出来全部。
/// 「不对劲的事」碰上过一样才有：头一回是个意外，不提前说有这回事；没有它的时候见闻自己占一整行。
private struct Shelves: View {
    let journal: Journal
    @Binding var open: Shelf?

    var body: some View {
        let listed = journal.listedSightings(now: .now)
        let seen = listed.filter { journal.timesSeen($0) > 0 }
        let odd = journal.listedOddities, met = odd.filter { journal.timesMet($0) > 0 }
        VStack(spacing: PageLook.gap) {
            HStack(alignment: .top, spacing: PageLook.gap) {
                ShelfTile(title: tr("见闻"), have: seen.count, total: listed.count, icons: seen.map(\.icon),
                          isSecret: false, room: met.isEmpty ? 8 : 5, isOpen: open == .sightings) {
                    toggle(.sightings)
                }
                if !met.isEmpty {
                    ShelfTile(title: tr("不对劲的事"), have: met.count, total: odd.count,
                              icons: met.map(\.icon), isSecret: true, room: 5, isOpen: open == .oddities) {
                        toggle(.oddities)
                    }
                }
            }
            if open == .sightings {
                SightingsBoard(journal: journal, listed: listed)
                    .transition(.opacity)
            } else if open == .oddities, !met.isEmpty {
                OdditiesBoard(journal: journal, met: met)
                    .transition(.opacity)
            }
        }
    }

    private func toggle(_ shelf: Shelf) {
        withAnimation(.easeInOut(duration: 0.25)) {
            open = open == shelf ? nil : shelf
        }
        Haptics.select()
    }
}

/// 收着的半块：小标题、碰上了几样（大数字）和一共几样，底下一排小牌子。点一下打开、再点一下收起。
private struct ShelfTile: View {
    let title: String
    let have: Int
    let total: Int
    /// 碰上过的那几样的图标。
    let icons: [String]
    /// 没碰上的那些要不要瞒着：瞒着的是一个个问号（不对劲的事），不瞒的并成一个「+9」（见闻）。
    let isSecret: Bool
    /// 一排放得下几个牌子。
    let room: Int
    let isOpen: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Text(title)
                        .font(.footnote)
                        .tracking(Ink.tracking(13, 0.1))
                        .foregroundStyle(PageLook.dim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(PageLook.faint)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                        .accessibilityHidden(true)
                }
                (Text(String(have)).font(Theme.serif(40, .regular)).foregroundStyle(PageLook.ink)
                    + Text(verbatim: " / " + String(total)).font(Theme.serif(20, .regular)).foregroundStyle(PageLook.faint))
                    .monospacedDigit()
                    .lineLimit(1)
                    .padding(.top, 4)
                medals
                    .padding(.top, 10)
                    .accessibilityHidden(true)
            }
            .pageCard()
            .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOpen ? .isSelected : [])
    }

    /// 那一排小牌子：碰上过的在前面；剩下的，见闻并成一个「+几」，不对劲的事是一个个问号。
    private var medals: some View {
        let shown = Array(icons.prefix(isSecret ? room : room - 1))
        let left = max(0, total - shown.count)
        let blanks = isSecret ? min(left, room - shown.count) : 0
        let hasMore = !isSecret && left > 0
        let count = CGFloat(shown.count + blanks + (hasMore ? 1 : 0)), size = ShelfTile.medalSize
        return GeometryReader { proxy in
            // 一排放不下就叠得紧一点。不能照自己的宽把这半块撑开：两个半块一撑，整页都往两边顶出去，左右就没有边了
            HStack(spacing: min(-7, (proxy.size.width - size * count) / max(1, count - 1))) {
                ForEach(Array(shown.enumerated()), id: \.offset) { _, icon in
                    medal(isLit: true) {
                        Image(systemName: icon)
                            .font(.system(size: 14))
                    }
                }
                ForEach(0..<blanks, id: \.self) { _ in
                    medal(isLit: false) {
                        Image(systemName: "questionmark")
                            .font(.system(size: 11, weight: .semibold))
                    }
                }
                if hasMore {
                    medal(isLit: false) {
                        Text(verbatim: "+" + String(left))
                            .font(.system(size: 12))
                            .monospacedDigit()
                    }
                }
            }
        }
        .frame(height: size)
    }

    /// 一个小牌子多大。
    private static let medalSize: CGFloat = 34

    private func medal<Mark: View>(isLit: Bool, @ViewBuilder _ mark: () -> Mark) -> some View {
        mark()
            .foregroundStyle(isLit ? PageLook.gold : PageLook.faint)
            .frame(width: ShelfTile.medalSize, height: ShelfTile.medalSize)
            .background(Color(hex: isLit ? 0x2B2A3C : 0x20202E), in: Circle())
            .overlay {
                Circle().strokeBorder(Color(hex: 0x15151F), lineWidth: 1.5)
            }
    }
}

/// 见闻的全部：在窗边的时候窗外碰上过的小事，一样一个圆牌子。碰上过的亮着、角上是碰上过几次、底下写着是什么；
/// 没碰上过的只有一个虚线的圈。
private struct SightingsBoard: View {
    let journal: Journal
    let listed: [Sighting]

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            LazyVGrid(columns: columns, alignment: .center, spacing: 12) {
                ForEach(listed, id: \.self) { sighting in
                    cell(sighting, times: journal.timesSeen(sighting))
                }
            }
            PageNote(tr("在窗边的时候，窗外碰上的事。有的要多来几次才碰得上，有的只在高铁、飞机的窗外才有。"))
        }
        .pageCard()
    }

    private func cell(_ sighting: Sighting, times: Int) -> some View {
        let isSeen = times > 0
        return VStack(spacing: 6) {
            ZStack {
                if isSeen {
                    Circle()
                        .fill(PageLook.gold.opacity(0.14))
                    Image(systemName: sighting.icon)
                        .font(.system(size: 19))
                        .foregroundStyle(PageLook.gold)
                } else {
                    Circle()
                        .strokeBorder(Color.white.opacity(0.2), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
            }
            .frame(width: 46, height: 46)
            .overlay(alignment: .topTrailing) {
                if isSeen {
                    Text(String(times))
                        .font(Theme.serif(11))
                        .monospacedDigit()
                        .foregroundStyle(PageLook.ink.opacity(0.85))
                        .padding(.horizontal, 4)
                        .frame(minWidth: 17, minHeight: 17)
                        .background(Color(hex: 0x2B2A3C), in: Capsule())
                        .offset(x: 5, y: -3)
                }
            }
            // 没碰上的不写字，留一行的空，一排才对得齐
            Text(isSeen ? sighting.title : " ")
                .font(.caption2)
                .foregroundStyle(PageLook.ink)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isSeen ? sighting.title : tr("还没碰上"))
        .accessibilityValue(isSeen ? String(times) : "")
    }
}

/// 「不对劲的事」的全部：偶尔有一根烟出过的那几样（Oddity）。碰上过的写名字和次数；没碰上的只有几个问号，
/// 不说是什么（知道还有，不知道是什么）。
private struct OdditiesBoard: View {
    let journal: Journal
    /// 碰上过的那几样。
    let met: [Oddity]

    var body: some View {
        let left = journal.listedOddities.count - met.count
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(met.enumerated()), id: \.element) { index, oddity in
                if index > 0 {
                    PageRule()
                }
                row(oddity, times: journal.timesMet(oddity))
            }
            if left > 0 {
                PageRule()
                unmet(left)
            }
            PageNote(tr("有的烟抽着抽着，有一点不对劲。碰上了才知道是什么。"))
                .padding(.top, 8)
        }
        .pageCard()
    }

    /// 碰上过的一样：图标、名字、碰上过几次。
    private func row(_ oddity: Oddity, times: Int) -> some View {
        HStack(spacing: 12) {
            Image(systemName: oddity.icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(PageLook.gold)
                .frame(width: 24)
            Text(oddity.title)
                .font(.subheadline)
                .foregroundStyle(PageLook.ink)
            Spacer(minLength: 8)
            Text(String(times))
                .font(Theme.serif(15, .regular))
                .monospacedDigit()
                .foregroundStyle(PageLook.dim)
        }
        .frame(minHeight: 42)
        .accessibilityElement(children: .combine)
    }

    /// 还没碰上的几样并成一行：几个问号，不说是什么。
    private func unmet(_ count: Int) -> some View {
        HStack(spacing: 9) {
            ForEach(0..<count, id: \.self) { _ in
                Image(systemName: "questionmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(PageLook.faint)
            }
            Spacer(minLength: 8)
            Text(tr("还没碰上"))
                .font(.footnote)
                .foregroundStyle(PageLook.faint)
        }
        .padding(.leading, 6)
        .frame(minHeight: 42)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 身体在恢复

/// 身体在恢复：离上一根真烟过了多久，身体走到哪一步了（世界卫生组织公布的那几个节点，见 Recovery）。
/// 平时只说正在走的那一步：一个圆环是这一步走了几成，旁边是多久、身体怎么样；底下八个点是一共八步走到第几步。
/// 点一下，底下出来全部八步（左边一栏是多久，右边是身体怎么样了）。抽了真烟，这里从那一根重新算起。
private struct RecoveryTile: View {
    /// 离上一根真烟过了多久（秒）。
    let elapsed: TimeInterval
    /// 八步全列出来了没有（云端截最底下那一张的时候开着）。
    @State private var showsAll = PreviewScreen.requested == .statsMore

    var body: some View {
        let all = Recovery.allCases
        let next = Recovery.next(elapsed: elapsed)
        let reached = all.filter { elapsed >= $0.after }.count
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) {
                    showsAll.toggle()
                }
                Haptics.select()
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    head(reached: reached, count: all.count)
                    summary(next ?? all[all.count - 1], isDone: next == nil)
                        .padding(.top, 14)
                    dots(reached: reached, count: all.count)
                        .padding(.top, 18)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            if showsAll {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(all, id: \.self) { stage in
                        row(stage, isReached: elapsed >= stage.after, isNext: stage == next)
                    }
                }
                .padding(.top, 22)
                .transition(.opacity)
            }
            PageNote(tr("从上一根真烟算起。这是一般的情况，不是医疗建议；身体上的事请问医生。"))
                .padding(.top, 14)
            // 来源要点得开（审核 1.4.1）：只写一句「来源：某某」的，别的 App 被拒过
            Link(destination: HealthSource.recovery.url) {
                HStack(spacing: 4) {
                    Text(tr("来源：世界卫生组织"))
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 9, weight: .semibold))
                        .accessibilityHidden(true)
                }
                .font(.caption)
                .foregroundStyle(PageLook.gold)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .accessibilityHint(tr("在浏览器里打开"))
        }
        .pageCard()
    }

    /// 顶上那一行：小标题，右边是走到第几步，和一个开合的小箭头。
    private func head(reached: Int, count: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            PageLabel(tr("身体在恢复"))
            Spacer(minLength: 8)
            Text(String(reached) + " / " + String(count))
                .font(Theme.serif(17, .regular))
                .monospacedDigit()
                .foregroundStyle(PageLook.ink)
            Image(systemName: "chevron.down")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(PageLook.faint)
                .rotationEffect(.degrees(showsAll ? 180 : 0))
                .accessibilityHidden(true)
        }
    }

    /// 正在走的那一步：圆环是走了几成，旁边是多久、身体怎么样。都到了的话是最后一步，圆环是满的。
    private func summary(_ stage: Recovery, isDone: Bool) -> some View {
        HStack(spacing: 16) {
            GoldRing(share: isDone ? 1 : stage.progress(elapsed: elapsed), width: 7)
                .frame(width: 84, height: 84)
            VStack(alignment: .leading, spacing: 3) {
                Text(isDone ? tr("已经到了") : tr("下一步"))
                    .font(.caption)
                    .foregroundStyle(PageLook.dim)
                Text(stage.span)
                    .font(Theme.serif(26, .regular))
                    .monospacedDigit()
                    .foregroundStyle(PageLook.glow)
                Text(stage.title)
                    .font(.subheadline)
                    .foregroundStyle(PageLook.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    /// 八个点连成一条线：到了的是实心的，正在走的是一个金圈，还没到的是暗圈。
    private func dots(reached: Int, count: Int) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { index in
                if index > 0 {
                    Rectangle()
                        .fill(index <= reached ? PageLook.gold.opacity(0.55) : Color.white.opacity(0.14))
                        .frame(height: 1.5)
                }
                dot(isReached: index < reached, isNext: index == reached)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func dot(isReached: Bool, isNext: Bool) -> some View {
        if isReached {
            Circle()
                .fill(PageLook.gold)
                .frame(width: 12, height: 12)
                .shadow(color: PageLook.gold.opacity(0.6), radius: 4)
        } else {
            Circle()
                .strokeBorder(isNext ? PageLook.gold : Color.white.opacity(0.22), lineWidth: 1.5)
                .frame(width: 12, height: 12)
        }
    }

    /// 「多久」那一栏的字。
    private func when(_ stage: Recovery) -> Text {
        Text(stage.span)
            .font(.subheadline.weight(.semibold))
            .monospacedDigit()
    }

    /// 最宽的那个「多久」（看不见，只占地方）：左边那一栏照它来，每一行都靠右对齐，中英文都不用另外量。
    private var widest: some View {
        ZStack {
            ForEach(Recovery.allCases, id: \.self) { stage in
                when(stage)
                    .fixedSize()
            }
        }
        .hidden()
        .accessibilityHidden(true)
    }

    /// 全部列出来的时候的一步：左边是多久，当中是圆点和往下连的线，右边是身体怎么样了。
    private func row(_ stage: Recovery, isReached: Bool, isNext: Bool) -> some View {
        let isLast = stage == Recovery.allCases.last
        return HStack(alignment: .top, spacing: 10) {
            widest.overlay(alignment: .topTrailing) {
                when(stage)
                    .foregroundStyle(isReached ? PageLook.gold : (isNext ? PageLook.ink : PageLook.faint))
                    .fixedSize()
            }
            VStack(spacing: 0) {
                marker(isReached: isReached, isNext: isNext)
                if !isLast {
                    Rectangle()
                        .fill(isReached ? PageLook.gold.opacity(0.45) : Color.white.opacity(0.12))
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                }
            }
            .frame(width: 18)
            .accessibilityHidden(true)
            Text(stage.title)
                .font(.subheadline)
                .foregroundStyle(isReached || isNext ? PageLook.ink : PageLook.faint)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, isLast ? 0 : 16)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        // 当中那条线跟右边的文字一样高
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isReached ? tr("已经到了") : "")
    }

    /// 圆点：到了的是实心的勾，正在走的是一个亮圈，还没到的是暗圈。
    @ViewBuilder
    private func marker(isReached: Bool, isNext: Bool) -> some View {
        if isReached {
            Image(systemName: "checkmark")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(PageLook.night)
                .frame(width: 18, height: 18)
                .background(PageLook.gold, in: Circle())
        } else {
            Circle()
                .strokeBorder(isNext ? PageLook.gold : Color.white.opacity(0.2), lineWidth: 2)
                .frame(width: 18, height: 18)
        }
    }
}

extension Recovery {
    /// 离上一根真烟多久。照世界卫生组织的写法，有的是一段时间。
    var span: String {
        switch self {
        case .pulse: tr("20 分钟")
        case .monoxide: tr("12 小时")
        case .circulation: tr("2–12 周")
        case .breathing: tr("1–9 个月")
        case .heart: tr("1 年")
        case .stroke: tr("5–15 年")
        case .lung: tr("10 年")
        case .heartFull: tr("15 年")
        }
    }

    /// 到了这一步，身体怎么样了。
    var title: String {
        switch self {
        case .pulse: tr("心率和血压降下来")
        case .monoxide: tr("血液里的一氧化碳降到正常水平")
        case .circulation: tr("血液循环改善，肺功能增强")
        case .breathing: tr("咳嗽和气短减轻")
        case .heart: tr("得冠心病的风险降到吸烟者的一半左右")
        case .stroke: tr("中风的风险降到和不吸烟的人一样")
        case .lung: tr("得肺癌的风险降到吸烟者的一半左右")
        case .heartFull: tr("得冠心病的风险和不吸烟的人一样")
        }
    }
}

// MARK: - 一天里什么时候抽

/// 一天里什么时候抽：左边一个 24 小时的钟面，一个钟点一根往外伸的短杠，越长越多；
/// 记录够多了，最多的那一根烧起来，右边写上是几点到几点。
/// 记过真烟的，短杠画的是真烟，里面一圈金色的点是点空烟的钟点（越大越多）；一根真烟都没记过，短杠画的是空烟（早先的样子）。
private struct ClockTile: View {
    /// 真烟：24 个数，下标是几点。
    let real: [Int]
    /// 空烟：24 个数。
    let empty: [Int]
    /// 真烟最多的钟点；记得太少是 nil。
    let realPeak: Int?
    /// 最容易想抽（点空烟最多）的钟点；记得太少是 nil。
    let emptyPeak: Int?

    /// 短杠画的是不是真烟。
    private var showsReal: Bool {
        real.contains { $0 > 0 }
    }

    private var peak: Int? {
        showsReal ? realPeak : emptyPeak
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            PageLabel(showsReal ? tr("一天里什么时候抽") : tr("一天里什么时候想抽"))
            HStack(spacing: 14) {
                dial
                    .frame(width: 168, height: 168)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 10) {
                    if let peak {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(showsReal ? tr("真烟最多的时候") : tr("最容易想抽的时候"))
                                .font(.footnote)
                                .foregroundStyle(PageLook.dim)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(ClockTile.span(peak))
                                .font(Theme.serif(24, .regular))
                                .monospacedDigit()
                                .foregroundStyle(PageLook.glow)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                        .accessibilityElement(children: .combine)
                    } else {
                        PageNote(showsReal ? tr("再多记几次，就能看出哪个钟点抽得最多")
                            : tr("再多记几次，就能看出什么时候最容易想抽"))
                    }
                    if showsReal, empty.contains(where: { $0 > 0 }) {
                        PageNote(tr("里面一圈金色的点，是点空烟的钟点"))
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .pageCard()
    }

    /// 钟面：0 点在正上方，顺时针一圈是一天。
    private var dial: some View {
        Canvas { context, size in
            let middle = CGPoint(x: size.width / 2, y: size.height / 2)
            // 外面留一圈写 0、6、12、18
            let outer: CGFloat = min(size.width, size.height) / 2 - 15
            let inner: CGFloat = outer * (showsReal ? 0.52 : 0.46)
            let counts = showsReal ? real : empty
            let most = CGFloat(max(counts.max() ?? 0, 1))
            let mostBlank = CGFloat(max(empty.max() ?? 0, 1))

            for hour in 0..<24 {
                let count = hour < counts.count ? counts[hour] : 0
                let angle: CGFloat = (CGFloat(hour) + 0.5) / 24 * 2 * .pi - .pi / 2
                let length: CGFloat = count > 0 ? max(6, (outer - inner) * CGFloat(count) / most) : 2
                let from = CGPoint(x: middle.x + cos(angle) * inner, y: middle.y + sin(angle) * inner)
                let reach: CGFloat = inner + length
                let to = CGPoint(x: middle.x + cos(angle) * reach, y: middle.y + sin(angle) * reach)
                var spoke = Path()
                spoke.move(to: from)
                spoke.addLine(to: to)
                let style = StrokeStyle(lineWidth: showsReal ? 4 : 5, lineCap: .round)
                if hour == peak {
                    // 最多的那一根：烧着的颜色，带一圈光
                    var glow = context
                    glow.addFilter(.shadow(color: Color(hex: 0xFF7A45).opacity(0.9), radius: 6))
                    glow.stroke(spoke, with: .color(Color(hex: 0xFF7A45)), style: style)
                } else {
                    let lit: Color = showsReal ? Color(hex: 0xDE7C5E).opacity(0.6) : PageLook.gold.opacity(0.85)
                    context.stroke(spoke, with: .color(count > 0 ? lit : Color.white.opacity(0.14)), style: style)
                }
                // 里面一圈：这个钟点点过空烟，一个金色的点，越多越大
                let blank = hour < empty.count ? empty[hour] : 0
                if showsReal, blank > 0 {
                    let share: CGFloat = CGFloat(blank) / mostBlank
                    let radius: CGFloat = 1.3 + 2 * share
                    let ring: CGFloat = inner - 8
                    let spot = CGRect(x: middle.x + cos(angle) * ring - radius, y: middle.y + sin(angle) * ring - radius,
                                      width: radius * 2, height: radius * 2)
                    context.fill(Path(ellipseIn: spot), with: .color(Color(hex: 0xFFD58E).opacity(0.5 + 0.5 * Double(share))))
                }
            }

            for hour in [0, 6, 12, 18] {
                let angle: CGFloat = CGFloat(hour) / 24 * 2 * .pi - .pi / 2
                let reach: CGFloat = outer + 9
                let spot = CGPoint(x: middle.x + cos(angle) * reach, y: middle.y + sin(angle) * reach)
                let label = Text(String(hour)).font(.caption2).foregroundStyle(PageLook.faint)
                context.draw(label, at: spot)
            }

            if let peak {
                let label = Text(String(format: "%02d:00", peak)).font(Theme.serif(showsReal ? 14 : 16, .regular))
                    .foregroundStyle(PageLook.ink)
                context.draw(label, at: middle)
            } else {
                context.draw(Text(Image(systemName: "clock")).font(.system(size: 18)).foregroundStyle(PageLook.faint),
                             at: middle)
            }
        }
    }

    /// 比如「15:00–16:00」。
    private static func span(_ hour: Int) -> String {
        String(format: "%02d:00–%02d:00", hour, (hour + 1) % 24)
    }
}

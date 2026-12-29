import SwiftUI

/// 「记录」：一打开，大半屏是那座城（天色是没抽真烟的日子走到哪了，第 30 天日出；亮着的窗是忍住的次数，
/// 你点亮的那些窗点开能看是哪一晚），天数的大数字直接写在城上；底下露着一块「今天忍住的次数」。
/// 往上划，城虚成后面的一片光，上面是一块块玻璃：抽完以后的回答、最近五周（一周一栋楼，一层一天）、
/// 见闻和不对劲的事（各半块，点开看全部）、身体在恢复、一天里什么时候最想抽。
/// 抽了真烟也在这里记一笔（按钮就在「今天」那一块底下）。
/// 顺序是 2026-12-22 调的：只有这个 App 才答得了的那一样（点完一根空的，还想不想抽）往上放，
/// 钱是照「以前一天几根」估出来的，放在那几个数的最后，不当头一样。
/// 样子是 2026-12-30 的第二版（见 PageStyle）。版式在 prototype/pages/v2.html。
struct StatsView: View {
    @Environment(Store.self) private var store
    @State private var confirmingRealSmoke = false
    /// 往上滚了没有：滚了，状态栏那一截盖上。
    @State private var isScrolled = false
    /// 见闻、不对劲的事点开了哪一样（云端截最底下那一张的时候开着见闻）。
    @State private var shelf: Shelf? = PreviewScreen.requested == .statsMore ? .sightings : nil
    /// 去「窗边」、去「设置」（底下那条 Dock）。
    let go: (RootTab) -> Void

    var body: some View {
        let journal = store.journal
        let now = Date.now
        PageFrame(scenery: journal.scenery(place: .rooftop, now: now), current: .stats, isScrolled: isScrolled,
                  go: go) { space in
            ScrollView {
                VStack(spacing: 0) {
                    NightHero(journal: journal, now: now, height: space.heroHeight)
                    VStack(spacing: PageLook.gap) {
                        tiles(journal, now: now)
                    }
                    .padding(.horizontal, PageLook.side)
                    .padding(.top, 14)
                    .padding(.bottom, space.dockRoom)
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
        .confirmationDialog(tr("记一根真烟？"), isPresented: $confirmingRealSmoke, titleVisibility: .visible) {
            Button(tr("记下来"), role: .destructive) {
                store.addRealSmoke()
            }
            Button(tr("取消"), role: .cancel) {}
        } message: {
            // 圣诞那几天下的是雪
            Text(Christmas.isOn(.now) ? tr("今晚会下一场大雪。亮过的窗、熬过的日子都还在。")
                : tr("今晚会下一场雨。亮过的窗、熬过的日子都还在。"))
        }
    }

    /// 城底下那一块块玻璃。
    @ViewBuilder
    private func tiles(_ journal: Journal, now: Date) -> some View {
        // 少抽的烟和省的钱是照以前一天抽几根算出来的，跟点了多少根空的没关系
        TodayTile(today: journal.resistedCount(on: now), rest: [
            (tr("一共忍住的次数"), String(journal.resistedCount)),
            (tr("比以前少抽的烟"), String(Int(journal.cigarettesAvoided(now: now)))),
            (tr("省下的钱"), Money.text(journal.moneySaved(now: now))),
        ])
        // 天色、身体恢复、省的钱都靠这一笔：放在数字底下，不用往下翻
        Button(tr("我抽了一根真烟")) {
            confirmingRealSmoke = true
        }
        .buttonStyle(GlassButtonStyle())
        if journal.undoableRealSmoke(now: now) != nil {
            // 刚记下的那一根，十分钟里能撤：手滑记错了，天色、身体恢复、省的钱都跟着变，得有一条退路
            HStack(spacing: 8) {
                Text(tr("刚记了一根真烟。"))
                    .foregroundStyle(PageLook.dim)
                Button(tr("记错了，撤销")) {
                    store.undoRealSmoke()
                }
                .foregroundStyle(PageLook.gold)
            }
            .font(.footnote)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 2)
        }
        if let rate = journal.reliefRate {
            // 「现在还想抽吗」攒下来的回答：点一根空的到底有没有用，看这个
            CravingTile(counts: journal.cravingCounts, rate: rate)
        }
        WeekStreet(days: journal.recentDays(35, now: now))
        Shelves(journal: journal, open: $shelf)
        RecoveryTile(elapsed: journal.sinceLastSmoke(now: now))
        if journal.resistedCount > 0 {
            ClockTile(counts: journal.resistedByHour(), peak: journal.peakHour())
        }
    }

    /// 云端截图时这一页一打开停在哪：平时是 nil（从顶上开始）。
    private static var previewAnchor: UnitPoint? {
        switch PreviewScreen.requested {
        case .statsMiddle: UnitPoint.center
        case .statsMore: UnitPoint.bottom
        default: nil
        }
    }
}

/// 收着的那两样：点开一样，底下出来全部。
private enum Shelf {
    case sightings, oddities
}

// MARK: - 顶上那座城

/// 顶上的全景：窗边看出去的那座城（跟「窗边」是同一座，横着看得宽一点），铺满屏幕的宽，从屏幕最顶上画起，
/// 底下一点点化进后面那片虚的光里。
/// 天色是没抽真烟的日子走到哪了，第 30 天日出；亮着的窗是忍住的次数；刚开始的头三天和抽了真烟的那天在下雨。
/// 写在城上的：左下是没抽真烟的日子有多少天（这一页最大的字），右下是离天亮还有几天，底下一条线是这三十天走到哪了（DawnTrack）。
/// 你点亮的那些窗（每忍住一次一扇）点一下，城底下出来那一根留下的几行（WindowNote）：哪一晚、在哪、什么风、
/// 几口、碰上了什么；还能一根一根往前翻。
private struct NightHero: View {
    let journal: Journal
    let now: Date
    /// 那座城占多高。
    let height: CGFloat
    /// 点开的是第几扇你的窗。
    @State private var picked: Int?

    var body: some View {
        let scenery = journal.scenery(place: .rooftop, now: now)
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

    /// 天数那个大数字多大：矮的手机上跟着小。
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

    /// 写在城上面的：多少天、离天亮几天，底下那条线；最底下一行小字说窗能点。
    private func foot(lit: Int) -> some View {
        let days = journal.cleanDays(now: now)
        return VStack(spacing: 0) {
            VStack(spacing: 16) {
                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(String(days))
                            .font(Theme.serif(numeral, .regular))
                            .monospacedDigit()
                            .foregroundStyle(PageLook.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            // 这么大的字上下自带一截空，收掉一点，说明才挨得上
                            .padding(.top, -numeral * 0.18)
                            .padding(.bottom, -numeral * 0.14)
                        // 头一天是 0（当天不算）：说一声过了今晚就算，不然只有一个干巴巴的 0
                        Text(journal.isFirstDay(now: now) ? tr("没抽真烟的日子，过了今晚算头一天") : tr("没抽真烟的日子"))
                            .font(.subheadline)
                            .foregroundStyle(PageLook.ink.opacity(0.92))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                    Spacer(minLength: 0)
                    dawn(journal.daysToDawn(now: now))
                }
                DawnTrack(days: days)
            }
            // 两个角上也有你的窗：点开一扇的时候数字淡下去，圈出来的那扇才看得见
            .opacity(picked == nil ? 1 : 0.3)
            .allowsHitTesting(false)
            if lit > 0 {
                hint(lit)
            }
        }
        .shadow(color: .black.opacity(0.55), radius: 10, y: 1)
        .padding(.horizontal, 24)
        .padding(.bottom, 10)
    }

    /// 最底下那一行：说一声窗能点；窗很小，不想找的话从最近的一根看起。
    private func hint(_ lit: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(tr("点一扇亮着的窗，看是哪一晚点亮的"))
                .foregroundStyle(PageLook.dim)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            Button(tr("看最近的一根")) {
                withAnimation(.easeInOut(duration: 0.25)) {
                    picked = lit - 1
                }
            }
            .foregroundStyle(PageLook.gold)
            .fixedSize()
        }
        .font(.footnote)
        .padding(.top, 12)
        // 点开了一扇就先收起来（地方留着，底下的东西不跳）
        .opacity(picked == nil ? 1 : 0)
        .allowsHitTesting(picked == nil)
    }

    /// 右下角：离天亮还有几天；亮了以后是一个太阳。
    @ViewBuilder
    private func dawn(_ toDawn: Int) -> some View {
        if toDawn > 0 {
            VStack(alignment: .trailing, spacing: 4) {
                Text(String(toDawn))
                    .font(Theme.serif(32, .regular))
                    .monospacedDigit()
                    .foregroundStyle(PageLook.ink)
                Text(tr("离天亮的天数"))
                    .font(.footnote)
                    .foregroundStyle(PageLook.ink.opacity(0.72))
            }
            .accessibilityElement(children: .combine)
        } else {
            HStack(spacing: 6) {
                Image(systemName: "sun.max.fill")
                    .foregroundStyle(PageLook.gold)
                Text(tr("天亮了"))
                    .foregroundStyle(PageLook.ink)
            }
            .font(.subheadline.weight(.semibold))
            .accessibilityElement(children: .combine)
        }
    }
}

/// 三十天那条线：从下雨的夜里走到日出。走过的那一段亮着，走到哪是一个光点；
/// 线上四个小记号是天色变的那几天：下雨、月亮出来（第 7 天）、天边变白（第 14 天）、日出（第 30 天）。
/// 只是给眼睛看的：天数、离天亮几天上面都写着。
private struct DawnTrack: View {
    /// 没抽真烟的日子有几天。
    let days: Int

    /// 一共走多少天。
    private static let span = 30.0
    /// 记号：在第几天上、画哪个。头一个是下雨的那三天，画在当中。
    private static let marks: [(day: Double, icon: String)] = [(1.6, "cloud.rain"), (7, "moon"), (14, "sunrise")]

    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width
            // 线在哪一行
            let rail: CGFloat = proxy.size.height - 6
            let gone = min(max(Double(days) / DawnTrack.span, 0), 1)
            let at: CGFloat = wide * CGFloat(gone)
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
                ForEach(DawnTrack.marks, id: \.day) { mark in
                    icon(mark.icon, isPast: Double(days) >= mark.day)
                        .position(x: wide * CGFloat(mark.day / DawnTrack.span), y: rail - 15)
                }
                icon("sun.max", isPast: gone >= 1)
                    .position(x: wide - 8, y: rail - 15)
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

// MARK: - 今天

/// 「今天」那一块：今天忍住的次数是这一块最大的字，旁边五扇窗、忍住几次亮几扇；
/// 底下一排三个数：一共忍住的次数、比以前少抽的烟、省下的钱。
private struct TodayTile: View {
    let today: Int
    /// 底下那三样：说明和数字。
    let rest: [(String, String)]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    PageLabel(tr("今天忍住的次数"))
                    Text(String(today))
                        .font(Theme.serif(66, .regular))
                        .monospacedDigit()
                        .foregroundStyle(PageLook.glow)
                        .shadow(color: PageLook.gold.opacity(0.35), radius: 14)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.top, -6)
                        .padding(.bottom, -12)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 8)
                HStack(spacing: 6) {
                    ForEach(0..<5, id: \.self) { index in
                        pane(isLit: index < today)
                    }
                }
                .padding(.bottom, 5)
                .accessibilityHidden(true)
            }
            PageRule()
                .padding(.top, 14)
            HStack(alignment: .top, spacing: 10) {
                ForEach(Array(rest.enumerated()), id: \.offset) { _, item in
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
            .padding(.top, 14)
        }
        .pageCard()
    }

    /// 一扇窗：亮着的是暖的一块光，没亮的只有个框。
    @ViewBuilder
    private func pane(isLit: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 3, style: .continuous)
        if isLit {
            shape
                .fill(LinearGradient(colors: [Color(hex: 0xFFE3AE), Color(hex: 0xF5B55C)], startPoint: .top,
                                     endPoint: .bottom))
                .frame(width: 20, height: 27)
                .shadow(color: Color(hex: 0xFFBE69).opacity(0.6), radius: 7)
        } else {
            shape
                .fill(Color.white.opacity(0.07))
                .overlay {
                    shape.strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                }
                .frame(width: 20, height: 27)
        }
    }
}

// MARK: - 抽完以后的回答

/// 一个金色的圆环：走了几成亮几成，带一圈淡淡的光。
private struct GoldRing: View {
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

// MARK: - 最近五周

/// 最近五周：一周一栋楼，一层是一天。每栋楼最底下一层是那周的头一天，最右边那栋的顶层是今天。
/// 一层五扇窗，那天忍住几次就亮几扇（五次以上整层亮、更亮一点）；抽了真烟的那一层窗照样亮着、暗一点，左边一道红；
/// 开始戒以前的日子只有个架子。点一层，底下写着是哪天；没点的时候是今天。
private struct WeekStreet: View {
    /// 最近 35 天，从早到晚。
    let days: [DayRecord]
    /// 点了哪一天（days 的下标）；nil 是今天。
    @State private var picked: Int?

    private static let floors = 7
    private static let windows = 5
    private static let floorHeight: CGFloat = 17
    /// 楼顶上还要留出一点地方：天线、水箱。
    private static let roofRoom: CGFloat = 18
    private static let wall = Color(hex: 0x0C0C16).opacity(0.72)
    private static let dark = Color.white.opacity(0.05)
    private static let ember = Color(hex: 0xFF7A45)

    var body: some View {
        let chosen = min(picked ?? days.count - 1, days.count - 1)
        VStack(alignment: .leading, spacing: 12) {
            PageLabel(tr("最近五周"))
            GeometryReader { proxy in
                Canvas { context, size in
                    draw(context, size: size, chosen: chosen)
                }
                .contentShape(Rectangle())
                .onTapGesture { location in
                    if let index = index(at: location, size: proxy.size) {
                        picked = index
                        Haptics.select()
                    }
                }
            }
            .frame(height: CGFloat(WeekStreet.floors) * WeekStreet.floorHeight + WeekStreet.roofRoom + 4)
            .accessibilityHidden(true)
            if days.indices.contains(chosen) {
                detail(days[chosen])
            }
            HStack(spacing: 6) {
                PageNote(tr("一层是一天，亮几扇就是那天忍住几次"))
                Spacer(minLength: 8)
                Rectangle()
                    .fill(WeekStreet.ember)
                    .frame(width: 3, height: 11)
                PageNote(tr("抽了真烟"))
                    .fixedSize()
            }
        }
        .pageCard()
    }

    /// 底下那一行：是哪天，那天忍住几次、抽了几根真烟。
    private func detail(_ day: DayRecord) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(day.date.formatted(.dateTime.month(.abbreviated).day().weekday(.abbreviated)
                                        .locale(AppLanguage.locale)))
                .font(Theme.serif(17, .regular))
                .foregroundStyle(PageLook.ink)
            Spacer(minLength: 8)
            if day.isTracked {
                count(tr("忍住"), day.resisted, PageLook.gold)
                if day.realSmokes > 0 {
                    count(tr("真烟"), day.realSmokes, WeekStreet.ember)
                }
            } else {
                Text(tr("还没开始"))
                    .font(.caption)
                    .foregroundStyle(PageLook.dim)
            }
        }
        .accessibilityElement(children: .combine)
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

    /// 第 week 栋楼占的那一格（左边在哪、多宽）。
    private func building(_ week: Int, width: CGFloat) -> (x: CGFloat, wide: CGFloat) {
        let slot = width / 5
        let wide = slot * 0.8
        return (slot * CGFloat(week) + (slot - wide) / 2, wide)
    }

    private func draw(_ context: GraphicsContext, size: CGSize, chosen: Int) {
        let ground = size.height - 2
        let floorHeight = WeekStreet.floorHeight
        // 亮着的窗带一点光晕，跟顶上那座城里的窗是一个样子
        var lights = context
        lights.addFilter(.shadow(color: Color(hex: 0xFFC470).opacity(0.6), radius: 3))
        context.fill(Path(CGRect(x: 0, y: ground, width: size.width, height: 1)), with: .color(Color.white.opacity(0.14)))
        for week in 0..<5 {
            let (x, wide) = building(week, width: size.width)
            let top = ground - CGFloat(WeekStreet.floors) * floorHeight
            drawRoof(context, week: week, x: x, wide: wide, top: top)
            for floor in 0..<WeekStreet.floors {
                let index = week * WeekStreet.floors + floor
                guard days.indices.contains(index) else { continue }
                let day = days[index]
                let y = ground - CGFloat(floor + 1) * floorHeight
                let slab = CGRect(x: x, y: y, width: wide, height: floorHeight)
                if !day.isTracked {
                    // 开始戒以前：只有个架子
                    context.stroke(Path(slab.insetBy(dx: 0.5, dy: 0.5)), with: .color(Color.white.opacity(0.14)),
                                   style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                    continue
                }
                context.fill(Path(slab), with: .color(WeekStreet.wall))
                drawWindows(context, lights: lights, day: day, slab: slab, seed: index)
                if day.realSmokes > 0 {
                    context.fill(Path(CGRect(x: x - 4, y: y + 2, width: 2.5, height: floorHeight - 4)),
                                 with: .color(WeekStreet.ember))
                }
                if index == chosen {
                    context.stroke(Path(roundedRect: slab.insetBy(dx: -1.5, dy: -0.5), cornerRadius: 2),
                                   with: .color(Color.white.opacity(0.85)), lineWidth: 1)
                }
            }
        }
    }

    /// 一层的五扇窗：忍住几次亮几扇，亮度各不一样；五次以上整层亮、更亮一点。
    /// 抽了真烟的那天，亮过的窗照样亮着，只是暗一点（那天在下雨），左边另有一道红（2026-12-22 改的：
    /// 早先整层全黑，白天忍住五次、晚上记了一根真烟，五扇窗一下子全灭，等于罚老实记的人，
    /// 也跟记真烟时说的「亮过的窗都还在」对不上）。lights 是带光晕的那支笔。
    private func drawWindows(_ context: GraphicsContext, lights: GraphicsContext, day: DayRecord, slab: CGRect,
                             seed: Int) {
        let gap: CGFloat = 3
        let count = WeekStreet.windows
        let wide = (slab.width - gap * CGFloat(count + 1)) / CGFloat(count)
        let lit = min(day.resisted, count)
        let dim: Double = day.realSmokes > 0 ? 0.6 : 1
        for k in 0..<count {
            let frame = CGRect(x: slab.minX + gap + CGFloat(k) * (wide + gap), y: slab.minY + 3.5, width: wide,
                               height: slab.height - 7)
            if k < lit {
                let glow = 0.65 + 0.35 * Noise.hash(Double(seed * 7 + k))
                let color = day.resisted > count ? Color(hex: 0xFFE0A8).opacity(dim)
                    : Color(hex: 0xFFCD7D).opacity(glow * dim)
                lights.fill(Path(frame), with: .color(color))
            } else {
                context.fill(Path(frame), with: .color(WeekStreet.dark))
            }
        }
    }

    /// 楼顶上的东西：每栋不一样（天线、水箱、斜顶……），最右边那栋（今天在的那栋）顶上一盏红灯。
    private func drawRoof(_ context: GraphicsContext, week: Int, x: CGFloat, wide: CGFloat, top: CGFloat) {
        let ink = WeekStreet.wall
        switch week {
        case 0:
            context.fill(Path(CGRect(x: x + wide * 0.3, y: top - 10, width: 1.5, height: 10)), with: .color(ink))
        case 1:
            context.fill(Path(CGRect(x: x + wide * 0.55, y: top - 7, width: wide * 0.3, height: 7)), with: .color(ink))
        case 2:
            context.fill(Path(CGRect(x: x + wide * 0.2, y: top - 9, width: wide * 0.26, height: 6)), with: .color(ink))
            context.fill(Path(CGRect(x: x + wide * 0.23, y: top - 3, width: 1.2, height: 3)), with: .color(ink))
            context.fill(Path(CGRect(x: x + wide * 0.42, y: top - 3, width: 1.2, height: 3)), with: .color(ink))
        case 3:
            var slope = Path()
            slope.move(to: CGPoint(x: x, y: top))
            slope.addLine(to: CGPoint(x: x + wide, y: top - 8))
            slope.addLine(to: CGPoint(x: x + wide, y: top))
            slope.closeSubpath()
            context.fill(slope, with: .color(ink))
        default:
            context.fill(Path(CGRect(x: x + wide * 0.62, y: top - 15, width: 1.5, height: 15)), with: .color(ink))
            context.fill(Path(ellipseIn: CGRect(x: x + wide * 0.62 - 1.5, y: top - 18, width: 4.5, height: 4.5)),
                         with: .color(WeekStreet.ember))
        }
    }

    /// 点在哪一层上（days 的下标）；点在楼和楼之间、楼顶上面不算。
    private func index(at point: CGPoint, size: CGSize) -> Int? {
        let ground = size.height - 2
        let week = Int(point.x / (size.width / 5))
        guard week >= 0, week < 5 else { return nil }
        let (x, wide) = building(week, width: size.width)
        guard point.x >= x - 4, point.x <= x + wide + 4 else { return nil }
        let floor = Int((ground - point.y) / WeekStreet.floorHeight)
        guard floor >= 0, floor < WeekStreet.floors else { return nil }
        let index = week * WeekStreet.floors + floor
        return days.indices.contains(index) ? index : nil
    }
}

// MARK: - 见闻、不对劲的事

/// 见闻和不对劲的事：平时各收成半块（一个数、几个小牌子），点一下，底下出来全部。
/// 「不对劲的事」碰上过一样才有：头一回是个意外，不提前说有这回事；没有它的时候见闻自己占一整行。
private struct Shelves: View {
    let journal: Journal
    @Binding var open: Shelf?

    /// 列出来的那几样见闻。雪橇一年只有圣诞那几天碰得上：没碰上过的话平时不列，不然那一格要空等一年。
    private var listed: [Sighting] {
        Sighting.allCases.filter { $0 != .sleigh || journal.timesSeen($0) > 0 || Christmas.isOn(.now) }
    }

    var body: some View {
        let listed = self.listed
        let seen = listed.filter { journal.timesSeen($0) > 0 }
        let met = Oddity.allCases.filter { journal.timesMet($0) > 0 }
        VStack(spacing: PageLook.gap) {
            HStack(alignment: .top, spacing: PageLook.gap) {
                ShelfTile(title: tr("见闻"), have: seen.count, total: listed.count, icons: seen.map(\.icon),
                          isSecret: false, room: met.isEmpty ? 8 : 5, isOpen: open == .sightings) {
                    toggle(.sightings)
                }
                if !met.isEmpty {
                    ShelfTile(title: tr("不对劲的事"), have: met.count, total: Oddity.allCases.count,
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
        return HStack(spacing: -7) {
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
            if !isSecret, left > 0 {
                medal(isLit: false) {
                    Text(verbatim: "+" + String(left))
                        .font(.system(size: 12))
                        .monospacedDigit()
                }
            }
        }
    }

    private func medal<Mark: View>(isLit: Bool, @ViewBuilder _ mark: () -> Mark) -> some View {
        mark()
            .foregroundStyle(isLit ? PageLook.gold : PageLook.faint)
            .frame(width: 34, height: 34)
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
        let left = Oddity.allCases.count - met.count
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
            PageNote(tr("从上一根真烟算起。来源：世界卫生组织。这是一般的情况，不是医疗建议。"))
                .padding(.top, 14)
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

// MARK: - 一天里什么时候想抽

/// 一天里什么时候想抽：左边一个 24 小时的钟面，一个钟点一根往外伸的短杠，越长次数越多；
/// 记录够多了，最容易想抽的那一根烧起来，右边写上是几点到几点。
private struct ClockTile: View {
    /// 24 个数，下标是几点。
    let counts: [Int]
    /// 最容易想抽的钟点；记录太少是 nil。
    let peak: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            PageLabel(tr("一天里什么时候想抽"))
            HStack(spacing: 14) {
                dial
                    .frame(width: 168, height: 168)
                    .accessibilityHidden(true)
                if let peak {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tr("最容易想抽的时候"))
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
                    PageNote(tr("再多记几次，就能看出什么时候最容易想抽"))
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
            let inner: CGFloat = outer * 0.46
            let most = CGFloat(max(counts.max() ?? 0, 1))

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
                let style = StrokeStyle(lineWidth: 5, lineCap: .round)
                if hour == peak {
                    // 最容易想抽的那一根：烧着的颜色，带一圈光
                    var glow = context
                    glow.addFilter(.shadow(color: Color(hex: 0xFF7A45).opacity(0.9), radius: 6))
                    glow.stroke(spoke, with: .color(Color(hex: 0xFF7A45)), style: style)
                } else {
                    let color: Color = count > 0 ? PageLook.gold.opacity(0.85) : Color.white.opacity(0.14)
                    context.stroke(spoke, with: .color(color), style: style)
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
                let label = Text(String(format: "%02d:00", peak)).font(Theme.serif(16, .regular))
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

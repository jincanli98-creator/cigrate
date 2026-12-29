import SwiftUI

/// 「记录」：顶上铺满的一幅城市全景，天色是没抽真烟的日子走到哪了（第 30 天日出），亮着的窗是忍住的次数，
/// 你点亮的那些窗点开能看是哪一晚；下面是忍住的次数、少抽的烟、省的钱，抽完以后的回答，
/// 最近五周（一周一栋楼，一层一天）、身体在恢复、见闻（窗外碰上的事）、一天里什么时候最想抽。
/// 抽了真烟也在这里记一笔（按钮就在那几个数字底下）。
/// 顺序是 2026-12-22 调的：只有这个 App 才答得了的那一样（点完一根空的，还想不想抽）往上放，
/// 钱是照「以前一天几根」估出来的，放在那几个数的最后，不当头一样。
/// 样子是 2026-12-29 重做的（见 PageStyle）：城市不放在盒子里，数字直接写在这一页上，今天的那个数最大；
/// 往下一块一块的只有一层淡底。版式在 prototype/pages/index.html。
struct StatsView: View {
    @Environment(Store.self) private var store
    @State private var confirmingRealSmoke = false
    /// 往下滚了没有：滚了，顶上那一行垫实。
    @State private var isScrolled = false
    /// 去「窗边」、去「设置」：这一页没有标签栏，靠顶上那一行小字。
    let go: (RootTab) -> Void

    var body: some View {
        let journal = store.journal
        let now = Date.now
        let answers = journal.cravingCounts
        GeometryReader { proxy in
            let top = proxy.safeAreaInsets.top
            // 整块屏幕多高：顶上那座城占一半多一点，矮的手机上跟着矮
            let tall: CGFloat = proxy.size.height + top + proxy.safeAreaInsets.bottom
            ZStack(alignment: .top) {
                ScrollView {
                    VStack(spacing: 0) {
                        NightHero(journal: journal, now: now, height: min(436, tall * 0.52))
                        VStack(alignment: .leading, spacing: 0) {
                            // 少抽的烟和省的钱是照以前一天抽几根算出来的，跟点了多少根空的没关系
                            Figures(today: String(journal.resistedCount(on: now)), rest: [
                                (tr("一共忍住的次数"), String(journal.resistedCount)),
                                (tr("比以前少抽的烟"), String(Int(journal.cigarettesAvoided(now: now)))),
                                (tr("省下的钱"), Money.text(journal.moneySaved(now: now))),
                            ])
                            .padding(.top, 30)
                            // 天色、身体恢复、省的钱都靠这一笔：放在数字底下，不用往下翻
                            Button(tr("我抽了一根真烟")) {
                                confirmingRealSmoke = true
                            }
                            .buttonStyle(StageButtonStyle(kind: .quiet, height: 48))
                            .padding(.top, 26)
                            if journal.undoableRealSmoke(now: now) != nil {
                                // 刚记下的那一根，十分钟里能撤：手滑记错了，天色、身体恢复、省的钱都跟着变，得有一条退路
                                HStack(spacing: 8) {
                                    Text(tr("刚记了一根真烟。"))
                                        .foregroundStyle(Theme.secondary)
                                    Button(tr("记错了，撤销")) {
                                        store.undoRealSmoke()
                                    }
                                    .foregroundStyle(Theme.amber)
                                }
                                .font(.footnote)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 12)
                            }
                            if let rate = journal.reliefRate {
                                // 「现在还想抽吗」攒下来的回答：点一根空的到底有没有用，看这个
                                PageRule()
                                    .padding(.top, 30)
                                CravingBlock(counts: answers, rate: rate)
                                    .padding(.top, 22)
                            }
                            VStack(spacing: 18) {
                                WeekStreet(days: journal.recentDays(35, now: now))
                                RecoveryCard(elapsed: journal.sinceLastSmoke(now: now))
                                SightingsCard(journal: journal)
                                if !journal.oddKinds.isEmpty {
                                    // 碰上过一样才有这一块：头一回是个意外，不提前说有这回事
                                    OdditiesCard(journal: journal)
                                }
                                if journal.resistedCount > 0 {
                                    ClockCard(counts: journal.resistedByHour(), peak: journal.peakHour())
                                }
                            }
                            .padding(.top, 30)
                        }
                        .padding(.horizontal, PageLook.side)
                        .padding(.bottom, 44)
                    }
                    .background(alignment: .top) {
                        ScrollMark(isScrolled: $isScrolled)
                    }
                }
                .coordinateSpace(.named(PageLook.space))
                // 云端截中间、截下半截的时候，一打开就停在那里
                .defaultScrollAnchor(StatsView.previewAnchor)
                PageBar(title: tr("记录"), other: tr("设置"), top: top, isSolid: isScrolled) {
                    go(.ritual)
                } onOther: {
                    go(.settings)
                }
            }
            .ignoresSafeArea(edges: .top)
            .modifier(PageArrival())
        }
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .tabBar)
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

    /// 云端截图时这一页一打开停在哪：平时是 nil（从顶上开始）。
    private static var previewAnchor: UnitPoint? {
        switch PreviewScreen.requested {
        case .statsMiddle: UnitPoint.center
        case .statsMore: UnitPoint.bottom
        default: nil
        }
    }
}

/// 顶上的全景：窗边看出去的那座城（跟「窗边」是同一座，横着看得宽一点），铺满屏幕的宽，底下一点点化进这一页。
/// 天色是没抽真烟的日子走到哪了，第 30 天日出；亮着的窗是忍住的次数；刚开始的头三天和抽了真烟的那天在下雨。
/// 左下角是没抽真烟的日子有多少天，右下角是离天亮还有几天，底下一条线是这三十天走到哪了（DawnTrack）。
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
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottom) {
                SkylineView(scenery: scenery, highlight: picked) { window in
                    withAnimation(.easeInOut(duration: 0.25)) {
                        picked = window == picked ? nil : window
                    }
                }
                veil
                foot
                    // 两个角上也有你的窗：点开一扇的时候数字淡下去，圈出来的那扇才看得见
                    .opacity(picked == nil ? 1 : 0.3)
            }
            .frame(height: height)
            .clipped()
            Group {
                if let picked, let smoke = journal.resist(lighting: picked) {
                    WindowNote(smoke: smoke, hasOlder: picked > 0, hasNewer: picked + 1 < lit) { step in
                        withAnimation(.easeInOut(duration: 0.25)) {
                            self.picked = picked + step
                        }
                    }
                    .padding(.top, 14)
                    .transition(.opacity)
                } else if lit > 0 {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(tr("点一扇亮着的窗，看是哪一晚点亮的"))
                            .foregroundStyle(Theme.secondary)
                            .accessibilityHidden(true)
                        Spacer(minLength: 0)
                        // 窗很小，不想找的话从最近的一根看起
                        Button(tr("看最近的一根")) {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                picked = lit - 1
                            }
                        }
                        .foregroundStyle(Theme.amber)
                    }
                    .font(.footnote)
                    .padding(.top, 12)
                }
            }
            .padding(.horizontal, PageLook.side)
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

    /// 盖在城上面的一层暗：两个下角压暗一点，上面的数字才看得清；最底下化进这一页的底色。
    private var veil: some View {
        ZStack {
            RadialGradient(colors: [Color(hex: 0x090705).opacity(0.82), Color(hex: 0x090705).opacity(0)],
                           center: .bottomLeading, startRadius: 0, endRadius: 300)
            RadialGradient(colors: [Color(hex: 0x090705).opacity(0.74), Color(hex: 0x090705).opacity(0)],
                           center: .bottomTrailing, startRadius: 0, endRadius: 230)
            LinearGradient(stops: [
                .init(color: Theme.background.opacity(0), location: 0.58),
                .init(color: Theme.background.opacity(0.5), location: 0.86),
                .init(color: Theme.background, location: 1),
            ], startPoint: .top, endPoint: .bottom)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// 写在城上面的：多少天、离天亮几天，底下那条线。
    private var foot: some View {
        let days = journal.cleanDays(now: now)
        return VStack(spacing: 14) {
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(String(days))
                        .font(Theme.serif(height > 400 ? 92 : 74, .regular))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text)
                        // 这么大的字底下自带一截空，收掉一点，说明才挨得上
                        .padding(.bottom, -10)
                    // 头一天是 0（当天不算）：说一声过了今晚就算，不然只有一个干巴巴的 0
                    Text(journal.isFirstDay(now: now) ? tr("没抽真烟的日子，过了今晚算头一天") : tr("没抽真烟的日子"))
                        .font(.subheadline)
                        .foregroundStyle(Theme.text.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                dawn(journal.daysToDawn(now: now))
            }
            DawnTrack(days: days)
        }
        .shadow(color: .black.opacity(0.6), radius: 9, y: 1)
        .padding(.horizontal, PageLook.side)
        .padding(.bottom, 16)
        .allowsHitTesting(false)
    }

    /// 右下角：离天亮还有几天；亮了以后是一个太阳。
    @ViewBuilder private func dawn(_ toDawn: Int) -> some View {
        if toDawn > 0 {
            VStack(alignment: .trailing, spacing: 3) {
                Text(String(toDawn))
                    .font(Theme.serif(30))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
                Text(tr("离天亮的天数"))
                    .font(.footnote)
                    .foregroundStyle(Theme.text.opacity(0.75))
            }
            .accessibilityElement(children: .combine)
        } else {
            HStack(spacing: 6) {
                Image(systemName: "sun.max.fill")
                    .foregroundStyle(Theme.amber)
                Text(tr("天亮了"))
                    .foregroundStyle(Theme.text)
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
                    .fill(Color.white.opacity(0.14))
                    .frame(width: wide, height: 2)
                    .position(x: wide / 2, y: rail)
                Capsule()
                    .fill(LinearGradient(colors: [Color(hex: 0x6E7FA6), Color(hex: 0xB99A7A), Theme.amber],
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
                    .fill(Color(hex: 0xFFE3B4))
                    .frame(width: 10, height: 10)
                    .shadow(color: Color(hex: 0xFFBE6E).opacity(0.8), radius: 5)
                    .position(x: min(max(at, 5), wide - 5), y: rail)
            }
        }
        .frame(height: 36)
        .accessibilityHidden(true)
    }

    private func icon(_ name: String, isPast: Bool) -> some View {
        Image(systemName: name)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(isPast ? Theme.amber : Color.white.opacity(0.4))
    }
}

/// 那几个数：今天忍住的次数最大，放左边；别的几样排在右边，一行一样。直接写在这一页上，没有盒子。
private struct Figures: View {
    let today: String
    /// 右边那几样：说明和数字。
    let rest: [(String, String)]

    var body: some View {
        HStack(alignment: .top, spacing: 22) {
            VStack(alignment: .leading, spacing: 0) {
                Text(today)
                    .font(Theme.serif(68, .regular))
                    .monospacedDigit()
                    .foregroundStyle(Color(hex: 0xFFDFAF))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.top, -12)
                    .padding(.bottom, -4)
                Text(tr("今天忍住的次数"))
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 118, alignment: .leading)
            .accessibilityElement(children: .combine)
            VStack(spacing: 0) {
                ForEach(Array(rest.enumerated()), id: \.offset) { index, item in
                    if index > 0 {
                        PageRule()
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(item.0)
                            .font(.footnote)
                            .foregroundStyle(Theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 4)
                        Text(item.1)
                            .font(Theme.serif(22))
                            .monospacedDigit()
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .layoutPriority(1)
                    }
                    .padding(.top, index == 0 ? 0 : 9)
                    .padding(.bottom, 9)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

/// 点完一根空的以后的回答：没那么想抽了的占几成，一条分成三段的横条，加每种回答的次数。
private struct CravingBlock: View {
    /// 不想了、好一点了、还是想各几次。
    let counts: [Int]
    /// 不想了和好一点了占多少。
    let rate: Double

    private static let colors = [Theme.amber, Theme.amber.opacity(0.5), Color(hex: 0x5C4B3D)]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .lastTextBaseline, spacing: 12) {
                PageLabel(tr("点完一根空的，没那么想抽了"))
                Spacer(minLength: 8)
                // 百分号小一点：两种界面语言都是数字在前
                (Text(String(Int((rate * 100).rounded()))).font(Theme.serif(46, .regular))
                    + Text(verbatim: "%").font(Theme.serif(24)).foregroundStyle(Ink.soft))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
                    .fixedSize()
            }
            .accessibilityElement(children: .combine)
            bar
                .padding(.top, 14)
            HStack(alignment: .top, spacing: 8) {
                legend(0, tr("不想了"))
                legend(1, tr("好一点了"))
                legend(2, tr("还是想"))
            }
            .padding(.top, 12)
        }
    }

    private func count(_ index: Int) -> Int {
        index < counts.count ? counts[index] : 0
    }

    /// 三段横条：每一段的宽度照次数分。
    private var bar: some View {
        let total = CGFloat(max(1, count(0) + count(1) + count(2)))
        let shown = [0, 1, 2].filter { count($0) > 0 }
        return GeometryReader { proxy in
            let gaps = CGFloat(max(0, shown.count - 1)) * 3
            let room: CGFloat = max(0, proxy.size.width - gaps)
            HStack(spacing: 3) {
                ForEach(shown, id: \.self) { index in
                    Capsule()
                        .fill(CravingBlock.colors[index])
                        .frame(width: room * CGFloat(count(index)) / total)
                }
            }
        }
        .frame(height: 10)
        .accessibilityHidden(true)
    }

    private func legend(_ index: Int, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(String(count(index)))
                .font(Theme.serif(20))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
            HStack(spacing: 6) {
                Circle()
                    .fill(CravingBlock.colors[index])
                    .frame(width: 7, height: 7)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// 一块里顶上那一行：左边小标题，右边可以有一个数（「4 / 13」）。
private struct BlockHead: View {
    let title: String
    var figure: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            PageLabel(title)
            Spacer(minLength: 8)
            if let figure {
                Text(figure)
                    .font(Theme.serif(17))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
            }
        }
    }
}

/// 一块里底下那一段小字的说明。
private struct BlockNote: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(Theme.secondary.opacity(0.85))
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// 身体恢复的时间线：离上一根真烟过了多久，身体走到哪一步了（世界卫生组织公布的那几个节点，见 Recovery）。
/// 左边一栏是多久，当中一条线，右边是身体怎么样了。到了的打勾，正在走的那一步带一条进度，还没到的暗着。
/// 抽了真烟，这里从那一根重新算起。
private struct RecoveryCard: View {
    /// 离上一根真烟过了多久（秒）。
    let elapsed: TimeInterval

    var body: some View {
        let next = Recovery.next(elapsed: elapsed)
        VStack(alignment: .leading, spacing: 14) {
            BlockHead(title: tr("身体在恢复"))
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Recovery.allCases, id: \.self) { stage in
                    row(stage, isReached: elapsed >= stage.after, isNext: stage == next)
                }
            }
            BlockNote(tr("从上一根真烟算起。来源：世界卫生组织。这是一般的情况，不是医疗建议。"))
        }
        .pageCard()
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

    /// 一步：左边是多久，当中是圆点和往下连的线，右边是身体怎么样了。
    private func row(_ stage: Recovery, isReached: Bool, isNext: Bool) -> some View {
        let isLast = stage == Recovery.allCases.last
        return HStack(alignment: .top, spacing: 10) {
            widest.overlay(alignment: .topTrailing) {
                when(stage)
                    .foregroundStyle(isReached ? Theme.amber : (isNext ? Theme.text : Theme.secondary.opacity(0.75)))
                    .fixedSize()
            }
            VStack(spacing: 0) {
                marker(isReached: isReached, isNext: isNext)
                if !isLast {
                    Rectangle()
                        .fill(isReached ? Theme.amber.opacity(0.45) : Theme.line)
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                }
            }
            .frame(width: 18)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(stage.title)
                    .font(.subheadline)
                    .foregroundStyle(isReached || isNext ? Theme.text : Theme.secondary.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
                if isNext {
                    bar(stage.progress(elapsed: elapsed))
                        .padding(.top, 8)
                }
            }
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
                .foregroundStyle(Theme.background)
                .frame(width: 18, height: 18)
                .background(Theme.amber, in: Circle())
        } else {
            Circle()
                .strokeBorder(isNext ? Theme.amber : Theme.line, lineWidth: 2)
                .frame(width: 18, height: 18)
        }
    }

    /// 正在走的那一步走了几成。
    private func bar(_ share: Double) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Theme.line)
                Capsule()
                    .fill(Theme.amber)
                    .frame(width: max(4, proxy.size.width * CGFloat(share)))
            }
        }
        .frame(height: 4)
        .accessibilityHidden(true)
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
    private static let wall = Color(hex: 0x2B2219)
    private static let dark = Color(hex: 0x140F0B)

    var body: some View {
        let chosen = min(picked ?? days.count - 1, days.count - 1)
        VStack(alignment: .leading, spacing: 12) {
            BlockHead(title: tr("最近五周"))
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
                BlockNote(tr("一层是一天，亮几扇就是那天忍住几次"))
                Spacer(minLength: 8)
                Rectangle()
                    .fill(Theme.ember)
                    .frame(width: 3, height: 11)
                BlockNote(tr("抽了真烟"))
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
                .font(Theme.serif(17))
                .foregroundStyle(Theme.text)
            Spacer(minLength: 8)
            if day.isTracked {
                count(tr("忍住"), day.resisted, Theme.amber)
                if day.realSmokes > 0 {
                    count(tr("真烟"), day.realSmokes, Theme.ember)
                }
            } else {
                Text(tr("还没开始"))
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func count(_ title: String, _ value: Int, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.secondary)
            Text(String(value))
                .font(Theme.serif(17))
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
        lights.addFilter(.shadow(color: Color(hex: 0xFFBE6E).opacity(0.5), radius: 2.5))
        context.fill(Path(CGRect(x: 0, y: ground, width: size.width, height: 1)), with: .color(Theme.line))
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
                    context.stroke(Path(slab.insetBy(dx: 0.5, dy: 0.5)), with: .color(Theme.line.opacity(0.6)),
                                   style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                    continue
                }
                context.fill(Path(slab), with: .color(WeekStreet.wall))
                drawWindows(context, lights: lights, day: day, slab: slab, seed: index)
                if day.realSmokes > 0 {
                    context.fill(Path(CGRect(x: x - 4, y: y + 2, width: 2.5, height: floorHeight - 4)),
                                 with: .color(Theme.ember))
                }
                if index == chosen {
                    context.stroke(Path(roundedRect: slab.insetBy(dx: -1.5, dy: -0.5), cornerRadius: 2),
                                   with: .color(Color.white.opacity(0.8)), lineWidth: 1)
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
                let glow = 0.6 + 0.4 * Noise.hash(Double(seed * 7 + k))
                let color = day.resisted > count ? Color(hex: 0xFFD89A).opacity(dim) : Theme.amber.opacity(glow * dim)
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
                         with: .color(Theme.ember))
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

/// 见闻：在窗边的时候窗外碰上过的小事，一样一个圆牌子。碰上过的亮着、角上是碰上过几次、底下写着是什么；
/// 没碰上过的只有一个虚线的圈。
private struct SightingsCard: View {
    let journal: Journal

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 4)

    /// 列出来的那几样。雪橇一年只有圣诞那几天碰得上：没碰上过的话平时不列，不然那一格要空等一年。
    private var listed: [Sighting] {
        Sighting.allCases.filter { $0 != .sleigh || journal.timesSeen($0) > 0 || Christmas.isOn(.now) }
    }

    var body: some View {
        let listed = self.listed
        let seen = listed.filter { journal.timesSeen($0) > 0 }.count
        VStack(alignment: .leading, spacing: 14) {
            BlockHead(title: tr("见闻"), figure: String(seen) + " / " + String(listed.count))
            LazyVGrid(columns: columns, alignment: .center, spacing: 12) {
                ForEach(listed, id: \.self) { sighting in
                    cell(sighting, times: journal.timesSeen(sighting))
                }
            }
            BlockNote(tr("在窗边的时候，窗外碰上的事。有的要多来几次才碰得上，有的只在高铁、飞机的窗外才有。"))
        }
        .pageCard()
    }

    private func cell(_ sighting: Sighting, times: Int) -> some View {
        let isSeen = times > 0
        return VStack(spacing: 6) {
            ZStack {
                if isSeen {
                    Circle()
                        .fill(Theme.amber.opacity(0.12))
                    Image(systemName: sighting.icon)
                        .font(.system(size: 19))
                        .foregroundStyle(Theme.amber)
                } else {
                    Circle()
                        .strokeBorder(Theme.secondary.opacity(0.28), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
            }
            .frame(width: 46, height: 46)
            .overlay(alignment: .topTrailing) {
                if isSeen {
                    Text(String(times))
                        .font(Theme.serif(11))
                        .monospacedDigit()
                        .foregroundStyle(Ink.soft)
                        .padding(.horizontal, 4)
                        .frame(minWidth: 17, minHeight: 17)
                        .background(Color(hex: 0x2A2018), in: Capsule())
                        .offset(x: 5, y: -3)
                }
            }
            // 没碰上的不写字，留一行的空，一排才对得齐
            Text(isSeen ? sighting.title : " ")
                .font(.caption2)
                .foregroundStyle(Theme.text)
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

/// 「不对劲的事」：偶尔有一根烟出过的那几样（Oddity）。碰上过的写名字和次数；没碰上的只有几个问号，
/// 不说是什么（知道还有，不知道是什么）。
private struct OdditiesCard: View {
    let journal: Journal

    var body: some View {
        let met = Oddity.allCases.filter { journal.timesMet($0) > 0 }
        let left = Oddity.allCases.count - met.count
        VStack(alignment: .leading, spacing: 0) {
            BlockHead(title: tr("不对劲的事"), figure: String(met.count) + " / " + String(Oddity.allCases.count))
                .padding(.bottom, 6)
            ForEach(Array(met.enumerated()), id: \.element) { index, oddity in
                if index > 0 {
                    PageRule()
                }
                row(oddity, times: journal.timesMet(oddity))
            }
            if left > 0 {
                if !met.isEmpty {
                    PageRule()
                }
                unmet(left)
            }
            BlockNote(tr("有的烟抽着抽着，有一点不对劲。碰上了才知道是什么。"))
                .padding(.top, 8)
        }
        .pageCard()
    }

    /// 碰上过的一样：图标、名字、碰上过几次。
    private func row(_ oddity: Oddity, times: Int) -> some View {
        HStack(spacing: 12) {
            Image(systemName: oddity.icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.amber)
                .frame(width: 24)
            Text(oddity.title)
                .font(.subheadline)
                .foregroundStyle(Theme.text)
            Spacer(minLength: 8)
            Text(String(times))
                .font(Theme.serif(15))
                .monospacedDigit()
                .foregroundStyle(Theme.secondary)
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
                    .foregroundStyle(Theme.secondary.opacity(0.5))
            }
            Spacer(minLength: 8)
            Text(tr("还没碰上"))
                .font(.footnote)
                .foregroundStyle(Theme.secondary.opacity(0.7))
        }
        .padding(.leading, 6)
        .frame(minHeight: 42)
        .accessibilityElement(children: .combine)
    }
}

/// 一天里什么时候想抽：一个 24 小时的钟面，一个钟点一根往外伸的短杠，越长次数越多；
/// 记录够多了，最容易想抽的那一根烧起来，中间写上是几点。
private struct ClockCard: View {
    /// 24 个数，下标是几点。
    let counts: [Int]
    /// 最容易想抽的钟点；记录太少是 nil。
    let peak: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            BlockHead(title: tr("一天里什么时候想抽"))
            ZStack {
                dial
                if let peak {
                    Text(String(format: "%02d:00", peak))
                        .font(Theme.serif(22))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text)
                } else {
                    Image(systemName: "clock")
                        .font(.system(size: 22))
                        .foregroundStyle(Theme.line)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 232)
            .accessibilityHidden(true)
            if let peak {
                HStack(alignment: .firstTextBaseline) {
                    PageLabel(tr("最容易想抽的时候"))
                    Spacer(minLength: 8)
                    Text(ClockCard.span(peak))
                        .font(Theme.serif(20))
                        .monospacedDigit()
                        .foregroundStyle(Theme.amber)
                }
                .accessibilityElement(children: .combine)
            } else {
                BlockNote(tr("再多记几次，就能看出什么时候最容易想抽"))
            }
        }
        .pageCard()
    }

    /// 钟面：0 点在正上方，顺时针一圈是一天。
    private var dial: some View {
        Canvas { context, size in
            let middle = CGPoint(x: size.width / 2, y: size.height / 2)
            // 外面留一圈写 0、6、12、18
            let outer: CGFloat = min(size.width, size.height) / 2 - 16
            let inner: CGFloat = outer * 0.44
            let most = CGFloat(max(counts.max() ?? 0, 1))

            let rim = CGRect(x: middle.x - inner + 9, y: middle.y - inner + 9, width: (inner - 9) * 2,
                             height: (inner - 9) * 2)
            context.stroke(Path(ellipseIn: rim), with: .color(Theme.line), lineWidth: 1)

            for hour in 0..<24 {
                let count = hour < counts.count ? counts[hour] : 0
                let angle: CGFloat = (CGFloat(hour) + 0.5) / 24 * 2 * .pi - .pi / 2
                let length: CGFloat = count > 0 ? max(7, (outer - inner) * CGFloat(count) / most) : 2
                let from = CGPoint(x: middle.x + cos(angle) * inner, y: middle.y + sin(angle) * inner)
                let reach: CGFloat = inner + length
                let to = CGPoint(x: middle.x + cos(angle) * reach, y: middle.y + sin(angle) * reach)
                var spoke = Path()
                spoke.move(to: from)
                spoke.addLine(to: to)
                let style = StrokeStyle(lineWidth: 6, lineCap: .round)
                if hour == peak {
                    // 最容易想抽的那一根：烧着的颜色，带一圈光
                    var glow = context
                    glow.addFilter(.shadow(color: Theme.ember.opacity(0.9), radius: 7))
                    glow.stroke(spoke, with: .color(Theme.ember), style: style)
                } else {
                    let color: Color = count > 0 ? Theme.amber.opacity(0.8) : Theme.line
                    context.stroke(spoke, with: .color(color), style: style)
                }
            }

            for hour in [0, 6, 12, 18] {
                let angle: CGFloat = CGFloat(hour) / 24 * 2 * .pi - .pi / 2
                let reach: CGFloat = outer + 10
                let spot = CGPoint(x: middle.x + cos(angle) * reach, y: middle.y + sin(angle) * reach)
                let label = Text(String(hour)).font(.caption2).foregroundStyle(Theme.secondary)
                context.draw(label, at: spot)
            }
        }
    }

    /// 比如「15:00–16:00」。
    private static func span(_ hour: Int) -> String {
        String(format: "%02d:00–%02d:00", hour, (hour + 1) % 24)
    }
}

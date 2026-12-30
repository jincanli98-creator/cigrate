import SwiftUI

/// 「记录」：顶上一幅城市的全景，天色是没抽真烟的日子走到哪了（第 30 天日出），亮着的窗是忍住的次数，
/// 你点亮的那些窗点开能看是哪一晚；下面是忍住的次数、少抽的烟、省的钱，抽完以后的回答，
/// 最近五周（一周一栋楼，一层一天）、身体在恢复、见闻（窗外碰上的事）、一天里什么时候最想抽。
/// 抽了真烟也在这里记一笔（按钮就在那几个数字底下）。
/// 顺序是 2026-12-22 调的：只有这个 App 才答得了的那一样（点完一根空的，还想不想抽）往上放，
/// 钱是照「以前一天几根」估出来的，放在四个数的最后，不当头一样。
struct StatsView: View {
    @Environment(Store.self) private var store
    @AppStorage(AppSettings.currency) private var currency = ""
    @State private var confirmingRealSmoke = false

    var body: some View {
        let journal = store.journal
        let now = Date.now
        let answers = journal.cravingCounts
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    NightHero(journal: journal, now: now)
                    // 少抽的烟和省的钱是照以前一天抽几根算出来的，跟点了多少根空的没关系
                    StatGrid(cells: [
                        (tr("今天忍住的次数"), String(journal.resistedCount(on: now))),
                        (tr("一共忍住的次数"), String(journal.resistedCount)),
                        (tr("比以前少抽的烟"), String(Int(journal.cigarettesAvoided(now: now)))),
                        (tr("省下的钱"), Money.text(journal.moneySaved(now: now), currency)),
                    ])
                    // 天色、身体恢复、省的钱都靠这一笔：放在数字底下，不用往下翻
                    Button(tr("我抽了一根真烟")) {
                        confirmingRealSmoke = true
                    }
                    .buttonStyle(OutlineButtonStyle())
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
                    }
                    if let rate = journal.reliefRate {
                        // 「现在还想抽吗」攒下来的回答：点一根空的到底有没有用，看这个
                        CravingCard(counts: answers, rate: rate)
                    }
                    WeekStreet(days: journal.recentDays(35, now: now))
                    RecoveryCard(elapsed: journal.sinceLastSmoke(now: now))
                    SightingsCard(journal: journal)
                    if !journal.oddKinds.isEmpty {
                        // 碰上过一样才有这张卡片：头一回是个意外，不提前说有这回事
                        OdditiesCard(journal: journal)
                    }
                    if journal.resistedCount > 0 {
                        ClockCard(counts: journal.resistedByHour(), peak: journal.peakHour())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
            }
            // 云端截中间、截下半截的时候，一打开就停在那里
            .defaultScrollAnchor(StatsView.previewAnchor)
            .background(PageGlow())
            .navigationTitle(tr("记录"))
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

/// 整页的底：深色上面，顶上透出一团火光。
private struct PageGlow: View {
    var body: some View {
        ZStack {
            Theme.background
            RadialGradient(colors: [Theme.ember.opacity(0.2), Theme.ember.opacity(0)],
                           center: UnitPoint(x: 0.5, y: 0.16), startRadius: 0, endRadius: 380)
        }
        .ignoresSafeArea()
    }
}

/// 顶上的全景：窗边看出去的那座城（跟「窗边」是同一座，横着看得宽一点）。天色是没抽真烟的日子走到哪了，
/// 第 30 天日出；亮着的窗是忍住的次数；刚开始的头三天和抽了真烟的那天在下雨。
/// 左下角是没抽真烟的日子有多少天，右上角是离天亮还有几天。
/// 你点亮的那些窗（每忍住一次一扇）点一下，城底下出来那一根留下的几行（WindowNote）：哪一晚、在哪、什么风、
/// 几口、碰上了什么；还能一根一根往前翻。
private struct NightHero: View {
    let journal: Journal
    let now: Date
    /// 点开的是第几扇你的窗。
    @State private var picked: Int?

    var body: some View {
        let scenery = journal.scenery(place: .rooftop, now: now)
        // 有窗可以点开的有几根
        let lit = min(journal.resistedCount, MyWindows.count)
        VStack(alignment: .leading, spacing: 8) {
            SkylineView(scenery: scenery, highlight: picked) { window in
                withAnimation(.easeInOut(duration: 0.25)) {
                    picked = window == picked ? nil : window
                }
            }
            .frame(height: 250)
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(String(journal.cleanDays(now: now)))
                        .font(Theme.serif(64))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text)
                    // 头一天是 0（当天不算）：说一声过了今晚就算，不然只有一个干巴巴的 0
                    Text(journal.isFirstDay(now: now) ? tr("没抽真烟的日子，过了今晚算头一天") : tr("没抽真烟的日子"))
                        .font(.subheadline)
                        .foregroundStyle(Theme.text.opacity(0.85))
                }
                .shadow(color: .black.opacity(0.75), radius: 8, y: 1)
                // 左下角也有你的窗：点开一扇的时候数字淡下去，圈出来的那扇才看得见
                .opacity(picked == nil ? 1 : 0.3)
                .padding(.horizontal, 18)
                .padding(.bottom, 14)
                .allowsHitTesting(false)
                .accessibilityElement(children: .combine)
            }
            .overlay(alignment: .topTrailing) {
                dawn(journal.daysToDawn(now: now))
                    .padding(.horizontal, 13)
                    .padding(.vertical, 8)
                    .background(Color.black.opacity(0.36), in: RoundedRectangle(cornerRadius: 14))
                    .padding(12)
                    .allowsHitTesting(false)
                    .accessibilityElement(children: .combine)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
            if let picked, let smoke = journal.resist(lighting: picked) {
                WindowNote(smoke: smoke, hasOlder: picked > 0, hasNewer: picked + 1 < lit) { step in
                    withAnimation(.easeInOut(duration: 0.25)) {
                        self.picked = picked + step
                    }
                }
                .padding(.top, 4)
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
                .padding(.horizontal, 4)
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

    /// 右上角：离天亮还有几天；亮了以后是一个太阳。
    @ViewBuilder private func dawn(_ toDawn: Int) -> some View {
        if toDawn > 0 {
            VStack(alignment: .trailing, spacing: 0) {
                Text(String(toDawn))
                    .font(Theme.serif(22))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
                Text(tr("离天亮的天数"))
                    .font(.caption)
                    .foregroundStyle(Theme.text.opacity(0.8))
            }
        } else {
            HStack(spacing: 6) {
                Image(systemName: "sun.max.fill")
                    .foregroundStyle(Theme.amber)
                Text(tr("天亮了"))
                    .foregroundStyle(Theme.text)
            }
            .font(.subheadline.weight(.semibold))
        }
    }
}

/// 四个数并在一张卡片里：两行两列，中间细线隔开。数字用衬线字。
private struct StatGrid: View {
    /// 说明和数字，顺序是左上、右上、左下、右下。
    let cells: [(String, String)]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                cell(0)
                line.frame(width: 1)
                cell(1)
            }
            line.frame(height: 1)
            HStack(spacing: 0) {
                cell(2)
                line.frame(width: 1)
                cell(3)
            }
        }
        // 一排两格一样高（英文的说明有的一行、有的两行）
        .fixedSize(horizontal: false, vertical: true)
        .card()
    }

    private var line: some View {
        Rectangle().fill(Theme.line.opacity(0.7))
    }

    private func cell(_ index: Int) -> some View {
        let item = index < cells.count ? cells[index] : ("", "")
        return VStack(alignment: .leading, spacing: 0) {
            Text(item.0)
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
            // 说明行数不一样时，数字都贴着底对齐
            Spacer(minLength: 8)
            Text(item.1)
                .font(Theme.serif(30))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(16)
        .accessibilityElement(children: .combine)
    }
}

/// 身体恢复的时间线：离上一根真烟过了多久，身体走到哪一步了（世界卫生组织公布的那几个节点，见 Recovery）。
/// 到了的打勾，正在走的那一步带一条进度，还没到的暗着。抽了真烟，这里从那一根重新算起。
private struct RecoveryCard: View {
    /// 离上一根真烟过了多久（秒）。
    let elapsed: TimeInterval

    var body: some View {
        let next = Recovery.next(elapsed: elapsed)
        VStack(alignment: .leading, spacing: 14) {
            Text(tr("身体在恢复"))
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Recovery.allCases, id: \.self) { stage in
                    row(stage, isReached: elapsed >= stage.after, isNext: stage == next)
                }
            }
            Text(tr("从上一根真烟算起。来源：世界卫生组织。这是一般的情况，不是医疗建议。"))
                .font(.caption)
                .foregroundStyle(Theme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .card()
    }

    /// 一步：左边是圆点和往下连的线，右边是多久、身体怎么样了。
    private func row(_ stage: Recovery, isReached: Bool, isNext: Bool) -> some View {
        let isLast = stage == Recovery.allCases.last
        return HStack(alignment: .top, spacing: 12) {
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
            VStack(alignment: .leading, spacing: 3) {
                Text(stage.span)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(isReached ? Theme.amber : (isNext ? Theme.text : Theme.secondary))
                Text(stage.title)
                    .font(.subheadline)
                    .foregroundStyle(isReached || isNext ? Theme.text : Theme.secondary.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
                if isNext {
                    bar(stage.progress(elapsed: elapsed))
                        .padding(.top, 5)
                }
            }
            .padding(.bottom, isLast ? 0 : 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityValue(isReached ? tr("已经到了") : "")
        }
        // 左边那条线跟右边的文字一样高
        .fixedSize(horizontal: false, vertical: true)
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
/// 一层五扇窗，那天忍住几次就亮几扇（五次以上整层亮、更亮一点）；抽了真烟的那一层窗是黑的，左边一道红；
/// 开始戒以前的日子只有个架子。点一层，底下写着是哪天；没点的时候是今天。
private struct WeekStreet: View {
    /// 最近 35 天，从早到晚。
    let days: [DayRecord]
    /// 点了哪一天（days 的下标）；nil 是今天。
    @State private var picked: Int?

    private static let floors = 7
    private static let windows = 5
    private static let floorHeight: CGFloat = 15
    /// 楼顶上还要留出一点地方：天线、水箱。
    private static let roofRoom: CGFloat = 18
    private static let wall = Color(hex: 0x2B2219)
    private static let dark = Color(hex: 0x140F0B)

    var body: some View {
        let chosen = min(picked ?? days.count - 1, days.count - 1)
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("最近五周"))
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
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
                Text(tr("一层是一天，亮几扇就是那天忍住几次"))
                Spacer(minLength: 8)
                Rectangle()
                    .fill(Theme.ember)
                    .frame(width: 3, height: 11)
                Text(tr("抽了真烟"))
            }
            .font(.caption)
            .foregroundStyle(Theme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .card()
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
                drawWindows(context, day: day, slab: slab, seed: index)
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
    /// 也跟记真烟时说的「亮过的窗都还在」对不上）。
    private func drawWindows(_ context: GraphicsContext, day: DayRecord, slab: CGRect, seed: Int) {
        let gap: CGFloat = 3
        let count = WeekStreet.windows
        let wide = (slab.width - gap * CGFloat(count + 1)) / CGFloat(count)
        let lit = min(day.resisted, count)
        let dim: Double = day.realSmokes > 0 ? 0.6 : 1
        for k in 0..<count {
            let frame = CGRect(x: slab.minX + gap + CGFloat(k) * (wide + gap), y: slab.minY + 3, width: wide,
                               height: slab.height - 6)
            let color: Color
            if k < lit {
                let glow = 0.6 + 0.4 * Noise.hash(Double(seed * 7 + k))
                color = day.resisted > count ? Color(hex: 0xFFD89A).opacity(dim) : Theme.amber.opacity(glow * dim)
            } else {
                color = WeekStreet.dark
            }
            context.fill(Path(frame), with: .color(color))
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

/// 见闻：抽一根的时候窗外碰上过的小事。碰上过的亮着、写着碰上过几次；没碰上过的只有个影子。
private struct SightingsCard: View {
    let journal: Journal

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    /// 列出来的那几样。雪橇一年只有圣诞那几天碰得上：没碰上过的话平时不列，不然那一格影子要空等一年。
    private var listed: [Sighting] {
        Sighting.allCases.filter { $0 != .sleigh || journal.timesSeen($0) > 0 || Christmas.isOn(.now) }
    }

    var body: some View {
        let listed = self.listed
        let seen = listed.filter { journal.timesSeen($0) > 0 }.count
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(tr("见闻"))
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                Spacer(minLength: 8)
                Text(String(seen) + " / " + String(listed.count))
                    .font(Theme.serif(17))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
            }
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(listed, id: \.self) { sighting in
                    cell(sighting, times: journal.timesSeen(sighting))
                }
            }
            Text(tr("在窗边的时候，窗外碰上的事。有的要多来几次才碰得上，有的只在高铁、飞机的窗外才有。"))
                .font(.caption)
                .foregroundStyle(Theme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .card()
    }

    private func cell(_ sighting: Sighting, times: Int) -> some View {
        let isSeen = times > 0
        return VStack(spacing: 5) {
            Image(systemName: sighting.icon)
                .font(.system(size: 19))
                .foregroundStyle(isSeen ? Theme.amber : Theme.line)
                .frame(height: 24)
            Text(isSeen ? sighting.title : tr("还没碰上"))
                .font(.caption2)
                .foregroundStyle(isSeen ? Theme.text : Theme.secondary.opacity(0.7))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Text(isSeen ? String(times) : " ")
                .font(Theme.serif(13))
                .monospacedDigit()
                .foregroundStyle(Theme.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 88)
        .padding(.vertical, 6)
        .background(Theme.background.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}

/// 「不对劲的事」：偶尔有一根烟出过的那几样（Oddity）。碰上过的写名字和次数；没碰上的只有一个问号，
/// 不说是什么（知道还有，不知道是什么）。
private struct OdditiesCard: View {
    let journal: Journal

    var body: some View {
        let met = Oddity.allCases.filter { journal.timesMet($0) > 0 }
        let left = Oddity.allCases.count - met.count
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(tr("不对劲的事"))
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                Spacer(minLength: 8)
                Text(String(met.count) + " / " + String(Oddity.allCases.count))
                    .font(Theme.serif(17))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
            }
            VStack(spacing: 8) {
                ForEach(met, id: \.self) { oddity in
                    row(oddity, times: journal.timesMet(oddity))
                }
                if left > 0 {
                    unmet(left)
                }
            }
            Text(tr("有的烟抽着抽着，有一点不对劲。碰上了才知道是什么。"))
                .font(.caption)
                .foregroundStyle(Theme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .card()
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
        .padding(.horizontal, 12)
        .frame(height: 40)
        .background(Theme.background.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    /// 还没碰上的几样并成一行：几个问号，不说是什么。
    private func unmet(_ count: Int) -> some View {
        HStack(spacing: 9) {
            ForEach(0..<count, id: \.self) { _ in
                Image(systemName: "questionmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.line)
            }
            Spacer(minLength: 8)
            Text(tr("还没碰上"))
                .font(.footnote)
                .foregroundStyle(Theme.secondary.opacity(0.7))
        }
        .padding(.leading, 19)
        .padding(.trailing, 12)
        .frame(height: 40)
        .background(Theme.background.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}

/// 点完一根空的以后的回答：一条分成三段的横条，加每种回答的次数。
private struct CravingCard: View {
    /// 不想了、好一点了、还是想各几次。
    let counts: [Int]
    /// 不想了和好一点了占多少。
    let rate: Double

    private static let colors = [Theme.amber, Theme.amber.opacity(0.5), Color(hex: 0x5C4B3D)]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(tr("点完一根空的，没那么想抽了"))
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                Spacer(minLength: 8)
                Text(rate.formatted(.percent.precision(.fractionLength(0))))
                    .font(Theme.serif(30))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
            }
            .accessibilityElement(children: .combine)
            bar
            HStack(alignment: .top, spacing: 8) {
                legend(0, tr("不想了"))
                legend(1, tr("好一点了"))
                legend(2, tr("还是想"))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .card()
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
                        .fill(CravingCard.colors[index])
                        .frame(width: room * CGFloat(count(index)) / total)
                }
            }
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }

    private func legend(_ index: Int, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(String(count(index)))
                .font(Theme.serif(20))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
            HStack(spacing: 5) {
                Circle()
                    .fill(CravingCard.colors[index])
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

/// 一天里什么时候想抽：一个 24 小时的钟面，一个钟点一根往外伸的短杠，越长次数越多；
/// 记录够多了，最容易想抽的那一根烧起来，中间写上是几点。
private struct ClockCard: View {
    /// 24 个数，下标是几点。
    let counts: [Int]
    /// 最容易想抽的钟点；记录太少是 nil。
    let peak: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("一天里什么时候想抽"))
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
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
            .frame(height: 228)
            .accessibilityHidden(true)
            if let peak {
                HStack(alignment: .firstTextBaseline) {
                    Text(tr("最容易想抽的时候"))
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                    Spacer(minLength: 8)
                    Text(ClockCard.span(peak))
                        .font(Theme.serif(20))
                        .monospacedDigit()
                        .foregroundStyle(Theme.amber)
                }
                .accessibilityElement(children: .combine)
            } else {
                Text(tr("再多记几次，就能看出什么时候最容易想抽"))
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .card()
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

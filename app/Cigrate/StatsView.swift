import SwiftUI

/// 「记录」：顶上一个烧着的环，是没抽真烟的天数和离下一个目标还有多远；下面是省的钱、少抽的烟、忍住的次数，
/// 最近五周每天的情况、抽完以后的回答、一天里什么时候最想抽。抽了真烟也在这里记一笔。
struct StatsView: View {
    @Environment(Store.self) private var store
    @State private var confirmingRealSmoke = false

    var body: some View {
        let journal = store.journal
        let now = Date.now
        let milestone = journal.milestone(now: now)
        let answers = journal.cravingCounts
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    StreakHero(days: journal.smokeFreeDays(now: now), goal: milestone.goal,
                               progress: milestone.progress)
                    // fixedSize：一排两格一样高（英文的说明有的一行、有的两行）
                    HStack(spacing: 14) {
                        StatTile(icon: "banknote", title: tr("省下的钱"), value: money(journal.moneySaved(now: now)))
                        // 照以前一天抽几根算出来的，跟点了多少根虚拟烟没关系
                        StatTile(icon: "nosign", title: tr("比以前少抽的烟"),
                                 value: String(Int(journal.cigarettesAvoided(now: now))))
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 14) {
                        StatTile(icon: "flame", title: tr("今天忍住的次数"),
                                 value: String(journal.resistedCount(on: now)))
                        StatTile(icon: "hand.raised", title: tr("一共忍住的次数"), value: String(journal.resistedCount))
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    CalendarCard(days: journal.recentDays(35, now: now))
                    if let rate = journal.reliefRate {
                        // 「现在还想抽吗」攒下来的回答：模拟抽烟到底有没有用，看这个
                        CravingCard(counts: answers, rate: rate)
                    }
                    if journal.resistedCount > 0 {
                        ClockCard(counts: journal.resistedByHour(), peak: journal.peakHour())
                    }

                    Button(tr("我抽了一根真烟")) {
                        confirmingRealSmoke = true
                    }
                    .buttonStyle(OutlineButtonStyle())
                    .padding(.top, 18)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
            }
            // 云端截下半截的时候，一打开就停在最底下
            .defaultScrollAnchor(PreviewScreen.requested == .statsMore ? UnitPoint.bottom : nil)
            .background(Backdrop())
            .navigationTitle(tr("记录"))
            .confirmationDialog(tr("记一根真烟？"), isPresented: $confirmingRealSmoke, titleVisibility: .visible) {
                Button(tr("记下来"), role: .destructive) {
                    store.addRealSmoke()
                }
                Button(tr("取消"), role: .cancel) {}
            } message: {
                Text(tr("天数从今天重新数，别的记录都还在。"))
            }
        }
    }

    /// 金额按手机所在地区的货币显示，查不到就按人民币。
    private func money(_ amount: Double) -> String {
        amount.formatted(.currency(code: Locale.current.currency?.identifier ?? "CNY"))
    }
}

/// 整页的底：深色上面，顶上透出一团火光。
private struct Backdrop: View {
    var body: some View {
        ZStack {
            Theme.background
            RadialGradient(colors: [Theme.ember.opacity(0.2), Theme.ember.opacity(0)],
                           center: UnitPoint(x: 0.5, y: 0.16), startRadius: 0, endRadius: 380)
        }
        .ignoresSafeArea()
    }
}

/// 顶上的大环：中间是没抽真烟的天数，烧着的那一段是从上一个目标到下一个目标走了多远。
private struct StreakHero: View {
    let days: Int
    /// 下一个目标是几天。
    let goal: Int
    /// 离它还有多远，0...1。
    let progress: Double

    /// 环现在画到几成：页面出现的时候从 0 烧到 progress。
    @State private var shown = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let ringSize: CGFloat = 196
    private let ringWidth: CGFloat = 14

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                // 表盘一圈的刻度
                Circle()
                    .stroke(Theme.line, style: StrokeStyle(lineWidth: 5, dash: [1.5, 9]))
                    .frame(width: ringSize + 34, height: ringSize + 34)
                Circle()
                    .stroke(Color.white.opacity(0.06), lineWidth: ringWidth)
                    .frame(width: ringSize, height: ringSize)
                glowingArc
                    .frame(width: ringSize, height: ringSize)
                // 烧到哪了：最前头一个亮点
                Circle()
                    .fill(Color(hex: 0xFFF1D6))
                    .frame(width: 7, height: 7)
                    .offset(y: -ringSize / 2)
                    .rotationEffect(.degrees(360 * lit))
                VStack(spacing: 0) {
                    Text(String(days))
                        .font(.system(size: 76, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(LinearGradient(colors: [Color.white, Theme.amber], startPoint: .top,
                                                        endPoint: .bottom))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(tr("没抽真烟的天数"))
                        .font(.footnote)
                        .foregroundStyle(Theme.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: ringSize - 56)
            }
            .frame(width: ringSize + 40, height: ringSize + 40)
            .accessibilityElement(children: .combine)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "flag.checkered")
                    .font(.footnote)
                    .foregroundStyle(Theme.amber)
                Text(tr("下一个目标（天）"))
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                Spacer(minLength: 8)
                Text(String(goal))
                    .font(.system(size: 24, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.amber)
            }
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .card()
        .onAppear {
            if reduceMotion {
                shown = progress
            } else {
                withAnimation(.easeOut(duration: 1.1)) {
                    shown = progress
                }
            }
        }
        .onDisappear {
            // 下次再点进来，重新烧一遍
            shown = 0
        }
        .onChange(of: progress) { _, value in
            shown = value
        }
    }

    /// 环上亮着的那一段有多长。刚开始的那天也留一小截，不然环是空的。
    private var lit: Double {
        min(1, max(0.03, shown))
    }

    /// 烧着的那一段，带一圈一明一暗的火光。
    @ViewBuilder
    private var glowingArc: some View {
        if reduceMotion {
            arc.shadow(color: Theme.ember.opacity(0.6), radius: 14)
        } else {
            arc.phaseAnimator([0.4, 1.0]) { view, strength in
                view.shadow(color: Theme.ember.opacity(0.75 * strength), radius: 16)
            } animation: { _ in
                .easeInOut(duration: 2.2)
            }
        }
    }

    private var arc: some View {
        let colors = [Theme.amber, Theme.ember, Color(hex: 0xFFC76B)]
        let sweep = AngularGradient(colors: colors, center: .center, startAngle: .degrees(0),
                                    endAngle: .degrees(360 * lit))
        return Circle()
            .trim(from: 0, to: lit)
            .stroke(sweep, style: StrokeStyle(lineWidth: ringWidth, lineCap: .round))
            .rotationEffect(.degrees(-90))
    }
}

/// 一格数字：左上一个小图标，一行说明，下面大数字。
private struct StatTile: View {
    let icon: String
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.amber)
                .frame(width: 30, height: 30)
                .background(Theme.amber.opacity(0.14), in: Circle())
                .accessibilityHidden(true)
            Text(title)
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
                .padding(.top, 12)
            // 说明行数不一样时，数字都贴着底对齐
            Spacer(minLength: 6)
            Text(value)
                .font(.system(size: 30, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(16)
        .card()
        .accessibilityElement(children: .combine)
    }
}

/// 最近五周，一天一格：忍住的次数越多越亮，抽了真烟的那天套一个红圈。最后一格是今天。
private struct CalendarCard: View {
    let days: [DayRecord]

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("最近五周"))
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(days.indices, id: \.self) { index in
                    cell(days[index], isToday: index == days.count - 1)
                }
            }
            .accessibilityHidden(true)
            HStack(spacing: 6) {
                Text(tr("忍住"))
                ForEach([1, 2, 3, 5], id: \.self) { count in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(CalendarCard.shade(count))
                        .frame(width: 12, height: 12)
                }
                Spacer(minLength: 8)
                RoundedRectangle(cornerRadius: 3)
                    .strokeBorder(Theme.ember, lineWidth: 2)
                    .frame(width: 12, height: 12)
                Text(tr("抽了真烟"))
            }
            .font(.caption)
            .foregroundStyle(Theme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .card()
    }

    private func cell(_ day: DayRecord, isToday: Bool) -> some View {
        let fill: Color = day.isTracked ? CalendarCard.shade(day.resisted) : Theme.line.opacity(0.3)
        let edge: Color = day.realSmokes > 0 ? Theme.ember : (isToday ? Color.white.opacity(0.75) : Color.clear)
        return RoundedRectangle(cornerRadius: 6)
            .fill(fill)
            .frame(height: 26)
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(edge, lineWidth: day.realSmokes > 0 ? 2 : 1))
    }

    /// 一天忍住 count 次是什么颜色：一次都没有是暗的，越多越亮。
    private static func shade(_ count: Int) -> Color {
        switch count {
        case ..<1: Theme.line
        case 1: Theme.amber.opacity(0.35)
        case 2: Theme.amber.opacity(0.55)
        case 3, 4: Theme.amber.opacity(0.78)
        default: Theme.amber
        }
    }
}

/// 抽完虚拟烟以后的回答：一条分成三段的横条，加每种回答的次数。
private struct CravingCard: View {
    /// 不想了、好一点了、还是想各几次。
    let counts: [Int]
    /// 不想了和好一点了占多少。
    let rate: Double

    private static let colors = [Theme.amber, Theme.amber.opacity(0.5), Color(hex: 0x5C4B3D)]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(tr("抽完虚拟烟后没那么想抽了"))
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                Spacer(minLength: 8)
                Text(rate.formatted(.percent.precision(.fractionLength(0))))
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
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
                .font(.system(size: 20, weight: .semibold, design: .rounded))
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
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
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
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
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

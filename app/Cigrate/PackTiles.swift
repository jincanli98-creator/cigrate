import SwiftUI

// 「记录」页上跟买烟、省钱有关的几块（2026-12-31；效果图是 prototype/pages/packs.html，用户看了说「就按这个改」）：
// · 这一包（PackTile）：买烟的时候记的人，头一块是它：手上这一包撑了多久、点一下记一包（一条）。
// · 省下的钱（SavingsTile）：两种记法都有：一个月一栋楼，底下像小票一样一行一行减给人看。
// · 补记、改一笔（PurchaseSheet）。
// 账怎么算都在 core 的 PackLedger，这里只管摆出来。

/// 几包怎么写。英文分单复数，所以数字和「包」一起译。
enum PackCount {
    static func text(_ count: Int) -> String {
        text(Double(count))
    }

    /// isExact：账上的数（省下几包），跟「省下的钱」那张单子写得一样。
    static func text(_ count: Double, isExact: Bool = false) -> String {
        let written = isExact ? exact(count) : number(count)
        return written == "1" ? tr("1 包") : tr("%@ 包", written)
    }

    /// 账上的数：不是整包的（两种记法掺着，见 SavingsBill）一律写到一位小数，一行一行才加得起来。
    static func exact(_ count: Double) -> String {
        let whole = count.rounded()
        return abs(count - whole) < 0.05 ? Int(whole).formatted() : String(format: "%.1f", count)
    }

    /// 只要那个数。不一定是整包的（以前一个星期三包，三十天就是 12.9 包）：十包往上的凑成整数，十包以下的留一位小数。
    static func number(_ count: Double) -> String {
        let whole = count.rounded()
        return count >= 10 || abs(count - whole) < 0.05 ? Int(whole).formatted() : String(format: "%.1f", count)
    }
}

extension Text {
    /// 一句话，里头有一截（多半是个数）写亮一点。
    static func lit(_ text: String, _ part: String, color: Color = PageLook.ink) -> Text {
        guard let place = text.range(of: part) else { return Text(text) }
        return Text(String(text[..<place.lowerBound])) + Text(part).foregroundStyle(color)
            + Text(String(text[place.upperBound...]))
    }
}

/// 一包烟的小图标：一个盒子、一道翻盖的缝，盒口冒出三个头。不画任何牌子。
struct PackMark: View {
    var width: CGFloat = 15
    var color = PageLook.ink.opacity(0.86)

    var body: some View {
        PackOutline()
            .stroke(color, style: StrokeStyle(lineWidth: 1.3 * width / 15, lineJoin: .round))
            .frame(width: width, height: width / 15 * 20)
            .accessibilityHidden(true)
    }
}

/// 那个小图标的几笔，照 15 宽、20 高画的。
private struct PackOutline: Shape {
    func path(in rect: CGRect) -> Path {
        let k = rect.width / 15
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * k, y: rect.minY + y * k)
        }
        let heads: [(left: CGFloat, top: CGFloat)] = [(2.9, 3.7), (5.7, 1), (8.5, 4.7)]
        var path = Path()
        for head in heads {
            path.move(to: at(head.left, 7))
            path.addLine(to: at(head.left, head.top))
            path.addLine(to: at(head.left + 2.8, head.top))
            path.addLine(to: at(head.left + 2.8, 7))
        }
        path.addRoundedRect(in: CGRect(origin: at(1, 7), size: CGSize(width: 13 * k, height: 12.2 * k)),
                            cornerSize: CGSize(width: 1.5 * k, height: 1.5 * k))
        path.move(to: at(1, 11))
        path.addLine(to: at(14, 11))
        return path
    }
}

// MARK: - 这一包

/// 头一块（买烟的时候记的人）：手上这一包撑到现在多久了，旁边一个小环是离自己最久的那一包还差多少；
/// 底下「买了一包」「一条」点一下就记上，不弹框确认。刚记的那一笔十分钟里能改、能撤销；忘了记的，右上角能补。
/// 比的是自己的上一包、最久的那一包，和以前多久一包，不排行。
struct PackTile: View {
    let journal: Journal
    let currency: String
    /// 买了几包，记一笔。
    let buy: (Int) -> Void
    let undo: () -> Void
    /// 打开面板：补记一笔，或者改刚记的那一笔。
    let fix: (PurchaseDraft) -> Void

    var body: some View {
        // 一分钟叫一次重画；过了多久一律拿现在的钟点去算
        TimelineView(.everyMinute) { _ in
            face(now: Date.now)
        }
    }

    private func face(now: Date) -> some View {
        let span = journal.packSpan()
        let fresh = span == nil ? nil : journal.undoablePurchase(now: now)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                PageLabel(PackTile.title(span?.count ?? 1, isFresh: fresh != nil))
                Spacer(minLength: 8)
                Button(tr("忘了记？补上")) {
                    fix(PurchaseDraft(date: now, price: journal.profile.nextPrice, isNew: true))
                }
                .buttonStyle(.plain)
                .font(.footnote)
                .tracking(Ink.tracking(13, 0.04))
                .foregroundStyle(PageLook.gold)
                // 字小，点得中的地方大一点
                .padding(.vertical, 10)
                .contentShape(Rectangle())
                .padding(.vertical, -10)
            }
            if let span {
                running(span, isFresh: fresh != nil, now: now)
            } else {
                waiting
            }
            Group {
                if let fresh {
                    logged(fresh)
                } else {
                    buttons
                }
            }
            .padding(.top, 14)
        }
        .pageCard()
    }

    /// 「这一包」；一趟买了几包的写「这 3 包」；刚记上的那十分钟写「新的一包」。
    private static func title(_ count: Int, isFresh: Bool) -> String {
        if isFresh {
            return count == 1 ? tr("新的一包") : tr("新的 %@ 包", String(count))
        }
        return count == 1 ? tr("这一包") : tr("这 %@ 包", String(count))
    }

    /// 撑了多久的钟、小环、底下一句话。
    private func running(_ span: PackSpan, isFresh: Bool, now: Date) -> some View {
        let elapsed = max(0, now.timeIntervalSince(span.since))
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                LapseClock(seconds: elapsed)
                Spacer(minLength: 8)
                // 刚记上的也留一个点：看得出这是个环
                GoldRing(share: max(elapsed / PackTile.goal(span), 0.004), width: 5)
                    .frame(width: 58, height: 58)
            }
            .padding(.top, 2)
            line(span, elapsed: elapsed, isFresh: isFresh)
                .font(.footnote)
                .foregroundStyle(PageLook.dim)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        }
    }

    /// 还没记过买烟（刚开始用，或者刚从一根一根记换过来）。
    private var waiting: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(tr("下次买烟，点一下"))
                .font(Theme.serif(27, .regular))
                .foregroundStyle(PageLook.glow)
                .shadow(color: PageLook.gold.opacity(0.35), radius: 13)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 50, alignment: .leading)
            Text(tr("从那时候起，数着它能撑几天"))
                .font(.footnote)
                .foregroundStyle(PageLook.dim)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 6)
    }

    /// 环走满是多久：自己最久的那一包；还没有抽完过的、一趟买了几包的，拿以前多久抽完来比。
    private static func goal(_ span: PackSpan) -> TimeInterval {
        max(60, span.count == 1 ? span.best ?? span.usual : span.usual)
    }

    /// 时钟底下那一句。
    private func line(_ span: PackSpan, elapsed: TimeInterval, isFresh: Bool) -> Text {
        let before = PackTile.before(journal.profile)
        if isFresh, let last = span.last {
            let took = Lapse.span(last)
            return Text.lit(tr("上一包撑了 %@", took) + tr("；") + before, took)
        }
        if span.count == 1, let best = span.best {
            guard elapsed < best else { return Text(tr("已经是最久的一包了") + tr("；") + before) }
            let rest = Lapse.span(max(60, best - elapsed))
            return Text.lit(tr("离最久的那一包还差 %@", rest) + tr("；") + before, rest)
        }
        let rest = Lapse.span(max(60, abs(span.usual - elapsed)))
        return Text.lit(elapsed < span.usual ? tr("照以前，还有 %@ 就该抽完了", rest) : tr("照以前，%@ 前就该抽完了", rest), rest)
    }

    /// 以前多久一包。
    private static func before(_ profile: Profile) -> String {
        let lasted = 86_400 / profile.rate
        return abs(lasted - 86_400) < 1800 ? tr("以前一天一包") : tr("以前 %@ 一包", Lapse.span(lasted))
    }

    private var buttons: some View {
        HStack(spacing: 10) {
            Button {
                Haptics.select()
                buy(1)
            } label: {
                HStack(spacing: 10) {
                    PackMark()
                    Text(tr("买了一包"))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(LogButtonStyle())
            Button {
                Haptics.select()
                buy(PackPurchase.carton)
            } label: {
                Text(tr("一条"))
                    .font(.subheadline)
                    .foregroundStyle(PageLook.ink.opacity(0.82))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: 72)
            }
            .buttonStyle(LogButtonStyle())
            .accessibilityLabel(tr("一条，%@ 包", String(PackPurchase.carton)))
        }
    }

    /// 刚记上的那一笔：写着记的是多少，旁边能改、能撤销。一趟买了两包的也从「改一下」里改。
    private func logged(_ purchase: PackPurchase) -> some View {
        let cost = Money.text(purchase.cost, currency, isWhole: Money.isWhole([purchase.cost]))
        return HStack(spacing: 22) {
            Text(tr("记上了，%@", purchase.count == 1 ? cost : PackCount.text(purchase.count) + " " + cost))
                .foregroundStyle(PageLook.dim)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Spacer(minLength: 0)
            Button(tr("改一下")) {
                fix(PurchaseDraft(purchase))
            }
            .fixedSize()
            Button(tr("撤销")) {
                undo()
            }
            .fixedSize()
        }
        .buttonStyle(QuietGoldStyle())
        .font(.subheadline)
        .padding(.horizontal, 22)
        .frame(height: 50)
        .background(Color(hex: 0x0A0A14).opacity(0.3), in: Capsule())
        .overlay {
            Capsule().strokeBorder(Color.white.opacity(0.1), lineWidth: 1)
        }
    }
}

/// 一行里的小金字按钮：看着只是几个字，点得中的地方有一指高。
struct QuietGoldStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .tracking(Ink.tracking(15, 0.08))
            .foregroundStyle(PageLook.gold)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

// MARK: - 省下的钱

/// 省下的钱：右上角选看哪一段（这个月、一年、一共）；一个月一栋楼，一扇窗一包烟，暗的是买了的，亮的是省下的；
/// 底下像小票一样一行一行减给人看：照以前的买法该买几包，真的买了几包，手上还没抽完的先不扣，剩下的就是省下的。
/// 看一年的时候，最底下还有一条：照最近这样买，一年能省多少（记满一年就不猜了）。
/// 抽一根记一根的人看的也是它，只是单子上数的是根。
struct SavingsTile: View {
    let journal: Journal
    let now: Date
    let currency: String
    @State private var span = SavingsTile.firstSpan

    var body: some View {
        let bill = journal.bill(span, now: now)
        let months = SavingsTile.months(journal, span, now: now)
        let plan = CityPlan(months)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                PageLabel(tr("省下的钱"))
                Spacer(minLength: 8)
                SpanPicker(span: $span)
            }
            SavingsCity(months: months, plan: plan, gone: journal.reduction(now: now), now: now)
                .id(span)
                .transition(.opacity)
                .padding(.top, 14)
            legend(plan, style: bill.style)
                .padding(.top, 8)
            PageRule()
                .padding(.top, 14)
            receipt(bill)
                .padding(.top, 6)
            if span == .year, let ahead = journal.yearAhead(now: now) {
                forecast(ahead.money, days: ahead.days, style: bill.style)
                    .padding(.top, 12)
            }
        }
        .pageCard()
    }

    // MARK: 看哪几个月

    /// 楼从哪个月排起。一年的：从开始记的那个月起十二栋（后面还没到的只有影子），满了一年是最近的十二个月。
    private static func months(_ journal: Journal, _ span: SavingsSpan, now: Date) -> [MonthSavings] {
        let calendar = Calendar.current
        func first(of date: Date) -> Date {
            calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
        }
        let this = first(of: now), start = first(of: min(journal.ledgerStart, now))
        // 连这个月一共记了几个月
        let been = max(0, calendar.dateComponents([.month], from: start, to: this).month ?? 0) + 1
        switch span {
        case .month:
            return journal.monthSavings(from: this, count: 1, now: now)
        case .year:
            let from = been <= 12 ? start : calendar.date(byAdding: .month, value: -11, to: this) ?? start
            return journal.monthSavings(from: from, count: 12, now: now)
        case .all:
            return merged(journal.monthSavings(from: start, count: been, now: now))
        }
    }

    /// 记了好多年的，几个月并成一栋：最多六十栋，再多就看不清了。
    private static func merged(_ months: [MonthSavings]) -> [MonthSavings] {
        let each = (months.count + 59) / 60
        guard each > 1 else { return months }
        return stride(from: 0, to: months.count, by: each).map { start in
            var sum = months[start]
            for month in months[start..<min(start + each, months.count)].dropFirst() {
                sum.usual += month.usual
                sum.ahead += month.ahead
                sum.real += month.real
            }
            return sum
        }
    }

    // MARK: 图例

    private func legend(_ plan: CityPlan, style: LogStyle) -> some View {
        HStack(spacing: 16) {
            key(SavingsCity.real, style == .packs ? tr("买了的") : tr("抽了的"))
            key(SavingsCity.saved, tr("省下的"), isLit: true)
            Spacer(minLength: 4)
            if !plan.isBars {
                Text(plan.unit == 1 ? tr("一扇窗是一包") : tr("一扇窗是 %@ 包", String(plan.unit)))
                    .foregroundStyle(PageLook.faint)
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(PageLook.dim)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    private func key(_ color: Color, _ title: String, isLit: Bool = false) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(color)
                .frame(width: 9, height: 9)
                .shadow(color: Color(hex: 0xFFC470).opacity(isLit ? 0.8 : 0), radius: 4)
            Text(title)
        }
    }

    // MARK: 单子

    /// 一行一行减：照以前的、真的、手上还没抽完的（先不扣），一道虚线，省下的。
    private func receipt(_ bill: SavingsBill) -> some View {
        let isPacks = bill.style == .packs
        let isWhole = Money.isWhole([bill.usualCost, bill.realCost, bill.carriedCost, bill.savedCost])
        func money(_ amount: Double) -> String {
            Money.text(amount, currency, isWhole: isWhole)
        }
        return VStack(spacing: 0) {
            line(isPacks ? tr("照以前的买法") : tr("照以前的抽法"), bill.usual, money(bill.usualCost), isPacks)
            line(isPacks ? tr("真的买了") : tr("真的抽了"), bill.real, money(bill.realCost), isPacks)
            if bill.carried > 0 {
                line(tr("手上还没抽完的"), bill.carried, nil, isPacks)
            } else if bill.carried < 0 {
                // 这一段开头手上就有的，在这一段里抽掉了：也得算上
                line(tr("开头手上就有的"), -bill.carried, money(-bill.carriedCost), isPacks)
            }
            DashedRule()
                .padding(.top, 5)
            total(bill, money(abs(bill.savedCost)), isPacks)
                .padding(.top, 4)
        }
    }

    /// 单子上的一行：是什么、几包、多少钱。money 是 nil 的写「先不扣」。
    private func line(_ title: String, _ count: Double, _ money: String?, _ isPacks: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(title)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: .leading)
            SavingsTile.count(count, isPacks, size: 19, color: PageLook.ink)
            Group {
                if let money {
                    Text(money)
                        .font(Theme.serif(19, .regular))
                        .monospacedDigit()
                        .foregroundStyle(PageLook.ink)
                } else {
                    Text(tr("先不扣"))
                }
            }
            .minimumScaleFactor(0.55)
            .padding(.leading, SavingsTile.moneyGap)
            .frame(width: SavingsTile.moneyWide, alignment: .trailing)
        }
        .font(.system(size: 14.5))
        .foregroundStyle(PageLook.dim)
        .lineLimit(1)
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    /// 最后那一行：省下了多少。比以前花得还多的写「多花了」；包数和钱朝两边走的（换了贵的、换了便宜的），包数前头写明是少是多。
    private func total(_ bill: SavingsBill, _ money: String, _ isPacks: Bool) -> some View {
        let isLess = bill.savedCost > -0.005
        let agrees = bill.saved == 0 || (bill.saved > 0) == isLess
        return HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(SavingsTile.sumTitle(span, bill, isLess: isLess))
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: .leading)
            SavingsTile.count(abs(bill.saved), isPacks, size: 25, color: PageLook.glow,
                              lead: agrees ? "" : (bill.saved > 0 ? tr("少") : tr("多")))
            Text(money)
                .font(Theme.serif(25, .regular))
                .monospacedDigit()
                .foregroundStyle(PageLook.glow)
                .shadow(color: PageLook.gold.opacity(0.32), radius: 11)
                .minimumScaleFactor(0.5)
                .padding(.leading, SavingsTile.moneyGap)
                .frame(width: SavingsTile.moneyWide, alignment: .trailing)
        }
        .font(.system(size: 14.5))
        .foregroundStyle(PageLook.ink)
        .lineLimit(1)
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private static let countWide: CGFloat = 82
    private static let moneyWide: CGFloat = 100
    /// 钱那一列左边留的一道缝：钱数写得长（¥198.75）也不跟前头的「包」挤在一起。
    private static let moneyGap: CGFloat = 8

    /// 几包、几根：数字大、单位小。
    private static func count(_ count: Double, _ isPacks: Bool, size: CGFloat, color: Color, lead: String = "") -> some View {
        let unit = Text(verbatim: " " + (isPacks ? tr("包") : tr("根"))).font(.system(size: 12.5)).foregroundStyle(PageLook.dim)
        let number = Text(verbatim: PackCount.exact(count)).font(Theme.serif(size, .regular)).foregroundStyle(color)
        let words = Text(verbatim: lead.isEmpty ? "" : lead + " ").font(.system(size: 12.5)).foregroundStyle(PageLook.dim)
        return (words + number + unit)
            .monospacedDigit()
            .minimumScaleFactor(0.55)
            .frame(width: countWide, alignment: .trailing)
    }

    /// 最后那一行怎么写：「7 个月省下」「这个月省下」。
    private static func sumTitle(_ span: SavingsSpan, _ bill: SavingsBill, isLess: Bool) -> String {
        switch span {
        case .month:
            return isLess ? tr("这个月省下") : tr("这个月多花了")
        case .year where bill.days >= 364:
            return isLess ? tr("这一年省下") : tr("这一年多花了")
        default:
            guard bill.days >= 1 else { return isLess ? tr("到现在省下") : tr("到现在多花了") }
            let since = Lapse.since(days: bill.days)
            return isLess ? tr("%@省下", since) : tr("%@多花了", since)
        }
    }

    // MARK: 照最近这样，一年能省多少

    private func forecast(_ money: Double, days: Int, style: LogStyle) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(style == .packs ? tr("照最近 %@ 天这样买", String(days)) : tr("照最近 %@ 天这样抽", String(days)))
                Text(tr("一年能省"))
            }
            .font(.system(size: 13.5))
            .foregroundStyle(PageLook.ink.opacity(0.82))
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Text(Money.text(money, currency, isWhole: true))
                .font(Theme.serif(29, .regular))
                .monospacedDigit()
                .foregroundStyle(PageLook.glow)
                .shadow(color: PageLook.gold.opacity(0.4), radius: 11)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background {
            shape.fill(LinearGradient(colors: [PageLook.gold.opacity(0.17), PageLook.gold.opacity(0.05)],
                                      startPoint: .leading, endPoint: .trailing))
        }
        .overlay {
            shape.strokeBorder(PageLook.gold.opacity(0.22), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }

    /// 一打开看哪一段：一年。云端截图时能当启动参数传（「-savings month」「-savings all」）。
    private nonisolated static var firstSpan: SavingsSpan {
        #if DEBUG
        if PreviewScreen.requested == .stats,
           let asked = SavingsSpan(rawValue: UserDefaults.standard.string(forKey: "savings") ?? "") {
            return asked
        }
        #endif
        return .year
    }
}

/// 看哪一段：三个挨着的字，选中的垫一块亮的。
private struct SpanPicker: View {
    @Binding var span: SavingsSpan

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        HStack(spacing: 3) {
            ForEach(SavingsSpan.allCases, id: \.self) { one in
                button(one)
            }
        }
        .padding(3)
        .background(Color(hex: 0x080812).opacity(0.34), in: shape)
        .overlay {
            shape.strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
        }
    }

    private func button(_ one: SavingsSpan) -> some View {
        let isOn = one == span
        return Button {
            guard !isOn else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                span = one
            }
            Haptics.select()
        } label: {
            Text(SpanPicker.name(one))
                .font(.system(size: 12.5))
                .tracking(Ink.tracking(12.5, 0.04))
                .foregroundStyle(isOn ? PageLook.glow : PageLook.dim)
                .lineLimit(1)
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(Color.white.opacity(isOn ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .padding(.vertical, 6)
                .contentShape(Rectangle())
                .padding(.vertical, -6)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private static func name(_ span: SavingsSpan) -> String {
        switch span {
        case .month: tr("这个月")
        case .year: tr("一年")
        case .all: tr("一共")
        }
    }
}

/// 一道虚线（小票上加总的那一道）。
private struct DashedRule: View {
    var body: some View {
        GeometryReader { proxy in
            Path { path in
                path.move(to: CGPoint(x: 0, y: 0.5))
                path.addLine(to: CGPoint(x: proxy.size.width, y: 0.5))
            }
            .stroke(Color.white.opacity(0.2), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
        .frame(height: 1)
        .accessibilityHidden(true)
    }
}

/// 那几栋楼怎么盖：一层几扇窗、一层多高、一扇窗算几包。最高的那栋也要放得下。
struct CityPlan: Equatable {
    /// 一扇窗是几包。
    var unit = 1
    /// 一层几扇窗。
    var columns = 3
    /// 一层多高。
    var step: CGFloat = 8.6
    /// 楼太多，一扇一扇的窗画不下了：一栋只画两截（买了的、省下的）。
    var isBars = false
    /// 只有一栋（只看这个月）。
    var isSingle = false
    /// 最高的那栋有几包。
    var most = 0.0

    /// 楼最高能有多高。
    static let tallest: CGFloat = 114

    init(_ months: [MonthSavings]) {
        most = months.map { max($0.usual + $0.ahead, $0.real) }.max() ?? 0
        if months.count == 1 {
            isSingle = true
            unit = max(1, Int((most / 96).rounded(.up)))
            let panes = max(1, Int((most / Double(unit)).rounded(.up)))
            columns = min(16, max(4, (panes + 3) / 4))
            step = min(24, Self.tallest / CGFloat((panes + columns - 1) / columns))
            return
        }
        isBars = months.count > 15
        // 十三层以里：抽得多的人，一扇窗算两包、三包
        unit = [1, 2, 3, 5, 10].first { most / Double($0) <= 39 } ?? 20
        let panes = most / Double(unit)
        columns = panes <= 8 ? 1 : (panes <= 20 ? 2 : 3)
        let floor: CGFloat = columns == 1 ? 13 : (columns == 2 ? 10 : 8.6)
        step = min(floor, Self.tallest / max(1, CGFloat((panes / Double(columns)).rounded(.up))))
    }
}

/// 一个月一栋楼：从底下往上先是买了的（暗），上面是省下的（亮）。这个月的套一圈金边；还没到的日子只有影子，
/// 照最近这样买会亮到哪。跟顶上那座城里的窗是一个样子。
private struct SavingsCity: View {
    let months: [MonthSavings]
    let plan: CityPlan
    /// 比以前少了几成：还没到的那些天照它画影子。
    let gone: Double
    let now: Date

    static let real = Color(hex: 0xC87056).opacity(0.42)
    static let saved = Color(hex: 0xFFD58E)
    private static let height: CGFloat = 146
    /// 楼底在哪一行。
    private static let ground: CGFloat = 122

    var body: some View {
        Canvas { context, size in
            draw(context, size: size)
        }
        .frame(height: SavingsCity.height)
        .accessibilityHidden(true)
    }

    /// 一栋楼里的四种窗各几扇，从底下往上排：买了的、省下的，还没到的日子里多半会买的、多半会省的。
    private func panes(_ month: MonthSavings) -> [Int] {
        let unit = Double(plan.unit)
        let whole = Int(((month.usual + month.ahead) / unit).rounded())
        let passed = Int((month.usual / unit).rounded())
        let real = Int((month.real / unit).rounded())
        let rest = max(0, whole - max(passed, real))
        let likely = Int((Double(rest) * (1 - gone)).rounded())
        return [real, max(0, passed - real), likely, rest - likely]
    }

    private func draw(_ context: GraphicsContext, size: CGSize) {
        let ground = SavingsCity.ground
        context.fill(Path(CGRect(x: 0, y: ground + 2, width: size.width, height: 1)), with: .color(Color.white.opacity(0.14)))
        guard !months.isEmpty else { return }
        let count = CGFloat(months.count)
        // 才几个月的时候挨着摆在当中，不摊得老远
        let slot = plan.isSingle ? size.width : min(size.width / count, 46)
        let left = (size.width - slot * count) / 2
        let current = months.lastIndex { $0.date <= now }

        var kinds = [Path(), Path(), Path(), Path()]
        for (index, month) in months.enumerated() {
            let middle = left + slot * (CGFloat(index) + 0.5)
            let isAhead = index > (current ?? months.count)
            let block = plan.isBars ? bar(month, middle: middle, slot: slot, into: &kinds)
                : house(month, middle: middle, slot: slot, into: &kinds)
            if let block {
                let wall = Path(roundedRect: block, cornerRadius: plan.isSingle ? 6 : 2.6)
                context.fill(wall, with: .color(Color(hex: 0x0A0A14).opacity(isAhead ? 0.16 : 0.55)))
                if index == current {
                    context.stroke(wall, with: .color(PageLook.gold.opacity(0.6)), lineWidth: 1)
                }
            }
            if let words = caption(index) {
                let color = index == current ? PageLook.gold : PageLook.ink.opacity(isAhead ? 0.26 : 0.6)
                context.draw(Text(words).font(.system(size: 10.5)).foregroundStyle(color),
                             at: CGPoint(x: middle, y: ground + 15.5), anchor: .center)
            }
        }
        // 亮着的窗带一点光晕
        var lights = context
        lights.addFilter(.shadow(color: Color(hex: 0xFFC470).opacity(0.85), radius: plan.isSingle ? 5 : 2.5))
        context.fill(kinds[0], with: .color(SavingsCity.real))
        lights.fill(kinds[1], with: .color(SavingsCity.saved))
        context.fill(kinds[2], with: .color(Color.white.opacity(0.045)))
        context.fill(kinds[3], with: .color(SavingsCity.saved.opacity(0.14)))
    }

    /// 一扇窗一扇窗的楼。回来的是楼身那一块；这个月一扇窗都没有是 nil。
    private func house(_ month: MonthSavings, middle: CGFloat, slot: CGFloat, into kinds: inout [Path]) -> CGRect? {
        let columns = plan.columns, step = plan.step
        // 一扇多宽、隔多远
        let pane: CGFloat, gap: CGFloat
        if plan.isSingle {
            let each = min(34, (slot - 24) / CGFloat(columns))
            pane = each * 0.76
            gap = each * 0.24
        } else {
            let room = min(columns == 1 ? 14 : 20, slot - 6.3)
            gap = columns == 3 ? 1.9 : 2.4
            pane = (room - gap * CGFloat(columns - 1)) / CGFloat(columns)
        }
        let high = step * (plan.isSingle ? 0.66 : 0.7)
        let wide = pane * CGFloat(columns) + gap * CGFloat(columns - 1)
        let start = middle - wide / 2
        var place = 0
        for (kind, number) in panes(month).enumerated() {
            for _ in 0..<number {
                let row = place / columns
                let corner = CGPoint(x: start + CGFloat(place % columns) * (pane + gap),
                                     y: SavingsCity.ground - CGFloat(row + 1) * step + (step - high) / 2)
                kinds[kind].addPath(Path(roundedRect: CGRect(origin: corner, size: CGSize(width: pane, height: high)),
                                         cornerRadius: plan.isSingle ? 2.4 : 1.2))
                place += 1
            }
        }
        guard place > 0 else { return nil }
        let tall = CGFloat((place + columns - 1) / columns) * step
        let edge: CGFloat = plan.isSingle ? 9 : 2.6
        return CGRect(x: start - edge, y: SavingsCity.ground - tall - edge, width: wide + edge * 2, height: tall + edge + 2.4)
    }

    /// 楼太多的时候，一栋只画两截：底下是买了的，上面是省下的。
    private func bar(_ month: MonthSavings, middle: CGFloat, slot: CGFloat, into kinds: inout [Path]) -> CGRect? {
        let tall = CityPlan.tallest / CGFloat(max(plan.most, 1))
        let wide = max(2, slot * 0.66)
        var top = SavingsCity.ground
        for (kind, amount) in [(0, month.real), (1, max(0, month.usual - month.real))] where amount > 0 {
            let high = CGFloat(amount) * tall
            kinds[kind].addRect(CGRect(x: middle - wide / 2, y: top - high, width: wide, height: max(high - 0.8, 0.8)))
            top -= high
        }
        return nil
    }

    /// 第几栋楼底下写什么：几月。楼多了只在一年的头一栋底下写是哪年。
    private func caption(_ index: Int) -> String? {
        let calendar = Calendar.current, date = months[index].date
        if plan.isSingle {
            return date.formatted(.dateTime.month(.abbreviated).locale(AppLanguage.locale))
        }
        if plan.isBars {
            let year = calendar.component(.year, from: date)
            return index > 0 && calendar.component(.year, from: months[index - 1].date) != year ? String(year) : nil
        }
        let number = calendar.component(.month, from: date)
        var named = calendar
        named.locale = AppLanguage.locale
        let names = named.veryShortStandaloneMonthSymbols
        return names.indices.contains(number - 1) ? names[number - 1] : String(number)
    }
}

// MARK: - 补记、改一笔

/// 正在补记、正在改的那一笔。
struct PurchaseDraft: Identifiable {
    /// 改的是哪一笔（PackPurchase 的 id）；补记的是新的。
    var id = UUID()
    var date: Date
    var count = 1
    /// 一包多少钱。
    var price: Double
    let isNew: Bool

    init(date: Date, price: Double, isNew: Bool) {
        self.date = date
        self.price = price
        self.isNew = isNew
    }

    init(_ purchase: PackPurchase) {
        id = purchase.id
        date = purchase.date
        count = purchase.count
        price = purchase.price
        isNew = false
    }

    /// 几包的加减号走的一格一格：十包（一条）往上，一条一条加。
    private static let steps = Array(1...10) + [20, 30, 40, 50]

    mutating func step(up: Bool) {
        count = up ? Self.steps.first { $0 > count } ?? count : Self.steps.last { $0 < count } ?? 1
    }
}

/// 补记一次买烟，或者改记下的那一笔：哪天买的、几包、一包多少钱。
struct PurchaseSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let currency: String
    @State private var draft: PurchaseDraft
    @FocusState private var isTyping: Bool

    init(_ draft: PurchaseDraft, currency: String) {
        _draft = State(initialValue: draft)
        self.currency = currency
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(draft.isNew ? tr("补记一次买烟") : tr("改这一笔"))
                .font(Theme.serif(24, .regular))
                .foregroundStyle(PageLook.ink)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text(tr("哪天买的"))
                        .foregroundStyle(PageLook.ink)
                    Spacer(minLength: 8)
                    DatePicker(tr("哪天买的"), selection: $draft.date, in: earliest...Date.now, displayedComponents: .date)
                        .labelsHidden()
                        .tint(PageLook.gold)
                }
                .frame(minHeight: 56)
                PageRule()
                StepRow {
                    draft.step(up: false)
                } more: {
                    draft.step(up: true)
                } value: {
                    StepNumber(String(draft.count))
                } label: {
                    Text(tr("几包"))
                }
                PageRule()
                StepRow {
                    draft.price = Money.pricier(draft.price, currency, up: false)
                } more: {
                    draft.price = Money.pricier(draft.price, currency, up: true)
                } value: {
                    PriceField(price: $draft.price, currency: currency, isTyping: $isTyping)
                } label: {
                    Text(tr("一包多少钱"))
                }
            }
            .padding(.horizontal, 18)
            .background(GlassPane(radius: 24))
            .onTapGesture {
                isTyping = false
            }
            .padding(.top, 18)
            Button(draft.isNew ? tr("记上") : tr("改好了")) {
                store.keepPurchase(draft)
                Haptics.select()
                dismiss()
            }
            .buttonStyle(GoldButtonStyle())
            .padding(.top, 18)
            if !draft.isNew {
                Button(tr("删掉这一笔")) {
                    store.dropPurchase(draft.id)
                    dismiss()
                }
                .buttonStyle(.plain)
                .font(.subheadline)
                .foregroundStyle(PageLook.dim)
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(.top, 6)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 22)
        .padding(.top, 30)
        .presentationDetents([.height(draft.isNew ? 366 : 412)])
        .presentationDragIndicator(.visible)
        .presentationBackground {
            LinearGradient(colors: [Color(hex: 0x20223A), Color(hex: 0x0D0E18)], startPoint: .top, endPoint: .bottom)
        }
    }

    /// 最早能补到哪天：开始用的那天。
    private var earliest: Date {
        min(Calendar.current.startOfDay(for: store.journal.startDate), draft.date, Date.now)
    }
}

// MARK: - 一行一行填数的小部件

/// 一行：左边是什么，右边一个减号、当中的数、一个加号。按住不放接着走。
struct StepRow<Value: View, Title: View>: View {
    let less: () -> Void
    let more: () -> Void
    let value: Value
    let label: Title

    init(less: @escaping () -> Void, more: @escaping () -> Void, @ViewBuilder value: () -> Value,
         @ViewBuilder label: () -> Title) {
        self.less = less
        self.more = more
        self.value = value()
        self.label = label()
    }

    var body: some View {
        HStack(spacing: 8) {
            label
                .foregroundStyle(PageLook.ink)
            Spacer(minLength: 8)
            round("minus", tr("减少"), less)
            value
            round("plus", tr("增加"), more)
        }
        .frame(minHeight: 56)
    }

    private func round(_ icon: String, _ name: String, _ run: @escaping () -> Void) -> some View {
        Button {
            run()
            Haptics.select()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(PageLook.ink)
                .frame(width: 30, height: 30)
                .background(Color.white.opacity(0.09), in: Circle())
                .padding(7)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .padding(-3)
        .accessibilityLabel(name)
    }
}

/// 加号减号当中的那个数。
struct StepNumber: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(Theme.serif(23, .regular))
            .monospacedDigit()
            .foregroundStyle(PageLook.glow)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(minWidth: 42)
    }
}

/// 一包多少钱当中的那个数：点一下能自己打。符号跟着选的那种钱，写在它该在的那一头。
struct PriceField: View {
    @Binding var price: Double
    let currency: String
    /// 是不是正在打字：外面拿着它，好把键盘收起来、把这一行滚到键盘上面。
    var isTyping: FocusState<Bool>.Binding
    @State private var text = ""

    var body: some View {
        let mark = Money.symbol(currency), leads = Money.leads(currency)
        HStack(spacing: 1) {
            if leads {
                Text(mark)
            }
            TextField("", text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.center)
                .fixedSize()
                .frame(minWidth: 10)
                .focused(isTyping)
                .accessibilityLabel(tr("一包多少钱"))
            if !leads, !mark.isEmpty {
                Text(mark)
                    .padding(.leading, 3)
            }
        }
        .font(Theme.serif(23, .regular))
        .foregroundStyle(PageLook.glow)
        .lineLimit(1)
        .frame(minWidth: 42, minHeight: 44)
        .contentShape(Rectangle())
        .onTapGesture {
            isTyping.wrappedValue = true
        }
        .onAppear {
            text = PriceField.plain(price)
        }
        .onChange(of: price) { _, now in
            // 按了加减号、换了一种钱：写成新的数。自己正打着的不去动它
            if PriceField.value(text) != now {
                text = PriceField.plain(now)
            }
        }
        .onChange(of: text) { _, now in
            if let typed = PriceField.value(now), typed != price {
                price = typed
            }
        }
        .onChange(of: isTyping.wrappedValue) { _, typing in
            // 打完了：空着的、没打完的都写回那个数
            if !typing {
                text = PriceField.plain(price)
            }
        }
    }

    private static func plain(_ price: Double) -> String {
        price.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }

    /// 打的是多少。有的地方小数点写成逗号；空着、不是个数是 nil。
    private static func value(_ text: String) -> Double? {
        guard let value = Double(text.replacingOccurrences(of: ",", with: ".")), value >= 0, value < 1_000_000 else { return nil }
        return value
    }
}

/// 金色的大按钮：这一页最主要的那个动作（「就这样」「记上」）。跟「解锁全套」那颗一个样子。
struct GoldButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold))
            .tracking(Ink.tracking(17, 0.1))
            .foregroundStyle(FullSetLook.dark)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(FullSetLook.goldFill, in: Capsule())
            .shadow(color: Color(hex: 0xE9A24B).opacity(0.28), radius: 14, y: 8)
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

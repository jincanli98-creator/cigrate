import Foundation

// 真烟的两种记法，和「省了多少」的那本账（2026-12-31 改的，效果图是 prototype/pages/packs.html）。
//
// 早先拿「以前一天抽几根」乘天数，减去记下的真烟。用户说这样没意思：不是每天都抽得一样多；拿头七天来比也不对，
// 人家想知道的是一段时间（比如说一年）省了多少钱，「应该设计成买了多少烟」「不一定非得记多少根，两种选项都可以给」。
// 现在比的是**以前一个星期买几包**（一个星期里哪天多、哪天少都在里头）：照它该买几包，减去真的买了几包。
//   · 买烟的时候记（packs）：买一包、买一条，点一下。
//   · 抽一根记一根（sticks）：一根算二十分之一包，抽掉就算数。
// 两种记在同一条时间线上：换来换去，前面记下的照样算。
//
// **刚买的先不扣**：手上的照以前的快慢该抽到哪一刻，那以前都不算省；过了那一刻还没去买，才一点点算成省下的。
// 所以记一包，省下的数不会当场掉下去（买一条也一样）；写在账上是单独一行「手上还没抽完的，先不扣」。

/// 真烟怎么记。自己挑的，设置里随时能换。
enum LogStyle: String, CaseIterable, Sendable {
    /// 买烟的时候记：买一包点一下。
    case packs
    /// 抽一根记一根。
    case sticks
}

/// 从哪一刻起换成了哪种记法。
struct LogChoice: Codable, Equatable, Sendable {
    var date: Date
    /// LogStyle 的 rawValue。存成文字，道理跟 SightingRecord 一样：退回旧版本也不至于整份记录读不出来。
    var style: String

    init(_ style: LogStyle, since date: Date) {
        self.date = date
        self.style = style.rawValue
    }

    /// 是哪种；这个版本不认识的算抽一根记一根。
    var logStyle: LogStyle {
        LogStyle(rawValue: style) ?? .sticks
    }
}

/// 买了一次烟：一包，或者一条。
struct PackPurchase: Codable, Equatable, Sendable, Identifiable {
    var id = UUID()
    var date: Date
    /// 几包。
    var count = 1
    /// 一包多少钱：买的那时候的价，以后设置里改了价，这一笔不跟着变。
    var price: Double

    /// 一条是几包。
    static let carton = 10

    var cost: Double {
        Double(max(0, count)) * price
    }
}

/// 一趟买的烟：半个钟头里记的几笔算一趟（买了两包点两下，跟记成一笔两包一样）。
struct PackOuting: Equatable, Sendable {
    var date: Date
    var count: Int
    var cost: Double

    /// 隔得比这久（秒）的算两趟。
    static let gather = 1800.0
}

/// 那本账记到某一刻的几个数。照记录一笔一笔往前走（Journal.balances）。
struct PackBalance: Codable, Equatable, Sendable {
    /// 从哪一刻记起。
    var start: Date
    /// 记到了哪一刻。
    var date: Date
    /// 一共买了几包、花了多少钱。
    var bought = 0.0
    var spent = 0.0
    /// 手上还有几包：照以前的快慢，买来的里头还没抽完的。
    var stock = 0.0
    /// 手上的这些平均一包多少钱。
    var price = 0.0
    /// 手上不断货的这一阵里，一趟最多买过几包。
    var biggest = 0.0
    /// 手上是从哪一刻起没有烟的（手上还有的时候不看它）。
    var emptySince: Date

    /// 手上最多当攒着几包（一趟买得更多的照那一趟算）。买得比以前还勤的人，照以前的快慢手上会越攒越多，
    /// 可那些多半已经抽掉了：超出来的不再当「还没抽完」，照实算成多买了的。
    static let spare = 3.0

    init(start: Date) {
        self.start = start
        date = start
        emptySince = start
    }

    /// 走到 moment：手上的照以前的快慢（一天 rate 包）抽下去。
    mutating func run(to moment: Date, rate: Double) {
        guard moment > date else { return }
        if stock > 0 {
            let passed = moment.timeIntervalSince(date)
            let lasts = stock / rate * 86_400
            if lasts <= passed {
                emptySince = date.addingTimeInterval(lasts)
                stock = 0
                biggest = 0
            } else {
                stock -= passed / 86_400 * rate
            }
        }
        date = moment
    }

    /// 买了一趟。
    mutating func buy(_ outing: PackOuting) {
        let count = Double(outing.count)
        biggest = max(biggest, count)
        let kept = min(stock, max(biggest, Self.spare))
        price = (kept * price + outing.cost) / (kept + count)
        stock = kept + count
        bought += count
        spent += outing.cost
    }

    /// 换了一种记法。换成一根一根记的：手上没抽完的，从这一刻起抽一根记一根，先从买了的里头拿出来，不然同一包算两遍。
    /// 换成买烟的时候记的：手上本来就是空的，只把「从哪一刻起没有烟」挪到现在。
    mutating func change() {
        bought -= stock
        spent -= stock * price
        stock = 0
        biggest = 0
        emptySince = date
    }

    /// 没买烟的一天有多亮（0...1，月历上那一格）：手上的照以前的快慢还没抽完，只是微微亮（账还没记起来的那会儿也是，
    /// 口袋里多半还有）；抽完了还没去买，头一天、第二天、第三天往后，一天比一天亮。
    var light: Double {
        guard stock <= 0, date > start else { return Self.dim }
        let days = date.timeIntervalSince(emptySince) / 86_400
        return days < 1 ? 0.42 : (days < 2 ? 0.74 : 1)
    }

    /// 只是微微亮。
    static let dim = 0.2
}

/// 账看哪一段。
enum SavingsSpan: String, CaseIterable, Sendable {
    /// 这个月、最近一年、从开始用到现在。
    case month, year, all
}

/// 一段时间的一笔账：照以前该有多少、真的有多少、省下多少。写在界面上的都是整包、整根，一行一行加得起来。
/// 只有两种记法掺着、数的又是包的时候写到一位小数：一根一根记过的不是整包，凑成整包会差出大半包，
/// 刚换过记法的头几天能把「省下」写成「多花了」。
struct SavingsBill: Equatable, Sendable {
    /// 拿什么数：买烟的时候记的是包，抽一根记一根的是根。
    let style: LogStyle
    let from: Date
    let to: Date
    /// 照以前该买（抽）多少。
    let usual: Double
    /// 真的买了（抽了）多少。
    let real: Double
    /// 大于 0：手上还没抽完的，先不扣。小于 0：这段时间以前剩下、在这段时间里抽掉的，也得算上。多半是 0。
    let carried: Double
    let usualCost: Double
    let realCost: Double
    let carriedCost: Double

    /// 省下多少；比以前还多是负的。
    var saved: Double { ((usual - real + carried) * 10).rounded() / 10 }
    var savedCost: Double { usualCost - realCost + carriedCost }

    /// 一共几天。
    var days: Double {
        max(0, to.timeIntervalSince(from)) / 86_400
    }
}

/// 今天以前的那几天，真的买了（抽了）多少，对着以前的量。天色、「少了百分之几」、「一年能省多少」都看它。
/// 今天的不算进去：记一笔，天不会当场暗下去，过了零点才算。
struct Lately: Equatable, Sendable {
    /// 一共看几天。
    var span: Int
    /// 其中几天还没开始记：照以前的量算，不当成少抽了。
    var missing: Int
    /// 记着的那几天里真的有几包（一根一根记的，二十根算一包）、花了多少钱。
    var packs: Double
    var cost: Double
    /// 其中一根一根记的有几根。
    var sticks: Int
    /// 以前一天几包。
    var rate: Double

    /// 照以前，这么多天该有几包。
    var usual: Double {
        Double(span) * rate
    }

    /// 比以前少了几成，0...1。比以前还多算 0。
    var gone: Double {
        Noise.clamp(1 - (packs + Double(missing) * rate) / usual, 0, 1)
    }
}

/// 一个月的一栋楼（记录页「省下的钱」那张图）。单位都是包。
struct MonthSavings: Equatable, Sendable {
    /// 那个月 1 号的零点。
    var date: Date
    /// 照以前，过掉的那些天该有几包、还没到的那些天该有几包。
    var usual = 0.0
    var ahead = 0.0
    /// 真的有几包。
    var real = 0.0
}

/// 手上这一包（一趟买了几包的，那几包）撑到现在了。
struct PackSpan: Equatable, Sendable {
    /// 什么时候买的、几包。
    var since: Date
    var count: Int
    /// 照以前的快慢，这些该抽多久（秒）。
    var usual: TimeInterval
    /// 自己最久的那一包撑了多久（秒；一趟买几包的平均到一包）。还没有抽完过的是 nil。
    var best: TimeInterval?
    /// 上一包撑了多久（也是平均到一包）。
    var last: TimeInterval?
}

// MARK: - 怎么记

extension Journal {
    /// 现在是哪种记法。还没挑过的是抽一根记一根：2026-12-31 以前只有它。
    var logStyle: LogStyle {
        logging?.last?.logStyle ?? .sticks
    }

    /// 挑过没有。没挑过的，第一次打开的那一页、更新上来头一回点开「记录」的时候问一次。
    var hasChosenLogStyle: Bool {
        !(logging ?? []).isEmpty
    }

    /// 那一刻是哪种记法。
    func logStyle(at date: Date) -> LogStyle {
        let choices = logging ?? []
        return (choices.last(where: { $0.date <= date }) ?? choices.first)?.logStyle ?? .sticks
    }

    /// 真烟是从哪一刻起记的，省了多少从这儿算起。还没挑过记法的（2026-12-31 以前的存档）是开始用的那一刻；
    /// 挑过的是头一回挑好的那一刻，后来补记了更早的一包，就挪到那一包。
    /// 挑好以前零星记过的几根真烟还在月历里，不进这本账：那些天别的抽了没有，不知道。
    var loggedSince: Date {
        guard let first = logging?.first?.date else { return startDate }
        return max(startDate, min(first, (packs ?? []).map(\.date).min() ?? first))
    }

    /// 换一种记法。两种记下的都留着。
    mutating func chooseLogStyle(_ style: LogStyle, now: Date) {
        // 头一回挑：从这一刻算起。那以前的日子是真没抽、还是没记，不知道，不能当成省下的
        // （从旧版更新上来的人，一挑好就「省了几百块」；零星记过一两根的也一样）
        var choices = logging ?? []
        if choices.isEmpty {
            choices = [LogChoice(style, since: max(startDate, now))]
        }
        // 换过来以后什么都没记过的那一回不算数：来回点着看看的，不留下一串
        while let last = choices.last, !hasLogged(in: last, isFirst: choices.count == 1) {
            choices.removeLast()
            if choices.isEmpty {
                choices = [LogChoice(style, since: last.date)]
                break
            }
        }
        if choices.last?.logStyle != style {
            choices.append(LogChoice(style, since: now))
        }
        logging = choices
    }

    /// 换成这一种以后记过真烟（买的、抽的都算）没有。头一回挑的那一种，买的不看是哪天：补记的可能比挑的那一刻还早。
    private func hasLogged(in choice: LogChoice, isFirst: Bool) -> Bool {
        realSmokes.contains { $0.date >= choice.date } || (packs ?? []).contains { isFirst || $0.date >= choice.date }
    }

    /// 刚记下的那一包（一条），还能不能撤销：跟真烟一样是十分钟（undoWindow）。过了时候是 nil。
    func undoablePurchase(now: Date) -> PackPurchase? {
        guard let last = (packs ?? []).max(by: { $0.date < $1.date }) else { return nil }
        let age = now.timeIntervalSince(last.date)
        return age >= 0 && age <= Self.undoWindow ? last : nil
    }

    /// 那一天买过的烟，从早到晚。
    func purchases(on day: Date, calendar: Calendar = .current) -> [PackPurchase] {
        (packs ?? []).filter { calendar.isDate($0.date, inSameDayAs: day) }.sorted { $0.date < $1.date }
    }

    /// 一趟一趟买的烟，从早到晚。
    var outings: [PackOuting] {
        var result: [PackOuting] = []
        for purchase in (packs ?? []).sorted(by: { $0.date < $1.date }) where purchase.count > 0 {
            if let last = result.last, purchase.date.timeIntervalSince(last.date) <= PackOuting.gather {
                result[result.count - 1].count += purchase.count
                result[result.count - 1].cost += purchase.cost
            } else {
                result.append(PackOuting(date: purchase.date, count: purchase.count, cost: purchase.cost))
            }
        }
        return result
    }

    /// 手上这一包撑到现在了。这一阵还没记过买烟、或者现在是一根一根记的，是 nil。
    func packSpan() -> PackSpan? {
        guard logStyle == .packs else { return nil }
        // 当中有一阵是一根一根记的，前后两趟就不挨着：隔的那么久不是一包撑出来的
        let breaks = (logging ?? []).filter { $0.logStyle == .sticks }.map(\.date)
        func isWhole(_ from: Date, _ to: Date) -> Bool {
            !breaks.contains { $0 > from && $0 <= to }
        }
        let all = outings
        guard let now = all.last, isWhole(now.date, .distantFuture) else { return nil }
        var lasted: [TimeInterval] = []
        for (one, next) in zip(all, all.dropFirst()) where isWhole(one.date, next.date) {
            lasted.append(next.date.timeIntervalSince(one.date) / Double(one.count))
        }
        return PackSpan(since: now.date, count: now.count, usual: Double(now.count) / profile.rate * 86_400,
                        best: lasted.max(), last: lasted.last)
    }
}

// MARK: - 算账

extension Journal {
    /// 这本账从哪一刻记起。
    /// 一上来就是买烟的时候记的：从头一回买烟算起；一直没去买的，当手上那一包照以前的快慢抽完了才算起。
    /// 挑好记法的那会儿口袋里多半还有一包，不这样的话，什么都没变的人头一天就「省」了一包。
    /// 一上来是一根一根记的：从开始记的那一刻算起（loggedSince）。
    var ledgerStart: Date {
        if let opening {
            return opening.start
        }
        let since = loggedSince
        guard logStyle(at: since) == .packs else { return since }
        let first = (packs ?? []).map(\.date).min() ?? .distantFuture
        return max(startDate, min(first, since.addingTimeInterval(86_400 / profile.rate)))
    }

    /// 那几个时刻（从早到晚），这本账各记到哪了。
    func balances(at moments: [Date]) -> [PackBalance] {
        let rate = profile.rate
        var balance = opening ?? PackBalance(start: ledgerStart)
        let from = balance.date
        // 要一件一件过的：买烟的每一趟，还有哪一刻换了记法（outing 是 nil）。同一刻的先算买烟
        struct Step {
            var date: Date
            var outing: PackOuting?
        }
        var steps: [Step] = outings.map { outing in
            Step(date: max(outing.date, from), outing: outing)
        }
        for choice in (logging ?? []).dropFirst() where choice.date > from {
            steps.append(Step(date: choice.date, outing: nil))
        }
        steps.sort { $0.date != $1.date ? $0.date < $1.date : $0.outing != nil && $1.outing == nil }
        var results: [PackBalance] = []
        var index = 0
        for moment in moments {
            while index < steps.count, steps[index].date <= moment {
                balance.run(to: steps[index].date, rate: rate)
                if let outing = steps[index].outing {
                    balance.buy(outing)
                } else {
                    balance.change()
                }
                index += 1
            }
            balance.run(to: moment, rate: rate)
            results.append(balance)
        }
        return results
    }

    /// 从 from 到 to 的一笔账。
    func bill(from: Date, to: Date) -> SavingsBill {
        let start = ledgerStart
        let end = balances(at: [from, to])
        // 从头算起的，那时候手上什么都没有
        let isWhole = from <= start
        let first = isWhole ? PackBalance(start: start) : end[0], last = end[1]
        // 这本账记起来以前零星记过的几根不算
        let sticks = realSmokes.filter { (isWhole ? $0.date >= start : $0.date > from) && $0.date <= to }.count
        let days = max(0, last.date.timeIntervalSince(first.date)) / 86_400

        let style = logStyle
        let size = Double(max(1, profile.packSize))
        // 一包是几个单位
        let unit: Double = style == .packs ? 1 : size
        let should: Double = profile.rate * days * unit
        let did: Double = (last.bought - first.bought + Double(sticks) / size) * unit
        let gap: Double = (last.stock - first.stock) * unit
        let net: Double = should - did + gap
        let isRound = abs(did - did.rounded()) < 1e-6
        // 一包切成几份来写：平常就是整的；两种记法掺着、真的不是整包，写到一位小数（根本来就小，不用切）
        let parts: Double = isRound || style == .sticks ? 1 : 10
        let saved = Self.whole(net * parts)
        let real = Int((did * parts + 1e-6).rounded())
        let usual: Int, carried: Int
        if isRound {
            // 真的是整数：两头朝同一边取整，差出来的那一项就只在手上真有没抽完的（或者真有以前剩下的）时候才不是 0
            usual = Int(net > -1e-6 ? (should + 1e-6).rounded(.down) : (should - 1e-6).rounded(.up))
            carried = saved - usual + real
        } else {
            // 两种记法掺着的：手上的照实写，零头并在「照以前」里
            carried = Self.whole(gap * parts)
            usual = saved + real - carried
        }
        let before = Double(usual) / parts, now = Double(real) / parts, kept = Double(carried) / parts
        return SavingsBill(style: style, from: first.date, to: last.date, usual: before, real: now, carried: kept,
                           usualCost: before / unit * profile.packPrice,
                           realCost: last.spent - first.spent + Double(sticks) * profile.pricePerCigarette,
                           carriedCost: kept / unit * (kept > 0 ? last.price : first.price))
    }

    /// 这个月、最近一年、一共的那笔账。
    func bill(_ span: SavingsSpan, now: Date, calendar: Calendar = .current) -> SavingsBill {
        let start = ledgerStart
        let from: Date = switch span {
        case .month: calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? start
        case .year: calendar.date(byAdding: .year, value: -1, to: now) ?? start
        case .all: start
        }
        return bill(from: max(from, start), to: now)
    }

    /// 月历最底下那一笔：从 from 到 to（不含）真的买了（抽了）多少、花了多少钱。只买过烟的数包，只一根一根记过的数根。
    /// 两种都有的，跟「省下的钱」那张单子（bill）写同一个数：不然同一个月，上面写真的买了 10.1 包，底下写买了 3 包。
    /// 买过烟以后，这本账记起来以前零星记过的几根也跟单子一样不算（那几天的格子里照样写着）。
    func outlay(from: Date, to: Date, now: Date) -> (style: LogStyle, count: Double, cost: Double) {
        let bought = (packs ?? []).filter { $0.date >= from && $0.date < to }
        let sticks = realSmokes.filter { $0.date >= from && $0.date < to }
        if bought.isEmpty {
            let count = Double(sticks.count)
            return (sticks.isEmpty ? logStyle : .sticks, count, count * profile.pricePerCigarette)
        }
        let start = ledgerStart
        if sticks.contains(where: { $0.date >= start }) {
            let mixed = self.bill(from: max(from, start), to: min(to, now))
            return (mixed.style, mixed.real, mixed.realCost)
        }
        return (.packs, Double(bought.reduce(0) { $0 + $1.count }), bought.reduce(0) { $0 + $1.cost })
    }

    /// 往 0 那头取整：省下的少说一点，不多说。
    private static func whole(_ value: Double) -> Int {
        Int(value > -1e-6 ? (value + 1e-6).rounded(.down) : (value - 1e-6).rounded(.up))
    }

    /// 天色、「少了百分之几」看最近的几天：一根一根记的看七天；买烟的时候记的看得长一点（一包是一大块，七天里买三包还是四包
    /// 差得多）：平常 30 天，买得稀的（一个星期一两包、一条一条买）看到够六趟，最长 120 天。
    /// 刚开始用、还没这么多天的，有几天看几天，可至少要看满 least 天，没开始用的那些天照以前的量补上：头几天的数跳得厉害，不能当真。
    /// 想看别的天数就给 wanted。
    func lately(now: Date, calendar: Calendar = .current, days wanted: Int? = nil) -> Lately {
        let today = calendar.startOfDay(for: now)
        let first = calendar.startOfDay(for: ledgerStart)
        // 开始记的那天到昨天，一共几天
        let tracked = max(0, calendar.dateComponents([.day], from: first, to: today).day ?? 0)
        let span: Int
        if let wanted {
            span = max(1, wanted)
        } else if logStyle == .sticks {
            span = Self.skySpan
        } else {
            let (least, most) = packWindow(today: today)
            span = min(most, max(least, tracked))
        }
        let missing = max(0, span - tracked)
        let from = calendar.date(byAdding: .day, value: missing - span, to: today) ?? today
        let ends = balances(at: [from, today])
        let sticks = realSmokes.filter { $0.date >= from && $0.date < today }.count
        return Lately(span: span, missing: missing,
                      packs: ends[1].bought - ends[0].bought + Double(sticks) / Double(max(1, profile.packSize)),
                      cost: ends[1].spent - ends[0].spent + Double(sticks) * profile.pricePerCigarette,
                      sticks: sticks, rate: profile.rate)
    }

    /// 最长看多少天。
    static let longestWindow = 120

    /// 买烟的时候记的人，至少看几天、最多看几天。照平常一趟买几包：看得到六趟才不会一下子跳一大截。
    private func packWindow(today: Date) -> (least: Int, most: Int) {
        let since = today.addingTimeInterval(-86_400 * Double(Self.longestWindow))
        let recent = outings.filter { $0.date >= since && $0.date < today }
        let typical = recent.isEmpty ? 1 : Double(recent.reduce(0) { $0 + $1.count }) / Double(recent.count)
        let need = Int((6 * typical / profile.rate).rounded(.up))
        // 凑成整月：30、60、90、120 天
        let most = min(Self.longestWindow, max(1, (need + 29) / 30) * 30)
        return (min(most, max(Self.skySpan, need)), most)
    }

    /// 照最近这样买（抽），一年能省多少钱，和这个「最近」是几天。头几天还看不出来、没省的是 nil；
    /// 记满一年的也是 nil：那时候看真的省了多少就行，不用猜。
    func yearAhead(now: Date, calendar: Calendar = .current) -> (days: Int, money: Double)? {
        let tracked = calendar.dateComponents([.day], from: calendar.startOfDay(for: ledgerStart),
                                              to: calendar.startOfDay(for: now)).day ?? 0
        var recent = lately(now: now, calendar: calendar)
        guard tracked < 365, recent.missing == 0 else { return nil }
        if logStyle == .sticks {
            // 天色只看七天；一年能省多少看得长一点，一两个周末不至于把它带歪
            recent = lately(now: now, calendar: calendar, days: min(30, max(Self.skySpan, tracked)))
        }
        let money = profile.yearly - 365 * recent.cost / Double(recent.span)
        return money > 0 ? (recent.span, money) : nil
    }

    /// 一个月一栋楼：从 first 那个月起，一共 count 个月，各该有几包、真的有几包。还没到的月份只有 ahead。
    func monthSavings(from first: Date, count: Int, now: Date, calendar: Calendar = .current) -> [MonthSavings] {
        guard count > 0, let start = calendar.date(from: calendar.dateComponents([.year, .month], from: first)) else { return [] }
        let edges = (0...count).map { calendar.date(byAdding: .month, value: $0, to: start) ?? start }
        let begin = ledgerStart, rate = profile.rate
        // 照以前，from 到 to 该有几包；这本账还没记起来的那些天不算
        func usual(_ from: Date, _ to: Date) -> Double {
            rate * max(0, to.timeIntervalSince(max(from, begin))) / 86_400
        }
        var months: [MonthSavings] = []
        for index in 0..<count {
            let from = edges[index], to = edges[index + 1]
            months.append(MonthSavings(date: from, usual: usual(from, min(to, now)), ahead: usual(max(from, now), to)))
        }
        // 那一刻落在第几个月；不在里头是 nil
        func slot(_ moment: Date) -> Int? {
            guard moment >= edges[0], moment < edges[count] else { return nil }
            return (edges.firstIndex { $0 > moment } ?? 1) - 1
        }
        for outing in outings {
            if let index = slot(outing.date) {
                months[index].real += Double(outing.count)
            }
        }
        let one = 1 / Double(max(1, profile.packSize))
        for smoke in realSmokes where smoke.date >= begin {
            if let index = slot(smoke.date) {
                months[index].real += one
            }
        }
        return months
    }
}

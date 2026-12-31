import Foundation

/// 小组件要看的那几样，从记录里摘出来的一小份。
/// 小组件在另一个进程里，读不到 App 的存档；App 每次存盘把这份摘要交给它（放在两边共用的钥匙串里，所以要小：
/// 几年的记录摘出来也只有几千字节）。
/// 照它还原出来的记录（journal），算小组件上那几样——今天抽了几根真烟、手上这一包撑了多久、今天点了几根空的、天色、
/// 亮了几扇窗、省下的钱——跟原来的记录算出来一样；别的（每一次的回答、走过的路、为什么想戒）都不带。
struct WidgetDigest: Codable, Equatable, Sendable {
    var startDate: Date
    var profile: Profile
    /// 最近这些天抽的真烟的时刻，从早到晚：今天抽了几根、天色（看今天以前的七天）都靠它；更早的只带笔数。
    /// 早先的摘要里没有这一项（那时候带的是抽过真烟的日子 smokyDays，现在不看了）：App 打开一次就换成新的。
    var smoked: [Date]?
    /// 省下的那本账记起来以后（Journal.ledgerStart），真烟一共记了几笔：省下的钱要扣掉它。
    var realCount: Int
    /// 最近忍住的那些次的时刻，从早到晚，最多 recent 次；今天的次数也在这里面。
    var resisted: [Date]
    /// 一共忍住了几次：天台上亮几扇「你的窗」看它。早先的摘要里没有这一项。
    var total: Int?
    /// 没带过来的那些次里，圣诞那几天忍住的是第几次（从 0 数）：它们点亮的窗是彩色的，过了多久都是。没有是 nil。
    var festive: [Int]?
    /// 真烟的记法换过哪几回（Journal.logging）。没挑过是 nil。
    var logging: [LogChoice]?
    /// 最近买的烟，从早到晚：天色要看多少天就带多少天。没买过是 nil。
    var bought: Shopping?
    /// 更早买的那些，账记到哪了。没有更早的是 nil。
    var opening: PackBalance?
    /// 真烟的时刻只带最近那几天的（smoked）；买烟的时候记的人天色要看得更久，再往前的那些天哪天抽了几根。没有是 nil。
    var earlier: Tally?

    /// 买烟的几笔，一样一列：一笔一份地存，光是名字就占掉一大半。
    struct Shopping: Codable, Equatable, Sendable {
        var dates: [Date]
        var counts: [Int]
        var prices: [Double]
    }

    /// 哪天几根：那天头一根的时刻，和那天的根数。
    struct Tally: Codable, Equatable, Sendable {
        var days: [Date]
        var counts: [Int]
    }

    /// 忍住的时刻带几次：一天再多也用不完；更早的只带次数。
    static let recent = 240
    /// 真烟的时刻带今天和今天以前这么多天的：天色看七天，多带一天，换夏令时的那天也不缺。
    static let smokedDays = Journal.skySpan + 1
    /// 买的烟带今天和今天以前这么多天的，也多带两天。
    static let boughtDays = Journal.longestWindow + 2

    /// now 是交出去的这一刻：真烟只带离它近的那些天。
    init(_ journal: Journal, now: Date = .now, calendar: Calendar = .current) {
        startDate = journal.startDate
        profile = journal.profile
        let today = calendar.startOfDay(for: now)
        let from = calendar.date(byAdding: .day, value: -Self.smokedDays, to: today) ?? today
        smoked = journal.realSmokes.map(\.date).filter { $0 >= from }.sorted()
        let start = journal.ledgerStart
        realCount = journal.realSmokes.filter { $0.date >= start }.count
        resisted = Array(journal.virtualSmokes.map(\.date).sorted().suffix(Self.recent))
        total = journal.virtualSmokes.count
        let missing = journal.virtualSmokes.count - resisted.count
        let early = journal.christmasWindows(calendar: calendar).filter { $0 < missing }.sorted()
        festive = early.isEmpty ? nil : early

        logging = journal.logging
        let since = calendar.date(byAdding: .day, value: -Self.boughtDays, to: today) ?? today
        if let last = journal.outings.last {
            // 从 cut 那一刻起一笔一笔带。最后买的那一趟总带着：很久没买了的人，手上那一包撑了多久还要从它数
            let packs = (journal.packs ?? []).filter { $0.count > 0 }.sorted { $0.date < $1.date }
            let cut = min(since, last.date)
            let kept = packs.filter { $0.date >= cut }
            bought = Shopping(dates: kept.map(\.date), counts: kept.map(\.count), prices: kept.map(\.price))
            if kept.count < packs.count {
                var before = journal
                before.packs = packs.filter { $0.date < cut }
                opening = before.balances(at: [cut])[0]
            }
        }
        guard journal.logStyle == .packs else { return }
        // 换成买烟的时候记以前，一根一根记过的那些天。挑好记法的那天分成两截：挑好以前的几根不进账，不能并在一起
        var days: [Date] = [], counts: [Int] = []
        for smoke in journal.realSmokes.map(\.date).filter({ $0 >= since && $0 < from }).sorted() {
            if let day = days.last, calendar.isDate(day, inSameDayAs: smoke), (day >= start) == (smoke >= start) {
                counts[counts.count - 1] += 1
            } else {
                days.append(smoke)
                counts.append(1)
            }
        }
        earlier = days.isEmpty ? nil : Tally(days: days, counts: counts)
    }

    /// 照摘要还原出来的记录：只有算小组件上那几样用得着的部分。
    var journal: Journal {
        var journal = Journal(startDate: startDate)
        journal.profile = profile
        // 再往前的那些天，哪天几根
        var lately: [Date] = []
        if let earlier {
            for (day, count) in zip(earlier.days, earlier.counts) {
                lately += Array(repeating: day, count: max(0, count))
            }
        }
        lately += smoked ?? []
        journal.logging = logging
        journal.opening = opening
        if let bought {
            journal.packs = zip(bought.dates, zip(bought.counts, bought.prices)).map { date, rest in
                PackPurchase(date: date, count: rest.0, price: rest.1)
            }
        }
        // 更早的那些真烟：哪一刻抽的用不着，笔数要对。放在这本账记起来的那一刻：还有更早的真烟，
        // 那一刻就一定在带过来的这些天以前，不会算进哪一天。
        let start = journal.ledgerStart
        let counted = lately.filter { $0 >= start }.count
        journal.realSmokes = Array(repeating: RealSmoke(date: start), count: max(0, realCount - counted))
            + lately.map { RealSmoke(date: $0) }
        // 没带过来的那些次：哪一刻用不着，次数要对（放在很早以前，不算进哪一天）
        let missing = max(0, (total ?? resisted.count) - resisted.count)
        journal.virtualSmokes = longAgo(missing).map { VirtualSmoke(date: $0) } + resisted.map { VirtualSmoke(date: $0) }
        return journal
    }

    /// 给没带过来的那些次编的时刻，从早到晚：很早以前，一年一次，放在年中；圣诞那几天忍住的放在那一年的圣诞里，
    /// 照它还原出来，那几扇窗还是彩色的。排在你的窗以外的那些不看是哪天，都放在最后那一年。
    private func longAgo(_ count: Int) -> [Date] {
        guard let festive, !festive.isEmpty else {
            return Array(repeating: .distantPast, count: count)
        }
        let bright = Set(festive)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let far = MyWindows.count
        let last = calendar.date(from: DateComponents(year: far + 1, month: 6, day: 1)) ?? .distantPast
        return (0..<count).map { index in
            guard index < far else { return last }
            let isBright = bright.contains(index)
            // 圣诞的放在 23 日中午：手机在哪个时区都还在那几天里
            return calendar.date(from: DateComponents(year: index + 1, month: isBright ? 12 : 6, day: isBright ? 23 : 1,
                                                      hour: 12)) ?? .distantPast
        }
    }
}

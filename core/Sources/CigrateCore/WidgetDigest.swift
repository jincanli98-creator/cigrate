import Foundation

/// 小组件要看的那几样，从记录里摘出来的一小份。
/// 小组件在另一个进程里，读不到 App 的存档；App 每次存盘把这份摘要交给它（放在两边共用的钥匙串里，所以要小：
/// 几年的记录摘出来也只有几千字节）。
/// 照它还原出来的记录（journal），算小组件上那几样——没抽真烟的日子、离天亮的天数、天色、亮了几扇窗、
/// 今天忍住的次数、省下的钱——跟原来的记录算出来一样；别的（每一次的回答、走过的路、为什么想戒）都不带。
struct WidgetDigest: Codable, Equatable, Sendable {
    var startDate: Date
    var profile: Profile
    /// 抽过真烟的日子：每天只留头一笔的时刻，从早到晚。天数、今天下不下雨看它。
    var smokyDays: [Date]
    /// 真烟一共记了几笔：省下的钱要扣掉它。
    var realCount: Int
    /// 最近忍住的那些次的时刻，从早到晚，最多 recent 次；今天的次数也在这里面。
    var resisted: [Date]
    /// 一共忍住了几次：天台上亮几扇「你的窗」看它。早先的摘要里没有这一项。
    var total: Int?
    /// 没带过来的那些次里，圣诞那几天忍住的是第几次（从 0 数）：它们点亮的窗是彩色的，过了多久都是。没有是 nil。
    var festive: [Int]?

    /// 忍住的时刻带几次：一天再多也用不完；更早的只带次数。
    static let recent = 240

    init(_ journal: Journal, calendar: Calendar = .current) {
        startDate = journal.startDate
        profile = journal.profile
        var seen = Set<Date>()
        smokyDays = journal.realSmokes.map(\.date).sorted().filter { date in
            seen.insert(calendar.startOfDay(for: date)).inserted
        }
        realCount = journal.realSmokes.count
        resisted = Array(journal.virtualSmokes.map(\.date).sorted().suffix(Self.recent))
        total = journal.virtualSmokes.count
        let missing = journal.virtualSmokes.count - resisted.count
        let early = journal.christmasWindows(calendar: calendar).filter { $0 < missing }.sorted()
        festive = early.isEmpty ? nil : early
    }

    /// 照摘要还原出来的记录：只有算小组件上那几样用得着的部分。
    var journal: Journal {
        var journal = Journal(startDate: startDate)
        journal.profile = profile
        journal.realSmokes = smokyDays.map { RealSmoke(date: $0) }
        if let last = smokyDays.last, realCount > smokyDays.count {
            // 同一天的第二笔、第三笔：哪一刻抽的用不着，笔数要对
            journal.realSmokes += Array(repeating: RealSmoke(date: last), count: realCount - smokyDays.count)
        }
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

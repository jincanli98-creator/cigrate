import Foundation

/// 小组件要看的那几样，从记录里摘出来的一小份。
/// 小组件在另一个进程里，读不到 App 的存档；App 每次存盘把这份摘要交给它（放在两边共用的钥匙串里，所以要小：
/// 几年的记录摘出来也只有几千字节）。
/// 照它还原出来的记录（journal），算小组件上那几样——没抽真烟的日子、离天亮的天数、天色、亮了几成窗、
/// 今天忍住的次数、省下的钱——跟原来的记录算出来一样；别的（每一次的回答、走过的路、为什么想戒）都不带。
struct WidgetDigest: Codable, Equatable, Sendable {
    var startDate: Date
    var profile: Profile
    /// 抽过真烟的日子：每天只留头一笔的时刻，从早到晚。天数、今天下不下雨看它。
    var smokyDays: [Date]
    /// 真烟一共记了几笔：省下的钱要扣掉它。
    var realCount: Int
    /// 最近忍住的那些次的时刻，从早到晚，最多 Journal.fullyLit 次；今天的次数也在这里面。
    var resisted: [Date]
    /// 一共忍住了几次：天台上亮几扇「你的窗」看它。早先的摘要里没有这一项。
    var total: Int?

    init(_ journal: Journal, calendar: Calendar = .current) {
        startDate = journal.startDate
        profile = journal.profile
        var seen = Set<Date>()
        smokyDays = journal.realSmokes.map(\.date).sorted().filter { date in
            seen.insert(calendar.startOfDay(for: date)).inserted
        }
        realCount = journal.realSmokes.count
        resisted = Array(journal.virtualSmokes.map(\.date).sorted().suffix(Journal.fullyLit))
        total = journal.virtualSmokes.count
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
        journal.virtualSmokes = Array(repeating: VirtualSmoke(date: .distantPast), count: missing)
            + resisted.map { VirtualSmoke(date: $0) }
        return journal
    }
}

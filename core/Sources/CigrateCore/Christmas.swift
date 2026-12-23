import Foundation

/// 圣诞那几天（公历 12 月 20 日到 26 日，照手机上的日子算）：天台下的是雪，女儿墙上挂着彩灯，城里立着一棵亮着的树，
/// 窗外会飞过一架雪橇（Sighting.sleigh）。那几天忍住的每一次，亮起来的那扇「你的窗」是彩色的，过了节也留着。
/// 别的什么都不变，过了就跟平常一模一样。不存任何状态：窗外是什么样还是从钟点和记录里算（Journal.scenery）。
enum Christmas {
    /// 从 12 月几号到几号（最后那天也算）。
    static let firstDay = 20
    static let lastDay = 26

    /// 这一刻在不在那几天里。
    static func isOn(_ date: Date, calendar: Calendar = .current) -> Bool {
        if let forced {
            return forced != "NO"
        }
        return date >= season(from: date, calendar: calendar).start
    }

    /// date 这一刻正赶上的、或者往后最近的那个圣诞：从 20 日零点到 27 日零点（到零点就不算了）。
    /// 手机用的是别的历法（佛历、农历）也照公历的日子算，时区跟着手机。
    static func season(from date: Date, calendar: Calendar = .current) -> DateInterval {
        let western = gregorian(like: calendar)
        let year = western.component(.year, from: date)
        let this = season(year: year, in: western)
        return date < this.end ? this : season(year: year + 1, in: western)
    }

    private static func season(year: Int, in calendar: Calendar) -> DateInterval {
        let start = calendar.date(from: DateComponents(year: year, month: 12, day: firstDay)) ?? .distantFuture
        let end = calendar.date(from: DateComponents(year: year, month: 12, day: lastDay + 1)) ?? .distantFuture
        return DateInterval(start: start, end: max(start, end))
    }

    /// 平安夜、圣诞节当天：文字上单说一声的那两天。
    enum Feast: Sendable {
        case eve, day
    }

    /// 这一天是平安夜还是圣诞节；都不是是 nil。
    static func feast(on date: Date, calendar: Calendar = .current) -> Feast? {
        if forced == "eve" {
            return .eve
        }
        if forced == "day" {
            return .day
        }
        let parts = gregorian(like: calendar).dateComponents([.month, .day], from: date)
        guard parts.month == 12 else { return nil }
        switch parts.day {
        case 24: return .eve
        case 25: return .day
        default: return nil
        }
    }

    private static func gregorian(like calendar: Calendar) -> Calendar {
        var western = Calendar(identifier: .gregorian)
        western.timeZone = calendar.timeZone
        return western
    }

    /// 只给云端截图用（调试编译才认）：「-christmas NO」是平常日子的样子，「-christmas YES」是那几天的样子，
    /// 「-christmas eve」「-christmas day」是平安夜、圣诞节当天。没给就照日子算。
    private static var forced: String? {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "christmas")
        #else
        return nil
        #endif
    }

    // MARK: - 城里的那棵树

    /// 立在最远一排第几栋楼的楼顶上。挑的是这一栋：衬着天，前后都没有楼挡着，一扇「你的窗」都不压，
    /// 「抽一根」里也正好在烟的右边，不被烟和打火机挡住。
    static let treeBuilding = 6
    /// 多高、最底下一层枝子多宽（原型画面的单位）。
    static let treeTall = 58.0
    static let treeWide = 36.0

    /// 树根在哪（竖着从地平线量，往下是正的，跟 Skyline 一样）。
    static var treeFoot: Vec {
        let building = Skyline.buildings[0][treeBuilding]
        return Vec(x: building.x + building.wide / 2, y: building.roof)
    }
}

extension Journal {
    /// 圣诞那几天忍住的那几次，点亮的是第几扇「你的窗」（照时间先后，从 0 数）：这几扇是彩色的，过了节也留着。
    /// 「抽一根」每一帧都要看它，所以不一笔一笔去查日历：从早到晚走一遍，走过了一年的圣诞才去查下一年的。
    func christmasWindows(calendar: Calendar = .current) -> Set<Int> {
        var dates = virtualSmokes.map(\.date)
        if zip(dates, dates.dropFirst()).contains(where: { $0 > $1 }) {
            dates.sort()
        }
        var found = Set<Int>()
        var season: DateInterval?
        for (index, date) in dates.prefix(Skyline.mine.count).enumerated() {
            let near: DateInterval
            if let season, date < season.end {
                near = season
            } else {
                near = Christmas.season(from: date, calendar: calendar)
                season = near
            }
            if date >= near.start {
                found.insert(index)
            }
        }
        return found
    }

    /// 正赶上圣诞那几天，而且今年还没碰上过雪橇：下一根的头一件先给它（SightingPlan 的 owed）。
    func owesSleigh(now: Date, calendar: Calendar = .current) -> Bool {
        guard Christmas.isOn(now, calendar: calendar) else { return false }
        let start = Christmas.season(from: now, calendar: calendar).start
        return !(sightings ?? []).contains { $0.kind == Sighting.sleigh.rawValue && $0.date >= start }
    }
}

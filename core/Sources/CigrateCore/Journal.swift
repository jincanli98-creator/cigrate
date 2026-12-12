import Foundation

/// 抽完一根虚拟烟以后问「现在还想抽吗」，这是回答。攒下来能看出模拟抽烟到底有没有用。
enum Craving: String, Codable, Sendable, CaseIterable {
    /// 不想了。
    case gone
    /// 好一点了。
    case less
    /// 还是想。
    case same
}

/// 抽了一根虚拟烟，也就是忍住了一次真烟。
struct VirtualSmoke: Codable, Equatable, Sendable, Identifiable {
    var id = UUID()
    var date: Date
    /// 没回答（点了跳过）是 nil。
    var craving: Craving?
}

/// 抽了一根真烟。只记一笔，别的记录都不动。
struct RealSmoke: Codable, Equatable, Sendable, Identifiable {
    var id = UUID()
    var date: Date
}

/// 用户填的抽烟习惯，用来算省了多少钱。
struct Profile: Codable, Equatable, Sendable {
    /// 一包烟多少钱。
    var packPrice: Double = 25
    /// 一包几根。
    var packSize: Int = 20

    var pricePerCigarette: Double {
        packSize > 0 ? packPrice / Double(packSize) : 0
    }
}

/// 存在手机上的全部记录。
/// 存档是这个结构直接编成的 JSON：以后加字段要么用可选类型，要么自己写解码（decodeIfPresent），
/// 不然旧版本留下的存档会读不出来。
struct Journal: Codable, Equatable, Sendable {
    var profile = Profile()
    /// 从哪天开始戒的（第一次打开 App 的时间）。
    var startDate: Date
    var virtualSmokes: [VirtualSmoke] = []
    var realSmokes: [RealSmoke] = []
}

// MARK: - 统计

extension Journal {
    /// 一共忍住了几次。
    var resistedCount: Int { virtualSmokes.count }

    /// 某一天忍住了几次。
    func resistedCount(on day: Date, calendar: Calendar = .current) -> Int {
        virtualSmokes.filter { calendar.isDate($0.date, inSameDayAs: day) }.count
    }

    /// 省了多少钱：忍住一次算一根。
    var moneySaved: Double {
        Double(resistedCount) * profile.pricePerCigarette
    }

    /// 连续多少天没抽真烟：从最后一根真烟那天（没抽过就从开始戒的那天）数到今天，当天算 0。
    func smokeFreeDays(now: Date, calendar: Calendar = .current) -> Int {
        let last = realSmokes.map(\.date).max() ?? startDate
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: last),
                                           to: calendar.startOfDay(for: now)).day ?? 0
        return max(0, days)
    }

    /// 回答过「现在还想抽吗」的那些次里，说不想了或者好一点了的占多少。一次都没回答过是 nil。
    var reliefRate: Double? {
        let answers = virtualSmokes.compactMap(\.craving)
        guard !answers.isEmpty else { return nil }
        return Double(answers.filter { $0 != .same }.count) / Double(answers.count)
    }
}

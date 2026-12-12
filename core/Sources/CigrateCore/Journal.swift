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
    /// 没填过「以前一天抽几根」的时候按这么多算。
    static let usualPerDay = 20

    /// 一包烟多少钱。
    var packPrice: Double = 25
    /// 一包几根。
    var packSize: Int = 20
    /// 以前一天抽几根。没填过是 nil（早先的存档里没有这一项），按 usualPerDay 算。
    var cigarettesPerDay: Int?

    var pricePerCigarette: Double {
        packSize > 0 ? packPrice / Double(packSize) : 0
    }

    /// 以前一天抽几根，没填过就按通常的算。
    var perDay: Int {
        max(0, cigarettesPerDay ?? Self.usualPerDay)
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

    /// 比以前少抽了几根：从开始戒到现在，照以前的抽法本来会抽的，减去记下的真烟。不会是负的。
    /// 跟点了多少根虚拟烟没关系：一天点三十根虚拟烟，也不会比原来抽的还多。
    func cigarettesAvoided(now: Date) -> Double {
        let days: Double = max(0, now.timeIntervalSince(startDate)) / 86_400
        return max(0, days * Double(profile.perDay) - Double(realSmokes.count))
    }

    /// 省了多少钱：少抽的烟按一根的价钱算。
    func moneySaved(now: Date) -> Double {
        cigarettesAvoided(now: now) * profile.pricePerCigarette
    }

    /// 连续多少天没抽真烟：从最后一根真烟那天（没抽过就从开始戒的那天）数到今天，当天算 0。
    func smokeFreeDays(now: Date, calendar: Calendar = .current) -> Int {
        let last = realSmokes.map(\.date).max() ?? startDate
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: last),
                                           to: calendar.startOfDay(for: now)).day ?? 0
        return max(0, days)
    }

    /// 一天里每个钟点各忍住了几次：24 个数，下标是几点。打开 App 点虚拟烟的时刻，就是犯烟瘾的时刻。
    func resistedByHour(calendar: Calendar = .current) -> [Int] {
        var counts = [Int](repeating: 0, count: 24)
        for smoke in virtualSmokes {
            let hour = calendar.component(.hour, from: smoke.date)
            if counts.indices.contains(hour) {
                counts[hour] += 1
            }
        }
        return counts
    }

    /// 记录不到这么多次，看不出什么时候最容易想抽。
    static let peakMinimum = 10

    /// 最容易想抽的钟点（从几点到下一个整点）。记录太少返回 nil。
    /// 前后相邻的钟点也算一点进去，免得刚好跨过整点的被拆成两半；一样多的取早的那个。
    func peakHour(calendar: Calendar = .current) -> Int? {
        guard virtualSmokes.count >= Self.peakMinimum else { return nil }
        let counts = resistedByHour(calendar: calendar)
        var best = 0, bestScore = -1
        for hour in 0..<24 {
            let score = counts[(hour + 23) % 24] + 2 * counts[hour] + counts[(hour + 1) % 24]
            if score > bestScore {
                best = hour
                bestScore = score
            }
        }
        return best
    }

    /// 回答过「现在还想抽吗」的那些次里，说不想了或者好一点了的占多少。一次都没回答过是 nil。
    var reliefRate: Double? {
        let answers = virtualSmokes.compactMap(\.craving)
        guard !answers.isEmpty else { return nil }
        return Double(answers.filter { $0 != .same }.count) / Double(answers.count)
    }
}

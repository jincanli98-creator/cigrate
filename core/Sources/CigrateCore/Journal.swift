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
    /// 这一根里出过的那一样「不对劲」（Oddity 的 rawValue）；大多数的烟没有，是 nil。早先的存档里没有这一项。
    var oddity: String?
    /// 这一根是怎么抽的（抽完那张记录卡上写的几行）。2026-12-26 以前的存档里没有这一项。
    var note: SmokeNote?
}

/// 一根烟抽完留下的那几行：在哪、什么风、几口、多久、几口是使劲吹出去的、窗外碰上了什么。
/// 抽完的卡片上写的就是它，记录页点开它点亮的那扇窗，看到的还是它。
/// 名字都存成文字（rawValue），道理跟 SightingRecord 一样：退回旧版本也不至于整份记录读不出来。
struct SmokeNote: Codable, Equatable, Sendable {
    /// 在哪抽的（Backdrop 的 rawValue）。
    var place: String
    /// 坐在哪个位子（Seat 的 rawValue）。靠窗的、只有一个角度的地方都是 nil；2026-12-30 以前的也没有这一项。
    var seat: String?
    /// 风从左边来（true）还是右边来（false）；那儿没有一直往一边吹的风是 nil（Breeze.isFromLeft）。
    var windFromLeft: Bool?
    /// 吸了几口、用了多久（秒）、其中几口是自己使劲吹出去的。
    var puffs: Int
    var seconds: Double
    var blown = 0
    /// 窗外碰上的（Sighting 的 rawValue），按先后。
    var seen: [String] = []
    /// 那一样「不对劲」是第几口出来的（0 是还没吸第一口）；没出过是 nil。
    var oddPuff: Int?

    init(place: Backdrop, seat: Seat = .window, windFromLeft: Bool? = nil, stats: CloseScene.Stats,
         seen: [Sighting] = [], oddPuff: Int? = nil) {
        self.place = place.rawValue
        self.seat = seat == .window ? nil : seat.rawValue
        self.windFromLeft = windFromLeft
        puffs = stats.puffs
        seconds = stats.seconds
        blown = stats.blown
        self.seen = seen.map(\.rawValue)
        self.oddPuff = oddPuff
    }

    /// 在哪；这个版本不认识的是 nil。
    var backdrop: Backdrop? {
        Backdrop(rawValue: place)
    }

    /// 坐在哪个位子看出去的；这个版本不认识的算靠窗。
    var viewpoint: Seat {
        seat.flatMap(Seat.init(rawValue:)) ?? .window
    }

    /// 窗外碰上的几样，这个版本不认识的跳过。
    var sightings: [Sighting] {
        seen.compactMap(Sighting.init(rawValue:))
    }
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

/// 抽一根的时候窗外碰上的一件小事（见闻，Sighting）。
struct SightingRecord: Codable, Equatable, Sendable, Identifiable {
    var id = UUID()
    /// Sighting 的 rawValue。存成文字：以后加了新的一样又退回旧版本，也不至于整份记录读不出来。
    var kind: String
    var date: Date

    init(_ sighting: Sighting, date: Date) {
        kind = sighting.rawValue
        self.date = date
    }

    /// 是哪一样；这个版本不认识的是 nil。
    var sighting: Sighting? {
        Sighting(rawValue: kind)
    }
}

/// 碰上过的一样「不对劲」（Oddity）：偶尔有一根烟，抽着抽着出一点不合常理的小事。
struct OddityRecord: Codable, Equatable, Sendable, Identifiable {
    var id = UUID()
    /// Oddity 的 rawValue。存成文字，道理跟 SightingRecord 一样。
    var kind: String
    var date: Date

    init(_ oddity: Oddity, date: Date) {
        kind = oddity.rawValue
        self.date = date
    }

    /// 是哪一样；这个版本不认识的是 nil。
    var oddity: Oddity? {
        Oddity(rawValue: kind)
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
    /// 为什么想戒：用户自己写的一句话，熬过一阵烟瘾以后给他看。没写是 nil。
    var reason: String?
    /// 正在走的短途（高铁、飞机）。没在路上是 nil。
    var activeTrip: Trip?
    /// 走完的短途，从早到晚。早先的存档里没有这一项。
    var trips: [Trip]?
    /// 碰上过的见闻，从早到晚。早先的存档里没有这一项。
    var sightings: [SightingRecord]?
    /// 碰上过的「不对劲」，从早到晚。早先的存档里没有这一项。
    var oddities: [OddityRecord]?
    /// 自己做的烟和打火机。没做过是 nil；早先的存档里没有这一项。
    var own: OwnThings?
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

    /// 没抽真烟的日子一共有多少天：从开始那天数到今天（当天不算），抽过真烟的那几天不算。
    /// 跟 smokeFreeDays 不一样：抽了真烟不从头数，只是那一天不往前走。天台的天色看这个。
    func cleanDays(now: Date, calendar: Calendar = .current) -> Int {
        let today = calendar.startOfDay(for: now)
        let first = calendar.startOfDay(for: startDate)
        let elapsed = max(0, calendar.dateComponents([.day], from: first, to: today).day ?? 0)
        var smoky = Set<Date>()
        for smoke in realSmokes {
            let day = calendar.startOfDay(for: smoke.date)
            if day >= first, day < today {
                smoky.insert(day)
            }
        }
        return max(0, elapsed - smoky.count)
    }

    /// 离天亮（没抽真烟的日子满三十天）还有几天；已经亮了是 0。
    func daysToDawn(now: Date, calendar: Calendar = .current) -> Int {
        max(0, Int(Scenery.dawnDays) - cleanDays(now: now, calendar: calendar))
    }

    /// 今天抽过真烟没有。
    func smokedToday(now: Date, calendar: Calendar = .current) -> Bool {
        realSmokes.contains { calendar.isDate($0.date, inSameDayAs: now) }
    }

    /// 今天是头一天，而且还没抽真烟：天数是 0（当天不算），记录页要说一声「过了今晚就算」，不然只有一个干巴巴的 0。
    func isFirstDay(now: Date, calendar: Calendar = .current) -> Bool {
        calendar.isDate(startDate, inSameDayAs: now) && !smokedToday(now: now, calendar: calendar)
    }

    /// 刚记下的那根真烟还能撤销多少秒：手滑记错了，天色、身体恢复、省的钱都跟着变，得有一条退路。
    static let undoWindow = 600.0

    /// 刚记下的那根真烟（最后一根，记下还不到 undoWindow）；没有、或者过了时候是 nil。
    func undoableRealSmoke(now: Date) -> RealSmoke? {
        guard let last = realSmokes.max(by: { $0.date < $1.date }) else { return nil }
        let age = now.timeIntervalSince(last.date)
        return age >= 0 && age <= Self.undoWindow ? last : nil
    }

    /// 每忍住一次，城里有一扇「你的窗」专门为这一次亮起来（MyWindows，画的时候看 Scenery.resisted）。
    /// 第 window 扇是哪一次忍住点亮的：按时间先后，第 0 扇是第一次。没有这一次是 nil。
    func resist(lighting window: Int) -> VirtualSmoke? {
        guard window >= 0, window < virtualSmokes.count else { return nil }
        return virtualSmokes.sorted { $0.date < $1.date }[window]
    }

    /// 这一样见闻碰上过几次。
    func timesSeen(_ sighting: Sighting) -> Int {
        (sightings ?? []).filter { $0.kind == sighting.rawValue }.count
    }

    /// 这一样「不对劲」碰上过几次。
    func timesMet(_ oddity: Oddity) -> Int {
        (oddities ?? []).filter { $0.kind == oddity.rawValue }.count
    }

    /// 碰上过哪几样「不对劲」。
    var oddKinds: Set<Oddity> {
        Set((oddities ?? []).compactMap(\.oddity))
    }

    /// 记录页上一共数几样「不对劲」：现在还会出的，加上碰上过、后来不再出了的（Oddity.restlessLighter）。
    var listedOddities: [Oddity] {
        Oddity.allCases.filter { Oddity.current.contains($0) || timesMet($0) > 0 }
    }

    /// 这一程里忍住了几次。
    func resistedCount(during trip: Trip, now: Date) -> Int {
        let until = trip.end ?? now
        return virtualSmokes.filter { $0.date >= trip.start && $0.date <= until }.count
    }

    /// 窗外现在是什么样。place 是在哪：正在走一程的话是那一程的车窗、舷窗，不然是用户选的地方。
    /// 圣诞那几天（Christmas）也照 now 算：小组件提前排好的后面几天，到了日子自己会换。
    func scenery(place: Backdrop, now: Date, calendar: Calendar = .current) -> Scenery {
        let days = cleanDays(now: now, calendar: calendar)
        return Scenery(place: activeTrip?.backdrop ?? place, days: Double(days),
                       isRaining: days < 3 || smokedToday(now: now, calendar: calendar),
                       progress: activeTrip?.progress(at: now) ?? Scenery.onTheWay, isOnTrip: activeTrip != nil,
                       resisted: resistedCount, isChristmas: Christmas.isOn(now, calendar: calendar),
                       festive: christmasWindows(calendar: calendar))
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

    /// 「现在还想抽吗」每种回答各有几次，顺序是不想了、好一点了、还是想。跳过没答的不算。
    var cravingCounts: [Int] {
        Craving.allCases.map { answer in
            virtualSmokes.filter { $0.craving == answer }.count
        }
    }

    /// 最近 days 天里每天的情况，从早到晚排，最后一个是今天。
    func recentDays(_ days: Int, now: Date, calendar: Calendar = .current) -> [DayRecord] {
        guard days > 0 else { return [] }
        let today = calendar.startOfDay(for: now)
        let first = calendar.startOfDay(for: startDate)
        var records: [DayRecord] = []
        for index in 0..<days {
            // 那一天离今天几天
            let ago = days - 1 - index
            let day = calendar.date(byAdding: .day, value: -ago, to: today) ?? today
            records.append(DayRecord(isTracked: day >= first, date: day))
        }
        for smoke in virtualSmokes {
            if let index = Self.slot(of: smoke.date, days: days, today: today, calendar: calendar) {
                records[index].resisted += 1
            }
        }
        for smoke in realSmokes {
            if let index = Self.slot(of: smoke.date, days: days, today: today, calendar: calendar) {
                records[index].realSmokes += 1
            }
        }
        return records
    }

    /// date 落在最近 days 天的第几格（最后一格是今天）；不在这些天里是 nil。
    private static func slot(of date: Date, days: Int, today: Date, calendar: Calendar) -> Int? {
        let ago = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: today).day ?? -1
        guard ago >= 0, ago < days else { return nil }
        return days - 1 - ago
    }

    /// 没抽真烟的天数要过的几道坎。
    static let milestones = [1, 3, 7, 14, 30, 60, 90, 180, 365]

    /// 没抽真烟的天数，下一个目标是几天、离它还差多远（0...1，上一个目标算 0）。
    /// 最后一个目标也过了以后，一年一年往上加。
    func milestone(now: Date, calendar: Calendar = .current) -> (goal: Int, progress: Double) {
        let days = smokeFreeDays(now: now, calendar: calendar)
        var previous = 0
        var goal: Int = Self.milestones.first(where: { $0 > days }) ?? 0
        if goal == 0 {
            // 过了一年：下一个整年
            let years = days / 365
            previous = years * 365
            goal = (years + 1) * 365
        } else if let index = Self.milestones.firstIndex(of: goal), index > 0 {
            previous = Self.milestones[index - 1]
        }
        let span = max(1, goal - previous)
        return (goal, Double(days - previous) / Double(span))
    }
}

/// 一天的情况（记录页的日历格用）。
struct DayRecord: Equatable, Sendable {
    /// 这一天在开始戒以后（之前的日子没有记录，画成空的）。
    var isTracked: Bool
    /// 哪一天（那天的零点）。
    var date = Date.distantPast
    /// 忍住了几次。
    var resisted = 0
    /// 抽了几根真烟。
    var realSmokes = 0
}

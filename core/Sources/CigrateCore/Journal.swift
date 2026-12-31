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

/// 以前是怎么买烟的：用户自己填的，省了多少都是对着它算。
struct Profile: Codable, Equatable, Sendable {
    /// 什么都没填过的时候按一天这么多根算。
    static let usualPerDay = 20

    /// 以前一包烟多少钱。
    var packPrice: Double = 25
    /// 一包几根。
    var packSize: Int = 20
    /// 以前一天抽几根。2026-12-31 以前问的是它，后来改问一个星期买几包（packsPerWeek）；填过的照它推出来。
    var cigarettesPerDay: Int?
    /// 以前一个星期买几包。没填过是 nil（早先的存档里没有这一项）。
    var packsPerWeek: Double?
    /// 下一次记买烟，一包先当是多少钱：改过哪一笔的价钱，就记住那个价。没改过是 nil，跟以前一样（packPrice）。
    var buyPrice: Double?

    var pricePerCigarette: Double {
        packSize > 0 ? packPrice / Double(packSize) : 0
    }

    /// 下一次记买烟，一包先填多少钱。
    var nextPrice: Double {
        buyPrice ?? packPrice
    }

    /// 以前一个星期买几包：没填过的照以前一天几根推，那个也没填过就按通常的算。
    var weekly: Double {
        let cigarettes = Double(cigarettesPerDay ?? Self.usualPerDay)
        return max(Self.weeklySteps[0], packsPerWeek ?? cigarettes * 7 / Double(max(1, packSize)))
    }

    /// 以前一天几包。
    var rate: Double {
        weekly / 7
    }

    /// 照以前的买法，一年要花多少钱。
    var yearly: Double {
        rate * 365 * packPrice
    }

    /// 「以前一个星期买几包」的加减号走的一格一格：三包以下半包一格，再往上一包一格。
    static let weeklySteps: [Double] = [0.5, 1, 1.5, 2, 2.5] + (3...42).map { Double($0) }

    /// 加减号按一下，到哪一格；到头了就停在那儿。
    static func weeklyStep(from value: Double, up: Bool) -> Double {
        if up {
            return weeklySteps.first(where: { $0 > value + 1e-9 }) ?? weeklySteps[weeklySteps.count - 1]
        }
        return weeklySteps.last(where: { $0 < value - 1e-9 }) ?? weeklySteps[0]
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
    /// 买烟的时候记下的（PackLedger）。没记过是 nil；早先的存档里没有这一项。
    var packs: [PackPurchase]?
    /// 真烟是哪种记法，换过几回，从早到晚，最后一个是现在的。没挑过是 nil，当抽一根记一根。
    var logging: [LogChoice]?
    /// 更早的那些买烟的账。App 自己的记录里永远是 nil（一笔一笔都在 packs 里）；小组件手上的那一份（WidgetDigest）
    /// 只带最近买的，更早的合成了这几个数。
    var opening: PackBalance?
}

// MARK: - 统计

extension Journal {
    /// 一共忍住了几次。
    var resistedCount: Int { virtualSmokes.count }

    /// 某一天忍住了几次。
    func resistedCount(on day: Date, calendar: Calendar = .current) -> Int {
        virtualSmokes.filter { calendar.isDate($0.date, inSameDayAs: day) }.count
    }

    /// 连续多少天没抽真烟：从最后一根真烟那天（没抽过就从开始戒的那天）数到今天，当天算 0。
    /// 界面上现在不用它了（记录页最大的数字是今天抽了几根真烟），milestone 还照它算。
    func smokeFreeDays(now: Date, calendar: Calendar = .current) -> Int {
        let last = realSmokes.map(\.date).max() ?? startDate
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: last),
                                           to: calendar.startOfDay(for: now)).day ?? 0
        return max(0, days)
    }

    /// 某一天抽了几根真烟。
    func realCount(on day: Date, calendar: Calendar = .current) -> Int {
        realSmokes.filter { calendar.isDate($0.date, inSameDayAs: day) }.count
    }

    /// 上一根真烟是什么时候抽的；一根都没记过是 nil。
    var lastRealSmoke: Date? {
        realSmokes.map(\.date).max()
    }

    /// 天色看今天以前的这么多天。买烟的时候记的看得更久一点（lately）。
    static let skySpan = 7

    /// 比以前少抽了几成（0...1）：今天以前的那几天里真的抽了（买了）多少，对着照以前的量该有多少（lately）。
    /// 记录页、小组件上那座城的天色看这个（skyline、Scenery.skyDay）；窗边的不看，总是夜里（scenery）。
    /// 还没开始用的那些天照以前的量算：头一天是 0；一根不抽，也要过满七天才到 1。
    /// 今天的不算进去：记一笔，天不会当场暗下去，过了零点才算；小组件提前排好的后面几天也就对得上。
    /// 抽得比以前还多算 0。
    /// 早先天色跟着「没抽真烟的日子」走（2026-12-30 改的）：只是少抽、没有全停的人一天都算不上，城里永远在下雨。
    func reduction(now: Date, calendar: Calendar = .current) -> Double {
        lately(now: now, calendar: calendar).gone
    }

    /// 这七天（今天和前六天）比再往前的七天少抽了几根真烟；多了是负的。
    /// 今天还没过完，所以再往前那七天的最后一天（上星期的今天）也只算到现在这个钟点：
    /// 整天去比的话，抽得跟以前一样多的人每天一早都显得「少了」一天的量。
    /// 再往前的七天还没全在记（开始记不到十四天）、这十四天里有几天是买烟的时候记的，都是 nil：
    /// 拿不知道抽了几根的日子去比，比出来的不算数。
    func weekChange(now: Date, calendar: Calendar = .current) -> Int? {
        let days = recentDays(14, now: now, calendar: calendar)
        guard days.count == 14, days[0].isTracked, days[0].date >= calendar.startOfDay(for: loggedSince),
              days.allSatisfy({ $0.light == nil }),
              let cut = calendar.date(byAdding: .day, value: -7, to: now) else { return nil }
        let before = realSmokes.filter { $0.date >= days[0].date && $0.date <= cut }.count
        let lately = days[7...].reduce(0) { $0 + $1.realSmokes }
        return before - lately
    }

    /// 刚记下的那根真烟（那一包）还能撤销多少秒：点一下就记上的，不弹框确认；手滑记错了，身体恢复、省的钱、
    /// 第二天的天色都跟着变，得有一条退路。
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

    /// 记录页上列出来的那几样见闻。有两样碰上过才列，不然那一格一直空着：雪橇一年只有圣诞那几天碰得上；
    /// 鸟要天快亮了才飞，窗边现在总是夜里（Scenery.clearNight），碰不上了。
    func listedSightings(now: Date, calendar: Calendar = .current) -> [Sighting] {
        Sighting.allCases.filter { sighting in
            switch sighting {
            case .birds: timesSeen(.birds) > 0
            case .sleigh: timesSeen(.sleigh) > 0 || Christmas.isOn(now, calendar: calendar)
            default: true
            }
        }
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

    /// 从窗边看出去现在是什么样。place 是在哪：正在走一程的话是那一程的车窗、舷窗，不然是用户选的地方。
    /// 天色不跟着记录变，总是有月亮的晴天夜里（Scenery.clearNight）。早先窗边也跟着变：2026-12-30 算法改成看
    /// 少抽了几成（reduction），七天里没记过真烟的人一打开就是粉色的日出，用户在真机上看了说
    /// 「普通的夜晚明明是这样的，你现在把它改的四不像」。会变的只留在记录页、小组件上（skyline）。
    func scenery(place: Backdrop, now: Date, calendar: Calendar = .current) -> Scenery {
        Scenery(place: activeTrip?.backdrop ?? place, days: Scenery.clearNight,
                progress: activeTrip?.progress(at: now) ?? Scenery.onTheWay, isOnTrip: activeTrip != nil,
                resisted: resistedCount, isChristmas: Christmas.isOn(now, calendar: calendar),
                festive: christmasWindows(calendar: calendar))
    }

    /// 记录页、小组件上那座城现在是什么样：天色跟着比以前少抽了几成走（reduction），底下那条线也是它。
    /// 圣诞那几天（Christmas）也照 now 算：小组件提前排好的后面几天，到了日子自己会换。
    func skyline(now: Date, calendar: Calendar = .current) -> Scenery {
        let days = Scenery.skyDay(reduction: reduction(now: now, calendar: calendar))
        return Scenery(place: .rooftop, days: days, isRaining: days < Scenery.rainDays, resisted: resistedCount,
                       isChristmas: Christmas.isOn(now, calendar: calendar), festive: christmasWindows(calendar: calendar))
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

    /// 一天里每个钟点各抽了几根真烟：24 个数，下标是几点。
    func realByHour(calendar: Calendar = .current) -> [Int] {
        var counts = [Int](repeating: 0, count: 24)
        for smoke in realSmokes {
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
    func peakHour(calendar: Calendar = .current) -> Int? {
        guard virtualSmokes.count >= Self.peakMinimum else { return nil }
        return Self.peak(of: resistedByHour(calendar: calendar))
    }

    /// 真烟抽得最多的钟点（从几点到下一个整点）。记下的真烟太少返回 nil。
    func realPeakHour(calendar: Calendar = .current) -> Int? {
        guard realSmokes.count >= Self.peakMinimum else { return nil }
        return Self.peak(of: realByHour(calendar: calendar))
    }

    /// 24 个钟点里哪个最多。前后相邻的钟点也算一点进去，免得刚好跨过整点的被拆成两半；一样多的取早的那个。
    static func peak(of counts: [Int]) -> Int {
        guard counts.count == 24 else { return 0 }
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

    /// 最近 days 天里每天的情况，从早到晚排，最后一个是今天。每一份跟 month(containing:) 给的一样。
    func recentDays(_ days: Int, now: Date, calendar: Calendar = .current) -> [DayRecord] {
        let today = calendar.startOfDay(for: now)
        guard days > 0, let start = calendar.date(byAdding: .day, value: 1 - days, to: today),
              let end = calendar.date(byAdding: .day, value: 1, to: today) else { return [] }
        return self.days(from: start, to: end, now: now, calendar: calendar)
    }

    /// date 所在的那个月里每天的情况，从 1 号排到月底（记录页的月历）。开始用以前的、还没到的日子 isTracked 是 false。
    func month(containing date: Date, now: Date, calendar: Calendar = .current) -> [DayRecord] {
        guard let start = calendar.date(from: calendar.dateComponents([.year, .month], from: date)),
              let end = calendar.date(byAdding: .month, value: 1, to: start) else { return [] }
        return days(from: start, to: end, now: now, calendar: calendar)
    }

    /// date 所在的那一年，一个月一份，从一月排到十二月（月历点开标题看的那一页）。每一份跟 month(containing:) 给的一样。
    func year(containing date: Date, now: Date, calendar: Calendar = .current) -> [[DayRecord]] {
        guard let start = calendar.date(from: calendar.dateComponents([.year], from: date)),
              let end = calendar.date(byAdding: .year, value: 1, to: start) else { return [] }
        var months: [[DayRecord]] = []
        var last = 0
        for day in days(from: start, to: end, now: now, calendar: calendar) {
            let month = calendar.component(.month, from: day.date)
            if month != last {
                months.append([])
                last = month
            }
            months[months.count - 1].append(day)
        }
        return months
    }

    /// 月历能翻到哪：最早是开始用的那一年的一月，最晚是今年十二月（今天就在十二月的话，到明年一月）。都是那个月的 1 号零点。
    /// 早先只能翻到开始用的那个月：刚装上的人两个箭头都是灰的，看着像不能换月份。
    func monthSpan(now: Date, calendar: Calendar = .current) -> ClosedRange<Date> {
        let from = min(startDate, now)
        let first = calendar.date(from: calendar.dateComponents([.year], from: from)) ?? from
        let this = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        let next = calendar.date(byAdding: .month, value: 1, to: this) ?? now
        var december = calendar.dateComponents([.year], from: now)
        december.month = 12
        return first...max(first, next, calendar.date(from: december) ?? next)
    }

    /// 从 start 那天到 end 前一天，一天一份。
    private func days(from start: Date, to end: Date, now: Date, calendar: Calendar) -> [DayRecord] {
        let today = calendar.startOfDay(for: now)
        let first = calendar.startOfDay(for: startDate), logged = calendar.startOfDay(for: loggedSince)
        var records: [DayRecord] = []
        var day = start
        while day < end {
            records.append(DayRecord(isTracked: day >= first && day <= today, isLogged: day >= logged, date: day))
            guard let next = calendar.date(byAdding: .day, value: 1, to: day), next > day else { break }
            day = next
        }
        let starts = records.map(\.date)
        // 那一刻落在第几格：最后一个零点不晚于它的那一天（对半找，一年里记了几千根也快）
        func slot(_ moment: Date) -> Int? {
            guard moment >= start, moment < end, !starts.isEmpty else { return nil }
            var low = 0, high = starts.count
            while high - low > 1 {
                let middle = (low + high) / 2
                if starts[middle] <= moment {
                    low = middle
                } else {
                    high = middle
                }
            }
            return low
        }
        for smoke in virtualSmokes {
            if let index = slot(smoke.date) {
                records[index].resisted += 1
            }
        }
        for smoke in realSmokes {
            if let index = slot(smoke.date) {
                records[index].realSmokes += 1
                records[index].isLogged = true
            }
        }
        for purchase in packs ?? [] {
            if let index = slot(purchase.date) {
                records[index].bought += max(0, purchase.count)
            }
        }
        // 买烟的时候记的那些日子，没买烟的一天有多亮：看到那天夜里（今天看到现在）
        var bright: [Int] = [], moments: [Date] = []
        for index in records.indices where records[index].isTracked {
            let moment = min(now, index + 1 < starts.count ? starts[index + 1] : end)
            if logStyle(at: moment) == .packs {
                bright.append(index)
                moments.append(moment)
            }
        }
        if !moments.isEmpty {
            for (index, balance) in zip(bright, balances(at: moments)) {
                records[index].light = balance.light
            }
        }
        // 开始用了、真烟还没记起来的那些天：不管哪种记法都只是微微亮，不当成一根没抽；零星记过几根的那天照几根写
        for index in records.indices where records[index].isTracked && records[index].date < logged {
            records[index].light = records[index].isLogged ? nil : PackBalance.dim
        }
        return records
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

/// 一天的情况（记录页的「这七天」、月历用）。
struct DayRecord: Equatable, Sendable {
    /// 这一天在开始戒以后（之前的日子没有记录，画成空的）。
    var isTracked: Bool
    /// 那天真烟在记了没有（Journal.loggedSince，那以前零星记过几根的那天也算）。
    /// 开始用了、可还没记起真烟来的那些天，只有点的空烟是准的。
    var isLogged = true
    /// 哪一天（那天的零点）。
    var date = Date.distantPast
    /// 忍住了几次。
    var resisted = 0
    /// 抽了几根真烟。
    var realSmokes = 0
    /// 买了几包。
    var bought = 0
    /// 没买烟的话这一天有多亮（0...1，PackBalance.light）。那天是一根一根记的，是 nil：亮不亮看抽了几根。
    /// 真烟还没记起来的那些天，两种记法都是微微亮。
    var light: Double?
}

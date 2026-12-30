import Foundation

/// 短的一程：一趟高铁或者一趟航班，这几个小时不能抽。出发的时候说好大概多久到，路上烟瘾来了就点一根空的，
/// 到站了算走完。长的一程是把真烟一点点抽少，不用单独记：照 Journal 里记下的真烟算（Journal.reduction）。
struct Trip: Codable, Equatable, Sendable, Identifiable {
    enum Kind: String, Codable, Sendable, CaseIterable {
        case train, plane
    }

    var id = UUID()
    var kind: Kind
    var start: Date
    /// 打算什么时候到。
    var arrival: Date
    /// 真的结束是什么时候；还在路上是 nil。
    var end: Date?

    /// 窗外是哪一种景。
    var backdrop: Backdrop {
        kind == .train ? .train : .plane
    }

    /// 走了多远，0...1。
    func progress(at now: Date) -> Double {
        let whole = arrival.timeIntervalSince(start)
        guard whole > 0 else { return 1 }
        return Noise.clamp(now.timeIntervalSince(start) / whole, 0, 1)
    }

    /// 离到站还有多少秒；到了是 0。
    func remaining(at now: Date) -> Double {
        max(0, arrival.timeIntervalSince(now))
    }

    /// 到站了没有。
    func hasArrived(at now: Date) -> Bool {
        now >= arrival
    }

    /// 到站以后过了这么久才回来看的，不再弹「到站了」的卡片：人早就下车了，过了几天再说「下车后的第一根」对不上。
    static let staleAfter = 3 * 3600.0

    /// 到站已经很久了。
    func isStale(at now: Date) -> Bool {
        now.timeIntervalSince(arrival) > Self.staleAfter
    }

    /// 这一程走了多久（秒）：结束了算到结束，还在路上算到 now。
    func duration(until now: Date) -> Double {
        max(0, (end ?? now).timeIntervalSince(start))
    }
}

/// 自己填「多久到」：跟厨房里的定时器一样，数字从右边一个一个推进来，后两位是分钟，前头是小时。
/// 按 2、3、5 是 2 小时 35 分，按 4、5 是 45 分；分钟那两位能按到 99，按 9、0 就是一个半小时。
struct TimeEntry: Equatable, Sendable {
    /// 能填多久（分钟）：最短一分钟，最长一整天。
    static let range = 1...1440
    /// 最多按几个数字。
    private static let longest = 4

    private var digits: [Int]
    /// 还没按过：摆着的是原来的时间，再按就是重新填，不接在它后面。
    private(set) var isFresh = true

    init(minutes: Int) {
        let all = minutes / 60 * 100 + minutes % 60
        digits = all > 0 ? String(all).compactMap(\.wholeNumberValue) : []
    }

    private var number: Int {
        digits.reduce(0) { $0 * 10 + $1 }
    }

    var hours: Int { number / 100 }
    var minutes: Int { number % 100 }

    /// 一共多少分钟。
    var total: Int { hours * 60 + minutes }

    var isValid: Bool { Self.range.contains(total) }

    mutating func press(_ digit: Int) {
        if isFresh {
            digits = []
            isFresh = false
        }
        // 前头的 0 不算；满四个就不再往里推
        guard digits.count < Self.longest, digit > 0 || !digits.isEmpty else { return }
        digits.append(digit)
    }

    /// 退掉末了那一个；还没按过的，整个清掉。
    mutating func erase() {
        if isFresh {
            digits = []
            isFresh = false
        } else if !digits.isEmpty {
            digits.removeLast()
        }
    }
}

/// 窗外现在是什么样：在哪、什么天色、城里的窗亮了几成、下没下雨、这一程走了多远。
/// 都是从记录里算出来的：窗边看出去的是 Journal.scenery（天色总是有月亮的夜里），
/// 记录页、小组件上那座城是 Journal.skyline（天色跟着少抽了几成走）。画法照它变（Outside、CityPicture）。
struct Scenery: Equatable, Sendable {
    /// 走到这么多天，天就亮了。
    static let dawnDays = 30.0
    /// 晴着、有月亮、天边还没白的夜里：窗边看出去总是它。给用户看的图都是照它画的，别的改动不许带着它变。
    static let clearNight = 9.0

    var place = Backdrop.dark
    /// 坐在哪个位子（高铁、飞机）。
    var seat = Seat.window
    /// 天色走到第几天（0...30）：头三天下雨，第 7 天月亮出来，第 14 天起天边一点点变白，第 30 天日出。
    /// 窗边总是 clearNight；会走的只有记录页、小组件上那座城，照「比以前少抽了几成」折算出来（skyDay，见 Journal.reduction）。
    var days = 0.0
    /// 在下雨：天色还没走到 rainDays（比以前少抽了不到两成）。圣诞那几天下的是大雪（isChristmas）。
    /// 窗边不下雨，要下雨的选「雨夜」（Backdrop.rain，它自己就是湿的，不看这一项）。
    var isRaining = false
    /// 天色还没走到这一天，在下雨。
    static let rainDays = 3.0
    /// 少抽了这么多成，月亮出来（第 7 天）。
    static let moonAt = 0.5
    /// 少抽了这么多成，天边开始变白（第 14 天）。一根不抽（1），日出（第 30 天）。
    static let glowAt = 0.8

    /// 比以前少抽了 reduction 成（0...1），天色走到第几天：跟以前一样多是 0，少一半是 7，少八成是 14，一根不抽是 30，
    /// 当中的照直线算。
    static func skyDay(reduction: Double) -> Double {
        let gone = Noise.clamp(reduction, 0, 1)
        let marks: [(gone: Double, day: Double)] = [(0, 0), (moonAt, 7), (glowAt, 14), (1, dawnDays)]
        for (one, next) in zip(marks, marks.dropFirst()) where gone <= next.gone {
            return one.day + (gone - one.gone) / (next.gone - one.gone) * (next.day - one.day)
        }
        return dawnDays
    }
    /// 这一程走了多远，0...1。只有高铁、飞机用得上：快到的时候窗外出现城市的灯。
    var progress = 0.0
    /// 真的在走一程（Trip）：走了多远照钟点算。
    var isOnTrip = false
    /// 没在走一程、只是选了高铁或者飞机的窗：从走到一小半算起，窗外有灯，城市还远。
    static let onTheWay = 0.4
    /// 这时候一根烟就是一程，从哪走到哪：烟往下烧，前面那座城就近了，抽完正好快到。
    /// 坐在车尾的反过来：刚从城里出来，看着它越来越远。
    static func stretch(_ seat: Seat) -> ClosedRange<Double> {
        seat == .back ? 0.04...0.24 : onTheWay...0.92
    }
    /// 一共忍住了几次：城里亮着几扇「你的窗」（MyWindows 排在前这么多扇的）。
    var resisted = 0
    /// 正赶上圣诞那几天（Christmas）：天台下雪、挂彩灯、城里立着一棵树，窗外会飞过一架雪橇。
    var isChristmas = false
    /// 圣诞那几天忍住的那几次点亮的是第几扇「你的窗」：这几扇是彩色的，过了节也留着。
    var festive: Set<Int> = []
}

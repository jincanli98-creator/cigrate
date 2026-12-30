import Foundation

/// 抽一根的时候，窗外偶尔碰上的一件小事：流星、一只猫、夜航的飞机……点一下会有点反应，碰上过的攒成一本「见闻」。
/// 都在「熬过这一阵」这一边：跟抽得好不好没关系，不打分、不排行（审核 1.4.3 不许鼓励吸烟）。
/// 在哪、什么天气碰得上哪几样不一样；暗处什么都没有。摆在哪、点不点得中在 Outside，画法在 App 的 CloseRenderer。
/// 路上（高铁、飞机）有路上的：对面来车、过隧道、过江；远处的雷暴、极光。一程里人坐得最久，窗外不能什么都不发生。
enum Sighting: String, CaseIterable, Codable, Sendable {
    case shootingStar
    case cat
    case nightFlight
    case lantern
    case fireworks
    /// 天快亮了才飞过来的一群鸟。窗边现在总是夜里（Scenery.clearNight），碰不上了；
    /// 名字留着，以前碰上过的记录里还列着（Journal.listedSightings）。
    case birds
    case boat
    case lightning
    // 路上的。新的往后加：前面的顺序动了，同一个编号排出来的见闻就变了
    /// 高铁：对面来了一趟车，一排亮着的窗呼啸而过。
    case passingTrain
    /// 高铁：进了隧道，窗外全黑，玻璃上只映着车厢里的灯和烟头的火星。
    case tunnel
    /// 高铁：过江，桥上的钢梁一根一根掠过去，底下是水。
    case bridge
    /// 飞机：云海尽头有一座雷暴云，一下一下从里面亮起来。
    case storm
    /// 飞机：极光。少见。
    case aurora
    /// 圣诞那几天（Christmas）：天上飞过一架雪橇。看得见天的地方都有：天台、海边、车窗、舷窗。
    case sleigh

    /// 从出现到走完几秒。
    var duration: Double {
        switch self {
        case .shootingStar: 4.5
        case .cat: 22
        case .nightFlight: 16
        case .lantern: 20
        case .fireworks: 9
        case .birds: 11
        case .boat: 24
        case .lightning: 1.6
        case .passingTrain: 3.6
        case .tunnel: 11
        case .bridge: 12
        case .storm: 15
        case .aurora: 22
        case .sleigh: 12
        }
    }

    /// 碰上的机会有多大（跟同一处碰得上的别的比）。
    var weight: Double {
        switch self {
        case .shootingStar: 3
        case .cat: 3
        case .nightFlight: 3
        case .lantern: 2
        case .fireworks: 1.2
        case .birds: 2
        case .boat: 3
        case .lightning: 3
        case .passingTrain: 3
        case .tunnel: 2.5
        case .bridge: 2
        case .storm: 3
        case .aurora: 1
        case .sleigh: 4
        }
    }

    /// 点一下有没有反应（闪电一下就没了，点不着；对面来车、过隧道、过江是从窗外整个掠过去的，也没处点）。
    var isTappable: Bool {
        switch self {
        case .lightning, .passingTrain, .tunnel, .bridge: false
        default: true
        }
    }

    /// 来的时候手上有没有一阵震动（对面来车那一阵风、进隧道那一下闷响、过桥的咣当声、雪橇远远的铃铛）。
    var isFelt: Bool {
        switch self {
        case .passingTrain, .tunnel, .bridge, .sleigh: true
        default: false
        }
    }

    /// 从出现到真的碰上要几秒。坐在最前头，看得见它远远地过来（对面来车的灯、洞口、桥），到了跟前才有那一阵震动；
    /// 坐在车尾只差一点点，靠窗的一出来就到了。画面（Outside）和震动（App 的 CloseModel）照的是同一个数。
    func delay(from seat: Seat) -> Double {
        switch (self, seat) {
        case (.passingTrain, .front): 1.9
        case (.tunnel, .front): 3.2
        case (.bridge, .front): 2.6
        case (.passingTrain, .back): 0.12
        case (.tunnel, .back): 0.1
        case (.bridge, .back): 0.3
        default: 0
        }
    }

    /// 点中了以后那点反应有几秒。
    var reactionSeconds: Double {
        switch self {
        case .cat: 2.4
        case .boat: 1.8
        case .storm: 1.6
        case .aurora: 2.6
        case .sleigh: 2.2
        default: 1.4
        }
    }

    /// 在这儿、这种天气会不会碰上。窗边看天色：星星和孔明灯要夜里，鸟要天快亮了；下雨的时候猫不出来
    /// （窗边现在总是晴着的夜里，所以碰得上的是流星、猫、夜航的飞机、孔明灯、烟花）。
    /// 高铁上是对面来车、隧道、过江，天上偶尔一颗流星；飞机上是雷暴云、极光、别的飞机、流星。
    /// 圣诞那几天该下雨的日子下的是大雪：天还是阴的，但是猫出来，也不打闪。
    func canHappen(in scenery: Scenery) -> Bool {
        if self == .sleigh {
            // 看得见天的地方都有，下着大雪也飞
            return scenery.isChristmas && scenery.place != .dark && scenery.place != .rain && scenery.seat != .below
        }
        let grey = scenery.isRaining
        let wet = grey && !scenery.isChristmas
        switch scenery.place {
        case .rooftop:
            switch self {
            case .shootingStar: return !grey && scenery.days < 24
            case .cat: return !wet
            case .fireworks: return !grey
            case .nightFlight: return true
            case .lantern: return !grey && scenery.days < 28
            case .birds: return !grey && scenery.days >= 16
            case .lightning: return wet
            case .boat, .passingTrain, .tunnel, .bridge, .storm, .aurora, .sleigh: return false
            }
        case .sea:
            return self == .shootingStar || self == .nightFlight || self == .boat
        case .rain:
            return self == .lightning
        case .train:
            return self == .passingTrain || self == .tunnel || self == .bridge || self == .shootingStar
        case .plane:
            if scenery.seat == .below {
                // 往下看的时候没有天：只有脚底下的雷雨云、低一层飞过去的飞机
                return self == .storm || self == .nightFlight
            }
            return self == .storm || self == .aurora || self == .nightFlight || self == .shootingStar
        case .dark:
            return false
        }
    }
}

/// 一根烟里的见闻：点着以后第几秒碰上哪一件。点着的时候排好，同样的编号、同样的窗外排出来总是一样。
/// 一根最多两件：第一件在点着以后十几到三十几秒，第二件（不一定有）在一分多钟到两分钟。
struct SightingPlan: Equatable, Sendable {
    struct Slot: Equatable, Sendable {
        let sighting: Sighting
        /// 点着以后第几秒出现。
        let start: Double
        /// 摆在哪、往哪走，照它算。
        let seed: Double

        var end: Double {
            start + sighting.duration
        }
    }

    var slots: [Slot]

    init(slots: [Slot]) {
        self.slots = slots
    }

    /// seed 是这一根的编号（比如一共忍住了几次），scenery 是窗外的样子。
    /// isFirstEver：这是头一根。碰得上流星的话，头一根先给一颗流星。
    /// owed：该先给的那一样（圣诞那几天还没碰上过的雪橇），碰得上的话排在头一件，比流星还先。
    init(seed: Int, scenery: Scenery, isFirstEver: Bool = false, owed: Sighting? = nil) {
        let pool = Sighting.allCases.filter { $0.canHappen(in: scenery) }
        guard !pool.isEmpty else {
            slots = []
            return
        }
        let n = Double(seed)
        var picked: [Slot] = []
        var first = SightingPlan.pick(from: pool, dice: Noise.hash(n * 1.31 + 0.7))
        if let owed, pool.contains(owed) {
            first = owed
        } else if isFirstEver, pool.contains(.shootingStar) {
            first = .shootingStar
        }
        picked.append(Slot(sighting: first, start: 14 + Noise.hash(n * 2.17 + 0.3) * 20, seed: n * 3.1 + 1))
        if Noise.hash(n * 5.03 + 0.9) < 0.7 {
            // 第二件尽量跟第一件不一样
            let rest = pool.count > 1 ? pool.filter { $0 != first } : pool
            let second = SightingPlan.pick(from: rest, dice: Noise.hash(n * 4.43 + 0.1))
            picked.append(Slot(sighting: second, start: 70 + Noise.hash(n * 3.71 + 0.5) * 50, seed: n * 3.1 + 2))
        }
        slots = picked
    }

    /// 照分量挑一件。dice 是 0..<1。
    private static func pick(from pool: [Sighting], dice: Double) -> Sighting {
        let total = pool.reduce(0) { $0 + $1.weight }
        var left = dice * total
        for sighting in pool {
            left -= sighting.weight
            if left < 0 {
                return sighting
            }
        }
        return pool[pool.count - 1]
    }

    /// 点着以后第 seconds 秒正在发生的那一件，和它走到哪了（0...1）。这会儿什么都没有是 nil。
    func active(at seconds: Double) -> (slot: Slot, progress: Double)? {
        for slot in slots where seconds >= slot.start && seconds < slot.end {
            return (slot, (seconds - slot.start) / slot.sighting.duration)
        }
        return nil
    }

    /// 什么都不会碰上。
    static let none = SightingPlan(slots: [])

    /// 测试版里点名要看隧道灭灯（设置 → 测试版 →「下一根出哪样」）：点着几秒就进隧道，编号 3 的隧道灯一定灭
    /// （Outside）。
    static let darkTunnel = SightingPlan(slots: [Slot(sighting: .tunnel, start: 5, seed: 3)])
}

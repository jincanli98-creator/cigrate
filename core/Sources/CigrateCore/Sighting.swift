import Foundation

/// 抽一根的时候，窗外偶尔碰上的一件小事：流星、一只猫、夜航的飞机……点一下会有点反应，碰上过的攒成一本「见闻」。
/// 都在「熬过这一阵」这一边：跟抽得好不好没关系，不打分、不排行（审核 1.4.3 不许鼓励吸烟）。
/// 在哪、什么天气碰得上哪几样不一样；暗处（原型那种）和路上（高铁、飞机）什么都没有。画法在 App 的 BackdropPainter。
enum Sighting: String, CaseIterable, Codable, Sendable {
    case shootingStar
    case cat
    case nightFlight
    case lantern
    case fireworks
    case birds
    case boat
    case lightning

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
        }
    }

    /// 点一下有没有反应（闪电一下就没了，点不着）。
    var isTappable: Bool {
        self != .lightning
    }

    /// 点中了以后那点反应有几秒。
    var reactionSeconds: Double {
        switch self {
        case .cat: 2.4
        case .boat: 1.8
        default: 1.4
        }
    }

    /// 在这儿、这种天气会不会碰上。天台上看天色：星星和孔明灯要夜里，鸟要天快亮了；下雨的时候猫不出来。
    func canHappen(in scenery: Scenery) -> Bool {
        let wet = scenery.isRaining
        switch scenery.place {
        case .rooftop:
            switch self {
            case .shootingStar: return !wet && scenery.days < 24
            case .cat, .fireworks: return !wet
            case .nightFlight: return true
            case .lantern: return !wet && scenery.days < 28
            case .birds: return !wet && scenery.days >= 16
            case .lightning: return wet
            case .boat: return false
            }
        case .sea:
            return self == .shootingStar || self == .nightFlight || self == .boat
        case .rain:
            return self == .lightning
        case .dark, .train, .plane:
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
    init(seed: Int, scenery: Scenery, isFirstEver: Bool = false) {
        let pool = Sighting.allCases.filter { $0.canHappen(in: scenery) }
        guard !pool.isEmpty else {
            slots = []
            return
        }
        let n = Double(seed)
        var picked: [Slot] = []
        var first = SightingPlan.pick(from: pool, dice: Noise.hash(n * 1.31 + 0.7))
        if isFirstEver, pool.contains(.shootingStar) {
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
}

/// 一件见闻这一刻在画面上的样子。坐标是原型画面里的（宽 390），height 是画面多高；
/// 天台的地平线在 0.64 处、女儿墙在 0.86 处，海边的海平线在 0.56 处（跟 BackdropPainter 一样）。
struct SightingFrame: Equatable, Sendable {
    let sighting: Sighting
    /// 走到哪了，0...1。
    let progress: Double
    /// 摆在哪、往哪走，照它算（SightingPlan.Slot.seed）。
    let seed: Double
    let height: Double
    /// 被点中以后过了几秒；没被点过、反应已经过去了是 nil。
    var reaction: Double?
    /// 点在哪了（烟花在那儿再放一朵）。
    var tap: Vec?

    init(sighting: Sighting, progress: Double, seed: Double, height: Double, reaction: Double? = nil, tap: Vec? = nil) {
        self.sighting = sighting
        self.progress = progress
        self.seed = seed
        self.height = height
        self.reaction = reaction
        self.tap = tap
    }

    /// 0..<1 的伪随机数，第 k 个。
    func dice(_ k: Double) -> Double {
        Noise.hash(seed * 1.7 + k * 13.3)
    }

    /// 猫画多大（照原型画面的单位，1 是最初画的那么大）。
    static let catScale = 1.7

    /// 天台的地平线、女儿墙。
    var horizon: Double {
        height * 0.64
    }

    var ledge: Double {
        height * 0.86
    }

    /// 流星往哪个方向划（已经是长度 1 的）：往画面中间斜着下去，不划出屏幕。
    var starDirection: Vec {
        let sign: Double = starStart.x > Stage.width / 2 ? -1 : 1
        return Vec(x: sign * cos(0.45), y: sin(0.45))
    }

    /// 猫朝哪边：-1 朝左（走进来、蹲着看烟），1 朝右（走回去）。
    var catFacing: Double {
        progress < 0.78 ? -1 : 1
    }

    /// 猫在走（不是蹲着）。
    var catIsWalking: Bool {
        progress < 0.22 || progress >= 0.78
    }

    /// 流星从哪儿开始划。
    var starStart: Vec {
        Vec(x: 90 + dice(1) * 210, y: height * (0.07 + dice(2) * 0.16))
    }

    /// 烟花：第 index 朵在哪开、什么时候开（progress 上的起点）。一共三朵。
    func burst(_ index: Int) -> (center: Vec, start: Double) {
        let k = Double(index)
        let center = Vec(x: 50 + dice(10 + k) * 290, y: height * (0.3 + dice(20 + k) * 0.2))
        return (center, k * 0.27)
    }

    /// 主角这一刻在哪：流星的头、猫的身子、飞机、孔明灯、鸟群的中间、船、闪电的上头、最近开的那朵烟花。
    var position: Vec {
        let p = progress
        switch sighting {
        case .shootingStar:
            let travel: Double = 160 * (1 - pow(1 - min(1, p * 1.15), 2))
            let start = starStart, direction = starDirection
            return Vec(x: start.x + direction.x * travel, y: start.y + direction.y * travel)
        case .cat:
            // 从右边沿着女儿墙走进来，在右头蹲一会儿（中间是按钮上面那一行字，不挡着），再走回去
            let x: Double = p < 0.22 ? 440 - 100 * (p / 0.22) : (p < 0.78 ? 340 : 340 + 100 * ((p - 0.78) / 0.22))
            return Vec(x: x, y: ledge - 7 * SightingFrame.catScale)
        case .nightFlight:
            return Vec(x: 420 - 460 * p, y: height * (0.1 + dice(1) * 0.12) + 14 * p)
        case .lantern:
            let x0: Double = 70 + dice(1) * 250
            return Vec(x: x0 + 14 * sin(p * 7 + dice(2) * 6), y: Noise.lerp(horizon - 16, height * 0.12, p))
        case .fireworks:
            let index = max(0, min(2, Int(p / 0.27)))
            return burst(index).center
        case .birds:
            // 贴着地平线上那一片亮起来的天飞：黑影衬在亮处才看得见
            return Vec(x: -40 + 470 * p, y: horizon - 70 - dice(1) * 45 + 8 * sin(p * 4))
        case .boat:
            return Vec(x: 50 + dice(1) * 290 + (p - 0.5) * 50, y: height * 0.56 + 2)
        case .lightning:
            return Vec(x: 60 + dice(1) * 270, y: height * 0.18)
        }
    }

    /// 点在 p 上算不算点中了它。流星跑得快、烟花满天都是，圈得大一点。
    func isHit(_ p: Vec) -> Bool {
        guard sighting.isTappable else { return false }
        let reach: Double
        switch sighting {
        case .shootingStar: reach = 46
        case .fireworks: reach = 80
        case .birds: reach = 44
        case .cat: reach = 42
        default: reach = 34
        }
        let center = position
        let dx = p.x - center.x, dy = p.y - center.y
        return (dx * dx + dy * dy).squareRoot() < reach
    }
}

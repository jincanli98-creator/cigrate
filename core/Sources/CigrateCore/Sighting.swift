import Foundation

/// 抽一根的时候，窗外偶尔碰上的一件小事：流星、一只猫、夜航的飞机……点一下会有点反应，碰上过的攒成一本「见闻」。
/// 都在「熬过这一阵」这一边：跟抽得好不好没关系，不打分、不排行（审核 1.4.3 不许鼓励吸烟）。
/// 在哪、什么天气碰得上哪几样不一样；暗处（原型那种）什么都没有。画法在 App 的 BackdropPainter。
/// 路上（高铁、飞机）有路上的：对面来车、过隧道、过江；远处的雷暴、极光。一程里人坐得最久，窗外不能什么都不发生。
enum Sighting: String, CaseIterable, Codable, Sendable {
    case shootingStar
    case cat
    case nightFlight
    case lantern
    case fireworks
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

    /// 在这儿、这种天气会不会碰上。天台上看天色：星星和孔明灯要夜里，鸟要天快亮了；下雨的时候猫不出来。
    /// 高铁上是对面来车、隧道、过江，天上偶尔一颗流星；飞机上是雷暴云、极光、别的飞机、流星。
    /// 圣诞那几天该下雨的日子下的是大雪：天还是阴的，但是猫出来，也不打闪。
    func canHappen(in scenery: Scenery) -> Bool {
        if self == .sleigh {
            // 看得见天的地方都有，下着大雪也飞
            return scenery.isChristmas && scenery.place != .dark && scenery.place != .rain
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
            return self == .storm || self == .aurora || self == .nightFlight || self == .shootingStar
        case .dark:
            return false
        }
    }
}

/// 车窗、舷窗的玻璃在画面上占哪一块（原型画面的单位，height 是画面多高）。
/// BackdropPainter 的 drawTrain、drawPlane 照同样的数画窗框，路上的见闻照它摆、照它裁：改一边要改另一边。
struct Pane: Equatable, Sendable {
    var left: Double
    var top: Double
    var right: Double
    var bottom: Double
    /// 四个角圆多少。
    var corner: Double
    /// 窗外的地平线在哪（飞机上是云海的那一道）。
    var horizon: Double
    /// 玻璃从哪往下是露着的：飞机的遮光板拉下来一截，挡住了最上头；没挡就是 top。
    var clear: Double

    var width: Double {
        right - left
    }

    var height: Double {
        bottom - top
    }

    /// 这个地方的窗；不是在路上就没有。
    static func of(_ place: Backdrop, height: Double) -> Pane? {
        switch place {
        case .train:
            return Pane(left: 12, top: height * 0.06, right: Stage.width - 12, bottom: height * 0.8, corner: 28,
                        horizon: height * 0.5, clear: height * 0.06)
        case .plane:
            let top: Double = height * 0.085, tall: Double = height * 0.5
            return Pane(left: 58, top: top, right: Stage.width - 58, bottom: top + tall, corner: 108,
                        horizon: top + tall * 0.6, clear: top + 35.2)
        default:
            return nil
        }
    }
}

/// 月亮在画面上的哪儿、多大（原型画面的单位，height 是画面多高）；看不见月亮的地方是 nil。
/// BackdropPainter 照它画月亮，雪橇照它飞（正好从月亮前面过）。
struct Moon: Equatable, Sendable {
    let x: Double
    let y: Double
    let radius: Double

    static func of(_ place: Backdrop, height: Double) -> Moon? {
        switch place {
        case .rooftop:
            // 中间偏右、往下一点：左上角是数字，右上角是按钮，别压着
            return Moon(x: Stage.width * 0.56, y: height * 0.215, radius: 12)
        case .sea:
            return Moon(x: Stage.width * 0.66, y: height * 0.2, radius: 21)
        case .plane:
            // 舷窗的右上：左边是离到站还有多久的那一条
            guard let pane = Pane.of(.plane, height: height) else { return nil }
            return Moon(x: pane.left + pane.width * 0.66, y: pane.top + pane.height * 0.24, radius: 8)
        case .dark, .rain, .train:
            return nil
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
    /// （SightingFrame.blackout）。
    static let darkTunnel = SightingPlan(slots: [Slot(sighting: .tunnel, start: 5, seed: 3)])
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
    /// 在哪碰上的。路上的窗比天台小得多（Pane），流星、别的飞机在窗里的位置跟着它定。
    let place: Backdrop
    /// 被点中以后过了几秒；没被点过、反应已经过去了是 nil。
    var reaction: Double?
    /// 点在哪了（烟花在那儿再放一朵）。
    var tap: Vec?
    /// 隧道里的灯会不会灭（blackout）。设置里关了「不对劲」的就不灭。
    var lightsCanFail = true

    init(sighting: Sighting, progress: Double, seed: Double, height: Double, place: Backdrop = .rooftop,
         reaction: Double? = nil, tap: Vec? = nil) {
        self.sighting = sighting
        self.progress = progress
        self.seed = seed
        self.height = height
        self.place = place
        self.reaction = reaction
        self.tap = tap
    }

    /// 在路上的话，车窗（舷窗）的玻璃在哪：见闻只画在玻璃里面。
    var pane: Pane? {
        Pane.of(place, height: height)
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

    /// 流星从哪儿开始划。车窗、舷窗里的天小一块：起头的地方收一收，划完还在玻璃里、地平线上面。
    var starStart: Vec {
        switch place {
        case .plane: Vec(x: 100 + dice(1) * 190, y: height * (0.165 + dice(2) * 0.07))
        case .train: Vec(x: 90 + dice(1) * 210, y: height * (0.11 + dice(2) * 0.12))
        default: Vec(x: 90 + dice(1) * 210, y: height * (0.07 + dice(2) * 0.16))
        }
    }

    /// 对面来的那趟车有多长（原型画面的单位）：比车窗长得多，三秒多才过完。
    static let trainLength = 8200.0

    /// 对面来的车，车头这一刻在哪（横着的位置）：从右边冲进来，车身往右一直拖到 trainFront + trainLength。
    var trainFront: Double {
        Stage.width + 40 - progress * (SightingFrame.trainLength + Stage.width + 80)
    }

    /// 隧道走过一半了：前一半看的是进洞的那道边，后一半看的是出洞的那道边。
    var tunnelIsLeaving: Bool {
        progress > 0.5
    }

    /// 洞口（进洞、出洞的那道边）这一刻横着在哪。车往右开，洞口从右往左掠过去，不到半秒就过完：
    /// 进洞时它右边是黑的（过完以后整扇窗都黑），出洞时它左边是黑的（过完以后窗外又回来了）。
    var tunnelEdge: Double {
        let sweep: Double = 0.035
        if tunnelIsLeaving {
            let u: Double = Noise.clamp((progress - (1 - sweep)) / sweep, 0, 1)
            return Stage.width + 30 - u * (Stage.width + 60)
        }
        let u: Double = Noise.clamp(progress / sweep, 0, 1)
        return Stage.width + 30 - u * (Stage.width + 60)
    }

    /// 隧道里车厢的灯灭了几成，0...1：有一半的隧道，走到一小半的时候灯闪两下就灭了，过四秒又闪着亮回来。
    /// 灭着的时候唯一的光就是烟头那点火星（画法在 ScenePainter.drawBlackout）。
    var blackout: Double {
        guard sighting == .tunnel, lightsCanFail, dice(9) < 0.5 else { return 0 }
        switch progress {
        // 闪两下，灭
        case 0.26..<0.272: return 0.7
        case 0.272..<0.286: return 0.15
        case 0.286..<0.292: return 0.85
        case 0.292..<0.3: return 0.35
        case 0.3..<0.66: return 1
        // 闪一下，亮回来
        case 0.66..<0.668: return 0.4
        case 0.668..<0.682: return 0.9
        case 0.682..<0.7: return 0.25
        default: return 0
        }
    }

    /// 雪橇：头一头鹿这一刻横着在哪。从左边飞进来；飞到头的时候，整队连后面撒的碎光都出了右边。
    var sleighFront: Double {
        let from: Double = (pane?.left ?? 0) - 10
        let to: Double = (pane?.right ?? Stage.width) + 150
        return Noise.lerp(from, to, progress)
    }

    /// 雪橇飞的那条线：横着在 x 的时候竖着在哪。一起一伏、慢慢往上爬；有月亮的地方正好从月亮前面过。
    /// 路上左上角挂着「离到站」那几条字，别钻到它们后面去：高铁上飞低一点，舷窗里从底下斜着爬上去。
    func sleighHeight(at x: Double) -> Double {
        let moon = Moon.of(place, height: height)
        let across: Double = (x - (moon?.x ?? Stage.width / 2)) / Stage.width
        let climb: Double = place == .plane ? 140 : 34
        return (moon?.y ?? height * 0.3) - climb * across + 4 * sin(across * 12.6)
    }

    /// 那条线在 x 那儿有多斜（弧度，往上爬是负的）：雪橇和鹿跟着它抬头、低头。
    func sleighSlope(at x: Double) -> Double {
        atan2(sleighHeight(at: x + 2) - sleighHeight(at: x - 2), 4)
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
            // 舷窗窄，划得短一点，不划到窗框外面去
            let reach: Double = place == .plane ? 110 : 160
            let travel: Double = reach * (1 - pow(1 - min(1, p * 1.15), 2))
            let start = starStart, direction = starDirection
            return Vec(x: start.x + direction.x * travel, y: start.y + direction.y * travel)
        case .cat:
            // 从右边沿着女儿墙走进来，在右头蹲一会儿（中间是按钮上面那一行字，不挡着），再走回去
            let x: Double = p < 0.22 ? 440 - 100 * (p / 0.22) : (p < 0.78 ? 340 : 340 + 100 * ((p - 0.78) / 0.22))
            return Vec(x: x, y: ledge - 7 * SightingFrame.catScale)
        case .nightFlight:
            if place == .plane {
                // 从舷窗里看见的另一架飞机：飞在云海上面，从右到左穿过这一小块天
                return Vec(x: 345 - 300 * p, y: height * (0.17 + dice(1) * 0.1) + 12 * p)
            }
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
        case .passingTrain:
            // 车窗的下半截：对面的车身和那一排亮着的窗
            return Vec(x: Stage.width / 2, y: height * 0.62)
        case .tunnel:
            return Vec(x: Stage.width / 2, y: height * 0.43)
        case .bridge:
            // 江面：地平线往下一点
            return Vec(x: Stage.width / 2, y: height * 0.56)
        case .storm:
            // 云海尽头的一座雷暴云：在舷窗的左半边（右上是月亮），飞着飞着慢慢落到后面去
            return Vec(x: 130 + dice(1) * 70 - 36 * p, y: height * 0.385 - 22)
        case .aurora:
            // 挂在云海上面的那一片天里
            return Vec(x: Stage.width / 2 - 14, y: height * 0.26)
        case .sleigh:
            // 整队的中间：前面是鹿，后面是雪橇
            let x: Double = sleighFront - 34
            return Vec(x: x, y: sleighHeight(at: x))
        }
    }

    /// 点在 p 上算不算点中了它。流星跑得快、烟花满天都是，圈得大一点；极光是一大片。
    func isHit(_ p: Vec) -> Bool {
        guard sighting.isTappable else { return false }
        let reach: Double
        switch sighting {
        case .shootingStar: reach = 46
        case .fireworks: reach = 80
        case .birds: reach = 44
        case .cat: reach = 42
        case .storm: reach = 56
        case .aurora: reach = 100
        case .sleigh: reach = 54
        default: reach = 34
        }
        let center = position
        let dx = p.x - center.x, dy = p.y - center.y
        return (dx * dx + dy * dy).squareRoot() < reach
    }
}

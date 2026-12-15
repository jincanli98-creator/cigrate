import Foundation

/// 火轮打出来的一颗火星。
struct WheelSpark: Sendable {
    var x: Double
    var y: Double
    var vx: Double
    var vy: Double
    var age: Double
    var life: Double
}

/// 打火机：盖子开没开、火打着没有、被拖到哪了。
///
/// 照抄浏览器原型（prototype/proto.js）里的 S.lt、setLid、strike 和 update 里打火机那一段，改的时候两边一起改。
/// 这里只算打火机自己；什么时候震、烟点没点着由 RitualScene 管。
struct Lighter: Sendable {
    /// 机身宽、高，盖子高（原型里的 BW、BH、LH）。出第二款打火机的时候挪进配方。
    static let bodyWidth = 78.0
    static let bodyHeight = 104.0
    static let lidHeight = 52.0

    /// 搓一下的结果。
    enum Strike: Sendable {
        /// 盖子没开，搓不了。
        case blocked
        /// 打出了火星（没打着，或者火本来就着着）。
        case sparked
        /// 这一下打着了。
        case caught
    }

    /// 机身上沿的中点在哪。
    var x: Double
    var y: Double
    /// 正在自己回到平时待的地方。
    var isGoingHome = false

    /// 盖子开了多少：0 合着，1 全开。是带一点回弹的弹簧，会冲过头一点。
    private(set) var open = 0.0
    /// 盖子是要开着还是合着（原型里的 target）。
    private(set) var wantsOpen = false
    /// 火打着了。
    private(set) var isLit = false
    /// 火苗长出来多少，0...1。
    private(set) var flame = 0.0
    /// 火轮转到哪了（弧度）。
    private(set) var wheelRotation = 0.0
    /// 横着挪得有多快（平滑过的）。火苗往后倒、机身跟着歪一点，都看它。
    private(set) var sway = 0.0
    /// 火苗那里横着刮的风有多快（手指划过、吹气带起来的，RitualScene 每帧告诉它）。原型里还没有。
    var gust = 0.0
    /// 上一次没打着是什么时候。
    private(set) var failTime = -9.0
    private(set) var sparks: [WheelSpark] = []

    private var openVelocity = 0.0
    private var wheelTarget = 0.0
    private var previousX: Double

    init(at rest: Vec) {
        x = rest.x
        y = rest.y
        previousX = rest.x
    }

    // MARK: - 给别处看的

    /// 盖子开得够大，可以搓火轮了。
    var canStrike: Bool {
        wantsOpen && open >= 0.6
    }

    /// 还有东西在动（盖子、火苗、火轮、火星，或者正在挪）。
    var isBusy: Bool {
        let target: Double = wantsOpen ? 1 : 0
        if abs(open - target) > 0.001 || abs(openVelocity) > 0.01 { return true }
        if isLit || flame > 0.02 || !sparks.isEmpty || isGoingHome { return true }
        return abs(wheelRotation - wheelTarget) > 0.01 || abs(sway) > 1
    }

    /// 火苗的根在哪（棉芯上面）。
    var flameBase: Vec {
        Vec(x: x - 6, y: y - 56)
    }

    /// 火苗的尖往旁边偏多少：打火机挪得快就往后倒，有风就被吹偏。
    func flameLean(tuning: Tuning) -> Double {
        let dragged: Double = -sway * tuning.flameLean * 0.09
        let blown: Double = Noise.clamp(gust * 0.07, -30, 30)
        return Noise.clamp(dragged, -34, 34) + blown + tuning.wind * 0.25
    }

    /// 这个点（烟头）在不在火苗的上半段里。
    func heats(_ tip: Vec, tuning: Tuning) -> Bool {
        guard isLit else { return false }
        let base = flameBase
        let lean = flameLean(tuning: tuning)
        let from = Vec(x: base.x + lean * 0.25, y: base.y - tuning.flameHeight * 0.25)
        let to = Vec(x: base.x + lean, y: base.y - tuning.flameHeight * 0.82)
        return Lighter.distance(from: tip, toSegment: from, to) < 22
    }

    // MARK: - 动作

    /// 开盖或者合盖。合上火就灭了。已经是这样了返回 false。
    mutating func setLid(open wanted: Bool) -> Bool {
        guard wantsOpen != wanted else { return false }
        wantsOpen = wanted
        if !wanted {
            isLit = false
        }
        return true
    }

    /// 把火灭掉（盖子不动）。
    mutating func putOut() {
        isLit = false
    }

    /// 搓一下火轮：打出一把火星，有一定的概率打着。
    mutating func strike(now: Double, tuning: Tuning, random: inout SeededRandom) -> Strike {
        guard canStrike else { return .blocked }
        wheelTarget += 1.1
        let count = Int(10 + random.range(0, 8))
        for _ in 0..<count {
            let sparkX = x + 12 + random.range(-2, 2), sparkY = y - 52 + random.range(-2, 2)
            let vx = random.range(-230, -30), vy = random.range(-170, 60)
            sparks.append(WheelSpark(x: sparkX, y: sparkY, vx: vx, vy: vy, age: 0, life: random.range(0.12, 0.34)))
        }
        guard !isLit else { return .sparked }
        if random.unit() < tuning.igniteChance {
            isLit = true
            failTime = -9
            return .caught
        }
        failTime = now
        return .sparked
    }

    // MARK: - 每帧更新

    /// 过了 dt 秒。rest 是平时待的地方；held 是手指正拖着它（拖着的时候不往回走）。
    mutating func update(seconds dt: Double, rest: Vec, held: Bool) {
        guard dt > 0 else { return }

        // 盖子是带一点回弹的弹簧
        let target: Double = wantsOpen ? 1 : 0
        let pull: Double = (target - open) * 380 - openVelocity * 24
        openVelocity += pull * dt
        open += openVelocity * dt
        if open < 0 {
            open = 0
            openVelocity *= -0.2
        } else if open > 1.06 {
            open = 1.06
            openVelocity *= -0.2
        }

        wheelRotation = Noise.lerp(wheelRotation, wheelTarget, 1 - exp(-30 * dt))
        // 火苗长出来慢一点，灭得快
        let pace: Double = isLit ? 14 : 30
        flame = Noise.lerp(flame, isLit ? 1 : 0, 1 - exp(-pace * dt))

        if isGoingHome, !held {
            let ease: Double = 1 - exp(-7 * dt)
            x = Noise.lerp(x, rest.x, ease)
            y = Noise.lerp(y, rest.y, ease)
            let dx = x - rest.x, dy = y - rest.y
            if (dx * dx + dy * dy).squareRoot() < 0.5 {
                isGoingHome = false
            }
        }
        let speed: Double = (x - previousX) / dt
        sway = Noise.lerp(sway, speed, 1 - exp(-12 * dt))
        previousX = x

        // 火星：往左上蹦出去，很快掉下来、灭掉
        var kept: [WheelSpark] = []
        kept.reserveCapacity(sparks.count)
        for var spark in sparks {
            spark.age += dt
            if spark.age >= spark.life { continue }
            spark.vy += 500 * dt
            spark.x += spark.vx * dt
            spark.y += spark.vy * dt
            kept.append(spark)
        }
        sparks = kept
    }

    /// 点 p 到线段 a–b 的距离（原型里的 distSeg）。
    private static func distance(from p: Vec, toSegment a: Vec, _ b: Vec) -> Double {
        let dx = b.x - a.x, dy = b.y - a.y
        let squared: Double = dx * dx + dy * dy
        let length2: Double = squared == 0 ? 1 : squared
        let along: Double = ((p.x - a.x) * dx + (p.y - a.y) * dy) / length2
        let t = Noise.clamp(along, 0, 1)
        let offX: Double = p.x - a.x - dx * t
        let offY: Double = p.y - a.y - dy * t
        return (offX * offX + offY * offY).squareRoot()
    }
}

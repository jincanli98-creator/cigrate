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
/// 原型里只有翻盖的那一个；别的几类（塑料的、防风的、电弧的、火柴，见 LighterSpec）是这边先做的，
/// 配方是翻盖的时候算出来的跟原型一模一样。
/// 这里只算打火机自己；什么时候震、烟点没点着由 RitualScene 管。
struct Lighter: Sendable {
    /// 搓一下（按一下、划一下）的结果。
    enum Strike: Sendable {
        /// 盖子没开、火柴已经用过了，打不了。
        case blocked
        /// 打出了火星（没打着，或者火本来就着着）。
        case sparked
        /// 这一下打着了。
        case caught
        /// 这一下把火关了（防风、电弧的按钮再按一下）。
        case doused
    }

    /// 这是哪一类打火机：样子、怎么打着、出什么样的火。
    private(set) var spec: LighterSpec

    /// 机身上沿的中点在哪（火柴是手上那一根的火柴头）。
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
    /// 火苗长出来多少，0...1（火柴刚划着的那一下会冲过 1）。
    private(set) var flame = 0.0
    /// 火轮转到哪了（弧度）。
    private(set) var wheelRotation = 0.0
    /// 横着挪得有多快（平滑过的）。火苗往后倒、机身跟着歪一点，都看它。
    private(set) var sway = 0.0
    /// 火苗那里横着刮的风有多快（手指划过、吹气带起来的，RitualScene 每帧告诉它）。原型里还没有。
    var gust = 0.0
    /// 这个地方自己的风横着有多快（Breeze；RitualScene 每帧告诉它）。只把火苗吹歪、吹得抖，**不会吹灭**：
    /// 手指扇的、嘴吹的才灭得了火。暗处没有风，是 0。原型里还没有。
    var breeze = 0.0
    /// 火苗变成另一种颜色几成了，0...1（Oddity.strangeFlame；RitualScene 每帧告诉它）：变过去以后一动不动。
    /// 平常是 0。变成哪一种看 FlameTint.stranger。
    var strange = 0.0
    /// 手机歪了多少（弧度，正的是屏幕上的「下」偏向右边；RitualScene 每帧告诉它）。火苗朝上、火星往下掉、
    /// 塑料打火机里的液面找平，都看它。原型里还没有；是 0 的时候跟原型一模一样。
    var tilt = 0.0
    /// 上一次没打着是什么时候。
    private(set) var failTime = -9.0
    private(set) var sparks: [WheelSpark] = []
    /// 这一次火着了多久（火柴烧到哪、电弧还能着多久都看它）。灭了也不清零，到换下一根才清。
    private(set) var burn = 0.0
    /// 火柴烧完（或者被吹灭、甩灭）以后过了多久；还没用过是 0。过一会儿换下一根。
    private(set) var spent = 0.0
    /// 新的一根火柴冒出来了多少，0...1。
    private(set) var appear = 1.0
    /// 打着的那一下闪的光，1 很快回到 0。
    private(set) var flash = 0.0
    /// 塑料打火机里的液面歪了多少（弧度，正的是右边高）：打火机一挪，液体晃一晃；手机歪了，液面还是平的。
    private(set) var slosh = 0.0
    /// 液面该停在哪（弧度）：晃完了就停在这。手机竖直拿着、打火机没在挪的时候是 0。
    private(set) var sloshRest = 0.0

    private var openVelocity = 0.0
    private var wheelTarget = 0.0
    private var previousX: Double
    private var sloshVelocity = 0.0

    init(at rest: Vec, spec: LighterSpec = LighterSpec()) {
        self.spec = spec
        x = rest.x
        y = rest.y
        previousX = rest.x
    }

    // MARK: - 给别处看的

    /// 有盖子（翻盖的、电弧的）。
    var hasLid: Bool {
        spec.lidHeight > 0
    }

    /// 现在打得着：盖子开得够大（有盖子的话）；火柴是还没划过的那一根。
    var canStrike: Bool {
        switch spec.ignition {
        case .wheel, .arc: wantsOpen && open >= 0.6
        case .wheelHold, .button: true
        case .strike: !isLit && spent == 0
        }
    }

    /// 火开着的时候嗡嗡地响（防风的喷火、电弧）：这时候喇叭里的声音会被麦克风当成吹气。
    var hums: Bool {
        isLit && spec.flame != .soft
    }

    /// 还有东西在动（盖子、火苗、火轮、火星，或者正在挪）。
    var isBusy: Bool {
        let target: Double = wantsOpen ? 1 : 0
        if abs(open - target) > 0.001 || abs(openVelocity) > 0.01 { return true }
        if isLit || flame > 0.02 || !sparks.isEmpty || isGoingHome { return true }
        if spent > 0 || appear < 1 || flash > 0.01 { return true }
        if abs(slosh - sloshRest) > 0.002 || abs(sloshVelocity) > 0.01 { return true }
        return abs(wheelRotation - wheelTarget) > 0.01 || abs(sway) > 1
    }

    /// 火苗的根在哪（棉芯上面；电弧是两道电弧交叉的地方；火柴是火柴头上面）。
    var flameBase: Vec {
        Vec(x: x + spec.flameRoot.x, y: y + spec.flameRoot.y)
    }

    /// 火轮、按钮在哪。火柴的擦皮在火柴盒上，不跟着火柴走，见 RitualScene.strikerBox。
    var striker: Vec {
        Vec(x: x + spec.striker.x, y: y + spec.striker.y)
    }

    /// 手指拖它的时候按在哪（引导的指印、云端演示都按这里）：塑料的是按着火轮，火柴是捏着火柴棍的中间。
    var grip: Vec {
        switch spec.ignition {
        case .wheelHold: return striker
        case .strike: return Vec(x: x + Self.matchDirection.x * 40, y: y + Self.matchDirection.y * 40)
        // 电弧打火机正面 40 那里是按钮，抓下半截
        case .arc: return Vec(x: x, y: y + 76)
        case .wheel, .button: return Vec(x: x, y: y + 40)
        }
    }

    /// 火柴棍从火柴头往哪边伸（朝右下）、有多长。
    static let matchDirection = Vec(x: 0.47, y: 0.88)
    static let matchLength = 74.0

    /// 火柴棍的另一头。
    var stickEnd: Vec {
        Vec(x: x + Self.matchDirection.x * Self.matchLength, y: y + Self.matchDirection.y * Self.matchLength)
    }

    /// 手机歪着的时候，火苗朝真的上面（不是朝屏幕顶上）：整个火苗绕着它的根转过去这么多弧度
    /// （正的是火苗的尖往屏幕左边倒）。软的火苗照实跟着；喷火是气压冲出来的，只偏一点；
    /// 电弧不管（跟被风吹歪的倍数是同一个）。手机竖直拿着是 0。
    var flameTurn: Double {
        tilt * min(1, spec.leanScale)
    }

    /// 烟头凑到哪最好点（火苗的半腰；电弧是正中间）。手机歪着的时候火苗是斜的，半腰也跟着偏。
    func heatSpot(tuning: Tuning) -> Vec {
        let base = flameBase
        let reach: Double
        switch spec.flame {
        case .arc: return base
        case .jet: reach = tuning.flameHeight * 0.55
        case .soft: reach = tuning.flameHeight * 0.5
        }
        let turn = flameTurn
        return Vec(x: base.x - sin(turn) * reach, y: base.y - cos(turn) * reach)
    }

    /// p 是不是按在打火机上（火柴是按在手上那一根上）。
    func contains(_ p: Vec) -> Bool {
        if spec.body == .matchbox {
            return Lighter.distance(from: p, toSegment: Vec(x: x, y: y), stickEnd) < 20
        }
        let dx = p.x - x, dy = p.y - y
        let reachX: Double = spec.width / 2 + 9
        return dx > -reachX && dx < reachX && dy > -(spec.top + 10) && dy < spec.height + 8
    }

    /// 火苗的尖往旁边偏多少：打火机挪得快就往后倒，有风就被吹偏。
    /// （手机歪着的时候整个火苗另外绕着根转过去，见 flameTurn；这里说的是火苗自己的方向上偏多少。）
    func flameLean(tuning: Tuning) -> Double {
        let dragged: Double = -sway * tuning.flameLean * 0.09
        let blown: Double = Noise.clamp(gust * 0.07, -30, 30)
        // 场景自己的风最多吹偏十三个点：比烟头够得着火的范围（heatReach）小，再大的风也点得着
        let leaning: Double = Noise.clamp(breeze * 0.22, -13, 13)
        return (Noise.clamp(dragged, -34, 34) + blown + tuning.wind * 0.25 + leaning) * spec.leanScale
    }

    /// 火苗抖得厉害几倍：场景里有风就抖得凶。喷火只跟着抖一点，电弧不抖。没有风是 1；
    /// 变了颜色的火（strange）一动不动，是 0。
    var flutter: Double {
        (1 + 1.3 * min(1, abs(breeze) / 60) * min(1, spec.leanScale)) * (1 - Noise.clamp(strange, 0, 1))
    }

    /// 这个点（烟头）在不在火里：火苗的上半段、喷火的那一道，或者电弧的正中间。
    func heats(_ tip: Vec, tuning: Tuning) -> Bool {
        guard isLit else { return false }
        let base = flameBase
        if spec.flame == .arc {
            let dx = tip.x - base.x, dy = tip.y - base.y
            return (dx * dx + dy * dy).squareRoot() < spec.heatReach
        }
        // 手机歪着的时候火苗是绕着根转过去的：把烟头转回火苗自己的方向再比
        var spot = tip
        let turn = flameTurn
        if turn != 0 {
            let dx: Double = tip.x - base.x, dy: Double = tip.y - base.y
            spot = Vec(x: base.x + dx * cos(turn) - dy * sin(turn), y: base.y + dx * sin(turn) + dy * cos(turn))
        }
        let lean = flameLean(tuning: tuning)
        let reach: Double = spec.flame == .jet ? 0.92 : 0.82
        let from = Vec(x: base.x + lean * 0.25, y: base.y - tuning.flameHeight * 0.25)
        let to = Vec(x: base.x + lean, y: base.y - tuning.flameHeight * reach)
        return Lighter.distance(from: spot, toSegment: from, to) < spec.heatReach
    }

    // MARK: - 动作

    /// 开盖或者合盖。合上火就灭了。已经是这样了（或者没有盖子）返回 false。
    mutating func setLid(open wanted: Bool) -> Bool {
        guard hasLid, wantsOpen != wanted else { return false }
        wantsOpen = wanted
        if !wanted {
            isLit = false
        }
        return true
    }

    /// 把火灭掉（盖子不动）。火柴灭了就用过了，过一会儿换下一根。
    mutating func putOut() {
        if isLit, spec.ignition == .strike {
            spent = 0.000_1
        }
        isLit = false
    }

    /// 搓一下火轮（按一下按钮、划一下火柴）：打出一把火星，有一定的概率打着。
    /// 防风、电弧的按钮，火开着的时候再按一下是关掉。
    mutating func strike(now: Double, tuning: Tuning, random: inout SeededRandom) -> Strike {
        guard canStrike else { return .blocked }
        switch spec.ignition {
        case .wheel, .wheelHold:
            wheelTarget += 1.1
            // 火星从火轮的左上角蹦出去（翻盖的火轮在 (17, −44)，火星从 (12, −52) 出来）
            let count = Int(10 + random.range(0, 8))
            for _ in 0..<count {
                let sparkX = striker.x - 5 + random.range(-2, 2), sparkY = striker.y - 8 + random.range(-2, 2)
                let vx = random.range(-230, -30), vy = random.range(-170, 60)
                sparks.append(WheelSpark(x: sparkX, y: sparkY, vx: vx, vy: vy, age: 0, life: random.range(0.12, 0.34)))
            }
            guard !isLit else { return .sparked }
        case .button, .arc:
            if isLit {
                isLit = false
                return .doused
            }
            // 按下去「咔」一下，喷嘴上蹦出几颗小小的电火花
            let root = flameBase
            for _ in 0..<5 {
                let vx = random.range(-90, 90), vy = random.range(-120, 20)
                sparks.append(WheelSpark(x: root.x + random.range(-2, 2), y: root.y + random.range(-2, 2), vx: vx,
                                         vy: vy, age: 0, life: random.range(0.06, 0.16)))
            }
        case .strike:
            // 火柴头在擦皮上一刮，往上溅一把火星
            let count = Int(8 + random.range(0, 8))
            for _ in 0..<count {
                let vx = random.range(-170, 70), vy = random.range(-220, -30)
                sparks.append(WheelSpark(x: x + random.range(-3, 3), y: y + random.range(-3, 3), vx: vx, vy: vy,
                                         age: 0, life: random.range(0.1, 0.3)))
            }
        }
        if random.unit() < tuning.igniteChance {
            light()
            return .caught
        }
        failTime = now
        return .sparked
    }

    /// 火着了。平常是搓着了（strike）；没人搓、自己着的是「迟到的火」（Oddity.lateFlame）。
    mutating func light() {
        isLit = true
        failTime = -9
        burn = 0
        flash = 1
    }

    // MARK: - 每帧更新

    /// 过了 dt 秒。rest 是平时待的地方；held 是手指正拖着它（拖着的时候不往回走，用过的火柴也先不换）。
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

        // 着一次能着多久：火柴烧完了、电弧到时间了，自己灭
        if isLit {
            burn += dt
            if spec.burnTime > 0, burn >= spec.burnTime {
                putOut()
            }
        }
        // 火苗长出来慢一点，灭得快；电弧一下子就满
        var flameTarget: Double = isLit ? 1 : 0
        var pace: Double = isLit ? 14 : 30
        if spec.flame == .arc {
            pace = 40
        } else if isLit, spec.ignition == .strike {
            // 火柴：划着的那一下先爆一团，再稳下来；快烧完的时候越来越小
            let flare: Double = 0.75 * exp(-burn / 0.35)
            let left: Double = spec.burnTime > 0 ? Noise.clamp((spec.burnTime - burn) / 3, 0.3, 1) : 1
            flameTarget = (1 + flare) * left
            pace = 24
        }
        flame = Noise.lerp(flame, flameTarget, 1 - exp(-pace * dt))
        flash *= exp(-6 * dt)

        // 用过的火柴：一会儿以后换一根新的，插回盒子里（手指还捏着的话等松手）
        if spent > 0 {
            spent += dt
            if spent > 1.4, !held {
                spent = 0
                burn = 0
                appear = 0
                flame = 0
                x = rest.x
                y = rest.y
                previousX = x
                isGoingHome = false
            }
        }
        appear = min(1, appear + dt / 0.35)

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

        // 塑料打火机里的液体：挪得快，液面往后歪，停下来晃几下才平；手机歪了，液体往低的那边流，液面还是平的
        if spec.body == .plastic {
            sloshRest = Noise.clamp(tilt, -1.1, 1.1)
            let lean: Double = Noise.clamp(-sway * 0.0016, -0.45, 0.45) + sloshRest
            sloshVelocity += ((lean - slosh) * 70 - sloshVelocity * 3.2) * dt
            slosh += sloshVelocity * dt
        }

        // 火星：往外蹦出去，很快掉下来、灭掉（手机歪着的时候照歪了的重力掉）
        let fallX: Double = 500 * sin(tilt), fallY: Double = 500 * cos(tilt)
        var kept: [WheelSpark] = []
        kept.reserveCapacity(sparks.count)
        for var spark in sparks {
            spark.age += dt
            if spark.age >= spark.life { continue }
            spark.vx += fallX * dt
            spark.vy += fallY * dt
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

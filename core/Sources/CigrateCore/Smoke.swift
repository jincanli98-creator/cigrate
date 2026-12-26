import Foundation

/// 画面上的一个点（原型画面的坐标：宽 390，y 往下）。
struct Vec: Codable, Equatable, Sendable {
    var x: Double
    var y: Double
}

/// 细烟上的一个点。一缕细烟就是沿着一条会摆动的曲线密密排开的这种点。
struct WispPoint: Sendable {
    /// 冒出来的位置。
    var x0: Double
    var y0: Double
    /// 现在升到多高了。
    var y: Double
    var age: Double
    /// 冒出来的时刻。往哪边摆由这一刻的噪声决定，所以波纹是跟着烟一起往上走的。
    var te: Double
    var life: Double
    /// 这一缕的速度系数。
    var k: Double
    /// 被风吹偏了多少。
    var dr: Double
    /// 现在的上升速度。
    var v: Double
    /// 浓淡：吸气时变淡，刚吸完变浓。
    var w: Double
}

/// 吐出来的一团烟（点着、掐灭、烟灰碎开时冒的小烟团也是这个）。
struct Puff: Sendable {
    var x: Double
    var y: Double
    var vx: Double
    var vy: Double
    var age: Double
    var life: Double
    /// 起始大小、散开后大小。
    var s0: Double
    var s1: Double
    var rot: Double
    var spin: Double
    /// 用第几张云团贴图。
    var sprite: Int
    /// 浓度。
    var a: Double
    var drag: Double
    /// 往上飘的劲，负的是往下沉。
    var buoy: Double
}

/// 烟圈。
struct SmokeRing: Sendable {
    var x: Double
    var y: Double
    var vy: Double
    /// 半径。
    var r: Double
    var age: Double
    var life: Double
    var seed: Double
}

/// 掉下来的烟灰：先是一整截，掉一小段以后碎成片，另外带几颗火星。
struct Debris: Sendable {
    enum Kind: Sendable {
        case chunk, flake, spark
    }

    var kind: Kind
    var x: Double
    var y: Double
    var vx: Double
    var vy: Double
    var rot: Double
    var vr: Double
    /// 宽、高；火星只用 w，当半径。
    var w: Double
    var h: Double
    var age: Double
    var life: Double
    /// 整截的已经碎开了。
    var broke = false
    /// 碎片的灰度，0...255。
    var gray = 0.0
    /// 掉一小截以后要在半空停多久（秒）。平常是 0；「不对劲」里那截不肯掉的灰（Oddity.hangingAsh）才有。
    var hang = 0.0
}

/// 画面上所有的烟和碎屑。算法照抄原型的 addPuff、emitWisp、updateParticles。
/// 烟跟着气流（Wind）走是这边先做的，原型里还没有：没有风的时候跟原型一模一样。
/// 手机歪了以后烟还是朝上飘、烟灰照歪了的重力掉（tilt）也是这边先做的：手机竖直拿着的时候跟原型一模一样。
/// 这个地方自己的风（Draft：楼间一阵一阵的风、海风、出风口）也是：没有风（暗处）的时候跟原型一模一样。
struct Smoke: Sendable {
    /// 手机歪着的时候，吐出来的烟团往高的那边滑得多快（点每秒，歪到横过来的时候）；烟圈结实一点，滑得慢。
    static let puffSlide = 46.0
    static let ringSlide = 22.0

    /// 三缕细烟各自的摆动种子和速度系数（原型里的 WS、WK）。
    static let wispSeeds = [11.3, 47.9, 83.1]
    static let wispSpeeds = [0.95, 1, 1.05]
    /// 云团贴图有几张。
    static let cloudSprites = 4

    private(set) var wisps: [[WispPoint]] = [[], [], []]
    private(set) var puffs: [Puff] = []
    private(set) var rings: [SmokeRing] = []
    private(set) var debris: [Debris] = []
    private var wispAcc = 0.0
    /// 吐出去的烟正被收回去（Oddity.returningSmoke）：往哪收、收了多久、一共收多久。平常是 nil。
    private var recalling: Recall?

    private struct Recall: Sendable {
        var x: Double
        var y: Double
        var age = 0.0
        var life: Double
    }

    /// 整截的烟灰掉多久以后停在半空（秒）：比平常碎开的时候（0.14 秒）晚，这时候已经掉下去五十来个点，
    /// 明显离开烟头了（早先是 0.22 秒，才二十来个点，云端截图里看着像还粘在烟头旁边）。
    static let hangAfter = 0.34

    /// 把吐出去的烟倒着收回 point 那里：seconds 秒里烟团都被往那边拉，到了就没了。
    mutating func recall(to point: Vec, seconds: Double) {
        recalling = Recall(x: point.x, y: point.y, life: seconds)
    }

    /// 什么都没有了，画面可以停下来。
    var isEmpty: Bool {
        puffs.isEmpty && rings.isEmpty && debris.isEmpty && wisps.allSatisfy(\.isEmpty)
    }

    /// 加一团烟。没给的数用配方里「吐出的烟」那一组。
    mutating func addPuff(x: Double, y: Double, vx: Double, vy: Double,
                          life: Double? = nil, s0: Double? = nil, s1: Double? = nil, a: Double? = nil,
                          drag: Double? = nil, buoy: Double = 14,
                          tuning: Tuning, random: inout SeededRandom) {
        puffs.append(Puff(
            x: x, y: y, vx: vx, vy: vy, age: 0,
            life: (life ?? tuning.puffLife) * random.range(0.75, 1.15),
            s0: (s0 ?? tuning.puffSize0) * random.range(0.7, 1.3),
            s1: (s1 ?? tuning.puffSize1) * random.range(0.75, 1.25),
            rot: random.range(0, 2 * .pi), spin: random.range(-0.5, 0.5),
            sprite: min(Self.cloudSprites - 1, Int(random.unit() * Double(Self.cloudSprites))),
            a: (a ?? tuning.puffAlpha) * random.range(0.7, 1.1),
            drag: drag ?? tuning.puffDrag, buoy: buoy))
    }

    mutating func addRing(_ ring: SmokeRing) {
        rings.append(ring)
    }

    mutating func addDebris(_ piece: Debris) {
        debris.append(piece)
    }

    /// 烟头冒细烟。ember 是火头的位置，angle 是烟的倾角，now 是现在的时刻，weight 是浓淡。
    /// 点数不变，浓淡靠每个点的权重，否则烟会断成虚线。
    mutating func emitWisp(seconds dt: Double, ember: Vec, angle: Double, now: Double, weight: Double,
                           tuning: Tuning) {
        wispAcc += tuning.wispRate * dt
        let count = Int(wispAcc.rounded(.down))
        wispAcc -= Double(count)
        guard count > 0 else { return }
        let wx = cos(angle), wy = sin(angle)
        for j in 0..<count {
            // 每个点照它真正该冒出来的那一刻算（一秒 wispRate 个，匀着冒），不是把这一帧的几个点在这一帧里摊开。
            // 摊开的话，帧率跟 wispRate 对不上的时候（一秒 60 帧、50 个点：六帧里有一帧一个点都没有），
            // 点和点一会儿近一会儿远，一缕烟上每隔十分之一秒的路就有一道缺口，看着是一串珠子（2026-12-22 改的）。
            // 剩在 wispAcc 里的零头，就是最后那个点冒出来以后又过了多久
            let age = (wispAcc + Double(count - 1 - j)) / tuning.wispRate
            for s in 0..<3 {
                let off = Double(s - 1) * 4
                let y0 = ember.y + wy * off
                let k = Self.wispSpeeds[s]
                let v = tuning.wispRise * k * 0.5
                wisps[s].append(WispPoint(
                    x0: ember.x + wx * off, y0: y0, y: y0 - v * age, age: age, te: now - age,
                    life: tuning.wispLife * (1 + Double(s - 1) * 0.06), k: k, dr: 0, v: v, w: weight))
            }
        }
    }

    /// 细烟上的一个点现在横着在哪：冒出来的位置，加上被风吹偏的，加上左右摆的。
    /// 往哪边摆由它冒出来那一刻的噪声决定，升得越高摆得越多，所以波纹是跟着烟一起往上走的（原型 renderSmoke 里的算法）。
    static func wispX(_ p: WispPoint, stream: Int, now: Double, tuning: Tuning) -> Double {
        let seed = wispSeeds[stream]
        let frequency = tuning.wispSwayFreq
        let height: Double = p.y0 - p.y
        let amplitude: Double = tuning.wispSway * Noise.smooth(0, 190, height)
        let slow: Double = Noise.fbm(p.te * frequency * 1.15 + seed)
        let quick: Double = Noise.signed(p.te * frequency * 3.3 + seed * 2.1 + now * 0.25)
        let ripple: Double = 0.55 * Noise.smooth(90, 380, height) * quick
        return p.x0 + p.dr + amplitude * (slow + ripple)
    }

    /// 过了 dt 秒。now 是现在的时刻，stageHeight 是画面有多高（掉出去的碎屑不要了），
    /// wind 是画面上的气流：有风的地方，烟跟着风走。
    /// tilt 是手机歪了多少（弧度，正的是屏幕上的「下」偏向右边）：烟朝真的上面飘，烟灰朝真的下面掉。
    /// draft 是这个地方自己的风（Breeze）：整个画面一起吹，不像 wind 那样只在划过、吹过的地方有。
    mutating func update(seconds dt: Double, now: Double, stageHeight: Double, wind: Wind = Wind(),
                         tilt: Double = 0, draft: Draft = Draft(), tuning: Tuning, random: inout SeededRandom) {
        let breezy = !wind.isCalm
        // 横着的风一共多快：调参面板里的「横向风」，加上这个地方自己的
        let across: Double = tuning.wind + draft.x
        // 屏幕上的「下」是 (downX, downY)；竖直拿着是 (0, 1)
        let downX: Double = sin(tilt), downY: Double = cos(tilt)
        for s in wisps.indices {
            wisps[s].removeAll { $0.age + dt >= $0.life }
            for i in wisps[s].indices {
                wisps[s][i].age += dt
                let age = wisps[s][i].age
                let speedUp: Double = 0.5 + 0.5 * min(1, age / 0.7)
                let v = tuning.wispRise * wisps[s][i].k * speedUp * draft.rise
                wisps[s][i].v = v
                wisps[s][i].y -= v * downY * dt
                wisps[s][i].dr -= v * downX * dt
                // 刚冒出来的一截还贴着烟头，慢慢才被风带着走
                let caught: Double = min(1, age / 1.2)
                wisps[s][i].dr += tuning.wind * dt * caught
                if draft.x != 0 {
                    // 高高低低的风不一样大：一缕烟被吹得弯弯曲曲，不是整根平着挪过去
                    let uneven: Double = 1 + 0.35 * sin(wisps[s][i].y * 0.013 - now * 1.1)
                    wisps[s][i].dr += draft.x * uneven * dt * caught
                }
                wisps[s][i].y += draft.y * dt * caught
                if breezy {
                    let point = wisps[s][i]
                    let x = Self.wispX(point, stream: s, now: now, tuning: tuning)
                    let air = wind.velocity(at: Vec(x: x, y: point.y))
                    wisps[s][i].dr += air.x * dt
                    wisps[s][i].y += air.y * dt
                }
            }
        }

        // 正在往回收的烟：拉的劲一点点加上去，这段时间里烟团不往上飘、也不怎么翻卷
        var pull: Recall?
        var grip = 0.0
        if var current = recalling {
            current.age += dt
            recalling = current.age >= current.life ? nil : current
            pull = current
            grip = Noise.smooth(0, 0.35, current.age)
        }
        puffs.removeAll { $0.age + dt >= $0.life }
        for i in puffs.indices {
            var p = puffs[i]
            p.age += dt
            let slow = exp(-p.drag * dt)
            p.vx *= slow
            p.vy *= slow
            // 刚喷出来的不收（收的是已经散开的那一口；这时候要是又吐了一口，新的照常出去）
            if let pull, p.age > 0.4 {
                let dx: Double = pull.x - p.x, dy: Double = pull.y - p.y
                let far: Double = max(1, (dx * dx + dy * dy).squareRoot())
                p.vx += dx / far * 1500 * grip * dt
                p.vy += dy / far * 1500 * grip * dt
                if far < 48 {
                    // 收到嘴边了：没了
                    p.age = p.life
                }
            }
            // 往上飘的劲朝真的上面（buoy 是负的就是往真的下面沉）
            p.vx -= p.buoy * downX * dt * (1 - grip)
            p.vy -= p.buoy * downY * dt * (1 - grip)
            // 翻卷：几个正弦叠出来的流场，烟团在里面被推来推去
            let swirlX: Double = sin(p.y * 0.013 + now * 0.7 + p.rot)
            let driftX: Double = sin((p.x + p.y) * 0.021 - now * 0.9)
            let swirlY: Double = cos(p.x * 0.015 - now * 0.6 + p.rot)
            let driftY: Double = sin(p.x * 0.027 + now * 0.5)
            let tu = tuning.turbulence * Noise.smooth(0.1, 1.2, p.age) * (1 - 0.8 * grip) * draft.stir
            let pushX: Double = (swirlX + driftX) * tu * 0.5 + across * 0.6
            let pushY: Double = (swirlY + driftY) * tu * 0.35 + draft.y * 0.6
            p.x += (p.vx + pushX) * dt
            p.y += (p.vy + pushY) * dt
            if downX != 0 {
                // 手机歪着：散开的烟慢慢往高的那边滑（刚喷出来的还带着冲劲，先不管）
                p.x -= downX * Self.puffSlide * Noise.smooth(0.3, 1.6, p.age) * dt
            }
            if breezy {
                let air = wind.velocity(at: Vec(x: p.x, y: p.y))
                p.x += air.x * dt
                p.y += air.y * dt
            }
            p.rot += p.spin * dt
            puffs[i] = p
        }

        rings.removeAll { $0.age + dt >= $0.life }
        for i in rings.indices {
            var r = rings[i]
            r.age += dt
            r.vy *= exp(-0.75 * dt)
            r.y += r.vy * dt
            r.x += across * 0.4 * dt
            r.y += draft.y * 0.4 * dt
            if downX != 0 {
                r.x -= downX * Self.ringSlide * dt
            }
            if breezy {
                // 烟圈比散烟结实一点：风只带得动它一半多
                let air = wind.velocity(at: Vec(x: r.x, y: r.y))
                r.x += air.x * 0.6 * dt
                r.y += air.y * 0.6 * dt
            }
            let growth: Double = 74 * exp(-r.age * 0.85) + 7
            r.r += growth * dt
            rings[i] = r
        }

        debris.removeAll { $0.age + dt >= $0.life || $0.y > stageHeight + 40 }
        var flakes: [Debris] = []
        for i in debris.indices {
            var d = debris[i]
            if d.hang > 0, d.age >= Self.hangAfter {
                // 停在半空：像被什么接住了，一下子刹住（十来个点以内），然后只是极慢地转、朝真的上面浮一点点。
                // 停够了再碎开落下去
                d.hang -= dt
                let brake = exp(-30 * dt)
                d.vx *= brake
                d.vy *= brake
                d.x += (d.vx - 5 * downX) * dt
                d.y += (d.vy - 5 * downY) * dt
                d.rot += d.vr * 0.06 * dt
                debris[i] = d
                continue
            }
            d.age += dt
            let gravity: Double
            switch d.kind {
            case .chunk: gravity = 900
            case .flake: gravity = 520
            case .spark: gravity = 260
            }
            d.vx += gravity * downX * dt
            d.vy += gravity * downY * dt
            if d.kind != .chunk {
                d.vx *= exp(-1.8 * dt)
                d.vy *= exp(-0.9 * dt)
                // 碎片、火星轻，被这个地方的风带着飘
                d.vx += draft.x * 1.8 * dt
            }
            d.x += d.vx * dt
            d.y += d.vy * dt
            d.rot += d.vr * dt
            if d.kind == .chunk, !d.broke, d.age > 0.14, d.hang <= 0 {
                // 掉下去一小段后碎开
                d.broke = true
                d.life = d.age + 0.12
                let count = 6 + Int((d.h / 4).rounded())
                let cs = cos(d.rot), sn = sin(d.rot)
                for _ in 0..<count {
                    let oy = random.range(-d.h / 2, d.h / 2), ox = random.range(-d.w / 2, d.w / 2)
                    flakes.append(Debris(
                        kind: .flake, x: d.x + ox * cs - oy * sn, y: d.y + ox * sn + oy * cs,
                        vx: d.vx + random.range(-60, 60), vy: d.vy + random.range(-70, 40),
                        rot: random.range(0, 2 * .pi), vr: random.range(-9, 9),
                        w: random.range(1.5, 5.5), h: random.range(1.2, 4), age: 0,
                        life: random.range(0.7, 1.5), gray: (150 + random.range(0, 70)).rounded(.down)))
                }
                for _ in 0..<3 {
                    addPuff(x: d.x + random.range(-6, 6), y: d.y + random.range(-6, 6),
                            vx: d.vx * 0.3 + random.range(-20, 20), vy: d.vy * 0.2 + random.range(-10, 20),
                            life: 1.3, s0: 10, s1: 46, a: 0.09, buoy: -20, tuning: tuning, random: &random)
                }
            }
            debris[i] = d
        }
        debris.append(contentsOf: flakes)
    }
}

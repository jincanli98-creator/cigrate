import Foundation

/// 画面有多大。宽永远按 390 算（原型画面的宽，等于 iPhone 上的点），高按手机屏幕的比例折算。
/// 默认值就是原型的画面（390 × 844，按钮在最底下）。
struct Stage: Equatable, Sendable {
    static let width = 390.0

    /// 整个屏幕有多高。吐出来的烟从屏幕底下冒上来。
    var height = 844.0
    /// 底下那一排按钮的下沿在哪。烟的位置跟着它定：手机上按钮在标签栏上面，烟也跟着往上挪。
    var floor = 800.0
}

/// 「抽一根」整个画面的状态：烟烧到哪了、在不在吸、烟雾和碎屑。每一帧 update 一次。
///
/// 照抄浏览器原型（prototype/proto.js）的状态 S、动作（igniteCig、startInhale、endInhale、dropAsh、
/// blowRing、finish、reset）和 update，改的时候两边一起改。原型里的打火机还没搬过来，点火先是一个按钮。
/// 这里只算数，不碰界面：画在 App 里的 ScenePainter，震动由界面拿 takeEvents() 的结果去放。
struct RitualScene: Sendable {
    enum Phase: Sendable {
        /// 还没点。
        case ready
        /// 在抽。
        case smoking
        /// 正在灭（掐灭或者烧完以后的一秒多）。
        case ending
        /// 结束了，等着问「现在还想抽吗」。
        case done
    }

    enum EndKind: Sendable {
        /// 自己掐灭的。
        case stub
        /// 烧到滤嘴了。
        case burnt
    }

    /// 该震一下的时刻，名字跟原型的震动点位（HAP）一样。
    enum Event: Sendable {
        case cigLit, inhale, full, exhale, ash, ashFall, ring, stub
    }

    /// 这一根吸了几口、用了多久。
    struct Stats: Equatable, Sendable {
        var puffs: Int
        var seconds: Double
    }

    /// 烟的倾角（原型里的 CA）：滤嘴在右下，烟头朝左上。
    static let angle = -32 * Double.pi / 180

    var stage = Stage()

    private(set) var time = 0.0
    private(set) var phase = Phase.ready
    private(set) var cigarette: Cigarette
    /// 吸了几口。
    private(set) var puffs = 0
    /// 弹烟灰时抖的那一下，1 慢慢回到 0。
    private(set) var kick = 0.0
    /// 掐灭时往下按了多少，0...1。
    private(set) var sink = 0.0
    /// 刚吸完的一小会儿细烟更浓，1 慢慢回到 0。
    private(set) var boost = 0.0
    private(set) var isInhaling = false
    /// 这一口吸了多久，最多到配方里的 inhaleMax。
    private(set) var inhaleSeconds = 0.0
    private(set) var inhaleIsFull = false
    /// 吸气进度圈显示了多少，0...1（原型里的 I.ui）。
    private(set) var inhaleRing = 0.0
    /// 结束以后才有。
    private(set) var endStats: Stats?
    private(set) var smoke = Smoke()

    private var litTime = 0.0
    private var exhale: Exhale?
    private var exhaleStart = -9.0
    private var endTime = 0.0
    private var endKind = EndKind.stub
    private var events: [Event] = []
    private var random: SeededRandom

    /// 正在吐的一口烟：一共要喷 total 团，已经喷了 done 团。
    private struct Exhale: Sendable {
        var t = 0.0
        var duration: Double
        var total: Double
        var done = 0.0
    }

    init(tuning: Tuning = Tuning(), seed: UInt64 = UInt64.random(in: 0...UInt64.max)) {
        cigarette = Cigarette(tuning: tuning)
        random = SeededRandom(seed: seed)
    }

    // MARK: - 给界面看的

    /// 点着以后过了多久；结束以后停在结束的那一刻。
    var smokingSeconds: Double {
        guard cigarette.isLit else { return 0 }
        return endStats?.seconds ?? (time - litTime)
    }

    /// 正在吐气（或者刚开始吐）。
    var isExhaling: Bool {
        exhale != nil || time - exhaleStart < 0.4
    }

    /// 画面上还有东西在动。没有的话可以停下来不刷新。
    var needsAnimation: Bool {
        phase == .smoking || phase == .ending || !smoke.isEmpty || kick > 0.001 || inhaleRing > 0.02
    }

    /// 取走攒下来的震动时刻。
    mutating func takeEvents() -> [Event] {
        defer { events.removeAll() }
        return events
    }

    // MARK: - 位置

    /// 滤嘴底端在哪（原型里的 CB）。掐灭的时候往下按一点。
    var base: Vec {
        Vec(x: Stage.width - 94, y: stage.floor - 110 + sink * 10)
    }

    /// 烟自己的坐标（x 横着穿过烟身，-y 朝烟头）换成画面上的位置（原型里的 c2w）。
    func point(_ lx: Double, _ ly: Double) -> Vec {
        let cs = cos(Self.angle), sn = sin(Self.angle)
        let origin = base
        return Vec(x: origin.x + lx * cs - ly * sn, y: origin.y + lx * sn + ly * cs)
    }

    /// 火头在哪。
    var emberPosition: Vec {
        let along: Double = cigarette.remainingLength + Cigarette.emberHeight * 0.6
        return point(0, -along)
    }

    // MARK: - 动作

    /// 点着。火头亮一下，冒几团小烟。
    mutating func ignite(tuning: Tuning) {
        guard phase == .ready else { return }
        cigarette.ignite()
        guard cigarette.isLit else { return }
        litTime = time
        boost = 1
        phase = .smoking
        events.append(.cigLit)
        let ember = emberPosition
        for _ in 0..<6 {
            let x = ember.x + random.range(-4, 4), y = ember.y + random.range(-4, 4)
            let vx = random.range(-14, 14), vy = random.range(-60, -25)
            smoke.addPuff(x: x, y: y, vx: vx, vy: vy, life: 2.4, s0: 8, s1: 70, a: 0.12, buoy: 26,
                          tuning: tuning, random: &random)
        }
    }

    /// 开始吸一口。
    mutating func startInhale() {
        guard phase == .smoking, !isInhaling else { return }
        isInhaling = true
        inhaleSeconds = 0
        inhaleIsFull = false
        exhale = nil
        events.append(.inhale)
    }

    /// 松开：吸得够久（0.3 秒）才算一口，接着把烟吐出来，吸得越久吐得越多。
    mutating func endInhale(tuning: Tuning) {
        guard isInhaling else { return }
        isInhaling = false
        boost = 1
        guard inhaleSeconds >= 0.3 else { return }
        puffs += 1
        let duration = Noise.clamp(inhaleSeconds * 0.9, 0.5, 3.2)
        exhale = Exhale(duration: duration, total: tuning.puffCount * inhaleSeconds)
        exhaleStart = time
        events.append(.exhale)
    }

    /// 弹烟灰。auto 是烟灰太长自己掉的。太短的弹不下来，只抖一下。
    mutating func dropAsh(auto: Bool = false) {
        guard cigarette.isLit, phase == .smoking else { return }
        kick = 1
        let length = cigarette.ashLength
        // 位置要在弹掉以前算
        let along: Double = cigarette.remainingLength + Cigarette.emberHeight + length / 2
        let center = point(0, -along)
        guard cigarette.dropAsh() > 0 else { return }

        let vx = random.range(-30, -8), vy = random.range(-20, 10), vr = random.range(-3.5, -1)
        smoke.addDebris(Debris(kind: .chunk, x: center.x, y: center.y, vx: vx, vy: vy, rot: Self.angle, vr: vr,
                               w: cigarette.width * 0.9, h: length, age: 0, life: 1))
        for _ in 0..<4 {
            let x = center.x + random.range(-5, 5)
            let sparkVX = random.range(-40, 40), sparkVY = random.range(-30, 30)
            let radius = random.range(0.6, 1.3), life = random.range(0.4, 0.9)
            smoke.addDebris(Debris(kind: .spark, x: x, y: center.y + length * 0.4, vx: sparkVX, vy: sparkVY,
                                   rot: 0, vr: 0, w: radius, h: 0, age: 0, life: life))
        }
        events.append(auto ? .ashFall : .ash)
    }

    /// 吐一个烟圈。
    mutating func blowRing() {
        guard phase == .smoking else { return }
        let seed = random.range(0, 100)
        smoke.addRing(SmokeRing(x: Stage.width * 0.5, y: stage.height * 0.86, vy: -210, r: 15, age: 0, life: 4.2,
                                seed: seed))
        events.append(.ring)
    }

    /// 这一根结束：掐灭，或者烧到头了。冒最后一股烟，一秒多以后变成 done。
    mutating func finish(_ kind: EndKind, tuning: Tuning) {
        guard phase == .smoking else { return }
        isInhaling = false
        exhale = nil
        endStats = Stats(puffs: puffs, seconds: time - litTime)
        phase = .ending
        endKind = kind
        endTime = 0
        let ember = emberPosition
        for _ in 0..<10 {
            let x = ember.x + random.range(-6, 6), y = ember.y + random.range(-6, 6)
            let vx = random.range(-30, 30), vy = random.range(-70, -20)
            smoke.addPuff(x: x, y: y, vx: vx, vy: vy, life: 2.6, s0: 14, s1: 90, a: 0.2, buoy: 30,
                          tuning: tuning, random: &random)
        }
        events.append(.stub)
    }

    /// 照配方换一根新的。还飘着的烟留着，自己慢慢散。
    mutating func reset(tuning: Tuning) {
        isInhaling = false
        exhale = nil
        cigarette = Cigarette(tuning: tuning)
        puffs = 0
        kick = 0
        sink = 0
        boost = 0
        endStats = nil
        phase = .ready
    }

    // MARK: - 每帧更新

    /// 过了 dt 秒。
    mutating func update(seconds dt: Double, tuning: Tuning) {
        guard dt > 0 else { return }
        time += dt

        switch phase {
        case .smoking:
            let flicker: Double = 1 + 0.08 * Noise.fbm(time * 3.1)
            cigarette.step(seconds: dt, inhaling: isInhaling, tuning: tuning,
                           flicker: flicker)
            if isInhaling {
                inhaleSeconds = min(tuning.inhaleMax, inhaleSeconds + dt)
                if inhaleSeconds >= tuning.inhaleMax, !inhaleIsFull {
                    inhaleIsFull = true
                    events.append(.full)
                }
            }
            if cigarette.ashLength > tuning.ashMax {
                dropAsh(auto: true)
            }
            if cigarette.isBurnedOut {
                finish(.burnt, tuning: tuning)
            }
        case .ending:
            endTime += dt
            cigarette.fade(seconds: dt)
            if endKind == .stub {
                sink = min(1, sink + dt * 5)
            }
            if endTime > 1.3 {
                phase = .done
            }
        case .ready, .done:
            break
        }
        kick *= exp(-9 * dt)
        boost *= exp(-dt / 0.9)
        let ease: Double = 1 - exp(-10 * dt)
        inhaleRing = Noise.lerp(inhaleRing, isInhaling ? 1 : 0, ease)

        // 吐烟：开头喷得多，后面变少。烟从屏幕底下（嘴的位置）往上喷
        if var breath = exhale {
            breath.t += dt
            let u = Noise.clamp(breath.t / breath.duration, 0, 1)
            let share: Double = 1 - pow(1 - u, 1.8)
            let want = breath.total * share
            while breath.done < want {
                breath.done += 1
                let spread: Double = random.range(-1, 1) * tuning.puffSpread * random.range(0.3, 1)
                let direction: Double = spread - Double.pi / 2 - 0.1
                let slowdown: Double = 1 - 0.35 * u
                let speed: Double = tuning.puffSpeed * random.range(0.45, 1) * slowdown
                let x = Stage.width * 0.5 + random.range(-12, 12)
                smoke.addPuff(x: x, y: stage.height + 26, vx: cos(direction) * speed, vy: sin(direction) * speed,
                              tuning: tuning, random: &random)
            }
            exhale = u >= 1 ? nil : breath
        }

        // 烟头自己冒的细烟：吸气时被吸走大半，刚吸完的一小会儿更浓
        if cigarette.isLit, phase == .smoking || (phase == .ending && endTime < 0.35) {
            let weight: Double = isInhaling ? 0.25 : 1 + 0.9 * boost
            smoke.emitWisp(seconds: dt, ember: emberPosition, angle: Self.angle, now: time, weight: weight,
                           tuning: tuning)
        }
        smoke.update(seconds: dt, now: time, stageHeight: stage.height, tuning: tuning, random: &random)
    }
}

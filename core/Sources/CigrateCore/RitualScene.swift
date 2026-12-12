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

/// 「抽一根」整个画面的状态：打火机、烟烧到哪了、在不在吸、烟雾和碎屑。每一帧 update 一次。
///
/// 照抄浏览器原型（prototype/proto.js）的状态 S、动作（setLid、strike、igniteCig、startInhale、endInhale、
/// dropAsh、blowRing、finish、reset）、手指的处理（ptr）和 update，改的时候两边一起改。
/// 爆珠（popCapsule、mint、capsuleFlash）和拖着烟挪位置（place）是先在这边做的，原型里还没有。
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
        case lidOpen, lidClose, wheel, ignite
        case cigLit, inhale, full, exhale, ash, ashFall, ring, stub
        /// 捏破爆珠（原型里还没有）。
        case capsule
    }

    /// 这一根吸了几口、用了多久。
    struct Stats: Equatable, Sendable {
        var puffs: Int
        var seconds: Double
    }

    /// 烟的倾角（原型里的 CA）：滤嘴在右下，烟头朝左上。
    static let angle = -32 * Double.pi / 180
    /// 手指离爆珠多近算按在它上面（滤嘴长 78、粗 27，差不多盖住整个滤嘴）。
    static let capsuleReach = 26.0

    /// 屏幕多大。按钮的下沿挪了，打火机跟着挪（烟的位置本来就是照它算的）。
    var stage = Stage() {
        didSet {
            lighter.y += stage.floor - oldValue.floor
        }
    }

    private(set) var time = 0.0
    private(set) var phase = Phase.ready
    private(set) var cigarette: Cigarette
    private(set) var lighter: Lighter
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
    /// 烟雾现在带多少薄荷色，0...1：捏破爆珠以后慢慢变过去，换一根新的又慢慢变回来。
    private(set) var mint = 0.0
    /// 捏破爆珠的那一下，1 很快回到 0（画那一圈散开的光用）。
    private(set) var capsuleFlash = 0.0
    /// 烟被拖到哪了：离原来的位置差多少。换一根新的也还在这。
    private(set) var place = Vec(x: 0, y: 0)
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
    private var touch: Touch?

    /// 按在屏幕上的那根手指在干什么（原型里的 ptr）。
    private struct Touch: Sendable {
        enum Mode: Sendable {
            /// 在搓火轮。
            case wheel
            /// 按在打火机上：不动就是开盖、合盖，动了就是拖着走。
            case lighter
            /// 按在烟上：动了就是拖着烟挪地方；没动、按的又是没捏破的爆珠，松手时捏破。
            case cigarette
            /// 吸气。抽着的时候按在哪都是吸气；按在烟上、还没吸够一口就拖走的，改成挪烟。
            case inhale
        }

        var mode: Mode
        /// 按下去的位置。
        var start: Vec
        /// 按下去的位置离打火机（或者滤嘴底）差多少，拖的时候保持不变。
        var offset = Vec(x: 0, y: 0)
        var isDragging = false
        /// 搓火轮：从哪开始算往下搓了多远。
        var anchor = 0.0
        /// 这一次按下去已经搓出过火星了。
        var struck = false
        /// 按下去的地方在烟上。
        var onCigarette = false
        /// 按下去的地方是没捏破的爆珠。
        var onCapsule = false
    }

    /// 正在吐的一口烟：一共要喷 total 团，已经喷了 done 团。
    private struct Exhale: Sendable {
        var t = 0.0
        var duration: Double
        var total: Double
        var done = 0.0
    }

    init(tuning: Tuning = Tuning(), seed: UInt64 = UInt64.random(in: 0...UInt64.max)) {
        cigarette = Cigarette(tuning: tuning)
        lighter = Lighter(at: RitualScene.restingPlace(on: Stage()))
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

    /// 这一口要吐多久（原型 endInhale 里的 d）；没在吐就是 0。吐气的那一声照这个长短做。
    var exhaleDuration: Double {
        exhale?.duration ?? 0
    }

    /// 刚才那一下没打着（提示「再搓一下」用）。
    var justMissed: Bool {
        time - lighter.failTime < 1.2
    }

    /// 画面上还有东西在动。没有的话可以停下来不刷新。
    var needsAnimation: Bool {
        if phase == .smoking || phase == .ending || touch != nil || lighter.isBusy { return true }
        // 没点着的烟头被烤红了，还在凉下去
        if phase == .ready, cigarette.lightProgress > 0 || cigarette.glow > 0 { return true }
        // 刚捏破爆珠，那一圈光还没散完；或者烟的颜色还在变
        if capsuleFlash > 0.01 || abs(mint - (cigarette.isCapsulePopped ? 1 : 0)) > 0.01 { return true }
        return !smoke.isEmpty || kick > 0.001 || inhaleRing > 0.02
    }

    /// 取走攒下来的震动时刻。
    mutating func takeEvents() -> [Event] {
        defer { events.removeAll() }
        return events
    }

    // MARK: - 位置

    /// 滤嘴底端在哪（原型里的 CB，加上被拖到别处的那一段）。掐灭的时候往下按一点。
    var base: Vec {
        let home = Self.home(on: stage)
        let spot = confined(Vec(x: home.x + place.x, y: home.y + place.y))
        return Vec(x: spot.x, y: spot.y + sink * 10)
    }

    /// 没拖过的时候滤嘴底端在哪（原型里的 CB）。
    private static func home(on stage: Stage) -> Vec {
        Vec(x: Stage.width - 94, y: stage.floor - 110)
    }

    /// 滤嘴底端能待的范围：整根烟（按没烧的时候那么长算）都留在画面里，上面不压住数字，下面不压住按钮。
    private func confined(_ spot: Vec) -> Vec {
        let reachX: Double = -sin(Self.angle) * cigarette.length
        let reachY: Double = cos(Self.angle) * cigarette.length
        let left: Double = reachX + 14, right: Double = max(left, Stage.width - 22)
        let top: Double = reachY + 96, bottom: Double = max(top, stage.floor - 84)
        return Vec(x: Noise.clamp(spot.x, left, right), y: Noise.clamp(spot.y, top, bottom))
    }

    /// 把烟摆到上次拖到的地方（offset 是离原来的位置差多少）。
    mutating func placeCigarette(_ offset: Vec) {
        place = offset
    }

    /// 把滤嘴底端挪到 spot（出了范围就停在边上）。
    private mutating func moveCigarette(to spot: Vec) {
        let home = Self.home(on: stage)
        let inside = confined(spot)
        place = Vec(x: inside.x - home.x, y: inside.y - home.y)
    }

    /// p 是不是按在烟上（烟身两边各放宽一点，手指好按）。
    private func isOnCigarette(_ p: Vec) -> Bool {
        let from = base
        let whole: Double = cigarette.remainingLength + Cigarette.emberHeight + cigarette.ashLength
        let to = point(0, -whole)
        return Self.distance(from: p, toSegment: from, to) < cigarette.width / 2 + 10
    }

    /// 点 p 到线段 a–b 有多远。
    private static func distance(from p: Vec, toSegment a: Vec, _ b: Vec) -> Double {
        let abX: Double = b.x - a.x, abY: Double = b.y - a.y
        let lengthSquared: Double = abX * abX + abY * abY
        var along = 0.0
        if lengthSquared > 0 {
            along = Noise.clamp(((p.x - a.x) * abX + (p.y - a.y) * abY) / lengthSquared, 0, 1)
        }
        let dx: Double = p.x - (a.x + abX * along), dy: Double = p.y - (a.y + abY * along)
        return (dx * dx + dy * dy).squareRoot()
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

    /// 烟头的端面在哪（火苗要凑到这里）。
    var tipPosition: Vec {
        point(0, -cigarette.remainingLength)
    }

    /// 爆珠在哪：滤嘴的正中间。
    var capsulePosition: Vec {
        point(0, -cigarette.capsuleCenter)
    }

    /// 打火机平时待的地方（原型里的 REST，机身上沿的中点）。盖子往左翻开，左边要留够地方。
    var lighterRest: Vec {
        RitualScene.restingPlace(on: stage)
    }

    private static func restingPlace(on stage: Stage) -> Vec {
        Vec(x: 124, y: stage.floor - 200)
    }

    // MARK: - 手指

    /// 手指按下去。按在火轮上是搓火，按在打火机上是开合盖子或者拖它；
    /// 按在烟上可以拖着它挪地方，按一下没捏破的爆珠是捏破它；抽着的时候按在哪都是吸气。
    mutating func touchBegan(at p: Vec) {
        guard touch == nil, phase != .done, phase != .ending else { return }
        let dx = p.x - lighter.x, dy = p.y - lighter.y
        let wheelX: Double = dx - 17, wheelY: Double = dy + 44
        let capsule = capsulePosition
        let capsuleX: Double = p.x - capsule.x, capsuleY: Double = p.y - capsule.y
        let onCapsule = cigarette.hasCapsule && !cigarette.isCapsulePopped
            && (capsuleX * capsuleX + capsuleY * capsuleY).squareRoot() < Self.capsuleReach
        if lighter.open > 0.6, (wheelX * wheelX + wheelY * wheelY).squareRoot() < 24 {
            touch = Touch(mode: .wheel, start: p, anchor: p.y)
        } else if dx > -48, dx < 48, dy > -62, dy < Lighter.bodyHeight + 8 {
            touch = Touch(mode: .lighter, start: p, offset: Vec(x: dx, y: dy))
            lighter.isGoingHome = false
        } else if onCapsule || isOnCigarette(p) {
            let origin = base
            let grab = Vec(x: p.x - origin.x, y: p.y - origin.y)
            if phase == .smoking, !onCapsule {
                // 抽着的时候按在烟上：先当吸气；还没吸够一口就拖走，才改成挪烟（见 touchMoved）
                touch = Touch(mode: .inhale, start: p, offset: grab, onCigarette: true)
                startInhale()
            } else {
                touch = Touch(mode: .cigarette, start: p, offset: grab, onCigarette: true, onCapsule: onCapsule)
            }
        } else if phase == .smoking {
            touch = Touch(mode: .inhale, start: p)
            startInhale()
        }
    }

    /// 手指挪了。
    mutating func touchMoved(to p: Vec, tuning: Tuning) {
        guard var current = touch else { return }
        switch current.mode {
        case .wheel:
            // 往下搓过一小段就打一次火；可以连着搓
            if p.y - current.anchor > 9 {
                strike(tuning: tuning)
                current.struck = true
                current.anchor = p.y + 6
            } else if p.y < current.anchor {
                current.anchor = p.y
            }
        case .lighter:
            let movedX: Double = p.x - current.start.x, movedY: Double = p.y - current.start.y
            if !current.isDragging, (movedX * movedX + movedY * movedY).squareRoot() > 6 {
                current.isDragging = true
            }
            if current.isDragging {
                lighter.x = Noise.clamp(p.x - current.offset.x, 118, Stage.width - 44)
                lighter.y = Noise.clamp(p.y - current.offset.y, 150, stage.floor - 106)
            }
        case .cigarette:
            let movedX: Double = p.x - current.start.x, movedY: Double = p.y - current.start.y
            if !current.isDragging, (movedX * movedX + movedY * movedY).squareRoot() > 6 {
                current.isDragging = true
            }
            if current.isDragging {
                moveCigarette(to: Vec(x: p.x - current.offset.x, y: p.y - current.offset.y))
            }
        case .inhale:
            // 按在烟上、还没吸够一口（0.3 秒）就拖走：这一下不算吸，改成挪烟。按住不动再挪的还是吸气
            let movedX: Double = p.x - current.start.x, movedY: Double = p.y - current.start.y
            if current.onCigarette, inhaleSeconds < 0.3, (movedX * movedX + movedY * movedY).squareRoot() > 8 {
                isInhaling = false
                current.mode = .cigarette
                current.isDragging = true
                moveCigarette(to: Vec(x: p.x - current.offset.x, y: p.y - current.offset.y))
            }
        }
        touch = current
    }

    /// 手指抬起来（或者被系统打断）。
    mutating func touchEnded(tuning: Tuning) {
        guard let current = touch else { return }
        touch = nil
        switch current.mode {
        case .wheel:
            // 只点了一下火轮也算搓一次
            if !current.struck {
                strike(tuning: tuning)
            }
        case .lighter:
            if !current.isDragging {
                setLid(open: !lighter.wantsOpen)
            }
        case .cigarette:
            if !current.isDragging, current.onCapsule {
                popCapsule()
            }
        case .inhale:
            endInhale(tuning: tuning)
        }
    }

    // MARK: - 动作

    /// 开盖或者合盖。合上火就灭了；烟已经点着的话，打火机自己回到原来的地方。
    mutating func setLid(open: Bool) {
        guard lighter.setLid(open: open) else { return }
        if open {
            events.append(.lidOpen)
        } else {
            events.append(.lidClose)
            if cigarette.isLit {
                lighter.isGoingHome = true
            }
        }
    }

    /// 搓一下火轮。盖子没开搓不了；有一定的概率打不着。
    mutating func strike(tuning: Tuning) {
        switch lighter.strike(now: time, tuning: tuning, random: &random) {
        case .blocked:
            break
        case .sparked:
            events.append(.wheel)
        case .caught:
            events.append(.wheel)
            events.append(.ignite)
        }
    }

    /// 点着（火苗烤够了；或者不用打火机直接点，原型里的「跳过点火」）。火头亮一下，冒几团小烟。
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

    /// 捏破滤嘴里的爆珠：清脆的一下，之后的烟带薄荷色。一根只能捏一次；没点着也能捏。
    mutating func popCapsule() {
        guard phase == .ready || phase == .smoking, cigarette.popCapsule() else { return }
        capsuleFlash = 1
        events.append(.capsule)
    }

    /// 开始吸一口。
    mutating func startInhale() {
        guard phase == .smoking, !isInhaling else { return }
        isInhaling = true
        inhaleSeconds = 0
        inhaleIsFull = false
        exhale = nil
        // 开始抽了，打火机自己合上、回去
        if lighter.wantsOpen {
            setLid(open: false)
            lighter.isGoingHome = true
        }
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

    /// 照配方换一根新的，打火机合上、回到原来的地方。还飘着的烟留着，自己慢慢散。
    mutating func reset(tuning: Tuning) {
        isInhaling = false
        exhale = nil
        setLid(open: false)
        lighter.putOut()
        lighter.isGoingHome = true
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

        let holdingLighter = touch.map { $0.mode == .lighter && $0.isDragging } ?? false
        lighter.update(seconds: dt, rest: lighterRest, held: holdingLighter)
        // 用火苗点烟：烟头要在火苗上半段里烤够时间；火苗拿开了又凉下去
        if phase == .ready {
            let inFlame = lighter.heats(tipPosition, tuning: tuning)
            if cigarette.heat(seconds: dt, inFlame: inFlame, tuning: tuning) {
                ignite(tuning: tuning)
            }
        }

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
        capsuleFlash *= exp(-7 * dt)
        // 烟的颜色不是一下子变的：捏破以后一秒多变成薄荷色，换了新的一根又慢慢变回去
        let mintTarget: Double = cigarette.isCapsulePopped ? 1 : 0
        mint = Noise.lerp(mint, mintTarget, 1 - exp(-dt / 0.6))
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

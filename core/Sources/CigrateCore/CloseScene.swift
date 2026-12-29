import Foundation

/// 「窗边」那个近景：这一根走到哪了。第一人称，屏幕底边就是嘴，烟从那里伸出去；
/// 手指按住是送到嘴边吸，松手是拿开、把烟吐出来，点一下是弹灰，划着是搅烟。没点着的时候按住就是打火。
///
/// 照小样写（prototype/close/close.js 的 S、step、down、up、flick、finish）：算法和数字一样，改一边要改另一边。
/// 小样里没有、只在这边的：对着手机吹气（mouthful）、松手往上一划（Exhale.push）、每个地方自己的风（draft）、
/// 手机拿歪了（tilt）、贴在嘴边（Press.lips）、爆珠、「不对劲」（oddities）、照编号排好的见闻。
/// 这些都关着的时候，算出来的跟小样一样。
/// 这里只算数，不碰界面：这一帧画什么在 CloseScene+Picture，画在 App 的 CloseRenderer；
/// 该震、该响、该闪的时刻由界面拿 takeEvents() 的结果去放。
struct CloseScene: Sendable {
    enum Phase: Sendable {
        /// 还黑着：画面没准备好。
        case closed
        /// 叼着一根没点的。
        case waiting
        /// 按住了，打火机凑上来。
        case lighting
        case smoking
        /// 抽完了：镜头推到那座城里，一扇窗亮起来。
        case ending
    }

    /// 该震一下、响一下、闪一下的时刻。
    enum Event: Equatable, Sendable {
        /// wheel 是打了一下火：搓火轮、按按钮、划火柴。
        case lidOpen, lidClose, wheel, ignite
        /// 火灭了，盖子没合（没有盖子的打火机、火柴；火被吹灭了）。
        case flameOut
        case cigLit, inhale, full, exhale, ash, ashFall, ring, stub
        /// 捏破爆珠。
        case capsule
        /// 对着手机吹气，开始把含着的烟吐出来。吹气的声音是真的，所以这一下只有震动。
        case blow
        /// 这一根里的那一样「不对劲」出来了（Oddity）。是哪一样看 oddity。
        case oddity
        /// 圣诞那几天，一片雪正好落在烟头上：「嗞」的一下，火星暗一暗又亮回来。
        case hiss
        /// 飞机颠了一下，手上的烟跟着抖。
        case bump
        /// 使劲一吹，烟灰等不到弹就被吹散了。
        case ashBlown
        /// 城里亮了一扇窗，是你的。
        case window
        /// 雨夜：雨刷刮一趟。
        case wiper
    }

    /// 这一根吸了几口、用了多久、有几口是自己使劲吹出去的。
    struct Stats: Equatable, Sendable {
        var puffs: Int
        var seconds: Double
        var blown = 0
    }

    /// 画面上那一行字该说哪一句。
    enum Hint: Equatable, Sendable {
        case none
        /// 按住，点上。
        case light
        /// 按住吸，松手吐。
        case draw
        /// 点一下，弹灰。
        case ash
        /// 对着手机吹，把烟吐出来。
        case blow
        /// 没听到吹气：再吹一口，或者点一下屏幕。
        case tap
        /// 点一下滤嘴，捏破爆珠。
        case capsule
    }

    /// 一粒火星、一片烟灰。
    struct Bit: Sendable {
        var x: Double
        var y: Double
        var vx: Double
        var vy: Double
        /// 往真的下面掉得多快；负的是往上飘的火星。
        var g: Double
        var t = 0.0
        var life: Double
        var isHot = false
        var r: Double
        /// 打火时蹦出来的：拖成一道线。
        var isStreak = false
        /// 在半空停多久才碎开（「不肯掉的灰」），0 是不停。
        var hang = 0.0
    }

    /// 挑款式、自己做的时候，把烟或者打火机举到眼前转着看。
    struct Stand: Equatable, Sendable {
        enum Item: Equatable, Sendable {
            case cigarette, lighter
        }

        var item = Item.cigarette
        /// 点着给你看：打火机开盖、打着火；烟冒着细烟（看烟雾是什么颜色）。
        var isBurning = false
        /// 从屏幕顶上往下露出来多高：再往下让面板挡着。
        var room = 400.0
    }

    // MARK: - 外面告诉它的

    /// 用的是什么烟、什么打火机。
    var kit = Kit()
    /// 窗外：在哪、没抽真烟多少天、忍住了几次……
    var scenery = Scenery()
    /// 画面多宽（高永远是 844）。
    var width = 390.0 {
        didSet {
            if abs(width - oldValue) > 2 {
                air.resize(width: width)
            }
        }
    }
    /// 手机上开了「减弱动态效果」：镜头少动，手机歪了也不跟。
    var isCalm = false
    /// 麦克风听到的吹气有多使劲，0...1；没开麦克风一直是 0。
    var blow = 0.0
    /// 在听吹气：吸完先含着，吹了才吐。
    var listensForBlow = false
    /// 手机歪了多少（弧度，正的是右边低）。
    var tiltTarget = 0.0
    /// 隧道里的灯会不会灭（设置里关了「不对劲」的就不灭）。
    var lightsCanFail = true
    /// 这一根里安排的那一样「不对劲」。
    var oddityCue: OddityCue?
    /// 这一根里排好的见闻：点着的时候界面交过来。
    var plan = SightingPlan.none
    /// 哪几个动作已经会了：不用再提示。
    var learned: Set<Lesson> = []

    // MARK: - 走到哪了

    private(set) var phase = Phase.closed
    private(set) var time = 0.0
    /// 这一步走了多久。
    private(set) var clock = 0.0
    private(set) var puffs = 0
    private(set) var blown = 0
    private(set) var isLit = false
    /// 烧掉了几厘米；烟灰有几厘米；火头多亮；正吸着几成。
    private(set) var burnt = 0.0
    private(set) var ash = 0.02
    private(set) var heat = 0.0
    private(set) var draw = 0.0
    /// 烟在手上（0）还是在嘴上（1）。
    private(set) var pose = 1.0
    private var poseSpeed = 0.0
    /// 从底下伸上来几成；眼睛看近处几成；画面亮起来几成；抽完收下去几成；换到城里时黑几成。
    private(set) var show = -0.2
    private(set) var focus = 0.0
    private(set) var light = 1.0
    private(set) var gone = 0.0
    private(set) var cut = 0.0
    /// 弹灰、颠簸时手上那一下。
    private(set) var jerk = 0.0
    private(set) var jolt = 0.0
    /// 手指在画面的哪边：画面跟着偏一点。
    private(set) var look = V2.zero
    private var lookTo = V2.zero
    /// 这会儿画的是哪儿（抽完以后都换到那座城）。
    private(set) var place = Backdrop.rooftop
    /// 走了多少米、这会儿一秒多少米（高铁、飞机）。
    private(set) var distance = 5200.0
    private(set) var speed = 0.0

    // 打火机
    /// 凑上来几成；这一次打火走了几秒；烤了几成。
    private(set) var lifted = 0.0
    private(set) var reach = 0.0
    private(set) var catching = 0.0
    private(set) var lid = 0.0
    private var lidSpeed = 0.0
    private var lidTo = 0.0
    private(set) var flame = 0.0
    private(set) var flameTo = 0.0
    private(set) var flare = 0.0
    /// 这一把火着了多久。
    private(set) var flameAge = 0.0
    private(set) var wheel = 0.0
    private(set) var wag = 0.0
    private(set) var slosh = 0.0
    private(set) var sloshSpeed = 0.0
    private(set) var bend = 0.0
    private var litReach = 0.0
    private var lidShutAt: Double?
    /// 火被吹灭以后，过一会儿自己再打一次。火柴灭了要放下去，重新划一根。
    private var relightAt: Double?
    private var isRestriking = false
    private var blownFor = 0.0

    // 手指、嘴
    private var press: Press?
    private var inhaled = 0.0
    private var isFull = false
    private(set) var isDrawing = false
    private var exhale: Exhale?
    private var mouthful: Mouthful?
    /// 这一刻吐出来的有多浓；是怎么吐的。
    private(set) var puff = 0.0
    private(set) var plume = Plume()
    /// 有几秒没往外吐了：老的烟边上化得快。
    private(set) var still = 0.0
    private var exhaledAt = -9.0
    private var hardFor = 0.0
    /// 吹在烟头上的那股气有多大。
    private var blast = 0.0

    // 镜头
    private(set) var zoom = V3(0, 430, 1)
    private(set) var pan = 0.0
    /// 卡片要出来的时候，画面往上让多少：新亮的那扇窗停在卡片上头。
    private(set) var rise = 0.0
    /// 新亮的那扇窗亮起来几成；亮了没有；以前亮着几扇。
    private(set) var fresh = 0.0
    private(set) var isWindowLit = false
    private(set) var windowsBefore = 0

    // 举起来看
    private(set) var stand: Stand?
    private(set) var room = 400.0
    /// 烟、打火机各举上来几成；点着看的时候往下让出地方几成；烟头的火星亮起来几成。
    private(set) var raised = V2.zero
    private(set) var lowered = 0.0
    private(set) var embers = 0.0
    /// 手指拨着转：绕着竖的转了多少、前后仰多少；松手以后还转着的劲。
    private(set) var turn = V2.zero
    private var spin = 0.0
    private var grab: (start: V2, last: V2, held: Double)?

    // 空气、烟
    private(set) var air = AirGrid(width: 390)
    private(set) var wisp = WispSheet()
    private(set) var mouth = MouthSmoke()
    private(set) var glass = WetGlass()
    private(set) var bits: [Bit] = []
    private var kicks: [Kick] = []
    private var strokes: [(at: V2, by: V2)] = []
    private(set) var breeze = Breeze()
    private(set) var draft = Draft()
    private var settled = Draft()
    private var shove = 0.0
    private var shoveAge = 0.0
    private(set) var tilt = 0.0
    private var flakeAt: Double?
    private(set) var damp = 0.0
    /// 使劲吹出去的，散得快。
    private(set) var thin = 0.0

    // 爆珠
    private(set) var isCapsulePopped = false
    private(set) var mint = 0.0

    // 窗外
    private(set) var happening: Outside.Happening?
    private var tapped: (sighting: Sighting, at: Double, spot: V2)?
    /// 窗外那件小事在哪、多大一块点得中：画的那一边算好了交回来。
    var spot: V3?

    // 不对劲
    private(set) var oddity: Oddity?
    /// 它是第几口出来的（正吸着的那口也算；0 是还没吸第一口）。
    private(set) var oddityPuff = 0
    private(set) var borrowed: (index: Int, glow: Double)?
    private var borrowedBreaths = 0
    private var phantom = 0.0
    private var visit: Double?
    private var visitor = 0.0
    private var recall = 0.0
    private var lateAt: Double?
    private var strangeAt: Double?
    /// 火苗变了颜色几成；火苗自己的钟（变了颜色的时候停着）。
    private(set) var strange = 0.0
    private(set) var flameClock = 0.0

    private var litTime = 0.0
    private(set) var endStats: Stats?
    private var events: [Event] = []
    private var dice = Mulberry(3)
    private var weather: SeededRandom

    init(seed: UInt64 = UInt64.random(in: 0...UInt64.max)) {
        weather = SeededRandom(seed: seed)
    }

    /// 手机最多算歪到多少（八十多度）：再歪就是倒过来了，不跟。
    static let steepest = 1.45

    /// 按着的这一下。
    private struct Press: Sendable {
        enum Source: Sendable {
            case finger
            /// 手机贴在嘴边。
            case lips
            /// 没人按，它自己来的（旁白的按钮、迟到的火）：到 until 秒松开；nil 是点着了再松。
            case itself(until: Double?)
        }

        var source: Source
        var start = V2.zero
        var point = V2.zero
        var held = 0.0
        /// 是在划（搅烟），不算吸。
        var isStirring = false
        /// 按下去的时候嘴里含着一口：这一下是把它吐出来。
        var isLettingOut = false
        /// 手指这一刻往上走得多快（点每秒，平滑过）。
        var lift = 0.0
        var swept: V2?

        var isFinger: Bool {
            if case .finger = source { return true }
            return false
        }
    }

    /// 正在吐的一口。
    private struct Exhale: Sendable {
        /// 多浓；一共几秒；过了几秒（负的是烟还没到嘴边）。
        var much: Double
        var seconds: Double
        var t = -0.32
        /// 松手的时候往上划得多猛，0...1。
        var push = 0.0
        var isAnnounced = false
    }

    /// 吸完含在嘴里、等着吹出来的一口。
    private struct Mouthful: Sendable {
        var much: Double
        var seconds: Double
        /// 出去几成了。
        var done = 0.0
        /// 含了多久；多久没吹了；已经开始吹了。
        var age = 0.0
        var idle = 0.0
        var hasStarted = false
        /// 平滑过的劲。
        var strength = 0.0
    }

    /// 一口烟吐出来是什么样子，各样都是平常吐气的几倍（全是 1 就是小样里的那一口）。
    /// 轻轻吹，烟又宽又厚，慢慢漫开、停在眼前；使劲吹，一道又窄又快的烟，冲上去就散了。
    struct Plume: Equatable, Sendable {
        var power = 1.0
        var spread = 1.0
        var life = 1.0
        var dense = 1.0
        /// 含着的那一口出得多快（只有对着手机吹的看它）。
        var pace = 1.0

        init() {}

        /// 松手就吐的：push 是松手的时候往上划得多猛。没划就是平常的样子。
        init(push: Double) {
            guard push > 0 else { return }
            power = 1 + 0.55 * push
            spread = 1 - 0.6 * push
            life = 1 - 0.52 * push
            dense = 1 + 0.6 * push
        }

        /// 对着手机吹出来的：strength 是吹得多使劲，0...1。0.45 上下是平常的样子。
        init(blown strength: Double) {
            let hard: Double = K.ss(0.45, 0.95, strength)
            let soft: Double = 1 - K.ss(0.1, 0.45, strength)
            power = 0.55 + 0.75 * strength - 0.08 * soft + 0.25 * hard
            spread = 1 + 1.5 * soft - 0.62 * hard
            life = 1 + 0.3 * soft - 0.55 * hard
            dense = 1 + 0.2 * soft + 0.7 * hard
            pace = 0.5 + 1.5 * strength + 0.6 * hard
        }

        /// 有多冲，0...1。
        var hardness: Double {
            K.clamp((power - 1) / 0.5)
        }
    }

    /// 吐气带起来的一小股乱风。
    private struct Kick: Sendable {
        var x: Double
        var y: Double
        var r: Double
        var fx: Double
        var fy: Double
        var t = 0.0
        var life: Double
    }

    // MARK: - 给界面看的

    /// 点着以后过了多久；结束以后停在结束的那一刻。
    var smokingSeconds: Double {
        guard isLit else { return 0 }
        return endStats?.seconds ?? (time - litTime)
    }

    /// 有手指按在画面上。
    var isTouched: Bool {
        press?.isFinger ?? false
    }

    /// 打火机自己冒上来了（没人碰）。
    var isVisiting: Bool {
        visit != nil
    }

    /// 正按着吸（或者打着火）。
    var isPressed: Bool {
        press.map { !$0.isStirring } ?? false
    }

    /// 烟含着，在等吹气。
    var isHolding: Bool {
        mouthful.map { !$0.hasStarted } ?? false
    }

    var isExhaling: Bool {
        exhale != nil || (mouthful?.hasStarted ?? false)
    }

    /// 这一口要吐多久；使了多大劲。吐气的声音和震动看它们。
    var exhaleDuration: Double {
        exhale?.seconds ?? 0
    }

    var exhaleForce: Double {
        exhale?.push ?? 0
    }

    /// 没人在吸，烟头自己亮着（Oddity.phantomPuff）。
    var isPhantomPuff: Bool {
        phantom > 0
    }

    /// 含着等了这么多秒还没听到吹气，就提醒一句。
    static let blowReminder = 3.5
    /// 吹到一半停了这么多秒，剩下的自己吐完。
    static let blowPatience = 2.5
    /// 含了这么多秒一下都没吹：人走开了，自己吐掉。
    static let forgotten = 45.0
    /// 刚松口的这一小会儿不听吹气：吸气那一阵震动的余音还在麦克风里。
    static let deafAfterInhale = 0.25
    /// 吹到多使劲算使足了劲；连着吹多久，烟灰就掉；多长的烟灰吹得动（厘米）。
    static let hardest = 0.7
    static let ashHolds = 0.2
    static let looseAsh = 0.5

    /// 这会儿麦克风的读数不能信，不该听吹气：正吸着（手机在震）、防风或电弧的火开着（喇叭一直在响）、刚松口。
    var isDeafToBlow: Bool {
        switch phase {
        case .waiting, .lighting, .smoking: break
        case .closed, .ending: return true
        }
        if draw > 0.05 || isPhantomPuff { return true }
        if flame > 0.1, kit.lighter.kind.build.fire != .soft { return true }
        return mouthful.map { $0.age < Self.deafAfterInhale } ?? false
    }

    /// 那一行字。
    var hint: Hint {
        switch phase {
        case .closed, .ending, .lighting:
            return .none
        case .waiting:
            guard press == nil, stand == nil else { return .none }
            // 头一根先学会点着，爆珠等下一根再说
            if learned.contains(.light), kit.cigarette.hasCapsule, !isCapsulePopped, !learned.contains(.capsule),
               clock > 2.1, clock < 7.5 {
                return .capsule
            }
            // 会了的人停久一点才提
            return clock > (learned.contains(.light) ? 6 : 2.1) ? .light : .none
        case .smoking:
            if let mouthful, !mouthful.hasStarted {
                if mouthful.age > Self.blowReminder { return .tap }
                return learned.contains(.blow) ? .none : .blow
            }
            guard press == nil, exhale == nil, mouthful == nil else { return .none }
            if puffs == 1, clock > 1.2, !learned.contains(.draw) { return .draw }
            if puffs >= 2, ash > 0.55, !learned.contains(.ash) { return .ash }
            return .none
        }
    }

    /// 能不能掐灭、能不能吐烟圈：那两个淡淡的按钮看它。
    var canStub: Bool {
        phase == .smoking && puffs > 0 && press == nil
    }

    var canRing: Bool {
        phase == .smoking && puffs > 0 && press == nil && !isExhaling && !isHolding
    }

    /// 取走攒下来的时刻。
    mutating func takeEvents() -> [Event] {
        defer { events.removeAll() }
        return events
    }

    // MARK: - 开头、换一根

    /// 画面准备好了：从黑里慢慢亮起来，眼睛从近处看到窗外去。
    mutating func open() {
        guard phase == .closed else { return }
        renew()
        show = -0.9
        focus = 1
        light = 0
    }

    /// 换新的一根。
    mutating func startOver() {
        guard phase != .closed else { return }
        renew()
    }

    private mutating func renew() {
        phase = .waiting
        clock = 0
        puffs = 0
        blown = 0
        isLit = false
        burnt = 0
        ash = 0.02
        heat = 0
        draw = 0
        pose = 1
        poseSpeed = 0
        show = -0.2
        gone = 0
        cut = 0
        jerk = 0
        jolt = 0
        lifted = 0
        reach = 0
        catching = 0
        lid = 0
        lidSpeed = 0
        lidTo = 0
        flame = 0
        flameTo = 0
        flare = 0
        flameAge = 0
        wag = 0
        bend = 0
        lidShutAt = nil
        relightAt = nil
        isRestriking = false
        press = nil
        inhaled = 0
        isFull = false
        isDrawing = false
        exhale = nil
        mouthful = nil
        blast = 0
        hardFor = 0
        isWindowLit = false
        isCapsulePopped = false
        flakeAt = nil
        damp = 0
        plan = .none
        happening = nil
        tapped = nil
        spot = nil
        oddityCue = nil
        oddity = nil
        oddityPuff = 0
        borrowed = nil
        borrowedBreaths = 0
        phantom = 0
        visit = nil
        visitor = 0
        recall = 0
        lateAt = nil
        strangeAt = nil
        strange = 0
        endStats = nil
        litTime = 0
        embers = 0
        grab = nil
        windowsBefore = scenery.resisted
        hasMoved = false
        move(to: scenery.place)
        breeze = Breeze(place: place, random: &weather)
    }

    /// 换了个地方：黑一下，从那边亮起来。
    private mutating func move(to new: Backdrop) {
        guard place != new else { return }
        place = new
        glass.clear()
        light = 0
        focus = max(focus, 0.5)
        zoom.z = 1
        pan = 0
        rise = 0
        fresh = 0
    }

    /// 换了烟、打火机，或者换了个地方：没点着的时候马上换上。
    mutating func change(kit: Kit, scenery: Scenery) {
        let isNewKit = kit != self.kit, isNewPlace = scenery.place != place
        self.scenery = scenery
        guard phase == .waiting || phase == .closed else { return }
        if kit.lighter.kind != self.kit.lighter.kind {
            swapLighter()
        }
        self.kit = kit
        windowsBefore = scenery.resisted
        if isNewKit || isNewPlace {
            move(to: scenery.place)
            isCapsulePopped = false
            breeze = Breeze(place: place, random: &weather)
            clock = 0
        }
    }

    // MARK: - 手指、嘴、手

    /// 手指按下去。
    mutating func touchBegan(at p: V2) {
        guard stand == nil else {
            grab = (p, p, 0)
            spin = 0
            return
        }
        lookTo = V2(K.clamp(p.x / (width / 2), -1, 1), K.clamp((p.y - 422) / 422, -1, 1))
        guard phase != .closed, phase != .ending else { return }
        if let press, press.isFinger { return }
        begin(Press(source: .finger, start: p, point: p))
    }

    private mutating func begin(_ new: Press) {
        var new = new
        visit = nil
        if phase == .smoking, isHolding, new.isFinger {
            // 含着一口、还没吹：点一下就是把它吐出来，这一下不算吸
            new.isLettingOut = true
            letOut()
        } else if let out = exhale {
            // 还没吐完就又按下来：剩下的很快收住
            exhale?.seconds = min(out.seconds, max(out.t, 0) + 0.12)
        }
        press = new
    }

    /// 手指挪了。
    mutating func touchMoved(to p: V2) {
        if let held = grab {
            twist(by: p - held.last)
            grab?.last = p
            return
        }
        lookTo = V2(K.clamp(p.x / (width / 2), -1, 1), K.clamp((p.y - 422) / 422, -1, 1))
        guard var now = press, now.isFinger else { return }
        if now.held < 0.24, K.hypot(p.x - now.start.x, p.y - now.start.y) > 14, phase != .lighting {
            now.isStirring = true
        }
        let by = V2(p.x - now.point.x, p.y - now.point.y)
        if K.hypot(by.x, by.y) > 3 {
            strokes.append((p, by))
            now.point = p
        }
        press = now
    }

    /// 手指抬起来。isCancelled 是被系统打断的（从底边往上划回桌面、锁屏）：松手照松，不算点了一下。
    mutating func touchEnded(isCancelled: Bool = false) {
        if let held = grab {
            grab = nil
            let moved: Double = K.hypot(held.last.x - held.start.x, held.last.y - held.start.y)
            if held.held < 0.3, moved < 10, !isCancelled {
                stand?.isBurning.toggle()
            }
            return
        }
        guard let now = press, now.isFinger else { return }
        release(now, isCancelled: isCancelled)
    }

    /// 手机贴到嘴边、又拿开了（距离传感器）。贴上去就是吸，拿开就是松口。
    mutating func lips(near: Bool) {
        if near {
            guard phase == .smoking, press == nil, !isHolding else { return }
            begin(Press(source: .lips))
        } else if let now = press, case .lips = now.source {
            release(now)
        }
    }

    /// 没有手指，自己来（开着旁白的时候那几个按钮）：点着它，或者吸一口。
    mutating func act() {
        guard press == nil else { return }
        if stand != nil {
            stand?.isBurning.toggle()
            return
        }
        switch phase {
        case .waiting: begin(Press(source: .itself(until: nil)))
        case .smoking:
            if isHolding {
                letOut()
            } else {
                begin(Press(source: .itself(until: time + 2.4)))
            }
        case .closed, .lighting, .ending: break
        }
    }

    /// 手机被甩了一下：抽着的时候弹灰；没点着的时候，手里的打火机冒上来，盖子开一下又合上。
    mutating func shake() {
        switch phase {
        case .smoking:
            if press == nil {
                flick()
            }
        case .waiting:
            if stand != nil {
                stand?.isBurning.toggle()
            } else if press == nil, visit == nil, lifted <= 0, kit.lighter.kind.hasLid {
                visit = 0
            }
        case .closed, .lighting, .ending: break
        }
    }

    private mutating func release(_ now: Press, isCancelled: Bool = false) {
        press = nil
        // 不管怎么松的手，吸就停了：没点着就松开的、按着变成搅烟的，都不能还算在吸（吸气声会一直响下去）
        defer {
            if press == nil {
                inhaled = 0
                isFull = false
                isDrawing = false
            }
        }
        if now.isStirring, inhaled < 0.12 {
            inhaled = 0
            return
        }
        switch phase {
        case .lighting:
            if isLit {
                phase = .smoking
                clock = 0
                putOut()
                breathe(push: 0)
            } else if holdsBackFlame, reach >= (kit.lighter.kind.moves.strikes.first ?? 9) {
                // 迟到的火：手拿开了，过一会儿它自己着
                lateAt = time + Self.lateBy
                press = Press(source: .itself(until: nil))
            } else {
                phase = .waiting
                clock = 0
                putOut()
                // 点一下常常比打火机冒上来的那一刻（0.12 秒）长一点：还是点了一下，滤嘴照样捏得破
                if now.held < 0.3, !isCancelled {
                    tap(now.start)
                }
            }
        case .smoking:
            if now.isLettingOut {
                inhaled = 0
            } else if now.held < 0.2, inhaled < 0.12 {
                inhaled = 0
                if !isCancelled {
                    tap(now.start)
                }
            } else {
                let throwsOut = now.isFinger && !listensForBlow && !isCancelled
                let push: Double = throwsOut ? K.clamp((now.lift - 250) / 1100) : 0
                breathe(push: push)
            }
        case .waiting:
            if now.held < 0.3, !isCancelled {
                tap(now.start)
            }
        case .closed, .ending: break
        }
    }

    /// 点了一下。
    private mutating func tap(_ p: V2) {
        if canPinch(p) {
            popCapsule()
            return
        }
        if phase == .smoking {
            if let now = happening, now.kind.isTappable, let spot, K.hypot(p.x - spot.x, p.y - spot.y) < spot.z {
                tapped = (now.kind, time, V2(p.x, min(p.y, 380)))
                return
            }
            if place == .rain {
                glass.sweep()
            }
            flick()
        }
    }

    /// 刚点中了窗外的那件小事：界面照它放震动、换那一行字。
    var isReacting: Bool {
        guard let tapped, let now = happening else { return false }
        return tapped.sighting == now.kind && time - tapped.at < now.kind.reactionSeconds
    }

    /// 点在滤嘴上（画面底下正中）、爆珠还没捏破。抽着的时候只认最底下那一截：别处点一下是弹灰。
    private func canPinch(_ p: V2) -> Bool {
        kit.cigarette.hasCapsule && !isCapsulePopped && abs(p.x) < 90 && p.y > (phase == .waiting ? 540 : 760)
    }

    mutating func popCapsule() {
        guard phase == .waiting || phase == .smoking, stand == nil, kit.cigarette.hasCapsule, !isCapsulePopped else { return }
        isCapsulePopped = true
        jerk = 0.35
        events.append(.capsule)
    }

    /// 松了口：吸进去的吐出来。在听吹气的话先含着，吹了才吐。
    private mutating func breathe(push: Double) {
        defer {
            inhaled = 0
            isFull = false
            isDrawing = false
        }
        guard inhaled > 0.12 else { return }
        puffs += 1
        if borrowedBreaths > 0 {
            borrowedBreaths -= 1
        }
        let much: Double = K.clamp(inhaled / 2.2, 0.35, 1.15), seconds: Double = 0.55 + inhaled * 0.62
        if listensForBlow {
            mouthful = Mouthful(much: much, seconds: seconds)
        } else {
            exhale = Exhale(much: much, seconds: seconds / (1 + 0.6 * push), push: push)
            if push > 0.35 {
                blown += 1
            }
        }
    }

    /// 含着的那一口不等吹气了，照平常那样吐出来。
    private mutating func letOut() {
        guard let breath = mouthful else { return }
        mouthful = nil
        let left: Double = 1 - breath.done
        guard left > 0.02 else { return }
        exhale = Exhale(much: breath.much, seconds: max(0.45, breath.seconds * left),
                        t: breath.hasStarted ? 0 : -0.1)
    }

    /// 吐一个烟圈。
    mutating func ring() {
        guard phase == .smoking, puffs > 0 else { return }
        mouth.ring(much: 1, side: (dice() - 0.5) * 0.8)
        events.append(.ring)
    }

    /// 掐灭。
    mutating func stub() {
        guard phase == .smoking else { return }
        if let press, press.isFinger {
            self.press = nil
        }
        finish()
    }

    private mutating func finish() {
        endStats = Stats(puffs: puffs, seconds: time - litTime, blown: blown)
        phase = .ending
        clock = 0
        hasMoved = !isAtTown
        press = nil
        inhaled = 0
        isDrawing = false
        mouthful = nil
        phantom = 0
        borrowed = nil
        tapped = nil
        events.append(.stub)
        if place == .rain {
            glass.sweep()
        }
    }

    /// 火收掉，盖子跟着合上。
    private mutating func putOut() {
        if flameTo > 0, lidTo <= 0 {
            events.append(.flameOut)
        }
        flameTo = 0
        relightAt = nil
        isRestriking = false
        if lidTo > 0, lidShutAt == nil {
            lidShutAt = time + 0.09
        }
    }

    private mutating func shutLid() {
        lidShutAt = nil
        guard lidTo > 0 else { return }
        lidTo = 0
        events.append(.lidClose)
    }

    // MARK: - 弹灰

    /// 弹一下：烟灰长了就掉下来，碎成一片。itself 是攒得太长、手机歪了、颠了一下，自己掉的。
    mutating func flick(byItself itself: Bool = false) {
        guard phase == .smoking else { return }
        if !itself {
            jerk = 1
        }
        events.append(itself ? .ashFall : .ash)
        guard ash >= 0.55 else { return }
        let wide: Double = kit.cigarette.radius / 0.4, now = hold()
        let e = K.screen(K.add(now.tip, now.axis, ash * 0.6))
        let big: Double = K.clamp(ash / 1.2, 0.5, 1.4)
        let hangs = isDue(.hangingAsh)
        for i in 0..<Int(44 * big) {
            let isChunk = i < 5
            let isHot = !isChunk && dice() < 0.16
            let x: Double = e.x + (dice() - 0.5) * 38 * wide, y: Double = e.y + (dice() - 0.5) * 26
            let vx: Double = (dice() - 0.5) * (isChunk ? 40 : 110), vy: Double = -30 + dice() * 80
            let g: Double = isChunk ? 780 : 420 + dice() * 300
            let life: Double = 0.9 + dice() * 0.7
            let r: Double = isHot ? 0.9 : isChunk ? (5 + dice() * 5 * big) * wide : 0.8 + dice() * 2.6
            var bit = Bit(x: x, y: y, vx: vx, vy: vy, g: g, life: life, isHot: isHot, r: r)
            if hangs, isChunk {
                // 掉了一小截就停在半空，过一会儿才碎开
                bit.hang = 1.3
                bit.life += 1.6
                bit.vy = 60
            }
            bits.append(bit)
        }
        if hangs {
            reveal(.hangingAsh)
        }
        ash = 0.30
    }

    /// 使劲吹：烟灰等不到弹就散了，碎成一片，顺着气往上飞出去。
    private mutating func blowAshOff() {
        guard phase == .smoking, ash >= Self.looseAsh else { return }
        let now = hold(), wide: Double = kit.cigarette.radius / 0.4
        let e = K.screen(K.add(now.tip, now.axis, ash * 0.6))
        for _ in 0..<Int(30 + 24 * min(ash, 1.6)) {
            let x: Double = e.x + (dice() - 0.5) * 40 * wide, y: Double = e.y + (dice() - 0.5) * 30
            let vx: Double = (dice() - 0.5) * 340, vy: Double = -180 - dice() * 420
            let life: Double = 0.8 + dice() * 0.8, isHot = dice() < 0.2
            bits.append(Bit(x: x, y: y, vx: vx, vy: vy, g: 300, life: life, isHot: isHot,
                            r: isHot ? 0.9 : 0.8 + dice() * 2.8))
        }
        ash = 0.24
        jerk = 0.5
        events.append(.ashBlown)
    }

    /// 打火的时候蹦出来的火星。
    private mutating func throwSparks(_ n: Int, spread: Double, from: Double, power: Double) {
        let grip = self.grip(), q = K.screen(K.add(grip.wick, grip.y, 0.05)), isMatch = kit.lighter.kind == .match
        for _ in 0..<n {
            let a: Double = from + dice() * spread, v: Double = power * (0.3 + dice())
            let x: Double = q.x + (isMatch ? 0 : 26) + dice() * 8
            let vx: Double = cos(a) * v - (isMatch ? -60 : 130), vy: Double = sin(a) * v
            let life: Double = 0.10 + dice() * 0.26, r: Double = 0.7 + dice() * 0.8
            bits.append(Bit(x: x, y: q.y - 6, vx: vx, vy: vy, g: 700, life: life, isHot: true, r: r, isStreak: true))
        }
    }

    // MARK: - 每一帧

    /// 这一帧往前走了几秒（显卡上那几张一直留着的图照它走）。
    private(set) var frameSeconds = 0.0

    /// 过了 seconds 秒：拆成几小步走。
    mutating func advance(_ seconds: Double) {
        glass.beginFrame()
        var left = min(seconds, 0.1)
        frameSeconds = left
        while left > 1e-5 {
            let dt = min(left, 1.0 / 60)
            step(dt)
            left -= dt
        }
        if isGlassWet {
            glass.step(frameSeconds, busy: place == .rain ? 34 : 15, width: width)
            if glass.hasSetOff {
                events.append(.wiper)
            }
        }
    }

    private mutating func step(_ dt: Double) {
        time += dt
        clock += dt
        press?.held += dt
        travel(dt)
        settle(dt)
        letGo()
        showOff(dt)
        if phase == .waiting, isPressed, (press?.held ?? 0) > 0.12, lifted < 0.05, raised.y <= 0 {
            phase = .lighting
            clock = 0
            reach = 0
            catching = 0
            flameAge = 0
        }
        if phase == .lighting {
            strike(dt)
        }
        workLighter(dt)
        smoke(dt)
        turnEyes(dt)
        lookOut(dt)
        feelAir(dt)
        oddities(dt)
        breatheOut(dt)
        stirAir(dt)
        moveBits(dt)
    }

    private mutating func travel(_ dt: Double) {
        speed = place == .plane ? 240 : 82 * (1 - 0.8 * K.ss(0.94, 1, scenery.progress))
        distance += speed * dt
    }

    private mutating func settle(_ dt: Double) {
        look.x = K.go(look.x, lookTo.x, 3, dt)
        look.y = K.go(look.y, lookTo.y, 3, dt)
        if phase != .closed {
            show = min(1, show + dt / 1.6)
            light = K.go(light, 1, 1.5, dt)
        }
        jerk = K.go(jerk, 0, 11, dt)
        jolt = K.go(jolt, 0, 2.6, dt)
        damp = K.go(damp, 0, 1.7, dt)
        mint = K.go(mint, isCapsulePopped ? 1 : 0, 1.7, dt)
        let goal: Double = isCalm ? 0 : K.clamp(tiltTarget, -Self.steepest, Self.steepest)
        tilt = K.go(tilt, goal, 10, dt)
        if abs(tilt - goal) < 0.0005 {
            tilt = goal
        }
    }

    /// 自己来的那一下，到时候松开。
    private mutating func letGo() {
        guard let now = press, case .itself(let until) = now.source else { return }
        if let until {
            if time >= until {
                release(now)
            }
        } else if phase == .lighting, isLit, reach > litReach + 1.0 {
            release(now)
        }
    }

    // MARK: 举起来看

    /// 举起来看：nil 是放下。没点着的时候才行。
    mutating func raise(_ new: Stand?) {
        guard new != stand, phase == .waiting || phase == .closed else { return }
        if let new {
            if raised == .zero {
                turn = .zero
                spin = 0
            }
            if let now = press, now.isFinger {
                press = nil
            }
            room = new.room
        } else {
            clock = 0
        }
        grab = nil
        stand = new
    }

    /// 手指拨着它转。
    private mutating func twist(by d: V2) {
        turn.x += d.x * 0.011
        turn.y = K.clamp(turn.y + d.y * 0.006, -0.55, 0.55)
        spin = K.clamp(d.x * 0.011 * 60, -9, 9)
    }

    /// 换了一类打火机：手上这个收下去，新的那个从底下拿上来，从头打。
    private mutating func swapLighter() {
        reach = 0
        flame = 0
        flameTo = 0
        flameAge = 0
        lid = 0
        lidSpeed = 0
        lidTo = 0
        lidShutAt = nil
        raised.y *= 0.4
    }

    private mutating func showOff(_ dt: Double) {
        let now = phase == .waiting ? stand : nil
        func climb(_ x: Double, _ isUp: Bool) -> Double {
            K.clamp(x + (isUp ? dt / 0.55 : -dt / 0.4))
        }
        raised = V2(climb(raised.x, now?.item == .cigarette), climb(raised.y, now?.item == .lighter))
        guard raised != .zero || now != nil else {
            lowered = 0
            embers = 0
            return
        }
        let burns = now?.isBurning ?? false
        lowered = K.go(lowered, burns ? 1 : 0, 6, dt)
        embers = K.go(embers, burns && now?.item == .cigarette ? 1 : 0, burns ? 2.4 : 6, dt)
        // 松了手还顺着转一会儿，停下来以后自己慢慢地转
        grab?.held += dt
        if grab == nil {
            turn.x += spin * dt
            spin = K.go(spin, isCalm ? 0 : 0.16, 1.6, dt)
            turn.y = K.go(turn.y, 0, 0.6, dt)
        } else {
            spin = K.go(spin, 0, 8, dt)
        }
        if burns, now?.item == .lighter {
            if raised.y > 0.55 {
                work(dt, holdsBack: false)
            }
        } else if phase == .waiting, visit == nil, flameTo > 0 || lidTo > 0 || reach > 0 {
            putOut()
            reach = 0
        }
    }

    // MARK: 打火

    /// 按住以后，照这一类打火机的动作一步一步来：开盖、搓、着了、把烟头烤红。
    private mutating func strike(_ dt: Double) {
        guard !isRestriking else { return }
        let holdsBack = holdsBackFlame
        work(dt, holdsBack: holdsBack)
        if let due = lateAt, time >= due {
            lateAt = nil
            if flameTo == 0 {
                ignite()
                reveal(.lateFlame)
            }
        }
        if let again = relightAt, time >= again {
            // 刚才被吹灭了，还按着：再打一下
            relightAt = nil
            events.append(.wheel)
            throwSparks(16, spread: 1.5, from: -1.9, power: 380)
            ignite()
        }
        if flame > 0.7, kit.lighter.kind != .match || reach > 1.1 {
            catching += dt / (1.05 * kit.cigarette.light)
        }
        if catching >= 1, !isLit {
            isLit = true
            heat = 0.8
            ash = 0.24
            litReach = reach
            litTime = time
            events.append(.cigLit)
        }
        if isLit, strangeAt == nil {
            if reach > litReach + 1.1, flameTo > 0 {
                flameTo = 0
                if lidTo <= 0 {
                    events.append(.flameOut)
                }
            }
            if reach > litReach + 1.4 {
                shutLid()
            }
        }
    }

    /// 打火机往下走 dt 秒：到了时候就开盖、搓、按、划，最后着了。holdsBack 是火迟迟不来的那一次。
    private mutating func work(_ dt: Double, holdsBack: Bool) {
        let kind = kit.lighter.kind, moves = kind.moves, a = reach
        reach += dt
        let b = reach
        func pass(_ x: Double?) -> Bool {
            guard let x else { return false }
            return a < x && b >= x
        }
        if pass(moves.open) {
            lidTo = 1
            events.append(.lidOpen)
        }
        // 迟到的火：头两下只蹦火星；还按着的话再搓两下，第四下照常着。手已经拿开了就不再搓
        var strikes = moves.strikes
        if holdsBack {
            strikes = lateAt == nil ? strikes + [Self.thirdStrike, Self.fourthStrike] : []
        }
        for x in strikes where pass(x) {
            wheel += 1.3
            events.append(.wheel)
            throwSparks(kind == .plastic ? 18 : 26, spread: 1.5, from: -1.9, power: 420)
        }
        if pass(moves.press) {
            events.append(.wheel)
        }
        if let from = moves.scrape {
            if pass(from) {
                events.append(.wheel)
            }
            if b > from, b < moves.on, dice() < dt * 60 {
                throwSparks(3, spread: 1.6, from: -2.4, power: 260)
            }
        }
        if holdsBack {
            if lateAt == nil, pass(Self.fourthStrike) {
                ignite()
            }
        } else if pass(moves.on) {
            ignite()
        }
    }

    private mutating func ignite() {
        flameTo = 1
        flare = 1
        flameAge = 0
        blownFor = 0
        events.append(.ignite)
        if kit.lighter.kind == .match {
            throwSparks(22, spread: 3, from: -3.1, power: 300)
        }
    }

    private mutating func workLighter(_ dt: Double) {
        let kind = kit.lighter.kind, build = kind.build
        if let shut = lidShutAt, time >= shut {
            shutLid()
        }
        var isUp = phase == .lighting && !isRestriking && !(isLit && reach > litReach + 1.6 && strangeAt == nil)
        if isRestriking, lifted <= 0 || phase != .lighting {
            isRestriking = false
            reach = 0
            flameAge = 0
        }
        if var t = visit {
            // 自己冒上来的：盖子开一下，又合上，沉下去
            let before = t
            t += dt
            if before < 0.75, t >= 0.75, kind.hasLid {
                lidTo = 1
                events.append(.lidOpen)
            }
            if before < 1.35, t >= 1.35 {
                shutLid()
            }
            isUp = t < 1.75
            visit = t > 2.4 ? nil : t
        }
        lifted = K.clamp(lifted + (isUp ? dt / 0.5 : -dt / 0.55))
        flare = K.go(flare, 0, 5, dt)
        if flame > 0.1 {
            flameAge += dt
            if stand != nil {
                // 举着给人看的火柴不往下烧
                flameAge = min(flameAge, 2)
            }
        }
        let isShaking = kind == .match && flameTo == 0 && lifted > 0 && reach > 1 && visit == nil
        wag = isShaking ? sin(time * 38) * K.ss(0, 0.3, lifted) : 0
        lidSpeed += ((lidTo * build.lid - lid) * 420 - lidSpeed * 26) * dt
        lid += lidSpeed * dt
        if lid < 0 {
            lid = 0
            lidSpeed *= -0.25
        }
        // 塑料壳里的液体：找平，上来下去的时候晃
        let level: Double = tan(K.clamp((raised.y > 0 ? 0 : build.roll) + tilt, -0.9, 0.9))
        let push: Double = (lifted > 0.02 && lifted < 0.98 ? (isUp ? 9 : -9) : 0) - spin * 6
        sloshSpeed += ((level - slosh) * 60 - sloshSpeed * 2.4 + push) * dt
        slosh += sloshSpeed * dt
        blowAtFlame(dt)
        flame = K.go(flame, flameTo, flameTo > 0 ? (build.fire == .soft ? 9 : 22) : 16, dt)
        flameClock += dt * (1 - strange)
        // 被吸进去的火苗、被风吹歪的火苗
        let lean: Double = phase == .lighting ? 0.10 + 0.16 * K.ss(0.3, 0.8, catching) : 0
        let wind: Double = K.clamp(draft.x * 0.0024, -0.22, 0.22)
        bend = K.go(bend, lean + wind, 5, dt)
    }

    /// 对着火吹气：软的火苗一吹就灭（防风的、电弧的吹不灭）；还按着的话过一会儿自己再打一下。
    private mutating func blowAtFlame(_ dt: Double) {
        guard phase == .lighting, flameTo > 0, !isLit, kit.lighter.kind.build.fire == .soft, blow > 0.6 else {
            blownFor = 0
            return
        }
        blownFor += dt
        guard blownFor > 0.18 else { return }
        blownFor = 0
        flameTo = 0
        events.append(.flameOut)
        if kit.lighter.kind == .match {
            // 火柴灭了只能重新划一根
            isRestriking = true
        } else {
            relightAt = time + 0.7
        }
    }

    // MARK: 吸

    private mutating func smoke(_ dt: Double) {
        var isSucking = false, isLifting = false
        if let press, !press.isStirring, !press.isLettingOut {
            isSucking = (phase == .smoking && press.held > 0.16) || (phase == .lighting && catching > 0.35)
            isLifting = phase == .smoking && press.held > 0.12
        }
        let isBreathing = exhale.map { $0.t < 0.15 } ?? false
        let toLips: Double = phase == .waiting || phase == .lighting || phase == .closed || isLifting
            || (phase == .smoking && isBreathing) ? 1 : 0
        poseSpeed += ((toLips - pose) * 95 - poseSpeed * 17) * dt
        pose = K.clamp(pose + poseSpeed * dt, -0.05, 1.05)
        let isIn = (isSucking && pose > 0.7 && inhaled < 3.6) || phantom > 0
        draw = K.go(draw, isIn ? 1 : 0, isSucking || phantom > 0 ? 3.4 : 7, dt)
        if isSucking, draw > 0.1 {
            if !isDrawing {
                isDrawing = true
                phantom = 0
                events.append(.inhale)
            }
            inhaled += dt
            if inhaled >= 3.6, !isFull {
                isFull = true
                events.append(.full)
            }
        }
        if phase == .smoking, inhaled > 3.7, let now = press {
            // 吸满了，自己松口
            release(now)
        }
        guard isLit else { return }
        burn(dt)
    }

    private mutating func burn(_ dt: Double) {
        let isOver = phase == .ending
        if !isOver {
            let eat: Double = (0.010 + 0.185 * draw) * kit.cigarette.burn * dt
            burnt += eat
            ash += eat * 0.92
        }
        var to: Double = isOver ? 0 : 0.40 + 0.05 * sin(time * 1.3) + 0.03 * sin(time * 3.7) + draw * 0.75
        // 风一来烟头自己就亮一下；对着它吹，亮得更厉害；挨了一片雪，暗下去
        to *= (1 + 0.4 * draft.strength * (1 - draw)) * (1 + 0.9 * blast) * (1 - 0.8 * damp)
        heat = K.go(heat, to, isOver ? 5 : draw > 0.3 || blast > 0.1 || damp > 0.2 ? 5 : 1.7, dt)
        if phase == .smoking, ash > 2.1 * ashHold, draw < 0.1 {
            flick(byItself: true)
        }
        if phase == .smoking, burnt > kit.cigarette.length * 0.5, press == nil, !isExhaling, mouthful == nil {
            finish()
        }
        // 吸着的时候，火头上偶尔蹦一粒火星
        if draw > 0.5, dice() < dt * 1.6 {
            let e = K.screen(hold().tip)
            let vx: Double = (dice() - 0.5) * 60, vy: Double = -40 - dice() * 90, life: Double = 0.5 + dice() * 0.7
            bits.append(Bit(x: e.x + (dice() - 0.5) * 30, y: e.y - 6, vx: vx, vy: vy, g: -30, life: life, isHot: true,
                            r: 0.8))
        }
    }

    /// 烟灰能攒到平常的几成才自己掉。手机歪到烟头朝下，烟灰挂不住，攒一小截就掉。
    private var ashHold: Double {
        1 - 0.65 * K.ss(0.5, 1.2, abs(tilt))
    }

    // MARK: 眼睛

    /// 眼睛看哪：打火、吸的时候看火头，窗外虚成一片光斑；没点着、抽完了看窗外；窗外有事的时候也看过去。
    private mutating func turnEyes(_ dt: Double) {
        var to = 0.0, pace = 3.2
        switch phase {
        case .closed:
            to = 1
        case .waiting:
            pace = visit == nil && stand == nil ? 1.7 : 3.2
            to = stand != nil ? 1 : visit == nil ? 0 : 0.7
        case .lighting:
            to = 1
        case .smoking:
            if isPressed {
                to = 1
            } else if happening != nil, !isExhaling {
                to = 0.14
                pace = 1.8
            } else {
                to = 0.86
            }
        case .ending:
            pace = clock > 0.9 ? 1.25 : 0.2
        }
        focus = K.go(focus, to, pace, dt)
        if phase == .ending {
            lookAtWindow(dt)
        } else {
            zoom.z = K.go(zoom.z, 1, 1.5, dt)
            pan = K.go(pan, 0, 1.5, dt)
            rise = K.go(rise, 0, 1.5, dt)
            fresh = K.go(fresh, 0, 1.4, dt)
        }
    }

    /// 这会儿看得见那座城。
    private var isAtTown: Bool {
        place == .rooftop || place == .rain
    }

    /// 不是在那座城抽的，抽完要先换过去：结束的那一下记住。
    private(set) var hasMoved = false

    /// 新亮的是哪一扇。
    var freshWindow: Int {
        windowsBefore % MyWindows.count
    }

    /// 抽完了：烟收下去，镜头推到城里，一扇窗亮起来。在别处抽的，淡黑一下，换到那座城。
    private mutating func lookAtWindow(_ dt: Double) {
        let calm: Double = isCalm ? 0.25 : 1, late: Double = hasMoved ? 1.1 : 0
        gone = K.ss(0.1, 0.8, clock)
        if hasMoved {
            cut = K.ss(0.9, 1.5, clock) * K.ss(2.5, 1.7, clock)
            if clock > 1.6 {
                if !isAtTown {
                    place = .rooftop
                    happening = nil
                    glass.clear()
                }
                focus = max(focus, 0.35 * K.ss(2.6, 1.6, clock))
            }
        }
        if clock > 2.4 + late, !isWindowLit {
            isWindowLit = true
            events.append(.window)
        }
        let k: Double = K.ss(1.2 + late, 6.5 + late, clock), m = MyWindows.all[freshWindow]
        // 卡片出来以后，窗停在画面上三分之一那儿；靠下的窗要多推近一点，不然底下露出画到头的那一边
        let card: Double = K.ss(5.9 + late, 8.6 + late, clock), close: Double = 1 + 0.42 * k * calm
        zoom = V3(m.x, m.y, K.mix(close, max(close, (K.height - Self.windowAt) / (870 - m.y)), card))
        pan = 0.62 * k * calm
        rise = (Self.windowAt - m.y - (430 - m.y) * pan) * card
        fresh = K.go(fresh, isWindowLit ? 1 : 0, 1.4, dt)
    }

    /// 卡片出来以后，新亮的那扇窗停在画面上多高的地方。
    static let windowAt = 292.0

    /// 抽完以后，那一行「这一阵，过去了」什么时候出来；底下的卡片什么时候出来。
    var isLastLineDue: Bool {
        phase == .ending && clock > (hasMoved ? 5.2 : 4.4)
    }

    var isCardDue: Bool {
        phase == .ending && clock > (hasMoved ? 7.6 : 6.8)
    }

    // MARK: 窗外

    private mutating func lookOut(_ dt: Double) {
        guard phase == .smoking, let (slot, progress) = plan.active(at: smokingSeconds) else {
            happening = nil
            return
        }
        var now = Outside.Happening(kind: slot.sighting, time: progress * slot.sighting.duration, seed: slot.seed)
        if let tapped, tapped.sighting == now.kind {
            now.tapped = time - tapped.at
            now.spot = tapped.spot
        }
        happening = now
    }

    /// 单独看窗外的一件小事（预览截图用）：停在第几秒、点中以后几秒。
    mutating func preview(_ kind: Sighting, at seconds: Double, seed: Double, tapped: Double? = nil) {
        plan = SightingPlan(slots: [SightingPlan.Slot(sighting: kind, start: smokingSeconds - seconds, seed: seed)])
        if let tapped {
            self.tapped = (kind, time - tapped, V2(0, 300))
        }
    }

    /// 隧道里的灯灭了几成。
    var blackout: Double {
        guard let now = happening, now.kind == .tunnel, lightsCanFail else { return 0 }
        return now.blackout
    }

    // MARK: 风

    /// 车厢被推了一把（对面来车的气浪、进隧道的那一下，见 Sighting.shove）。
    mutating func nudge(_ strength: Double) {
        guard strength > 0 else { return }
        shove = strength
        shoveAge = 0
    }

    private mutating func feelAir(_ dt: Double) {
        if breeze.place != place {
            breeze = Breeze(place: place, random: &weather)
        }
        // 外面在下雨：窗关着，只有一点点
        let isShut = place == .rooftop && scenery.isRaining && !scenery.isChristmas
        settled = settled.eased(to: breeze.draft(at: time).scaled(by: isShut ? 0.2 : 1), by: 1 - exp(-dt / 0.35))
        draft = settled
        if shove > 0 {
            shoveAge += dt
            draft.x += shove * exp(-shoveAge / 0.6) * cos(shoveAge * 4.6)
            if shoveAge > 3.5 {
                shove = 0
            }
        }
        guard phase == .smoking else { return }
        if breeze.bumps(from: time - dt, to: time) {
            jolt = 1
            events.append(.bump)
            if ash > 1.0 {
                flick(byItself: true)
            }
        }
        catchFlake()
    }

    /// 圣诞那几天窗外飘着雪：隔半分钟上下有一片正好落在烟头上，「嗞」一声暗一下，又自己亮回来。
    private mutating func catchFlake() {
        guard scenery.isChristmas, place == .rooftop || place == .sea else { return }
        let now = smokingSeconds
        guard let due = flakeAt else {
            flakeAt = now + weather.range(10, 22)
            return
        }
        guard now >= due, draw < 0.1 else { return }
        flakeAt = now + weather.range(24, 44)
        damp = 1
        events.append(.hiss)
    }

    // MARK: 吐

    /// 吐气：松手就吐的（exhale），或者含着、对着手机吹出来的（mouthful）。
    private mutating func breatheOut(_ dt: Double) {
        puff = 0
        still += dt
        blast = 0
        var strength: Double = isDeafToBlow ? 0 : K.clamp(blow)
        if var out = exhale {
            strength = 0
            out.t += dt
            if out.t > 0 {
                if !out.isAnnounced {
                    out.isAnnounced = true
                    exhale = out
                    events.append(.exhale)
                }
                let k: Double = K.ss(0, 0.34, out.t) * K.ss(out.seconds, out.seconds * 0.45, out.t)
                puff = k * out.much
                plume = Plume(push: out.push)
                blast = out.push * k
                blowSmoke(k: k, much: out.much, share: out.t / out.seconds, age: out.t, dt: dt)
                if out.push > Self.hardest, out.t > Self.ashHolds, out.t - dt <= Self.ashHolds {
                    blowAshOff()
                }
            }
            if out.t > out.seconds {
                exhale = nil
                exhaledAt = time
            } else {
                exhale = out
            }
        } else if var breath = mouthful {
            breath.age += dt
            breath.strength = K.go(breath.strength, strength, strength > breath.strength ? 14 : 7, dt)
            if strength > 0.02 {
                if !breath.hasStarted {
                    breath.hasStarted = true
                    blown += 1
                    events.append(.blow)
                }
                breath.idle = 0
            } else {
                breath.idle += dt
            }
            if breath.hasStarted, breath.strength > 0.02 {
                plume = Plume(blown: breath.strength)
                breath.done += dt / breath.seconds * plume.pace
                let k: Double = K.ss(0, 0.16, breath.strength) * K.ss(1.02, 0.7, breath.done)
                puff = k * breath.much
                blowSmoke(k: k, much: breath.much, share: K.clamp(breath.done), age: 0.4, dt: dt)
            }
            if breath.done >= 1 {
                mouthful = nil
                exhaledAt = time
            } else if breath.hasStarted ? breath.idle > Self.blowPatience : breath.age > Self.forgotten {
                // 吹到一半停了：剩下的自己吐完。一下都没吹过的不算，接着含着；含了大半分钟还没吹，是人走开了，
                // 也自己吐掉，不然这一根永远抽不完，屏幕也一直亮着
                mouthful = breath
                letOut()
            } else {
                mouthful = breath
            }
        } else if strength > 0.02 {
            // 没含着烟：吹气只是一阵风，把飘着的烟吹开
            air.drive(0, K.height + 2, 80, 0, -(300 + 700 * strength), share: 0.35 * strength)
        }
        if strength > 0.02 {
            blast = max(blast, strength)
        }
        hardFor = strength > Self.hardest ? hardFor + dt : 0
        if hardFor >= Self.ashHolds {
            hardFor = 0
            blowAshOff()
        }
        if puff > 0.02 {
            still = 0
        }
        thin = K.go(thin, puff > 0.02 ? plume.hardness : 0, puff > 0.02 ? 6 : 0.7, dt)
    }

    /// 嘴里出来的气：从屏幕底边往上冲，后面的把前面的顶开，边上带起一股一股的乱风。
    /// k 是这一刻有多大劲，much 是这一口有多浓，share 是吐到哪了，age 是吐了几秒。
    private mutating func blowSmoke(k: Double, much: Double, share: Double, age: Double, dt: Double) {
        let h = K.height, t = time, wide: Double = K.clamp(0.4 + 0.6 * plume.spread, 0.6, 1.5)
        let climb: Double = 330 * K.ss(0, 0.5, age) * much * plume.power
        let top: Double = max(60, h - 60 - climb)
        let side: Double = sin(t * 5.1) * 90 + sin(t * 13.7) * 60
        air.drive(sin(t * 2.3) * 14, h + 2, 78 * wide, side * wide, -(330 + 470 * much) * k * plume.power,
                  share: 0.5 * k)
        air.swell(sin(t * 1.7) * 30, K.mix(h - 40, top, 0.55), 120, 5.0 * k * (1 - 0.4 * share) * wide)
        air.swell(sin(t * 2.9) * 60, top, 104, 4.0 * k * (1 - 0.5 * share) * wide)
        if dice() < dt * 34 {
            let d: Double = 30 + dice() * (h - top + 60), a: Double = (dice() - 0.5) * 1.2 * wide, m: Double = 2600 * k
            let r: Double = 30 + dice() * 40, fx: Double = (dice() - 0.5) * 2 * m, fy: Double = (dice() - 0.5) * 1.5 * m
            kicks.append(Kick(x: sin(a) * d, y: h - cos(a) * d, r: r, fx: fx, fy: fy, life: 0.10 + dice() * 0.16))
        }
    }

    // MARK: 气流

    /// 气流：嘴里吹出来的、烟头烤热的、手指搅的、窗缝里进来的，都加进去，烟跟着走一步。
    private mutating func stirAir(_ dt: Double) {
        let q = hold(), e = K.screen(K.add(q.tip, q.axis, min(ash, 0.3) * 0.5)), t = time
        for i in kicks.indices {
            kicks[i].t += dt
            let c = kicks[i]
            air.push(c.x, c.y, c.r, c.fx * dt, c.fy * dt)
        }
        kicks.removeAll { $0.t >= $0.life }
        let up = V2(-sin(tilt), -cos(tilt))
        if isLit, phase != .ending {
            air.push(e.x, e.y - 14, 20, up.x * 340 * dt, up.y * 340 * dt)
        }
        if flame > 0.1, kit.lighter.kind.build.fire != .arc {
            let l = K.screen(grip().wick)
            air.push(l.x, l.y - 90, 46, up.x * 420 * dt * flame, up.y * 420 * dt * flame)
        }
        if draw > 0.2, phantom <= 0 {
            air.push(e.x, e.y - 20, 46, 0, 240 * dt * draw)
        }
        for stroke in strokes {
            if draw < 0.1 {
                air.push(stroke.at.x, stroke.at.y, 34, stroke.by.x * 9, stroke.by.y * 9)
            }
            if place == .rain {
                glass.rub(from: stroke.at - stroke.by, to: stroke.at)
            }
        }
        strokes.removeAll()
        if var now = press, now.isFinger {
            if let last = now.swept {
                now.lift = K.go(now.lift, (last.y - now.point.y) / dt, 20, dt)
            }
            now.swept = now.point
            press = now
        }
        air.push(sin(t * 0.21) * 120, 260 + sin(t * 0.17) * 180, 190, sin(t * 0.29 + 1) * 13 * dt, 0)
        if recall > 0 {
            // 往回收的那一口：空气也朝嘴边走
            air.drive(0, K.height - 40, 240, 0, 460, share: 0.2)
        }
        air.step(dt)
        var breath = MouthSmoke.Breath(dense: puff * kit.cigarette.puff * plume.dense, wide: plume.spread, life: plume.life)
        let much: Double = exhale?.much ?? mouthful?.much ?? 0.6
        breath.hard = ((330 + 520 * much) * plume.power - 330) / 520
        if visitor > 0 {
            breath = MouthSmoke.Breath(dense: 0.75 * K.ss(0, 0.3, visitor), hard: 0.15, wide: 1.25, isFromAcross: true)
        }
        mouth.step(dt, breath: breath, back: recall > 0 ? 1 : 0, lean: up, drift: V2(draft.x * 0.8, draft.y * 0.6),
                   stir: draft.stir, air: air)
        let glow: Double = isLit ? K.clamp(heat / 0.4) : embers
        // 举着的放下去：一松手就不冒了，不然烟跟着往下拖出一个弯钩
        let isShown: Bool = embers > 0.3 && (stand?.isBurning ?? false)
        wisp.step(dt, at: V2(e.x, e.y - 12), on: (isLit && phase != .ending) || isShown,
                  strength: glow * (1 - 0.55 * draw) * kit.cigarette.wisp, lean: up,
                  thick: (kit.cigarette.radius / 0.4).squareRoot(), rise: draft.rise,
                  drift: V2(draft.x * 1.2, draft.y), air: air)
    }

    private mutating func moveBits(_ dt: Double) {
        let down = V2(sin(tilt), cos(tilt))
        var dust: [Bit] = []
        for i in bits.indices {
            var p = bits[i]
            p.t += dt
            if p.hang > 0, p.t > 0.24 {
                // 停在半空，轻轻地晃；时候到了碎开
                p.hang -= dt
                p.vx = 6 * sin(time * 5 + p.life * 9)
                p.vy = 4 * cos(time * 4 + p.life * 7)
                if p.hang <= 0 {
                    p.t = p.life + 1
                    for _ in 0..<9 {
                        let vx: Double = (dice() - 0.5) * 90, vy: Double = (dice() - 0.5) * 60
                        dust.append(Bit(x: p.x + (dice() - 0.5) * p.r, y: p.y + (dice() - 0.5) * p.r, vx: vx, vy: vy,
                                        g: 420 + dice() * 300, life: 0.8 + dice() * 0.7, r: 0.8 + dice() * 2.2))
                    }
                }
            } else {
                p.vx += p.g * down.x * dt
                p.vy += p.g * down.y * dt
                if p.g < 0 {
                    p.vx += sin(time * 9 + p.life * 40) * 160 * dt + draft.x * dt
                }
            }
            p.x += p.vx * dt
            p.y += p.vy * dt
            bits[i] = p
        }
        bits.removeAll { $0.t >= $0.life }
        bits += dust
    }

    // MARK: - 不对劲

    /// 迟到的火隔多久才着；一直按着不放的话，第三下、第四下是什么时候搓。
    static let lateBy = 0.6
    private static let thirdStrike = 1.75
    private static let fourthStrike = 2.35

    /// 安排的是这一样、到时候了、还没出来。
    private func isDue(_ kind: Oddity) -> Bool {
        guard let cue = oddityCue, cue.kind == kind, oddity == nil, phase == .smoking else { return false }
        return smokingSeconds >= cue.after
    }

    private mutating func reveal(_ kind: Oddity) {
        oddity = kind
        oddityPuff = puffs + (isDrawing ? 1 : 0)
        events.append(.oddity)
    }

    /// 这一把该不该只蹦火星、把火留到后头自己着（搓火轮的翻盖才有）。
    private var holdsBackFlame: Bool {
        oddityCue?.kind == .lateFlame && oddity == nil && kit.lighter.kind == .flip && !isLit && flameTo == 0
            && reach < Self.fourthStrike
    }

    /// 借哪一扇窗：从这一根抽完会亮的那一扇起往后找，头一扇没被烟挡住的。
    private func clearWindow(from first: Int) -> Int {
        let last = min(MyWindows.count, first + 40)
        guard first < last else { return max(0, min(first, MyWindows.count - 1)) }
        for i in first..<last {
            let m = MyWindows.all[i]
            if abs(m.x - 20) > 62, abs(m.x) < width / 2 - 14, m.y < 560 {
                return i
            }
        }
        return first
    }

    /// 每一步：安排的那一样到了时候，等到合适的那一下就让它出来；已经出来的接着演完。
    /// （不肯掉的灰在 flick 里，迟到的火在 strike、release 里。）
    private mutating func oddities(_ dt: Double) {
        guard oddityCue != nil || oddity != nil else { return }
        let isQuiet = press == nil && !isExhaling && mouthful == nil
        let since: Double = time - exhaledAt
        // 倒着收回去的那口烟：吐完以后隔半秒多，散开的烟被收回嘴边
        if isDue(.returningSmoke), isQuiet, mouth.puffCount >= 8, since > 0.55, since < 1.8 {
            recall = 1.8
            reveal(.returningSmoke)
        }
        recall = max(0, recall - dt)
        // 自己动的打火机：没人碰，它自己从底下冒上来，盖子开一下又合上，沉下去
        if isDue(.restlessLighter), isQuiet, visit == nil, lifted <= 0, since > 1 {
            visit = 0
            reveal(.restlessLighter)
        }
        // 对面来的一口烟：自己这边安静了两秒多，从屏幕顶上往下来一口
        if isDue(.otherBreath), isQuiet, since > 2.2 {
            visitor = 1.1
            reveal(.otherBreath)
        }
        visitor = max(0, visitor - dt)
        // 借来的那扇窗：到时候以后的头一口起，跟三口，吸的时候亮、松口暗
        if isDue(.borrowedWindow), isDrawing, isAtTown {
            borrowedBreaths = 3
            borrowed = (clearWindow(from: oddityCue?.window ?? 0), 0)
            reveal(.borrowedWindow)
        }
        if var window = borrowed {
            let isOn = borrowedBreaths > 0 && draw > 0.3
            window.glow = K.go(window.glow, isOn ? 1 : 0, isOn ? 4.5 : 2, dt)
            borrowed = !isOn && borrowedBreaths == 0 && window.glow < 0.01 ? nil : window
        }
        // 没人吸的那一口：安静了三秒多，烟头自己亮起来，烧下去一小截
        if isDue(.phantomPuff), isQuiet, since > 3 {
            phantom = 1.9
            reveal(.phantomPuff)
        }
        phantom = max(0, phantom - dt)
        // 变了颜色的火：打着以后先照平常烧一小会儿，再变过去、一动不动地停两秒，又变回来
        if oddityCue?.kind == .strangeFlame, oddity == nil, phase == .lighting, flame > 0.7, flameAge > 0.45 {
            strangeAt = time
            reveal(.strangeFlame)
        }
        if let from = strangeAt {
            let age: Double = time - from
            strange = K.ss(0, 0.35, age) * (1 - K.ss(2.5, 3.1, age))
            if age > 3.1 || flameTo == 0 {
                strangeAt = nil
                strange = 0
            }
        }
    }
}

extension Outside.Happening {
    /// 隧道里车厢的灯灭了几成，0...1：有一半的隧道，走到一小半的时候灯闪两下就灭了，过四秒又闪着亮回来。
    /// 灭着的时候唯一的光就是烟头那点火星。
    var blackout: Double {
        guard kind == .tunnel, K.hash(seed * 1.7 + 9 * 13.3) < 0.5 else { return 0 }
        switch time / duration {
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
}

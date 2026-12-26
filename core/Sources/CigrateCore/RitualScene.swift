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
/// 用身体来抽也是这边先做的：烟能被手指和吹气搅动（wind）、对着手机吹气把烟吐出来（blow、held）、
/// 手机贴近嘴边就是吸（lips）、甩一下手机弹烟灰（flick）。这些都关着的时候，跟原型一模一样。
/// 别的几类打火机（塑料的、防风的、电弧的、火柴，见 LighterSpec）也是这边先做的；用翻盖的时候跟原型一样。
/// 每个地方自己的风（draft，见 Breeze）、天台上打在烟头上的雨滴、飞机上颠的那一下也是；暗处什么都没有，跟原型一样。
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
        /// wheel 是打了一下火：搓火轮、按按钮、划火柴（原型里只有搓火轮）。
        case lidOpen, lidClose, wheel, ignite
        case cigLit, inhale, full, exhale, ash, ashFall, ring, stub
        /// 捏破爆珠（原型里还没有）。
        case capsule
        /// 对着手机吹气，开始把含着的烟吐出来（原型里还没有）。吹气的声音是真的，所以这一下只有震动。
        case blow
        /// 火灭了，盖子没合：松开了塑料打火机、关了防风和电弧、火柴烧完或者被吹灭甩灭、风把火吹灭（原型里还没有）。
        case flameOut
        /// 这一根里的那一样「不对劲」出来了（Oddity，原型里没有）。是哪一样看 RitualScene.oddity。
        case oddity
        /// 天台上下着雨（雪），一滴正好打在烟头上：「嗞」的一下，火星暗一暗又亮回来（原型里没有）。
        case hiss
        /// 飞机颠了一下，手上的烟跟着抖（原型里没有）。
        case bump
        /// 使劲一吹（或者松手时往上猛地一划），烟灰等不到弹就被吹散了（原型里没有）。
        case ashBlown
    }

    /// 这一根吸了几口、用了多久、有几口是自己使劲吹出去的。
    struct Stats: Equatable, Sendable {
        var puffs: Int
        var seconds: Double
        var blown = 0
    }

    /// 烟的倾角（原型里的 CA）：滤嘴在右下，烟头朝左上。
    static let angle = -32 * Double.pi / 180
    /// 手指离爆珠多近算按在它上面（滤嘴长 78、粗 27，差不多盖住整个滤嘴）。
    static let capsuleReach = 26.0
    /// 手机最多算歪到多少（弧度，八十多度）：再歪就是倒过来了，不跟。
    static let steepest = 1.45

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
    /// 其中几口是自己使劲吐出去的：对着手机吹的，或者松手时往上一划的。
    private(set) var blown = 0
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
    /// 画面上的气流：手指划过、吹气、吐烟都会搅动它，烟跟着它走。
    private(set) var wind = Wind()
    /// 麦克风听到的吹气有多使劲，0...1。界面每一帧告诉它；没开麦克风就一直是 0。
    var blow = 0.0
    /// 在听吹气（麦克风开着）：吸完以后先含着，吹了才吐。
    var listensForBlow = false
    /// 手机贴在嘴边（距离传感器）：正在用嘴吸。
    private(set) var isAtLips = false
    /// 手机歪了多少（弧度）：0 是竖直拿着，正的是右边低（屏幕上的「下」偏向右边）。界面每一帧告诉它；
    /// 没开、读不到就一直是 0，那时候跟原型一模一样。
    var tiltTarget = 0.0
    /// 画面里的东西现在照歪了多少的重力算：跟着 tiltTarget 走，慢一点点，手抖的时候不跟着抖。
    /// 火苗和烟朝真的上面，烟灰、火星朝真的下面，塑料打火机里的液面找平，烟灰垂的方向，都看它。
    private(set) var tilt = 0.0

    /// 这个地方的风往哪边吹、几时来一阵（配方里的 backdrop 定是哪儿的风）。换一根烟、换一个地方就重新定一个。
    private(set) var breeze: Breeze
    /// 这一刻的风：烟跟着它走，火苗被它吹歪。暗处一直是没有风，那时候算出来的跟原型一模一样。
    private(set) var draft = Draft()
    /// 天上正掉着雨（雪）、又没有东西挡着：偶尔有一滴打在烟头上。点着的时候界面告诉它（只有天台上才会）。
    var isWet = false
    /// 刚挨了一滴雨：1 慢慢回到 0，这一会儿烟头暗着。
    private(set) var damp = 0.0
    /// 飞机颠了一下：1 很快回到 0，这一会儿手上的烟在抖。
    private(set) var jolt = 0.0

    /// 场景自己的风（不算车厢被推的那一把），慢半拍地跟着 breeze 走。
    private var settled = Draft()
    /// 车厢被推的那一把有多猛、过了多久（nudge）。
    private var shove = 0.0
    private var shoveAge = 0.0
    /// 下一滴雨在点着以后第几秒打上来；没在下是 nil。
    private var dropAt: Double?
    /// 风、雨滴另用一份随机数：不从 random 里拿，暗处的烟才跟原型一样。
    private var weather: SeededRandom

    /// 这一根里安排的那一样「不对劲」（Oddity）：点着的时候界面排好交过来（OddityPlan）。
    /// 没安排是 nil，那时候什么都跟原来一样。
    var oddityCue: OddityCue?
    /// 这一根里已经出来了的那一样；还没出来是 nil。界面看到 Event.oddity 来读它、记下来。
    private(set) var oddity: Oddity?
    /// 它是第几口出来的（正吸着的那口也算；0 是还没吸第一口）。抽完的卡片上写。
    private(set) var oddityPuff = 0
    /// 借来的那扇窗现在多亮，0...1（Oddity.borrowedWindow：跟着吸气亮、松口暗）。画背景的看它。
    private(set) var windowGlow = 0.0
    /// 借的是第几扇「你的窗」；没借是 nil。
    private(set) var breathWindow: Int?

    /// 借来的那扇窗还跟几口。
    private var windowBreaths = 0
    /// 自己开了盖子的打火机什么时候自己合上。
    private var lidShutAt: Double?
    /// 对面来的那口烟还有几团没出来；零头攒在 visitorOwed 里。
    private var visitor = 0
    private var visitorOwed = 0.0
    /// 没人吸的那一口还要亮几秒（Oddity.phantomPuff）。
    private var phantom = 0.0
    /// 迟到的火什么时候自己着；已经有几下是只蹦了火星、故意没着的（Oddity.lateFlame）。
    private var lateFlameAt: Double?
    private var heldStrikes = 0
    /// 火苗是什么时候开始变颜色的（Oddity.strangeFlame）。
    private var strangeAt: Double?
    /// 上一口烟是什么时候吐完的。
    private var exhaleEndTime = -9.0

    private var litTime = 0.0
    /// 这一刻有多大的一股气吹在烟头上，0...1：火星被吹亮。没人吹是 0。
    private var blast = 0.0
    /// 使足了劲连着吹了多久（够久了，烟灰就吹掉）。
    private var hardBlow = 0.0
    private var exhale: Exhale?
    private var exhaleStart = -9.0
    private var endTime = 0.0
    private var endKind = EndKind.stub
    private var events: [Event] = []
    private var random: SeededRandom
    private var touch: Touch?
    private var held: Held?
    /// 贴在嘴边吸满以后又过了多久（手机扣在桌上也会被当成贴着嘴，吸满一会儿就自己松口）。
    private var lipsFull = 0.0
    /// 火苗被大风连着吹了多久。
    private var blowOut = 0.0
    /// 灭掉的这根火柴已经冒过那一小股烟了。
    private var matchSmoked = false
    /// tilt 要走到哪（tiltTarget 乘上配方里跟几成、封了顶以后的数）。
    private var tiltGoal = 0.0
    /// 上一次往前算的时候 tiltTarget 是多少：画面停着的时候它变了，就得再动起来。
    private var tiltSeen = 0.0

    /// 按在屏幕上的那根手指在干什么（原型里的 ptr）。
    private struct Touch: Sendable {
        enum Mode: Sendable {
            /// 在搓火轮（按着按钮）。塑料打火机搓着了以后还按着，手指挪到哪打火机跟到哪。
            case wheel
            /// 按在打火机上：不动就是开盖、合盖，动了就是拖着走。
            case lighter
            /// 按在烟上：动了就是拖着烟挪地方；没动、按的又是没捏破的爆珠，松手时捏破。
            case cigarette
            /// 吸气。抽着的时候按在哪都是吸气；按在烟上、还没吸够一口就拖走的，改成挪烟；
            /// 按在空处、还没吸够一口就划走的，改成搅烟。
            case inhale
            /// 在空处划：搅烟。
            case stir
        }

        var mode: Mode
        /// 按下去的位置。
        var start: Vec
        /// 手指现在在哪。
        var point = Vec(x: 0, y: 0)
        /// 上一帧手指在哪（算它带起多大的风用）；这一次按下去还没过一帧就是 nil。
        var swept: Vec?
        /// 手指这一刻往上走得多快（点每秒，平滑过；往下走是负的）。松手的时候看它：往上一划就是使劲吐。
        var lift = 0.0
        /// 按下去的位置离打火机（或者滤嘴底）差多少，拖的时候保持不变。
        var offset = Vec(x: 0, y: 0)
        var isDragging = false
        /// 搓火轮：从哪开始算往下搓了多远。划火柴：火柴头在擦皮上刮了多远。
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
        /// 松手的时候往上划得多猛，0...1：0 是平常那样松开（原型里只有这一种）。
        var push = 0.0
    }

    /// 一口烟吐出来是什么样子，各样都是平常吐气的几倍（全是 1 就是原型里的那一口）。
    /// 轻轻吹，烟又宽又厚，慢慢漫开、停在眼前；使劲吹，一道又窄又快的烟，冲上去就散了。
    private struct Plume {
        /// 冲得多快、散得多开、停得多久、散开以后多大、多浓。
        var power = 1.0
        var spread = 1.0
        var life = 1.0
        var size = 1.0
        var alpha = 1.0
        /// 刚喷出来的那一团多大。冲得快的，前后两团离得远：不大一点、浓一点，看着是断断续续的几截，不是一道。
        var start = 1.0
        /// 含着的那一口出得多快（只有对着手机吹的看它）。
        var pace = 1.0
        /// 自己往上飘的劲。
        var buoy = 14.0

        /// 松手就吐的：push 是松手的时候往上划得多猛，0...1。没划就是平常的样子。
        init(push: Double) {
            guard push > 0 else { return }
            power = 1 + 0.55 * push
            spread = 1 - 0.6 * push
            life = 1 - 0.52 * push
            size = 1 - 0.32 * push
            alpha = 1 + 0.6 * push
            start = 1 + 0.4 * push
        }

        /// 对着手机吹出来的：strength 是吹得多使劲，0...1。0.45 上下是平常的样子。
        init(blown strength: Double) {
            let hard: Double = Noise.smooth(0.45, 0.95, strength)
            let soft: Double = 1 - Noise.smooth(0.1, 0.45, strength)
            power = 0.55 + 0.75 * strength - 0.08 * soft + 0.25 * hard
            spread = 1 + 1.5 * soft - 0.62 * hard
            life = 1 + 0.3 * soft - 0.55 * hard
            size = 1 + 0.15 * soft - 0.32 * hard
            alpha = 1 + 0.2 * soft + 0.7 * hard
            start = 1 + 0.45 * hard
            pace = 0.5 + 1.5 * strength + 0.6 * hard
            buoy = 14 + 12 * soft
        }
    }

    /// 吸完含在嘴里、还没吐完的一口烟：一共 total 团，平常的劲要 duration 秒吐完。
    private struct Held: Sendable {
        var total: Double
        var duration: Double
        /// 已经吐了几团；owed 是攒着还没凑够一团的零头。
        var done = 0.0
        var owed = 0.0
        /// 含了多久了；多久没吹了。
        var age = 0.0
        var idle = 0.0
        /// 已经开始往外吹了。
        var started = false
    }

    init(tuning: Tuning = Tuning(), seed: UInt64 = UInt64.random(in: 0...UInt64.max)) {
        cigarette = Cigarette(tuning: tuning)
        lighter = Lighter(at: RitualScene.restingPlace(on: Stage(), spec: tuning.lighter), spec: tuning.lighter)
        random = SeededRandom(seed: seed)
        var dice = SeededRandom(seed: seed ^ 0x5EED_0FA1)
        breeze = Breeze(place: tuning.backdrop, random: &dice)
        weather = dice
        settled = breeze.draft(at: 0).scaled(by: tuning.breeze)
        draft = settled
    }

    // MARK: - 给界面看的

    /// 点着以后过了多久；结束以后停在结束的那一刻。
    var smokingSeconds: Double {
        guard cigarette.isLit else { return 0 }
        return endStats?.seconds ?? (time - litTime)
    }

    /// 正在吐气（或者刚开始吐）。
    var isExhaling: Bool {
        exhale != nil || time - exhaleStart < 0.4 || (held?.started ?? false)
    }

    /// 吸完了，烟还含着，在等吹气。
    var isHolding: Bool {
        held.map { !$0.started } ?? false
    }

    /// 没人在吸，烟头自己亮着（Oddity.phantomPuff）。界面放噼啪声、吸气声看它。
    var isPhantomPuff: Bool {
        phantom > 0
    }

    /// 有手指按在画面上。
    var isTouched: Bool {
        touch != nil
    }

    /// 这一口要吐多久（原型 endInhale 里的 d）；没在吐就是 0。吐气的那一声照这个长短做。
    var exhaleDuration: Double {
        exhale?.duration ?? 0
    }

    /// 正在吐的这一口使了多大劲，0...1：平常那样松手是 0，松手时往上猛地一划是 1。吐气的声音和震动看它。
    var exhaleForce: Double {
        exhale?.push ?? 0
    }

    /// 刚才那一下没打着（提示「再搓一下」用）。
    var justMissed: Bool {
        time - lighter.failTime < 1.2
    }

    /// 含着的那一口等了好一会儿，还一下都没吹（提示「没听到吹气，点一下屏幕也能吐」用）。
    /// 麦克风没听出来、周围太吵静不下来，都会走到这里。
    var blowIsOverdue: Bool {
        held.map { !$0.started && $0.age > Self.blowReminder } ?? false
    }

    /// 含着等了这么多秒还没听到吹气，就提醒一句（吹一口用不了这么久：到这时候还没出烟，就是没听出来）。
    static let blowReminder = 3.5

    /// 刚松口的这一小会儿不听吹气：吸气那一阵震动的余音还在麦克风里。
    static let deafAfterInhale = 0.25

    /// 这会儿麦克风的读数不能信，不该听吹气：正吸着（手机在震）、防风或电弧的火开着（喇叭一直在响）、刚松口。
    /// 界面每一帧拿它去告诉听麦克风的那一边（BlowGauge）：这时候不听，也不算进「周围有多响」。
    var isDeafToBlow: Bool {
        guard phase == .ready || phase == .smoking, !isInhaling, !isPhantomPuff, !lighter.hums else { return true }
        return held.map { $0.age < Self.deafAfterInhale } ?? false
    }

    /// 画面上还有东西在动。没有的话可以停下来不刷新。
    var needsAnimation: Bool {
        if phase == .smoking || phase == .ending || touch != nil || lighter.isBusy { return true }
        // 还有风没停，或者正对着手机吹气
        if !wind.isCalm || held != nil || blow > 0.02 { return true }
        // 刚换到没有风的地方，原来那阵风还没停下来：停了才能不刷新，不然风（还有风声）就卡在半路上
        if breeze.air == Air(), draft != Draft() { return true }
        // 没点着的烟头被烤红了，还在凉下去
        if phase == .ready, cigarette.lightProgress > 0 || cigarette.glow > 0 { return true }
        // 刚捏破爆珠，那一圈光还没散完；或者烟的颜色还在变
        if capsuleFlash > 0.01 || abs(mint - (cigarette.isCapsulePopped ? 1 : 0)) > 0.01 { return true }
        // 手机歪了（或者正在回正），画面里的东西还没跟过去
        if abs(tiltTarget - tiltSeen) > 0.001 || abs(tilt - tiltGoal) > 0.002 { return true }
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
        // 飞机颠了一下：手跟着抖两下
        let shakeX: Double = jolt * 2.4 * sin(time * 29), shakeY: Double = jolt * 5 * sin(time * 36)
        return Vec(x: spot.x + shakeX, y: spot.y + sink * 10 + shakeY)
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
    /// 火柴是手上那一根插在火柴盒里的样子（火柴头在哪）。
    var lighterRest: Vec {
        RitualScene.restingPlace(on: stage, spec: lighter.spec)
    }

    /// 机身（火柴是火柴盒）平时待的地方：机身上沿的中点，机身的底边离按钮的下沿 96（原型里是 (124, 600)）。
    var dock: Vec {
        RitualScene.dockSpot(on: stage, spec: lighter.spec)
    }

    private static func dockSpot(on stage: Stage, spec: LighterSpec) -> Vec {
        Vec(x: 124, y: stage.floor - 96 - spec.height)
    }

    private static func restingPlace(on stage: Stage, spec: LighterSpec) -> Vec {
        let spot = dockSpot(on: stage, spec: spec)
        return Vec(x: spot.x + spec.restOffset.x, y: spot.y + spec.restOffset.y)
    }

    /// 火柴盒侧面那条擦皮的中心（只有火柴有）。
    var strikerStrip: Vec {
        let spot = dock
        return Vec(x: spot.x + lighter.spec.striker.x, y: spot.y + lighter.spec.striker.y)
    }

    /// 火柴头在不在擦皮上。
    private func isOnStrip(_ head: Vec) -> Bool {
        let strip = strikerStrip
        return abs(head.x - strip.x) < 11 && abs(head.y - strip.y) < lighter.spec.strikerReach
    }

    /// 把打火机挪到 spot（出了范围就停在边上）：整个机身留在画面里，盖子翻开有地方，不压住按钮。
    private mutating func moveLighter(to spot: Vec) {
        let spec = lighter.spec
        lighter.x = Noise.clamp(spot.x, spec.leftRoom, Stage.width - spec.rightRoom)
        lighter.y = Noise.clamp(spot.y, 150, stage.floor - spec.bottomRoom)
    }

    // MARK: - 手指

    /// 手指按下去。按在火轮（按钮）上是搓火，按在打火机上是开合盖子或者拖它；
    /// 按在烟上可以拖着它挪地方，按一下没捏破的爆珠是捏破它；抽着的时候按在哪都是吸气；
    /// 在空处划是搅烟。火柴是捏住手上那一根拖着走，拖过火柴盒的擦皮就是在划。
    mutating func touchBegan(at p: Vec) {
        guard touch == nil, phase != .done, phase != .ending else { return }
        defer { touch?.point = p }
        let dx = p.x - lighter.x, dy = p.y - lighter.y
        let wheel = lighter.striker
        let wheelX: Double = p.x - wheel.x, wheelY: Double = p.y - wheel.y
        let capsule = capsulePosition
        let capsuleX: Double = p.x - capsule.x, capsuleY: Double = p.y - capsule.y
        let onCapsule = cigarette.hasCapsule && !cigarette.isCapsulePopped
            && (capsuleX * capsuleX + capsuleY * capsuleY).squareRoot() < Self.capsuleReach
        // 火轮、按钮按得着：有盖子的要先把盖子打开（原型里是盖子开过六成）；火柴的擦皮不是用手指按的
        let strikerReady: Bool = switch lighter.spec.ignition {
        case .wheel, .arc: lighter.open > 0.6
        case .wheelHold, .button: true
        case .strike: false
        }
        if strikerReady, (wheelX * wheelX + wheelY * wheelY).squareRoot() < lighter.spec.strikerReach {
            touch = Touch(mode: .wheel, start: p, anchor: p.y)
        } else if lighter.contains(p) {
            touch = Touch(mode: .lighter, start: p, offset: Vec(x: dx, y: dy))
            lighter.isGoingHome = false
        } else if onCapsule || isOnCigarette(p) {
            let origin = base
            let grab = Vec(x: p.x - origin.x, y: p.y - origin.y)
            if phase == .smoking, !onCapsule, isHolding {
                // 含着一口、还没吹：点一下就是把它吐出来（见 letOut）
                touch = Touch(mode: .stir, start: p)
                letOut()
            } else if phase == .smoking, !onCapsule {
                // 抽着的时候按在烟上：先当吸气；还没吸够一口就拖走，才改成挪烟（见 touchMoved）
                touch = Touch(mode: .inhale, start: p, offset: grab, onCigarette: true)
                startInhale()
            } else {
                touch = Touch(mode: .cigarette, start: p, offset: grab, onCigarette: true, onCapsule: onCapsule)
            }
        } else if phase == .smoking, isHolding {
            // 含着一口、还没吹：点一下屏幕就是把它吐出来，这一下不算吸气
            touch = Touch(mode: .stir, start: p)
            letOut()
        } else if phase == .smoking {
            touch = Touch(mode: .inhale, start: p)
            startInhale()
        } else {
            touch = Touch(mode: .stir, start: p)
        }
    }

    /// 手指挪了。
    mutating func touchMoved(to p: Vec, tuning: Tuning) {
        guard var current = touch else { return }
        let previous = current.point
        current.point = p
        switch current.mode {
        case .wheel:
            switch lighter.spec.ignition {
            case .wheelHold where lighter.isLit:
                // 塑料打火机搓着了还按着：手指挪到哪，打火机跟到哪。
                // 从上一下手指在的地方算起，这一下挪的也算上，不慢一拍
                if !current.isDragging {
                    current.isDragging = true
                    current.struck = true
                    current.offset = Vec(x: previous.x - lighter.x, y: previous.y - lighter.y)
                }
                moveLighter(to: Vec(x: p.x - current.offset.x, y: p.y - current.offset.y))
            case .wheel, .wheelHold:
                // 往下搓过一小段就打一次火；可以连着搓
                if p.y - current.anchor > 9 {
                    strike(tuning: tuning)
                    current.struck = true
                    current.anchor = p.y + 6
                } else if p.y < current.anchor {
                    current.anchor = p.y
                }
            case .button, .arc, .strike:
                // 按钮是按一下松开才算；按着挪开了，就是抓着打火机拖走，不算按
                let movedX: Double = p.x - current.start.x, movedY: Double = p.y - current.start.y
                if (movedX * movedX + movedY * movedY).squareRoot() > 6 {
                    current.mode = .lighter
                    current.isDragging = true
                    current.struck = true
                    current.offset = Vec(x: current.start.x - lighter.x, y: current.start.y - lighter.y)
                    lighter.isGoingHome = false
                    moveLighter(to: Vec(x: p.x - current.offset.x, y: p.y - current.offset.y))
                }
            }
        case .lighter:
            let movedX: Double = p.x - current.start.x, movedY: Double = p.y - current.start.y
            if !current.isDragging, (movedX * movedX + movedY * movedY).squareRoot() > 6 {
                current.isDragging = true
            }
            if current.isDragging {
                let before = Vec(x: lighter.x, y: lighter.y)
                moveLighter(to: Vec(x: p.x - current.offset.x, y: p.y - current.offset.y))
                if lighter.spec.ignition == .strike {
                    scrape(from: before, &current, tuning: tuning)
                }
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
            let moved: Double = (movedX * movedX + movedY * movedY).squareRoot()
            if current.onCigarette, inhaleSeconds < 0.3, moved > 8 {
                isInhaling = false
                current.mode = .cigarette
                current.isDragging = true
                moveCigarette(to: Vec(x: p.x - current.offset.x, y: p.y - current.offset.y))
            } else if !current.onCigarette, inhaleSeconds < 0.3, moved > 14 {
                // 按在空处、还没吸够一口就划走：这一下不算吸，是在搅烟
                isInhaling = false
                current.mode = .stir
            }
        case .stir:
            break
        }
        touch = current
    }

    /// 手指抬起来（或者被系统打断）。
    mutating func touchEnded(tuning: Tuning) {
        guard let current = touch else { return }
        touch = nil
        switch current.mode {
        case .wheel:
            // 只点了一下火轮（按钮）也算搓一次
            if !current.struck {
                strike(tuning: tuning)
            }
            // 塑料打火机：一松手就灭
            if lighter.spec.ignition == .wheelHold {
                douse()
            }
        case .lighter:
            if !current.isDragging {
                if lighter.hasLid {
                    setLid(open: !lighter.wantsOpen)
                } else if lighter.spec.ignition == .button {
                    // 防风打火机：点机身也是按按钮
                    strike(tuning: tuning)
                }
            }
        case .cigarette:
            if !current.isDragging, current.onCapsule {
                popCapsule()
            }
        case .inhale:
            // 没在听吹气的时候，松手往上一划就是使劲吐：划得越猛，烟冲得越远
            let push: Double = listensForBlow ? 0 : Noise.clamp((current.lift - 250) / 1100, 0, 1)
            endInhale(tuning: tuning, push: push)
        case .stir:
            break
        }
    }

    /// 手机贴到嘴边、又拿开了（距离传感器）。贴上去就是吸，拿开就是松口。没在抽的时候不管。
    mutating func lips(near: Bool, tuning: Tuning) {
        if near {
            guard phase == .smoking, touch == nil, !isInhaling else { return }
            isAtLips = true
            lipsFull = 0
            startInhale()
        } else if isAtLips {
            isAtLips = false
            endInhale(tuning: tuning)
        }
    }

    /// 手机被甩了一下：抽着的时候是弹烟灰，没点着的时候是甩开（或者甩上）打火机的盖子。
    mutating func flick() {
        switch phase {
        case .smoking:
            if !isInhaling {
                dropAsh()
            }
        case .ready:
            if touch == nil {
                if lighter.hasLid {
                    setLid(open: !lighter.wantsOpen)
                } else if lighter.spec.ignition == .strike {
                    // 甩一下，把火柴甩灭
                    douse()
                }
            }
        case .ending, .done:
            break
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

    /// 搓一下火轮（按一下按钮、划一下火柴）。盖子没开搓不了；有一定的概率打不着。
    /// 防风、电弧的火开着的时候，再按一下是关掉。
    mutating func strike(tuning: Tuning) {
        if holdsBackFlame {
            // 迟到的火：这一下只蹦火星，过一会儿它自己着（见 oddities）
            var never = tuning
            never.igniteChance = 0
            _ = lighter.strike(now: time, tuning: never, random: &random)
            events.append(.wheel)
            heldStrikes += 1
            lateFlameAt = time + Self.lateBy
            return
        }
        lateFlameAt = nil
        switch lighter.strike(now: time, tuning: tuning, random: &random) {
        case .blocked:
            break
        case .sparked:
            events.append(.wheel)
        case .caught:
            events.append(.wheel)
            events.append(.ignite)
        case .doused:
            events.append(.wheel)
            events.append(.flameOut)
        }
    }

    /// 把火灭掉，盖子不动：松开塑料打火机、甩灭火柴、风把火吹灭。火本来就没着就什么都不做。
    private mutating func douse() {
        guard lighter.isLit else { return }
        lighter.putOut()
        events.append(.flameOut)
    }

    /// 拖着火柴的时候：火柴头在擦皮上刮够一段，就是划了一下。离开擦皮重新算；从外面挪到擦皮上的那一段不算。
    private mutating func scrape(from before: Vec, _ current: inout Touch, tuning: Tuning) {
        let head = Vec(x: lighter.x, y: lighter.y)
        guard lighter.canStrike, isOnStrip(head), isOnStrip(before) else {
            current.anchor = 0
            return
        }
        let dx: Double = head.x - before.x, dy: Double = head.y - before.y
        current.anchor += (dx * dx + dy * dy).squareRoot()
        if current.anchor > 22 {
            current.anchor = 0
            strike(tuning: tuning)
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
        held = nil
        phantom = 0
        // 开始抽了，打火机自己合上（关掉）、回去；火柴甩灭了扔掉，过一会儿盒子里冒出新的一根
        if lighter.wantsOpen {
            setLid(open: false)
            lighter.isGoingHome = true
        } else if lighter.isLit {
            douse()
            if lighter.spec.body != .matchbox {
                lighter.isGoingHome = true
            }
        }
        events.append(.inhale)
    }

    /// 松开：吸得够久（0.3 秒）才算一口，接着把烟吐出来，吸得越久吐得越多。
    /// 在听吹气的话先含着，对着手机吹了才吐（见 breathe）；不吹就一直含着，点一下屏幕也能吐（letOut）。
    /// push 是松手的时候往上划得多猛（0...1）：没开麦克风的人使劲吐一口，走的是这条路。0 就跟原型一样。
    mutating func endInhale(tuning: Tuning, push: Double = 0) {
        guard isInhaling else { return }
        isInhaling = false
        isAtLips = false
        boost = 1
        if windowBreaths > 0 {
            windowBreaths -= 1
        }
        guard inhaleSeconds >= 0.3 else { return }
        puffs += 1
        let duration = Noise.clamp(inhaleSeconds * 0.9, 0.5, 3.2)
        let total: Double = tuning.puffCount * inhaleSeconds
        if listensForBlow {
            held = Held(total: total, duration: duration)
        } else {
            exhale = Exhale(duration: duration / (1 + 0.6 * push), total: total, push: push)
            exhaleStart = time
            if push > 0.35 {
                blown += 1
            }
            events.append(.exhale)
        }
    }

    /// 含着的那一口不等吹气了，照平常那样吐出来：还没吹的时候点一下屏幕；吹到一半停了，剩下的也走这里。
    mutating func letOut() {
        guard let breath = held else { return }
        let left: Double = breath.total - breath.done
        held = nil
        guard left > 0 else { return }
        exhale = Exhale(duration: max(0.4, breath.duration * left / breath.total), total: left)
        exhaleStart = time
        events.append(.exhale)
    }

    /// 从嘴的位置（屏幕底下）往上喷一团烟。plume 是这一口的样子（多使劲），
    /// late 是这一口吐到哪了（0...1，越往后越慢）。
    private mutating func puffOut(_ plume: Plume, late: Double, tuning: Tuning) {
        let spread: Double = random.range(-1, 1) * tuning.puffSpread * random.range(0.3, 1) * plume.spread
        let direction: Double = spread - Double.pi / 2 - 0.1
        let slowdown: Double = 1 - 0.35 * late
        let speed: Double = tuning.puffSpeed * random.range(0.45, 1) * slowdown * plume.power
        let x = Stage.width * 0.5 + random.range(-12, 12)
        smoke.addPuff(x: x, y: stage.height + 26, vx: cos(direction) * speed, vy: sin(direction) * speed,
                      life: tuning.puffLife * plume.life, s0: tuning.puffSize0 * plume.start,
                      s1: tuning.puffSize1 * plume.size, a: tuning.puffAlpha * plume.alpha, buoy: plume.buoy,
                      tuning: tuning, random: &random)
    }

    /// 多长的烟灰吹得动（点）。太短的贴在火星上，吹不掉。
    static let looseAsh = 12.0
    /// 吹到多使劲算使足了劲；这么使劲连着吹多久（秒），烟灰就掉。
    static let hardest = 0.7
    static let ashHolds = 0.2

    /// 使劲吹：烟灰等不到弹就散了，碎成一片，顺着气往上飞出去（弹的是一整截往下掉）。
    private mutating func blowAshOff(tuning: Tuning) {
        let length = cigarette.ashLength
        guard phase == .smoking, length >= Self.looseAsh else { return }
        // 位置要在吹掉以前算
        let root: Double = cigarette.remainingLength + Cigarette.emberHeight
        let half: Double = cigarette.width * 0.42
        var spots: [Vec] = []
        let count = 9 + Int(length / 3)
        for index in 0..<count {
            let along: Double = root + length * (Double(index) + random.unit()) / Double(count)
            spots.append(point(random.range(-half, half), -along))
        }
        guard cigarette.dropAsh() > 0 else { return }
        kick = 0.6
        let heading: Double = atan2(Self.aim.y, Self.aim.x)
        for spot in spots {
            let direction: Double = heading + random.range(-0.5, 0.5), speed: Double = random.range(150, 430)
            let vx: Double = cos(direction) * speed, vy: Double = sin(direction) * speed
            let gray: Double = (150 + random.range(0, 70)).rounded(.down)
            smoke.addDebris(Debris(kind: .flake, x: spot.x, y: spot.y, vx: vx, vy: vy,
                                   rot: random.range(0, 2 * .pi), vr: random.range(-9, 9),
                                   w: random.range(1.6, 5), h: random.range(1.2, 3.6), age: 0,
                                   life: random.range(0.8, 1.6), gray: gray))
        }
        for _ in 0..<3 {
            let spot = spots[Int(random.unit() * Double(spots.count))]
            smoke.addPuff(x: spot.x, y: spot.y, vx: random.range(-30, 10), vy: random.range(-220, -110),
                          life: 1.3, s0: 9, s1: 60, a: 0.1, buoy: -10, tuning: tuning, random: &random)
        }
        events.append(.ashBlown)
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
        var chunk = Debris(kind: .chunk, x: center.x, y: center.y, vx: vx, vy: vy, rot: Self.angle, vr: vr,
                           w: cigarette.width * 0.9, h: length, age: 0, life: 1)
        if isDue(.hangingAsh) {
            // 这一截掉一小段就停在半空，过一会儿才碎开落下去
            chunk.hang = 1.3
            show(.hangingAsh)
        }
        smoke.addDebris(chunk)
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
        isAtLips = false
        exhale = nil
        held = nil
        phantom = 0
        endStats = Stats(puffs: puffs, seconds: time - litTime, blown: blown)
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
        isAtLips = false
        exhale = nil
        held = nil
        if lighter.spec != tuning.lighter {
            // 换了一类打火机：换一个新的，摆在它平时待的地方
            lighter = Lighter(at: Self.restingPlace(on: stage, spec: tuning.lighter), spec: tuning.lighter)
        } else {
            setLid(open: false)
            lighter.putOut()
            lighter.isGoingHome = true
        }
        cigarette = Cigarette(tuning: tuning)
        puffs = 0
        blown = 0
        blast = 0
        hardBlow = 0
        kick = 0
        sink = 0
        boost = 0
        endStats = nil
        phase = .ready
        oddityCue = nil
        oddity = nil
        oddityPuff = 0
        windowGlow = 0
        breathWindow = nil
        windowBreaths = 0
        lidShutAt = nil
        visitor = 0
        visitorOwed = 0
        phantom = 0
        lateFlameAt = nil
        heldStrikes = 0
        strangeAt = nil
        lighter.strange = 0
        damp = 0
        jolt = 0
        dropAt = nil
        // 换一根：风向、几时起风重新定（风本身慢慢转过去，不是一下子就换）
        breeze = Breeze(place: tuning.backdrop, random: &weather)
    }

    // MARK: - 这个地方的风和雨（原型里还没有）

    /// 车厢被推了一把（对面来车的气浪、进隧道的那一下，见 Sighting.shove）：空气晃两下，烟跟着晃。
    /// strength 是这一把有多猛（点每秒）。
    mutating func nudge(_ strength: Double) {
        guard strength > 0 else { return }
        shove = strength
        shoveAge = 0
    }

    /// 每一帧：这个地方这一刻的风有多大。暗处一直是没有风。
    private mutating func feelAir(seconds dt: Double, tuning: Tuning) {
        if breeze.place != tuning.backdrop {
            // 换了个地方（选款面板里换的，或者出发了、到站了）
            breeze = Breeze(place: tuning.backdrop, random: &weather)
        }
        let goal = breeze.draft(at: time).scaled(by: tuning.breeze)
        settled = settled.eased(to: goal, by: 1 - exp(-dt / 0.35))
        draft = settled
        if shove > 0 {
            shoveAge += dt
            draft.x += shove * exp(-shoveAge / 0.6) * cos(shoveAge * 4.6)
            if shoveAge > 3.5 {
                shove = 0
            }
        }
        lighter.breeze = draft.x

        jolt *= exp(-dt / 0.38)
        damp *= exp(-dt / 0.6)
        guard phase == .smoking else {
            dropAt = nil
            return
        }
        if breeze.bumps(from: time - dt, to: time) {
            jolt = 1
            events.append(.bump)
            // 烟灰攒得长了，这一颠就颠掉了
            if cigarette.ashLength > tuning.ashMax * 0.3 {
                dropAsh(auto: true)
            }
        }
        catchRain(tuning: tuning)
    }

    /// 天台上下着雨：隔二三十秒有一滴正好打在烟头上。火星一下子暗下去、冒一小股白汽，接着自己又亮回来，不会灭。
    private mutating func catchRain(tuning: Tuning) {
        guard isWet else {
            dropAt = nil
            return
        }
        let now = smokingSeconds
        guard let due = dropAt else {
            dropAt = now + weather.range(10, 22)
            return
        }
        guard now >= due else { return }
        dropAt = now + weather.range(24, 44)
        damp = 1
        cigarette.dampen(to: 0.3)
        events.append(.hiss)
        let ember = emberPosition
        for _ in 0..<4 {
            let x = ember.x + weather.range(-4, 4), y = ember.y + weather.range(-4, 2)
            let vx = weather.range(-22, 22), vy = weather.range(-80, -40)
            smoke.addPuff(x: x, y: y, vx: vx, vy: vy, life: 1.3, s0: 5, s1: 40, a: 0.2, buoy: 30,
                          tuning: tuning, random: &weather)
        }
    }

    // MARK: - 不对劲

    /// 安排的是这一样、到时候了、还没出来。
    private func isDue(_ kind: Oddity) -> Bool {
        guard let cue = oddityCue, cue.kind == kind, oddity == nil, phase == .smoking else { return false }
        return smokingSeconds >= cue.after
    }

    /// 这一样出来了：记下来，告诉界面。
    private mutating func show(_ kind: Oddity) {
        oddity = kind
        oddityPuff = puffs + (isInhaling ? 1 : 0)
        events.append(.oddity)
    }

    /// 迟到的火隔多久才着（秒）：手刚从火轮上拿开的那会儿。
    static let lateBy = 0.6

    /// 这一下该不该只蹦火星、把火留到后头自己着（Oddity.lateFlame）。搓得急的人不停手，一直等不到那个空当：
    /// 连着三下都没着就算了，后面照平常来。
    private var holdsBackFlame: Bool {
        oddityCue?.kind == .lateFlame && oddity == nil && phase == .ready && heldStrikes < 3
            && lighter.spec.ignition == .wheel && lighter.canStrike && !lighter.isLit
    }

    /// 借哪一扇窗：从这一根抽完会亮的那一扇起往后找，头一扇没被打火机、烟挡住的（挡住了看不见它亮；
    /// 云端截图里头一回正好在打火机后面）。旁边留出几个点。往后四十扇都挡着（不会）就用头一扇。
    private func clearWindow(from first: Int) -> Int {
        let horizon: Double = stage.height * Skyline.horizonShare
        let last = min(Skyline.mine.count, first + 40)
        guard first < last else { return first }
        for rank in first..<last {
            let corner = Skyline.origin(of: Skyline.mine[rank])
            let x: Double = corner.x + Skyline.windowWidth / 2
            let y: Double = horizon + corner.y + Skyline.windowHeight / 2
            var isHidden = false
            for offset in [-8.0, 0, 8] {
                let spot = Vec(x: x + offset, y: y)
                if lighter.contains(spot) || isOnCigarette(spot) {
                    isHidden = true
                }
            }
            if !isHidden {
                return rank
            }
        }
        return first
    }

    /// 每一帧：安排的那一样到了时候，等到合适的那一下就让它出来；已经出来的接着演完。
    /// （不肯掉的烟灰在 dropAsh 里。）
    private mutating func oddities(seconds dt: Double, tuning: Tuning) {
        let isQuiet = !isInhaling && exhale == nil && held == nil
        // 倒着收回去的那口烟：吐完以后隔半秒多，散开的烟被收回嘴边
        // （极细的烟、吸得短的人，一口吐出来只有十来团：门槛定得高了这一样就永远出不来）
        if isDue(.returningSmoke), isQuiet, smoke.puffs.count >= 8 {
            let since = time - exhaleEndTime
            if since > 0.55, since < 1.8 {
                smoke.recall(to: mouth, seconds: 1.8)
                show(.returningSmoke)
            }
        }
        // 自己动了一下的打火机：合着、放在那没人碰的时候，盖子开一下又合上
        if isDue(.restlessLighter), isQuiet, touch == nil, lighter.hasLid, !lighter.wantsOpen, !lighter.isLit,
           !lighter.isBusy {
            setLid(open: true)
            // 开着停半拍再合上：太快了像闪了一下，看不清
            lidShutAt = time + 0.5
            show(.restlessLighter)
        }
        if let shut = lidShutAt, time >= shut {
            lidShutAt = nil
            if lighter.wantsOpen, !lighter.isLit, touch == nil {
                setLid(open: false)
            }
        }
        // 对面来的一口烟：自己这边安静了两秒多，从屏幕顶上往下来一口
        if isDue(.otherBreath), isQuiet, time - exhaleEndTime > 2.2 {
            visitor = 26
            visitorOwed = 0
            show(.otherBreath)
        }
        if visitor > 0 {
            visitorOwed += 30 * dt
            while visitorOwed >= 1, visitor > 0 {
                visitorOwed -= 1
                visitor -= 1
                let x = Stage.width * 0.5 + random.range(-46, 46)
                let direction: Double = Double.pi / 2 + random.range(-0.4, 0.4)
                // 比自己吐的慢：停在画面上面那三四成，不盖到烟上
                let speed: Double = tuning.puffSpeed * random.range(0.28, 0.5)
                smoke.addPuff(x: x, y: -26, vx: cos(direction) * speed, vy: sin(direction) * speed,
                              tuning: tuning, random: &random)
            }
        }
        // 借来的那扇窗：到时候以后的头一口起，跟三口，吸的时候亮、松口暗
        if isDue(.borrowedWindow), isInhaling {
            windowBreaths = 3
            breathWindow = clearWindow(from: oddityCue?.window ?? 0)
            show(.borrowedWindow)
        }
        // 没人吸的那一口：安静了三秒多、没人碰，烟头自己亮起来，烧下去一小截（烧得多快跟吸着的时候一样）
        if isDue(.phantomPuff), isQuiet, touch == nil, time - exhaleEndTime > 3 {
            phantom = 1.9
            show(.phantomPuff)
        }
        if phantom > 0 {
            phantom -= dt
            if phantom <= 0 {
                phantom = 0
                // 跟真的吸完一样，细烟浓一小会儿
                boost = 1
            }
        }
        // 迟到的火：手拿开了，它自己着了
        if let due = lateFlameAt, time >= due {
            lateFlameAt = nil
            if phase == .ready, lighter.wantsOpen, !lighter.isLit {
                lighter.light()
                events.append(.ignite)
                show(.lateFlame)
            }
        }
        // 变了颜色的火：打着以后先照平常烧一小会儿，再变过去、一动不动地停两秒，又变回来
        if oddityCue?.kind == .strangeFlame, oddity == nil, phase == .ready || phase == .smoking,
           lighter.isLit, lighter.burn > 0.45 {
            strangeAt = time
            show(.strangeFlame)
        }
        if let since = strangeAt {
            let age: Double = time - since
            lighter.strange = Noise.smooth(0, 0.35, age) * (1 - Noise.smooth(2.5, 3.1, age))
            if age > 3.1 || (!lighter.isLit && lighter.flame < 0.02) {
                strangeAt = nil
                lighter.strange = 0
            }
        }
        let wanted: Double = windowBreaths > 0 && isInhaling ? 1 : 0
        if wanted != windowGlow {
            windowGlow = Noise.lerp(windowGlow, wanted, 1 - exp(-dt / (wanted > windowGlow ? 0.22 : 0.5)))
            if abs(windowGlow - wanted) < 0.004 {
                windowGlow = wanted
            }
        }
    }

    // MARK: - 每帧更新

    /// 过了 dt 秒。
    mutating func update(seconds dt: Double, tuning: Tuning) {
        guard dt > 0 else { return }
        time += dt

        // 手机歪了多少：慢一点点跟过去，再告诉打火机（火苗、火星、塑料壳里的液体看它）
        tiltSeen = tiltTarget
        tiltGoal = Noise.clamp(tiltTarget * tuning.tiltFollow, -Self.steepest, Self.steepest)
        tilt = Noise.lerp(tilt, tiltGoal, 1 - exp(-dt / 0.1))
        if abs(tilt - tiltGoal) < 0.001 {
            tilt = tiltGoal
        }
        lighter.tilt = tilt

        // 手指正按着打火机（或者按着塑料打火机的火轮拖着走）：不往回走，用过的火柴也先不换
        let holdingLighter = touch.map { ($0.mode == .lighter || $0.mode == .wheel) && $0.isDragging } ?? false
        let wasLit = lighter.isLit
        lighter.update(seconds: dt, rest: lighterRest, held: holdingLighter)
        if wasLit, !lighter.isLit {
            // 火柴烧完了、电弧到时间了
            events.append(.flameOut)
        }
        smokeSpentMatch(tuning: tuning)
        feelAir(seconds: dt, tuning: tuning)
        stir(seconds: dt, tuning: tuning)
        // 用火苗点烟：烟头要在火苗上半段里烤够时间；火苗拿开了又凉下去
        if phase == .ready {
            let inFlame = lighter.heats(tipPosition, tuning: tuning)
            if cigarette.heat(seconds: dt, inFlame: inFlame, tuning: tuning) {
                ignite(tuning: tuning)
            }
        }

        switch phase {
        case .smoking:
            var flicker: Double = 1 + 0.08 * Noise.fbm(time * 3.1)
            if !isInhaling {
                // 有风的地方，风一来烟头自己就亮一下；对着它吹，亮得更厉害
                flicker *= 1 + 0.55 * draft.strength
                flicker *= 1 + 1.3 * blast
            }
            // 刚挨了一滴雨：暗着，慢慢亮回来
            flicker *= 1 - 0.8 * damp
            cigarette.step(seconds: dt, inhaling: isInhaling || isPhantomPuff, tuning: tuning,
                           flicker: flicker)
            if isInhaling {
                inhaleSeconds = min(tuning.inhaleMax, inhaleSeconds + dt)
                if inhaleSeconds >= tuning.inhaleMax, !inhaleIsFull {
                    inhaleIsFull = true
                    events.append(.full)
                }
                // 贴着嘴吸满了还不拿开（多半是手机扣在桌上了）：过一会儿自己松口，别把一整根烧光
                if isAtLips, inhaleIsFull {
                    lipsFull += dt
                    if lipsFull > 1.5 {
                        lips(near: false, tuning: tuning)
                    }
                }
            }
            if cigarette.ashLength > tuning.ashMax * ashHold {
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

        breathe(seconds: dt, tuning: tuning)

        // 吐烟：开头喷得多，后面变少。烟从屏幕底下（嘴的位置）往上喷
        if var breath = exhale {
            breath.t += dt
            let u = Noise.clamp(breath.t / breath.duration, 0, 1)
            let share: Double = 1 - pow(1 - u, 1.8)
            let want = breath.total * share
            let plume = Plume(push: breath.push)
            while breath.done < want {
                breath.done += 1
                puffOut(plume, late: u, tuning: tuning)
            }
            // 吐烟也带着一股风，比吹气轻：细烟被它吹歪。松手时往上划了的，这股风大得多
            let speed: Double = 170 * (1 - 0.6 * u) * (1 + 1.5 * breath.push)
            wind.jet(from: mouth, direction: Self.aim, speed: speed, reach: 420 + 200 * breath.push, width: 30,
                     spread: 0.25, seconds: dt)
            if breath.push > 0 {
                blast = max(blast, breath.push * (1 - u))
                if breath.push > Self.hardest, breath.t > Self.ashHolds, breath.t - dt <= Self.ashHolds {
                    blowAshOff(tuning: tuning)
                }
            }
            exhale = u >= 1 ? nil : breath
            if u >= 1 {
                exhaleEndTime = time
            }
        }
        if oddityCue != nil || oddity != nil {
            oddities(seconds: dt, tuning: tuning)
        }
        wind.update(seconds: dt, settle: tuning.windSettle)

        // 烟头自己冒的细烟：吸气时被吸走大半，刚吸完的一小会儿更浓
        if cigarette.isLit, phase == .smoking || (phase == .ending && endTime < 0.35) {
            let weight: Double = isInhaling || isPhantomPuff ? 0.25 : 1 + 0.9 * boost
            smoke.emitWisp(seconds: dt, ember: emberPosition, angle: Self.angle, now: time, weight: weight,
                           tuning: tuning)
        }
        smoke.update(seconds: dt, now: time, stageHeight: stage.height, wind: wind, tilt: tilt, draft: draft,
                     tuning: tuning, random: &random)
    }

    /// 烟灰能攒到配方里那个长度的几成才自己掉。平常是 1；手机歪到烟头朝下（往左歪过五十八度），
    /// 烟灰挂不住，攒一小截就掉。
    var ashHold: Double {
        // 重力顺着烟身、朝烟头那边的那一份：平常是负的（重力把烟灰往火星上压）
        let along: Double = -cos(Self.angle + tilt)
        return 1 - 0.65 * Noise.smooth(0, 0.5, along)
    }

    // MARK: - 气流和吹气

    /// 嘴在哪：屏幕底下正中，吐出来的烟、吹出来的气都从这里往上。
    private var mouth: Vec {
        Vec(x: Stage.width * 0.5, y: stage.height + 26)
    }

    /// 气往哪边吹：朝上，稍稍偏左（跟吐烟的方向一样）。
    private static let aim = Vec(x: -sin(0.1), y: -cos(0.1))

    /// 火柴灭了：火柴头上冒一小股烟。
    private mutating func smokeSpentMatch(tuning: Tuning) {
        guard lighter.spent > 0 else {
            matchSmoked = false
            return
        }
        guard !matchSmoked else { return }
        matchSmoked = true
        let head = lighter.flameBase
        for _ in 0..<4 {
            let x = head.x + random.range(-2, 2), y = head.y + random.range(-3, 1)
            let vx = random.range(-10, 10), vy = random.range(-50, -25)
            smoke.addPuff(x: x, y: y, vx: vx, vy: vy, life: 2.2, s0: 5, s1: 46, a: 0.1, buoy: 24,
                          tuning: tuning, random: &random)
        }
    }

    /// 手指划过的地方，空气被带着走；火苗被风吹歪，风太大就灭了。
    private mutating func stir(seconds dt: Double, tuning: Tuning) {
        // 搓火轮、拖打火机的时候不算搅
        if var current = touch, current.mode != .wheel, current.mode != .lighter {
            if let last = current.swept {
                wind.sweep(from: last, to: current.point, seconds: dt, radius: tuning.stirRadius,
                           grip: tuning.stirGrip)
                let rise: Double = (last.y - current.point.y) / dt
                current.lift += (rise - current.lift) * (1 - exp(-dt / 0.05))
            }
            current.swept = current.point
            touch = current
        }
        let base = lighter.flameBase
        let air = wind.velocity(at: Vec(x: base.x, y: base.y - tuning.flameHeight * 0.4))
        lighter.gust = air.x
        // 防风的、电弧的吹不灭（blowOutSpeed 是 0）；火柴一吹就灭
        let limit = lighter.spec.blowOutSpeed
        if lighter.isLit, limit > 0, (air.x * air.x + air.y * air.y).squareRoot() > limit {
            blowOut += dt
            if blowOut > 0.12 {
                douse()
                blowOut = 0
            }
        } else {
            blowOut = 0
        }
    }

    /// 对着手机吹气：含着的那一口烟被吹出来。轻轻吹，烟又宽又厚地漫开；使劲吹，一道直直地冲上去就散了，
    /// 烟头被吹亮，攒长了的烟灰也一起吹掉（2026-12-26 改的：早先轻重只差在快慢，看着是同一口烟）。**不吹就不吐**，一直含着
    /// （2026-12-22 改的：早先含两秒半自己吐，吹不吹烟都出来，「用嘴吹」就成了摆设）；
    /// 麦克风听不出来的时候，点一下屏幕也能吐（touchBegan、letOut）。吹到一半停了，过一会儿剩下的自己吐完。
    /// 没含着烟的时候，吹气只是一阵风，把飘着的烟吹开。
    private mutating func breathe(seconds dt: Double, tuning: Tuning) {
        // 吸着的时候不听：吸气的那一阵震动会传到麦克风里，被当成吹气。
        // 防风、电弧的火开着的时候也不听：喇叭里一直嗡嗡响，也会被当成吹气（反正它们吹不灭）
        let canBlow = (phase == .ready || phase == .smoking) && !isInhaling && !lighter.hums
        var strength: Double = canBlow ? Noise.clamp(blow, 0, 1) : 0
        if var breath = held {
            breath.age += dt
            // 刚松口的那一小会儿不听（震动的余音）；过了就听，松手就接着吹的那一口也算。
            // 早先要等麦克风静下来一下才开始听：松手马上吹，整口都不算，得停下来再吹一次；周围吵的地方永远等不到。
            // 周围一直有的风声现在归 BlowGauge 管：它记着周围平常有多响，比那再响才算吹
            if breath.age < Self.deafAfterInhale {
                strength = 0
            }
            if strength > 0.02 {
                if !breath.started {
                    breath.started = true
                    blown += 1
                    exhaleStart = time
                    events.append(.blow)
                }
                breath.idle = 0
                let plume = Plume(blown: strength)
                breath.owed += breath.total / breath.duration * plume.pace * dt
                while breath.owed >= 1, breath.done < breath.total {
                    breath.owed -= 1
                    breath.done += 1
                    puffOut(plume, late: breath.done / breath.total, tuning: tuning)
                }
            } else {
                breath.idle += dt
            }
            if breath.done >= breath.total {
                held = nil
                exhaleEndTime = time
            } else if breath.started, breath.idle > tuning.holdBreath {
                // 吹到一半停了：剩下的自己吐出来。一下都没吹过的不算，接着含着
                held = breath
                letOut()
            } else {
                held = breath
            }
        }
        if strength > 0.02 {
            wind.jet(from: mouth, direction: Self.aim, speed: tuning.blowSpeed * strength,
                     reach: stage.height * 0.75, width: 36, spread: 0.22, seconds: dt)
        }
        // 气吹在烟头上：火星亮起来；使足了劲连着吹一小会儿，攒长了的烟灰也掉
        blast = strength
        hardBlow = strength > Self.hardest ? hardBlow + dt : 0
        if hardBlow >= Self.ashHolds {
            blowAshOff(tuning: tuning)
        }
    }
}

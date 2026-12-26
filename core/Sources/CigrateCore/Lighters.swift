import Foundation

/// 一个打火机的「配方」：长什么样、怎么打着、出什么样的火、火能着多久、怕不怕风。
/// 跟烟一样，打火机之间的差别都放在这份数值里（Tuning.lighter）；画法只看这里的外形（body、flame），
/// 不按打火机的名字写分支。能选的几种在下面的 LighterKind 里。
/// 原型里只有翻盖的那一个；默认值就是它，数字跟原型（Lighter 里抄的 BW、BH、LH、火苗的根、火轮）一样。
/// 位置都是离机身上沿中点多远（原型画面的单位，y 往下）。
struct LighterSpec: Codable, Equatable, Sendable {
    /// 外形：画法照这个画。
    enum Body: String, Codable, Sendable {
        /// 翻盖的金属打火机（原型的那一个）。
        case flip
        /// 塑料的一次性打火机：半透明的壳，看得见里面的液体，顶上一个金属罩。
        case plastic
        /// 防风打火机：方头方脑的金属机身，侧面一个大按钮，顶上是喷嘴。
        case torch
        /// 电弧打火机：细长的机身，翻开顶盖是四根电极。
        case arc
        /// 火柴：一盒火柴摆在那，手上拿的是一根。
        case matchbox
    }

    /// 怎么打着。
    enum Ignition: String, Codable, Sendable {
        /// 开盖，在火轮上往下搓，打着了火一直着，合上盖子才灭（翻盖）。
        case wheel
        /// 在火轮上往下搓，搓着了要一直按着，一松手就灭；按着的时候拖着手指，打火机跟着走（塑料的）。
        case wheelHold
        /// 按一下就着，再按一下灭（防风）。
        case button
        /// 开盖，按一下按钮，电弧着几秒自己灭；再按一下也灭（电弧）。
        case arc
        /// 捏住火柴在盒子侧面往下划，划着了烧一会儿就完了，下一根自己冒出来（火柴）。
        case strike
    }

    /// 火是什么样的。
    enum Flame: String, Codable, Sendable {
        /// 软软的一团，底下圆、尖朝上，会晃、会被吹歪（原型的那种）。
        case soft
        /// 喷出来的一道直火，细、硬、几乎不晃。
        case jet
        /// 没有火苗，两根电极之间交叉的两道电弧。
        case arc
    }

    var body = Body.flip
    var ignition = Ignition.wheel
    var flame = Flame.soft
    /// 机身宽，机身上沿往下多高（火柴是火柴盒的宽高）。
    var width = 78.0
    var height = 104.0
    /// 盖子高；没有盖子是 0。
    var lidHeight = 52.0
    /// 机身上沿往上还伸出去多少（合上的盖子、金属罩、喷嘴），按在这里也算按在打火机上。
    var top = 52.0
    /// 火苗的根（电弧是两道电弧交叉的地方）。火柴是离火柴头多远。
    var flameRoot = Vec(x: -6, y: -56)
    /// 火轮、按钮的中心；火柴是火柴盒侧面那条擦皮的中心（离火柴盒上沿中点多远）。
    var striker = Vec(x: 17, y: -44)
    /// 手指离它多近算按在上面；火柴是擦皮的半高。
    var strikerReach = 24.0
    /// 拖的时候离左边、右边、底下（按钮那一排）至少留多少。翻盖的盖子往左翻开，左边要留够。
    var leftRoom = 118.0
    var rightRoom = 44.0
    var bottomRoom = 106.0
    /// 平时待的地方离「机身上沿中点该在的地方」差多少。只有火柴不是 0：火柴盒摆在那，手上那一根插在盒子里。
    var restOffset = Vec(x: 0, y: 0)
    /// 风多快会把火吹灭（画面单位每秒）；0 是吹不灭。
    var blowOutSpeed = 220.0
    /// 拖着走的时候火苗往后倒、被风吹歪的倍数。
    var leanScale = 1.0
    /// 着一次能着多久（秒）；0 是一直着。
    var burnTime = 0.0
    /// 烟头离火苗中间那条线多近算在烤。
    var heatReach = 22.0
}

/// 能选的几类打火机。每一类是一份 LighterSpec，加上在调参面板那份火苗参数上改几处（高矮粗细、好不好打着、烤多久）。
enum LighterKind: String, CaseIterable, Codable, Sendable {
    /// 翻盖的金属打火机（原型的那一个）。
    case flip
    /// 塑料的一次性打火机：搓着了要按住，一松手就灭。
    case plastic
    /// 防风打火机：按一下就是一道蓝色的直火，吹不灭。
    case torch
    /// 电弧打火机：没有火，两道紫色的电弧，着几秒自己停。
    case arc
    /// 火柴：在盒子侧面划着，一根烧十几秒。
    case match

    /// 这一类的样子和手感。
    var spec: LighterSpec {
        switch self {
        case .flip:
            return LighterSpec()
        case .plastic:
            return LighterSpec(body: .plastic, ignition: .wheelHold, flame: .soft, width: 50, height: 124, lidHeight: 0,
                               top: 34, flameRoot: Vec(x: -5, y: -31), striker: Vec(x: 11, y: -22), strikerReach: 22,
                               leftRoom: 40, rightRoom: 34, bottomRoom: 126, blowOutSpeed: 200, leanScale: 1.1,
                               heatReach: 20)
        case .torch:
            return LighterSpec(body: .torch, ignition: .button, flame: .jet, width: 60, height: 110, lidHeight: 0,
                               top: 36, flameRoot: Vec(x: 0, y: -35), striker: Vec(x: 33, y: 26), strikerReach: 20,
                               leftRoom: 44, rightRoom: 48, bottomRoom: 112, blowOutSpeed: 0, leanScale: 0.2,
                               heatReach: 15)
        case .arc:
            return LighterSpec(body: .arc, ignition: .arc, flame: .arc, width: 44, height: 116, lidHeight: 32,
                               top: 32, flameRoot: Vec(x: 0, y: -18), striker: Vec(x: 0, y: 36), strikerReach: 16,
                               leftRoom: 70, rightRoom: 32, bottomRoom: 118, blowOutSpeed: 0, leanScale: 0,
                               burnTime: 9, heatReach: 16)
        case .match:
            return LighterSpec(body: .matchbox, ignition: .strike, flame: .soft, width: 96, height: 60, lidHeight: 0,
                               top: 0, flameRoot: Vec(x: 0, y: -3), striker: Vec(x: 53, y: 33), strikerReach: 26,
                               leftRoom: 24, rightRoom: 40, bottomRoom: 76, restOffset: Vec(x: -14, y: -52),
                               blowOutSpeed: 120, leanScale: 1.3, burnTime: 16, heatReach: 18)
        }
    }

    /// 把 base 改成这一类打火机：换上它的样子和手感，火苗的高矮粗细、好不好打着乘倍数
    /// （调参面板里调过的火苗，每一类都跟着变）。翻盖的就是 base 本身。
    func apply(to base: Tuning) -> Tuning {
        var t = base
        t.lighter = spec
        switch self {
        case .flip:
            break
        case .plastic:
            // 小一点的火，偏橙
            t.flameHeight *= 0.8
            t.flameWidth *= 0.82
        case .torch:
            // 一道又高又细的直火，几乎不晃；火力猛，烤得快；一按准着
            t.flameHeight *= 1.25
            t.flameWidth *= 0.6
            t.flameFlicker *= 0.45
            t.igniteChance = min(1, t.igniteChance * 1.3)
            t.lightTime *= 0.45
        case .arc:
            // 电弧不看运气，烤得也快
            t.igniteChance = 1
            t.lightTime *= 0.6
        case .match:
            // 火柴的火小一点、晃得厉害；划一下不一定着
            t.flameHeight *= 0.72
            t.flameWidth *= 0.95
            t.flameFlicker *= 1.4
            t.igniteChance *= 0.8
            t.lightTime *= 1.3
        }
        return t
    }

    /// 这一类能选的外壳（第一个是默认的）。
    var skins: [LighterSkin] {
        LighterSkin.allCases.filter { $0.kind == self }
    }
}

/// 火的颜色：在选款的面板里能换。自然是每一类打火机本来的颜色（火苗是橙黄的，防风的是蓝的，电弧是紫的）。
enum FlameTint: String, CaseIterable, Codable, Sendable {
    case natural
    /// 冰蓝。
    case ice
    /// 翠绿（像烧铜）。
    case emerald
    /// 紫。
    case violet
    /// 赤红。
    case crimson
    /// 彩虹：颜色一直在慢慢转。
    case rainbow

    /// 这种颜色的火在 time 这一刻的几层颜色。style 是火的样子（自然色每一种不一样）。
    func colors(for style: LighterSpec.Flame, time: Double) -> FlameColors {
        switch self {
        case .natural:
            switch style {
            case .soft: return .candle
            case .jet: return FlameColors(main: (80, 150, 255), deep: (40, 60, 235))
            case .arc: return FlameColors(main: (175, 125, 255), deep: (110, 60, 255))
            }
        case .ice: return FlameColors(main: (95, 185, 255), deep: (40, 90, 255))
        case .emerald: return FlameColors(main: (60, 235, 150), deep: (20, 150, 120))
        case .violet: return FlameColors(main: (185, 105, 255), deep: (110, 50, 230))
        case .crimson: return FlameColors(main: (255, 72, 92), deep: (190, 20, 70))
        case .rainbow:
            // 一圈大概八秒；底下的颜色比上面的走前一点
            let hue: Double = (time * 0.12).truncatingRemainder(dividingBy: 1)
            return FlameColors(main: Self.rainbow(hue, saturation: 0.82),
                               deep: Self.rainbow(hue + 0.09, saturation: 0.92))
        }
    }

    /// 「变了颜色的火」（Oddity.strangeFlame）变成哪一种：跟本来的差得远的，一眼看得出变了。
    /// 彩虹的本来就一直在变，变不出来，是 nil。
    var stranger: FlameTint? {
        switch self {
        case .natural, .violet: .emerald
        case .emerald: .violet
        case .ice: .crimson
        case .crimson: .ice
        case .rainbow: nil
        }
    }

    /// 色相 hue（0...1 转一圈）、饱和度 saturation、最亮的颜色，0...255。烟雾的彩虹也用它。
    static func rainbow(_ hue: Double, saturation: Double) -> (Double, Double, Double) {
        let h: Double = (hue - hue.rounded(.down)) * 6
        let sector = Int(h) % 6
        let f: Double = h - h.rounded(.down)
        let p: Double = 1 - saturation, q: Double = 1 - saturation * f, t: Double = 1 - saturation * (1 - f)
        let rgb: (Double, Double, Double)
        switch sector {
        case 0: rgb = (1, t, p)
        case 1: rgb = (q, 1, p)
        case 2: rgb = (p, 1, t)
        case 3: rgb = (p, q, 1)
        case 4: rgb = (t, p, 1)
        default: rgb = (1, p, q)
        }
        return (rgb.0 * 255, rgb.1 * 255, rgb.2 * 255)
    }
}

/// 一团火里的几层颜色（0...255 加不透明度），画火苗、喷火、电弧和火光都用这一份。
/// 自然色的软火苗（candle）就是原型 drawFlame 里写死的那几个颜色。
struct FlameColors: Equatable, Sendable {
    struct Shade: Equatable, Sendable {
        var r: Double
        var g: Double
        var b: Double
        var a: Double

        init(_ r: Double, _ g: Double, _ b: Double, _ a: Double) {
            self.r = r
            self.g = g
            self.b = b
            self.a = a
        }

        /// 往 other 那边走 share 那么多（0 是自己，1 是它）。
        func mixed(with other: Shade, share: Double) -> Shade {
            Shade(Noise.lerp(r, other.r, share), Noise.lerp(g, other.g, share), Noise.lerp(b, other.b, share),
                  Noise.lerp(a, other.a, share))
        }
    }

    /// 外焰从根到尖：根上一点蓝，往上越来越亮，到尖淡没。
    var root: Shade
    var low: Shade
    var mid: Shade
    var high: Shade
    var tip: Shade
    /// 内焰从根到尖。
    var coreRoot: Shade
    var core: Shade
    var coreTip: Shade
    /// 一圈光晕：中间、半腰、最外面。
    var glow: Shade
    var glowMid: Shade
    var glowEdge: Shade
    /// 火苗边上那一圈糊开的光。
    var halo: Shade

    /// 原型的火苗。
    static let candle = FlameColors(
        root: Shade(70, 120, 255, 0.55), low: Shade(255, 150, 40, 0.92), mid: Shade(255, 196, 80, 0.95),
        high: Shade(255, 225, 140, 0.75), tip: Shade(255, 235, 170, 0),
        coreRoot: Shade(120, 170, 255, 0.75), core: Shade(255, 246, 220, 0.95), coreTip: Shade(255, 255, 255, 0),
        glow: Shade(255, 150, 60, 0.30), glowMid: Shade(255, 110, 30, 0.10), glowEdge: Shade(255, 110, 30, 0),
        halo: Shade(255, 160, 50, 0.9))

    init(root: Shade, low: Shade, mid: Shade, high: Shade, tip: Shade, coreRoot: Shade, core: Shade, coreTip: Shade,
         glow: Shade, glowMid: Shade, glowEdge: Shade, halo: Shade) {
        self.root = root
        self.low = low
        self.mid = mid
        self.high = high
        self.tip = tip
        self.coreRoot = coreRoot
        self.core = core
        self.coreTip = coreTip
        self.glow = glow
        self.glowMid = glowMid
        self.glowEdge = glowEdge
        self.halo = halo
    }

    /// 往另一种火的颜色走 share 那么多（0 是自己，1 是它）：火苗变颜色的时候一层一层地换过去。
    func mixed(with other: FlameColors, share: Double) -> FlameColors {
        FlameColors(root: root.mixed(with: other.root, share: share), low: low.mixed(with: other.low, share: share),
                    mid: mid.mixed(with: other.mid, share: share), high: high.mixed(with: other.high, share: share),
                    tip: tip.mixed(with: other.tip, share: share),
                    coreRoot: coreRoot.mixed(with: other.coreRoot, share: share),
                    core: core.mixed(with: other.core, share: share),
                    coreTip: coreTip.mixed(with: other.coreTip, share: share),
                    glow: glow.mixed(with: other.glow, share: share),
                    glowMid: glowMid.mixed(with: other.glowMid, share: share),
                    glowEdge: glowEdge.mixed(with: other.glowEdge, share: share),
                    halo: halo.mixed(with: other.halo, share: share))
    }

    /// 照一个主色（main）和根上的深色（deep）配出整团火：越往上、越往里越接近白。
    init(main: (Double, Double, Double), deep: (Double, Double, Double)) {
        func mix(_ white: Double, _ alpha: Double) -> Shade {
            Shade(main.0 + (255 - main.0) * white, main.1 + (255 - main.1) * white, main.2 + (255 - main.2) * white,
                  alpha)
        }
        self.init(root: Shade(deep.0, deep.1, deep.2, 0.6), low: mix(0, 0.92), mid: mix(0.35, 0.95),
                  high: mix(0.62, 0.78), tip: mix(0.8, 0), coreRoot: mix(0.35, 0.8), core: mix(0.88, 0.96),
                  coreTip: Shade(255, 255, 255, 0), glow: mix(0.1, 0.32), glowMid: Shade(main.0, main.1, main.2, 0.11),
                  glowEdge: Shade(main.0, main.1, main.2, 0), halo: mix(0.15, 0.9))
    }
}

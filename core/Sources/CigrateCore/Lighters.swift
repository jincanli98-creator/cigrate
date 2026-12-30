import Foundation

/// 打火机。2026-12-30 起只有翻盖的：用户说塑料的、防风的那些都不要（电弧的、火柴一起拿掉了），全部做成翻盖的，
/// 靠料子分（LighterStuff）：龙鳞、苔藓、熔岩……高低是真的，光走上去有凹凸。
/// 尺寸都是厘米，从机身上沿的正中量起：x 往右、y 往上、z 朝着眼睛的反面。数字照小样（prototype/close/kit.js 的 LIGHTER）：
/// 改一边要改另一边。
enum Lighter {
    /// 火从哪冒；火轮在哪。
    static let root = V3(-0.12, 1.22, 0)
    static let wheel = V3(1.24, 0.92, 0)
    /// 外皮对着机身哪一块：左上角、宽、高；绕机身一圈多长（多出来的那一条是侧面）。
    static let skin = V4(-1.9, 2.2, 3.8, 6)
    static let round = 4.914
    /// 开着盖子整个装得下的盒子：正中、半宽、半高；合着的。
    static let openBox = V4(-1.98, 0.28, 4.13, 4.23)
    static let shutBox = V4(0, -0.8, 2.14, 3.16)
    /// 盖子翻开多少（弧度）。
    static let lid = 1.9
    /// 火多高（画面的单位，离眼睛十五厘米那么近的时候）。
    static let flame = 168.0
    /// 没点着的时候站在哪：火的根在画面上哪（x 从正中算）、画成真的几成大、歪多少。整个都在画面里，站在烟的左下边。
    static let rest = V4(-26, 556, 0.82, 0.02)
    /// 手指离火轮多近算按着。
    static let reach = 32.0
    /// 打一下有几成着（连着两下没着，第三下一定着）；打了以后隔多久火才起来。
    static let luck = 0.72
    static let fuse = 0.11
    /// 没有手指、自己来的时候：第几秒开盖、第几秒打。
    static let opens = 0.30
    static let strikes = 0.85
    /// 举着点给人看的时候（换一款、自己做）：几秒开盖、几秒搓、几秒有火。
    static let showOpens = 0.34
    static let showStrikes = [0.80, 1.12]
    static let showLights = 1.12
}

/// 火柴：一个立着的盒子，里头一根根红头的。照小样写（kit.js 的 MATCH、close.js 的 BOX、SLOT、HOLD、UPRIGHT）：改一边要改另一边。
/// 跟打火机排在一起选，状态也跟打火机用同一套（CloseScene 里 lid 是抽屉推开几成，at 是火柴头在画面上哪）。
enum Matchbox {
    /// 盒子的半宽、半高、半厚（厘米）；抽屉往上推出来多少；一根火柴多长。
    static let half = V3(1.8, 2.8, 0.75)
    static let slide = 1.75
    static let stick = 4.6
    /// 右边侧面那条擦皮划得着的一段：从盒子正中往上量，上头、下头。
    static let strip = V2(2.25, -2.2)
    /// 画成真的几成大。
    static let big = 0.86
    /// 盒子正中在画面上哪、侧过来多少：侧着一点，才看得见右边的擦皮。
    static let place = V3(-72, 636, 0.36)
    /// 抽的是抽屉里哪一根（离盒子上沿的正中多远）；前排抽走了第几根（着色器 box 的 uGap）。
    static let slot = V3(0.703, -0.428, 0.207)
    static let gap = 2.0
    /// 捏在手上歪多少：没着的斜着，头挨着擦皮；着了就竖起来。
    static let lean = -0.52
    static let upright = 0.06
    /// 火多高（跟 Lighter.flame 一样量）；一根烧多久（秒）；一秒往下烧几厘米、最多烧到哪。
    static let flame = 150.0
    static let lasts = 15.0
    static let burn = 0.115
    static let burnt = 1.75
    /// 挨着擦皮划过这么长（画面的单位）算擦一下；离擦皮这么近才算挨着。
    static let stroke = 34.0
    static let near = 36.0
}

/// 打火机的料子。画法在着色器的 stuff（颜色、高低）、relief（凹凸）、flip（打光）里，换款的时候算一遍存着。
/// 名字存在自己做的打火机里（LighterShape.stuff），别改；新的只往后加。
enum LighterStuff: String, Codable, CaseIterable, Sendable {
    /// 光面的：整张外皮都是画上去的（颜色、花纹、字、照片），金属几成、糙几成自己定。
    case plain
    /// 雾面钢：刷出来的细纹，几块磨花了的地方。
    case steel
    /// 幻彩：转一下颜色就变。
    case spectrum
    /// 龙鳞：一片压一片，正中一道脊。
    case dragon
    /// 苔藓。
    case moss
    /// 流彩：几种颜色搅在一起，上面一层厚厚的树脂。
    case resin
    /// 熔岩：黑石头，缝里透着火光。
    case lava
    /// 锤纹：一锤一个坑。
    case hammered
    /// 花纹钢：一层一层叠着锻出来的。
    case folded
    /// 冰裂。
    case ice
    /// 金缮：漆面裂了，用金补上。
    case mended
    /// 雨滴。
    case dew
    /// 海浪纹：一层压一层，金线鼓起来。
    case waves

    /// 着色器里是第几种。
    var code: Double {
        switch self {
        case .plain: 0
        case .steel: 1
        case .spectrum: 2
        case .dragon: 3
        case .moss: 4
        case .resin: 5
        case .lava: 6
        case .hammered: 7
        case .folded: 8
        case .ice: 9
        case .mended: 10
        case .dew: 11
        case .waves: 12
        }
    }

    /// 有几样颜色能换（LighterShape 的 base、second、third）。
    var colors: Int {
        switch self {
        case .plain: 1
        case .steel, .spectrum, .dragon, .lava, .hammered, .folded, .mended, .waves: 2
        case .moss, .resin, .ice, .dew: 3
        }
    }

    /// 最高的地方鼓出来多少厘米；0 是平的，光不用一步一步走上去。
    var rise: Double {
        switch self {
        case .plain, .steel, .spectrum, .folded: 0
        case .dragon, .ice: 0.22
        case .moss: 0.26
        case .resin: 0.19
        case .lava: 0.15
        case .hammered: 0.08
        case .mended: 0.06
        case .dew: 0.10
        case .waves: 0.09
        }
    }

    /// 几样光：幻彩几成、上面罩的一层清漆多亮、缝里透着火光、毛茸茸的。
    var finish: V4 {
        switch self {
        case .plain, .steel, .dragon, .hammered, .folded: V4(0, 0, 0, 0)
        case .spectrum: V4(1, 0.25, 0, 0)
        case .moss: V4(0, 0, 0, 1)
        case .resin: V4(0, 2.2, 0, 0)
        case .lava: V4(0, 0, 1, 0)
        case .ice: V4(0, 0.55, 0, 0)
        case .mended, .waves: V4(0, 0.8, 0, 0)
        case .dew: V4(0, 0.6, 0, 0)
        }
    }
}

/// 火的颜色：在选款的面板里能换，颜色到底是多少在 Kit.swift（fire）。本色是橙黄的火苗。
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
}

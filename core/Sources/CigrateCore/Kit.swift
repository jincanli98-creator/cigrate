import Foundation

// 近景里的烟和打火机长什么样：一款是一份数据，尺寸都是厘米。现成的几种、自己做的（OwnThings）都是同一种数据，
// 画法只看数据，不看名字。数字照小样（prototype/close/kit.js）：改一边要改另一边。

/// 印在外皮上的花纹。
enum Motif: String, Codable, CaseIterable, Sendable {
    case plain
    /// 从一种颜色慢慢变成另一种。
    case fade
    case stripes
    case diamonds
    case dots
    case waves
    case stars
    case marble
    // 下面三样只有现成的外壳上有
    /// 烧出来的蓝紫金。
    case titanium
    /// 一道道细刻线。
    case pins
    /// 正中一朵火焰。
    case flame

    /// 铺满一面的。别的只在正中，或者转过边去也是一个样。
    var isFull: Bool {
        switch self {
        case .stripes, .diamonds, .dots, .waves, .stars, .marble: true
        case .plain, .fade, .titanium, .pins, .flame: false
        }
    }

    /// 自己做的时候能挑的几样。
    static let makeable: [Motif] = [.plain, .fade, .stripes, .diamonds, .dots, .waves, .stars, .marble]
}

/// 外皮上印的东西：花纹、几个字、一张照片。
struct Print: Codable, Equatable, Sendable {
    /// 字最多几个。
    static let longest = 12

    var motif = Motif.plain
    /// 花纹的颜色，0xRRGGBB。
    var color: UInt32 = 0xD9B45F
    /// 花纹和字是烫上去的金属，会反光。
    var isFoil = false
    var text = ""
    /// 字的颜色。
    var ink: UInt32 = 0x2A2A2E
    /// 照片存在手机上的文件名（Photos 文件夹里）；没有照片是 nil。
    var photo: String?
    /// 照片放大几倍，看的是哪一处（0...1）。
    var zoom = 1.0
    var cx = 0.5
    var cy = 0.5

    init(motif: Motif = .plain, color: UInt32 = 0xD9B45F, isFoil: Bool = false, text: String = "",
         ink: UInt32 = 0x2A2A2E, photo: String? = nil) {
        self.motif = motif
        self.color = color
        self.isFoil = isFoil
        self.text = text
        self.ink = ink
        self.photo = photo
    }

    /// 少了的键用默认值：以后加了新的几样，以前做的也读得出来。
    init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        motif = Motif(rawValue: try values.decodeIfPresent(String.self, forKey: .motif) ?? "") ?? .plain
        color = try values.decodeIfPresent(UInt32.self, forKey: .color) ?? color
        isFoil = try values.decodeIfPresent(Bool.self, forKey: .isFoil) ?? isFoil
        text = String((try values.decodeIfPresent(String.self, forKey: .text) ?? text).prefix(Self.longest))
        ink = try values.decodeIfPresent(UInt32.self, forKey: .ink) ?? ink
        photo = try values.decodeIfPresent(String.self, forKey: .photo)
        zoom = K.clamp(try values.decodeIfPresent(Double.self, forKey: .zoom) ?? zoom, 1, 4)
        cx = K.clamp(try values.decodeIfPresent(Double.self, forKey: .cx) ?? cx)
        cy = K.clamp(try values.decodeIfPresent(Double.self, forKey: .cy) ?? cy)
    }

    /// 什么都没印。
    var isBlank: Bool {
        motif == .plain && text.isEmpty && photo == nil
    }
}

/// 一根烟：多粗多长、纸是什么颜色、滤嘴什么样、印着什么；还有它的手感。
struct CigaretteShape: Codable, Equatable, Sendable {
    enum Filter: String, Codable, Sendable {
        /// 软木纹的水松纸。
        case cork
        /// 纸包的，什么颜色都行。
        case paper
        /// 没有滤嘴：整根是茄衣。
        case leaf
    }

    /// 自己做的时候能做多细、多粗、多短、多长。
    static let radii: ClosedRange<Double> = 0.20...0.64
    static let lengths: ClosedRange<Double> = 7.0...9.6

    var radius = 0.40
    /// 从嘴到火头多长，其中滤嘴多长。
    var length = 8.3
    var filterLength = 2.55
    var paper: UInt32 = 0xF0EDE4
    var filter = Filter.cork
    var filterColor: UInt32 = 0xC59B65
    /// 滤嘴接缝上的一道细环；没有是 nil。
    var trim: UInt32?
    /// 滤嘴上一圈透气的小孔。
    var isPerforated = true
    /// 手卷的：纸薄，透出烟丝，有一道粘缝。（不画拧起来的纸头：那样像大麻烟卷，审核 1.4.3 连毒品一起管。）
    var isRolled = false
    /// 雪茄上套的那一圈纸；没有是 nil。
    var band: UInt32?
    /// 纸上印着一行小字 NOT A CIG。
    var hasMark = false
    /// 滤嘴里有一颗爆珠。
    var hasCapsule = false
    var print = Print()
    /// 手感：细烟多粗、吐的烟多浓、烧得多快、要烤多久。1 是普通的。
    var wisp = 1.0
    var puff = 1.0
    var burn = 1.0
    var light = 1.0

    var isLeaf: Bool {
        filter == .leaf
    }

    init(radius: Double = 0.40, length: Double = 8.3, filterLength: Double = 2.55, paper: UInt32 = 0xF0EDE4,
         filter: Filter = .cork, filterColor: UInt32 = 0xC59B65, trim: UInt32? = nil, isPerforated: Bool = true,
         isRolled: Bool = false, band: UInt32? = nil, hasMark: Bool = false, print: Print = Print(),
         wisp: Double = 1, puff: Double = 1, burn: Double = 1, light: Double = 1) {
        self.radius = radius
        self.length = length
        self.filterLength = filterLength
        self.paper = paper
        self.filter = filter
        self.filterColor = filterColor
        self.trim = trim
        self.isPerforated = isPerforated
        self.isRolled = isRolled
        self.band = band
        self.hasMark = hasMark
        self.print = print
        self.wisp = wisp
        self.puff = puff
        self.burn = burn
        self.light = light
    }

    init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func number(_ key: CodingKeys, _ usual: Double, _ range: ClosedRange<Double>) throws -> Double {
            K.clamp(try values.decodeIfPresent(Double.self, forKey: key) ?? usual, range.lowerBound, range.upperBound)
        }
        radius = try number(.radius, radius, Self.radii)
        length = try number(.length, length, Self.lengths)
        filterLength = try number(.filterLength, filterLength, 1...3)
        paper = try values.decodeIfPresent(UInt32.self, forKey: .paper) ?? paper
        filter = Filter(rawValue: try values.decodeIfPresent(String.self, forKey: .filter) ?? "") ?? filter
        filterColor = try values.decodeIfPresent(UInt32.self, forKey: .filterColor) ?? filterColor
        trim = try values.decodeIfPresent(UInt32.self, forKey: .trim)
        isPerforated = try values.decodeIfPresent(Bool.self, forKey: .isPerforated) ?? isPerforated
        isRolled = try values.decodeIfPresent(Bool.self, forKey: .isRolled) ?? isRolled
        band = try values.decodeIfPresent(UInt32.self, forKey: .band)
        hasMark = try values.decodeIfPresent(Bool.self, forKey: .hasMark) ?? hasMark
        hasCapsule = try values.decodeIfPresent(Bool.self, forKey: .hasCapsule) ?? hasCapsule
        print = try values.decodeIfPresent(Print.self, forKey: .print) ?? print
        wisp = try number(.wisp, wisp, 0.3...2)
        puff = try number(.puff, puff, 0.3...2)
        burn = try number(.burn, burn, 0.4...2)
        light = try number(.light, light, 0.4...2.5)
    }

    /// 改了粗细以后，手感跟着变：越粗烟越浓、烧得越慢、烤得越久（照现成那几种的数连成一条线）。
    mutating func feelLikeItsSize() {
        let u: Double = K.clamp((radius - 0.215) / (0.64 - 0.215))
        let thin: Double = K.clamp((0.40 - radius) / 0.185), thick: Double = K.clamp((radius - 0.40) / 0.24)
        wisp = 1 - 0.3 * thin + 0.5 * thick
        puff = 1 - 0.3 * thin + 0.35 * thick
        burn = K.mix(1.25, 0.62, u)
        light = K.mix(0.8, 1.5, u)
    }
}

/// 火是什么样的。
enum Fire: Int, Sendable {
    /// 软软的一团，会晃、会被吹歪。
    case soft = 0
    /// 喷出来的一道直火。
    case jet = 1
    /// 没有火苗，两道交叉的电弧。
    case arc = 2
}

/// 一个打火机：哪一类、外壳什么颜色什么料、印着什么。
struct LighterShape: Codable, Equatable, Sendable {
    var kind = LighterKind.flip
    /// 外壳的颜色（塑料的是塑料的颜色，火柴是盒子的颜色）。
    var base: UInt32 = 0xCFCECA
    /// 金属几成：1 是镜面的金属，0 是漆。
    var metal = 1.0
    /// 有多毛糙：0 是镜面，1 是磨砂。
    var matte = 0.0
    /// 塑料打火机顶上的金属罩。
    var cap: UInt32 = 0xD9D6D0
    /// 按钮、压杆、指示灯、火柴头的颜色。
    var accent: UInt32 = 0x2A2A2E
    /// 上下各两道镶边；没有是 nil。
    var trim: UInt32?
    var print = Print()

    /// 花纹铺满的、印了照片的：顶上、底下接着正面的边折过去，像包书皮。别的就是边上的颜色。
    var isWrapped: Bool {
        print.photo != nil || print.motif.isFull
    }

    init(kind: LighterKind = .flip, base: UInt32 = 0xCFCECA, metal: Double = 1, matte: Double = 0,
         cap: UInt32 = 0xD9D6D0, accent: UInt32 = 0x2A2A2E, trim: UInt32? = nil, print: Print = Print()) {
        self.kind = kind
        self.base = base
        self.metal = metal
        self.matte = matte
        self.cap = cap
        self.accent = accent
        self.trim = trim
        self.print = print
    }

    init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        kind = LighterKind(rawValue: try values.decodeIfPresent(String.self, forKey: .kind) ?? "") ?? kind
        base = try values.decodeIfPresent(UInt32.self, forKey: .base) ?? base
        metal = K.clamp(try values.decodeIfPresent(Double.self, forKey: .metal) ?? metal)
        matte = K.clamp(try values.decodeIfPresent(Double.self, forKey: .matte) ?? matte)
        cap = try values.decodeIfPresent(UInt32.self, forKey: .cap) ?? cap
        accent = try values.decodeIfPresent(UInt32.self, forKey: .accent) ?? accent
        trim = try values.decodeIfPresent(UInt32.self, forKey: .trim)
        print = try values.decodeIfPresent(Print.self, forKey: .print) ?? print
    }
}

/// 一类打火机的身子：火从哪冒、外壳那张图贴在哪一块、整个装得下多大的盒子（厘米，从机身上沿的正中量起）。
struct LighterBuild: Sendable {
    /// 火的根。
    let root: V3
    /// 外壳那张图对着机身哪一块：左上角、宽、高。
    let skin: V4
    /// 机身的圆角多大、半边多厚（跟着色器里搭的一样）。
    let edge: V2
    /// 整个装得下的盒子：正中、半宽、半高。
    let box: V4
    /// 盖子翻开多少（弧度）；没有盖子是 0。
    let lid: Double
    /// 火多高（画面的单位，离眼睛十五厘米那么近的时候）。
    let flame: Double
    let fire: Fire

    /// 侧面那一条有多宽：顺着圆角量，从正面的边到背面的边。
    var side: Double {
        2 * edge.y - 0.8584 * edge.x
    }
}

/// 自己动手点的时候，这一类是什么手感（怎么走的在 CloseScene 的「点火」里）。
struct LighterFeel: Sendable {
    /// 火轮、按钮在机身上哪儿（厘米，从机身上沿的正中量起）；手指离它多近算按着。防风的点哪儿都行，火柴是划的，没有这一样。
    var wheel: V3?
    var reach = 30.0
    /// 打一下有几成着（连着两下没着，第三下一定着）；打了以后隔多久火才起来。
    var luck = 1.0
    var fuse = 0.05
    /// 烤着一根烟要多久，是翻盖的几倍；着多久自己灭（电弧到时间了，火柴烧到头了），nil 是一直着。
    var slow = 1.0
    var lasts: Double?
    /// 没有手指、自己来的时候：第几秒开盖、第几秒打（火柴是第几秒开始划）。
    var opens: Double?
    var strikes = 0.45
}

/// 举着点给人看的时候（换一款、自己做）每一类怎么打着：几秒开盖、几秒搓、几秒有火。没有的那一步是 nil。
/// 真的点烟是手指自己来的，在 CloseScene 的「点火」里。
struct LighterMoves: Sendable {
    var open: Double?
    var strikes: [Double] = []
    var press: Double?
    /// 火柴从几秒开始划。
    var scrape: Double?
    var on: Double
}

extension LighterKind {
    var build: LighterBuild {
        switch self {
        case .flip:
            LighterBuild(root: V3(-0.12, 1.22, 0), skin: V4(-1.88, 1.93, 3.76, 7.3), edge: V2(0.22, 0.64),
                         box: V4(-2.1, -0.58, 4.1, 4.95), lid: 2.05, flame: 168, fire: .soft)
        case .plastic:
            LighterBuild(root: V3(-0.34, 0.98, 0), skin: V4(-1.24, 0, 2.48, 6.2), edge: V2(0.56, 0.62),
                         box: V4(0, -2.6, 1.5, 3.8), lid: 0, flame: 146, fire: .soft)
        case .torch:
            LighterBuild(root: V3(-0.22, 0.70, 0), skin: V4(-1.52, 0.06, 3.04, 6.6), edge: V2(0.24, 0.76),
                         box: V4(0, -2.8, 1.85, 3.9), lid: 0, flame: 156, fire: .jet)
        case .arc:
            LighterBuild(root: V3(0, 0.62, 0), skin: V4(-1.10, 1.43, 2.20, 7.5), edge: V2(0.17, 0.58),
                         box: V4(-1.2, -1.98, 2.5, 4.2), lid: 1.95, flame: 60, fire: .arc)
        case .match:
            LighterBuild(root: V3(0, 0.10, 0), skin: V4(-2.55, 1.72, 5.1, 3.44), edge: V2(0.05, 0.62),
                         box: V4(0, -2.32, 0.7, 2.75), lid: 0, flame: 138, fire: .soft)
        }
    }

    /// 没点着的时候站在哪：火的根在画面上哪（x 从正中算）、画成真的几成大、歪多少。整个打火机都在画面里，站在烟的左下边。
    var rest: V4 {
        switch self {
        case .flip: V4(-50, 540, 0.75, 0.02)
        case .plastic: V4(-86, 540, 0.82, 0.02)
        case .torch: V4(-84, 546, 0.80, 0.02)
        case .arc: V4(-78, 540, 0.84, 0.02)
        case .match: V4(-56, 584, 0.88, 0.50)
        }
    }

    var feel: LighterFeel {
        switch self {
        case .flip: LighterFeel(wheel: V3(1.24, 0.92, 0), luck: 0.72, fuse: 0.11, opens: 0.30, strikes: 0.85)
        case .plastic: LighterFeel(wheel: V3(0.64, 0.56, 0), luck: 0.72, fuse: 0.11)
        case .torch: LighterFeel(luck: 0.92, slow: 0.5)
        case .arc: LighterFeel(wheel: V3(0, -1.45, 0.6), reach: 24, slow: 0.65, lasts: 9, opens: 0.30, strikes: 0.85)
        case .match: LighterFeel(luck: 0.62, slow: 1.2, lasts: 15.8, strikes: 0.30)
        }
    }

    var moves: LighterMoves {
        switch self {
        case .flip: LighterMoves(open: 0.34, strikes: [0.80, 1.12], on: 1.12)
        case .plastic: LighterMoves(strikes: [0.44, 0.82], on: 0.82)
        case .torch: LighterMoves(press: 0.60, on: 0.63)
        case .arc: LighterMoves(open: 0.34, press: 0.82, on: 0.86)
        case .match: LighterMoves(scrape: 0.26, on: 0.47)
        }
    }

    /// 有盖子的（翻盖、电弧）。
    var hasLid: Bool {
        build.lid > 0
    }

    /// 单独摆出来、盖子合着的时候，整个装得下的盒子（火柴是那一盒）：正中、半宽、半高。
    var shut: V4 {
        switch self {
        case .flip: V4(0, -1.7, 2.0, 3.95)
        case .arc: V4(0, -2.33, 1.2, 4.0)
        case .match: V4(0, 0, 2.7, 1.9)
        case .plastic, .torch: build.box
        }
    }
}

extension CigaretteKind {
    /// 这一种烟的样子和手感。
    var shape: CigaretteShape {
        switch self {
        case .regular:
            CigaretteShape(hasMark: true)
        case .slim:
            CigaretteShape(radius: 0.285, length: 9.0, filterLength: 2.5, paper: 0xF1EEE6, filter: .paper,
                           filterColor: 0xF1EEE6, trim: 0xD9B866, wisp: 0.85, puff: 0.85, burn: 1.12, light: 0.9)
        case .superslim:
            CigaretteShape(radius: 0.215, length: 9.4, filterLength: 2.4, paper: 0xF5F2EC, filter: .paper,
                           filterColor: 0xF2EBE6, trim: 0xD3A28C, wisp: 0.7, puff: 0.7, burn: 1.25, light: 0.8)
        case .wide:
            CigaretteShape(radius: 0.50, length: 8.0, filterLength: 2.6, hasMark: true, wisp: 1.15, puff: 1.15,
                           burn: 0.9, light: 1.1)
        case .black:
            CigaretteShape(paper: 0x1E1D21, filter: .paper, filterColor: 0x131315, trim: 0xC9A04E,
                           isPerforated: false)
        case .rolled:
            CigaretteShape(radius: 0.33, length: 7.6, filterLength: 1.6, paper: 0xEDE6D6, filter: .paper,
                           filterColor: 0xF6F3EC, isPerforated: false, isRolled: true, wisp: 0.95, burn: 1.15,
                           light: 0.9)
        case .cigarillo:
            CigaretteShape(radius: 0.37, length: 8.4, filterLength: 2.4, paper: 0x4B2F1C, filter: .leaf,
                           isPerforated: false, band: 0x1F3B2E, wisp: 1.25, puff: 1.2, burn: 0.7, light: 1.3)
        case .cigar:
            CigaretteShape(radius: 0.64, length: 8.6, filterLength: 2.9, paper: 0x6B4426, filter: .leaf,
                           isPerforated: false, band: 0xA3221E, wisp: 1.6, puff: 1.4, burn: 0.55, light: 1.7)
        }
    }
}

extension LighterSkin {
    /// 这一种外壳的样子。
    var shape: LighterShape {
        let gold: UInt32 = 0xD4AF5A
        switch self {
        case .chrome:
            return LighterShape()
        case .brass:
            return LighterShape(base: 0xD9AE56)
        case .black:
            return LighterShape(base: 0x16171A, metal: 0.12)
        case .burgundy:
            return LighterShape(base: 0xA3202F, metal: 0.72)
        case .midnight:
            return LighterShape(base: 0x24489A, metal: 0.72)
        case .chromeFlame:
            return LighterShape(print: Print(motif: .flame, color: 0x3C3D41))
        case .blackDiamonds:
            return LighterShape(base: 0x16171A, metal: 0.12, print: Print(motif: .diamonds, isFoil: true))
        case .brassStripes:
            return LighterShape(base: 0xD9AE56, print: Print(motif: .pins, color: 0x6A4A1A))
        case .plasticRed:
            return LighterShape(kind: .plastic, base: 0xE8332C, metal: 0)
        case .plasticBlue:
            return LighterShape(kind: .plastic, base: 0x3E86EE, metal: 0, accent: 0xE4E4E8)
        case .plasticSmoke:
            return LighterShape(kind: .plastic, base: 0x8A93A0, metal: 0, cap: 0x4A4D54, accent: 0xE0592A)
        case .torchGunmetal:
            return LighterShape(kind: .torch, base: 0x5A5F69, metal: 0.85, accent: 0xD0352E)
        case .torchBlackGold:
            return LighterShape(kind: .torch, base: 0x1B1C20, metal: 0.25, accent: gold, trim: gold)
        case .torchTitanium:
            return LighterShape(kind: .torch, base: 0x6E7BD0, accent: 0x2A2C33, print: Print(motif: .titanium))
        case .arcBlack:
            return LighterShape(kind: .arc, base: 0x1C1E22, metal: 0.3, accent: 0x37E0FF)
        case .arcWhite:
            return LighterShape(kind: .arc, base: 0xE9E9EA, metal: 0, accent: 0x7C6BFF)
        case .arcRose:
            return LighterShape(kind: .arc, base: 0xE3A690, accent: 0xFFF4EE)
        case .matchRed:
            return LighterShape(kind: .match, base: 0xB3261F, metal: 0, accent: 0xA8241C,
                                print: Print(color: 0xF2E3C0))
        case .matchBlack:
            return LighterShape(kind: .match, base: 0x1A1B1E, metal: 0, accent: 0x2F8F4E,
                                print: Print(color: gold, isFoil: true))
        case .matchKraft:
            return LighterShape(kind: .match, base: 0xB98F5E, metal: 0, accent: 0xC8402E,
                                print: Print(color: 0x2B2118))
        }
    }
}

// MARK: - 自己做的

/// 自己做的一根烟。
struct OwnCigarette: Codable, Equatable, Sendable, Identifiable {
    var id = UUID()
    /// 自己起的名字；没起是空的，界面上写「自己做的」。
    var name = ""
    var shape = CigaretteShape()
    var date: Date
}

/// 自己做的一个打火机。
struct OwnLighter: Codable, Equatable, Sendable, Identifiable {
    var id = UUID()
    var name = ""
    var shape = LighterShape()
    var date: Date
}

/// 自己做的烟和打火机，先做的在前。跟记录存在一起，备份的时候一起带走。
struct OwnThings: Codable, Equatable, Sendable {
    /// 各最多存这么多。
    static let limit = 24

    var cigarettes: [OwnCigarette] = []
    var lighters: [OwnLighter] = []

    /// 用到的照片的文件名：别的照片没人用了，可以清掉。
    var photos: Set<String> {
        Set(cigarettes.compactMap(\.shape.print.photo) + lighters.compactMap(\.shape.print.photo))
    }

    var isEmpty: Bool {
        cigarettes.isEmpty && lighters.isEmpty
    }
}

/// 这一根用的是什么：烟、打火机、火和烟雾的颜色。
struct Kit: Equatable, Sendable {
    var cigarette = CigaretteShape()
    var lighter = LighterShape()
    var flameTint = FlameTint.natural
    /// 火的大小：1 是本来的大小。
    var flameSize = 1.0
    var smokeTint = SmokeTint.natural

    init(cigarette: CigaretteShape = CigaretteShape(), lighter: LighterShape = LighterShape(),
         flameTint: FlameTint = .natural, flameSize: Double = 1, smokeTint: SmokeTint = .natural) {
        self.cigarette = cigarette
        self.lighter = lighter
        self.flameTint = flameTint
        self.flameSize = flameSize
        self.smokeTint = smokeTint
    }
}

extension Loadout {
    /// 选的这一套到底是什么样。own 是自己做的那些：选的是自己做的、又已经删掉了的，用现成的那一种。
    func kit(own: OwnThings) -> Kit {
        var cigarette = kind.shape
        cigarette.hasCapsule = capsule && kind.allowsCapsule
        if let id = ownCigarette, let made = own.cigarettes.first(where: { $0.id == id }) {
            cigarette = made.shape
        }
        var lighter = skin.shape
        if let id = ownLighter, let made = own.lighters.first(where: { $0.id == id }) {
            lighter = made.shape
        }
        let size = K.clamp(flameSize, Self.flameSizes.lowerBound, Self.flameSizes.upperBound)
        return Kit(cigarette: cigarette, lighter: lighter, flameTint: flameTint, flameSize: size, smokeTint: smokeTint)
    }
}

// MARK: - 火和烟雾的颜色

/// 一团火的几种颜色（线性的）：外焰、里头、根上那点深的、照出去的光。
struct FireColors: Equatable, Sendable {
    var outer: V3
    var inner: V3
    var root: V3
    var light: V3

    /// 往另一种火走 share 那么多。
    func mixed(with other: FireColors, share: Double) -> FireColors {
        FireColors(outer: K.mix(outer, other.outer, share), inner: K.mix(inner, other.inner, share),
                   root: K.mix(root, other.root, share), light: K.mix(light, other.light, share))
    }
}

extension FlameTint {
    /// 这种颜色的火在 time 这一刻的几层颜色。fire 是火的样子（本色每一种不一样）。
    func fire(_ fire: Fire, time: Double) -> FireColors {
        switch self {
        case .natural:
            switch fire {
            case .soft:
                return FireColors(outer: V3(1, 0.20, 0.022), inner: V3(1, 0.60, 0.20), root: V3(0.035, 0.13, 0.80),
                                  light: V3(1, 0.52, 0.20))
            case .jet:
                return Self.layers(main: V3(0.10, 0.33, 1), deep: V3(0.04, 0.075, 0.86))
            case .arc:
                return Self.layers(main: V3(0.44, 0.22, 1), deep: V3(0.18, 0.06, 1))
            }
        case .ice: return Self.layers(main: Self.up(K.linear(0x5FB9FF)), deep: Self.up(K.linear(0x285AFF)))
        case .emerald: return Self.layers(main: Self.up(K.linear(0x3CEB96)), deep: Self.up(K.linear(0x149678)))
        case .violet: return Self.layers(main: Self.up(K.linear(0xB969FF)), deep: Self.up(K.linear(0x6E32E6)))
        case .crimson: return Self.layers(main: Self.up(K.linear(0xFF485C)), deep: Self.up(K.linear(0xBE1446)))
        case .rainbow:
            // 一圈大概八秒；底下的颜色比上面的走前一点
            return Self.layers(main: Self.up(Self.wheel(time * 0.12, 0.92)),
                               deep: Self.up(Self.wheel(time * 0.12 + 0.09, 0.98)))
        }
    }

    private static func layers(main: V3, deep: V3) -> FireColors {
        FireColors(outer: K.mix(deep, main, 0.35), inner: K.mix(main, V3(1, 1, 1), 0.42), root: deep,
                   light: up(K.mix(main, V3(1, 1, 1), 0.18)))
    }

    /// 最亮的那一路提到 1。
    private static func up(_ c: V3) -> V3 {
        c / V3(repeating: max(c.x, c.y, c.z))
    }

    /// 色相转到 u（0...1 一圈），饱和度 s。
    private static func wheel(_ u: Double, _ s: Double) -> V3 {
        func one(_ n: Double) -> Double {
            let k: Double = (n + u * 12).truncatingRemainder(dividingBy: 12)
            let v: Double = 0.5 - s * 0.5 * max(-1, min(k - 3, 9 - k, 1))
            return pow(v, 2.2)
        }
        return V3(one(0), one(8), one(4))
    }
}

extension SmokeTint {
    /// 烟雾染成什么颜色（乘在烟的亮度上）；彩虹的在着色器里转。
    var tone: V3 {
        switch self {
        case .natural, .rainbow: V3(1, 1, 1)
        case .ice: V3(0.60, 0.86, 1.22)
        case .violet: V3(0.90, 0.70, 1.30)
        case .rose: V3(1.25, 0.72, 0.94)
        case .gold: V3(1.24, 0.94, 0.52)
        }
    }

    /// 咬破爆珠以后的薄荷色。
    static let mint = V3(0.70, 1.14, 0.98)
}

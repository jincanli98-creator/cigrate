import Foundation

/// 烟的外观：颜色和滤嘴的样子。跟尺寸、手感一起算在一款烟的配方里（Tuning.look）。
/// 原型里只有一款烟，这些颜色是写死在画法里的；默认值就是原型的那一款。
struct CigaretteLook: Codable, Equatable, Sendable {
    enum Filter: String, Codable, Sendable {
        /// 软木纹的滤嘴。
        case cork
        /// 纸包的滤嘴：白的，或者 filterColor 给的颜色（黑纸的那款是黑的）。
        case white
        /// 没有滤嘴（雪茄）：手拿的那一段也是茄衣，头是圆的。
        case absent
    }

    var filter = Filter.cork
    /// 烟纸的颜色（雪茄是茄衣的颜色），0xRRGGBB。
    var paper: UInt32 = 0xF5F2EA
    /// 是不是茄衣：有斜着缠的叶脉和斑驳，没有烟纸上的横纹。
    var isLeaf = false
    /// 标环（雪茄上套的那一圈纸）的颜色，0xRRGGBB；没有是 nil。
    var band: UInt32?
    /// 纸包的滤嘴是什么颜色（filter 是 white 的时候用），0xRRGGBB。
    var filterColor: UInt32 = 0xF1EEE6
    /// 纸包的滤嘴跟烟纸接缝的地方那两道细线的颜色，0xRRGGBB。
    var trim: UInt32 = 0xD9B866
    /// 纸包的滤嘴上有一排排透气的小点。
    var perforated = true
    /// 手卷的：烟纸薄，透出里面的烟丝，有一道粘缝；滤嘴卷在烟纸里，隔着一层纸。
    /// （不画拧起来的纸头、卡纸卷的嘴：那样像大麻烟卷，审核 1.4.3 连毒品一起管。）
    var isRolled = false

    init(filter: Filter = .cork, paper: UInt32 = 0xF5F2EA, isLeaf: Bool = false, band: UInt32? = nil,
         filterColor: UInt32 = 0xF1EEE6, trim: UInt32 = 0xD9B866, perforated: Bool = true, isRolled: Bool = false) {
        self.filter = filter
        self.paper = paper
        self.isLeaf = isLeaf
        self.band = band
        self.filterColor = filterColor
        self.trim = trim
        self.perforated = perforated
        self.isRolled = isRolled
    }

    /// 少了的键用默认值：以前存的配方（还没有后来加的这几样）也读得出来。
    init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        filter = try values.decodeIfPresent(Filter.self, forKey: .filter) ?? filter
        paper = try values.decodeIfPresent(UInt32.self, forKey: .paper) ?? paper
        isLeaf = try values.decodeIfPresent(Bool.self, forKey: .isLeaf) ?? isLeaf
        band = try values.decodeIfPresent(UInt32.self, forKey: .band)
        filterColor = try values.decodeIfPresent(UInt32.self, forKey: .filterColor) ?? filterColor
        trim = try values.decodeIfPresent(UInt32.self, forKey: .trim) ?? trim
        perforated = try values.decodeIfPresent(Bool.self, forKey: .perforated) ?? perforated
        isRolled = try values.decodeIfPresent(Bool.self, forKey: .isRolled) ?? isRolled
    }
}

/// 烟雾的颜色（选款的面板里能换）。捏破爆珠以后还是换成薄荷色；火星、火苗旁边的烟还是被映暖。
/// 本色就是原型里的颜色。这是 Swift 这边先做的，原型里还没有。
enum SmokeTint: String, CaseIterable, Codable, Sendable {
    /// 本色：带一点蓝的灰白（原型里的 #cfd7e4）。
    case natural
    /// 冰蓝。
    case ice
    /// 紫。
    case violet
    /// 粉。
    case rose
    /// 金。
    case gold
    /// 彩虹：一缕烟从下往上换颜色，颜色还在慢慢转。
    case rainbow

    /// 彩虹分几份色相：每个烟点挑一份画，一缕烟里挨着的点颜色相近，看着是连着变的。
    static let rainbowSteps = 8

    /// 这种颜色的几份（0...255）：彩虹是一圈色相，别的只有一份。
    var shades: [SmokeShade] {
        switch self {
        case .natural: [SmokeShade(207, 215, 228)]
        case .ice: [SmokeShade(150, 205, 255)]
        case .violet: [SmokeShade(190, 162, 255)]
        case .rose: [SmokeShade(255, 172, 208)]
        case .gold: [SmokeShade(255, 212, 142)]
        case .rainbow:
            (0..<Self.rainbowSteps).map { step in
                let rgb = FlameTint.rainbow(Double(step) / Double(Self.rainbowSteps), saturation: 0.45)
                return SmokeShade(rgb.0, rgb.1, rgb.2)
            }
        }
    }

    /// 画在 (x, y) 的烟点用第几份颜色（shades 里的下标）。time 是画面上的时间。只有彩虹的不是 0：
    /// 越往上色相走得越远，整条颜色还在慢慢往上爬。
    func shade(x: Double, y: Double, time: Double) -> Int {
        guard self == .rainbow else { return 0 }
        let turn: Double = y / 460 + x / 1400 - time * 0.07
        let u: Double = turn - turn.rounded(.down)
        return min(Self.rainbowSteps - 1, max(0, Int(u * Double(Self.rainbowSteps))))
    }
}

/// 烟雾的一种颜色，0...255。
struct SmokeShade: Equatable, Sendable {
    var r: Double
    var g: Double
    var b: Double

    init(_ r: Double, _ g: Double, _ b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }
}

/// 打火机外壳的样子：外壳的颜色，加上刻在外壳上的花纹。尺寸在 LighterSpec 里。
/// 塑料打火机的 metal 是半透明塑料的颜色，火柴是火柴盒的颜色（ink 是盒子上印的花样）。
struct LighterLook: Codable, Equatable, Sendable {
    enum Pattern: String, Codable, Sendable {
        /// 素面。
        case plain
        /// 机身正中刻一朵火焰。
        case flame
        /// 满铺的菱形格。
        case diamonds
        /// 满铺的竖条纹。
        case stripes
    }

    /// 外壳从左到右的六个颜色（圆角金属的明暗：暗边、亮、高光、中间、亮、暗边），0xRRGGBB。
    /// 默认是原型的拉丝银。
    var metal: [UInt32] = [0x5C5E63, 0xB9BBC0, 0xECEDEE, 0xA4A6AB, 0xD5D6D9, 0x5E6065]
    var pattern = Pattern.plain
    /// 花纹的颜色，0xRRGGBB。
    var ink: UInt32 = 0x4A4C50
    /// 点缀的颜色，0xRRGGBB：塑料打火机的压杆、防风打火机的按钮、电弧打火机的指示灯、火柴头。
    /// 翻盖的没有（nil）。
    var accent: UInt32?
}

/// 能选的几种烟。每一种是在调参面板那份数值上改几处：尺寸、烧得快慢、烟量、外观。
/// 排的先后就是选款面板上的先后。
enum CigaretteKind: String, CaseIterable, Codable, Sendable {
    /// 普通的（原型的那一款）。
    case regular
    /// 细支：细、长，白滤嘴，烟少一点。
    case slim
    /// 极细：最细最长，烟更淡，接缝是一道玫瑰金。
    case superslim
    /// 粗支：粗、短一点，烟多一点。
    case wide
    /// 黑纸：黑烟纸、黑滤嘴，接缝处一道金线。
    case black
    /// 手卷：细一点、短一点，薄纸透出烟丝、一道粘缝，细细的白滤嘴卷在纸里；烧得快一点。
    case rolled
    /// 小雪茄：细的茄衣卷，没有滤嘴，烧得慢，烟浓。
    case cigarillo
    /// 雪茄：很粗，没有滤嘴，烧得慢，烟浓，烟灰挂得久。
    case cigar

    /// 这一种能不能带爆珠：茄衣卷的、手卷的没有。
    var allowsCapsule: Bool {
        switch self {
        case .regular, .slim, .superslim, .wide, .black: true
        case .rolled, .cigarillo, .cigar: false
        }
    }

    /// 把 base 改成这一种烟。倍数乘在 base 上：调参面板里调过的手感，每一种都跟着变。
    func apply(to base: Tuning) -> Tuning {
        var t = base
        switch self {
        case .regular:
            break
        case .slim:
            t.tobaccoLength = 232
            t.filterLength = 74
            t.cigaretteWidth = 19
            t.burnIdleSec *= 0.85
            t.puffCount *= 0.8
            t.wispWidth0 *= 0.8
            t.look = CigaretteLook(filter: .white)
        case .superslim:
            t.tobaccoLength = 240
            t.filterLength = 70
            t.cigaretteWidth = 14
            t.burnIdleSec *= 0.75
            t.puffCount *= 0.65
            t.wispWidth0 *= 0.65
            t.look = CigaretteLook(filter: .white, paper: 0xF8F6F2, filterColor: 0xF4EEEA, trim: 0xD3A28C)
        case .black:
            t.look = CigaretteLook(filter: .white, paper: 0x1E1D21, filterColor: 0x131315, trim: 0xC9A04E,
                                   perforated: false)
        case .rolled:
            t.tobaccoLength = 196
            t.filterLength = 44
            t.cigaretteWidth = 22
            t.burnIdleSec *= 0.8
            t.wispWidth0 *= 0.95
            t.capsule = false
            t.look = CigaretteLook(filter: .white, paper: 0xEFE9DC, filterColor: 0xFBFAF7, perforated: false,
                                   isRolled: true)
        case .cigarillo:
            t.tobaccoLength = 214
            t.filterLength = 70
            t.cigaretteWidth = 24
            t.burnIdleSec *= 2
            t.burnInhaleMul *= 0.8
            t.ashMax *= 1.3
            t.puffCount *= 1.3
            t.puffAlpha *= 1.1
            t.wispWidth0 *= 1.3
            t.wispAlpha *= 1.1
            t.lightTime *= 1.6
            t.capsule = false
            t.look = CigaretteLook(filter: .absent, paper: 0x4B2F1C, isLeaf: true, band: 0x1F3B2E)
        case .wide:
            t.tobaccoLength = 196
            t.filterLength = 76
            t.cigaretteWidth = 34
            t.burnIdleSec *= 1.15
            t.puffCount *= 1.2
            t.wispWidth0 *= 1.2
        case .cigar:
            t.tobaccoLength = 205
            t.filterLength = 92
            t.cigaretteWidth = 44
            t.burnIdleSec *= 3
            t.burnInhaleMul *= 0.7
            t.ashMax *= 1.6
            t.puffCount *= 1.5
            t.puffAlpha *= 1.15
            t.puffSize1 *= 1.15
            t.wispWidth0 *= 1.8
            t.wispAlpha *= 1.15
            // 雪茄要多烤一会儿才着
            t.lightTime *= 2.2
            t.capsule = false
            t.look = CigaretteLook(filter: .absent, paper: 0x6B4426, isLeaf: true, band: 0xA3221E)
        }
        return t
    }
}

/// 能选的几种打火机外壳。每一种属于一类打火机（kind）：选了哪个外壳，就是用哪一类打火机。
enum LighterSkin: String, CaseIterable, Codable, Sendable {
    /// 拉丝银（原型的那一款）。
    case chrome
    /// 黄铜。
    case brass
    /// 哑光黑。
    case black
    /// 酒红。
    case burgundy
    /// 午夜蓝。
    case midnight
    /// 银色，刻一朵火焰。
    case chromeFlame
    /// 黑色，金线菱形格。
    case blackDiamonds
    /// 黄铜，竖条纹。
    case brassStripes
    /// 塑料打火机：透红、透蓝、烟灰。
    case plasticRed
    case plasticBlue
    case plasticSmoke
    /// 防风打火机：枪灰、黑金、钛色（阳极氧化的那种，蓝紫泛金）。
    case torchGunmetal
    case torchBlackGold
    case torchTitanium
    /// 电弧打火机：黑、白、玫瑰金。
    case arcBlack
    case arcWhite
    case arcRose
    /// 火柴：红盒、黑盒、牛皮纸盒。
    case matchRed
    case matchBlack
    case matchKraft

    /// 属于哪一类打火机。
    var kind: LighterKind {
        switch self {
        case .chrome, .brass, .black, .burgundy, .midnight, .chromeFlame, .blackDiamonds, .brassStripes: .flip
        case .plasticRed, .plasticBlue, .plasticSmoke: .plastic
        case .torchGunmetal, .torchBlackGold, .torchTitanium: .torch
        case .arcBlack, .arcWhite, .arcRose: .arc
        case .matchRed, .matchBlack, .matchKraft: .match
        }
    }

    var look: LighterLook {
        let brass: [UInt32] = [0x6B4E1E, 0xC9A04E, 0xF3DC9A, 0xB58A3A, 0xDDBB6A, 0x6E5020]
        let black: [UInt32] = [0x121315, 0x2E3034, 0x4A4D52, 0x25272A, 0x383A3E, 0x131416]
        let gold: UInt32 = 0xD4AF5A
        switch self {
        case .chrome:
            return LighterLook()
        case .brass:
            return LighterLook(metal: brass)
        case .black:
            return LighterLook(metal: black)
        case .burgundy:
            return LighterLook(metal: [0x3A0C12, 0x8E1F2B, 0xC74353, 0x7A1722, 0xA62C3A, 0x3C0D13])
        case .midnight:
            return LighterLook(metal: [0x0B1630, 0x1F3D7A, 0x3F66B8, 0x1A3368, 0x2B4E96, 0x0C1733])
        case .chromeFlame:
            return LighterLook(pattern: .flame, ink: 0x4A4C50)
        case .blackDiamonds:
            return LighterLook(metal: black, pattern: .diamonds, ink: 0xC9A04E)
        case .brassStripes:
            return LighterLook(metal: brass, pattern: .stripes, ink: 0x5A4018)
        case .plasticRed:
            return LighterLook(metal: [0x5A0A0E, 0xC42A2F, 0xF27A72, 0xB01E25, 0xD9403F, 0x5C0B10], accent: 0x2A2A2E)
        case .plasticBlue:
            return LighterLook(metal: [0x0A2450, 0x2A64C8, 0x86BAF7, 0x1F55B0, 0x4381DD, 0x0B2654], accent: 0xE4E4E8)
        case .plasticSmoke:
            return LighterLook(metal: [0x1B1D22, 0x4A4F58, 0xA3AAB6, 0x3E434C, 0x6A717D, 0x1C1E23], accent: 0xE0592A)
        case .torchGunmetal:
            return LighterLook(metal: [0x1E2024, 0x4B4F57, 0x9196A0, 0x3C4047, 0x5E636C, 0x1F2125], ink: 0x16181B,
                               accent: 0xD0352E)
        case .torchBlackGold:
            return LighterLook(metal: [0x0E0F11, 0x26282C, 0x484B51, 0x1E2023, 0x323439, 0x0F1012], ink: gold,
                               accent: gold)
        case .torchTitanium:
            return LighterLook(metal: [0x2B1F5C, 0x3E6FD8, 0xA2D6FF, 0x7A4FD0, 0xD08A3A, 0x3A2460], ink: 0x1A1530,
                               accent: 0x15161A)
        case .arcBlack:
            return LighterLook(metal: [0x101113, 0x2A2C30, 0x44474C, 0x222428, 0x303237, 0x111214], ink: 0x3A3D42,
                               accent: 0x37E0FF)
        case .arcWhite:
            return LighterLook(metal: [0x9A9CA0, 0xE4E5E7, 0xFAFAFB, 0xD6D7DA, 0xEDEEEF, 0x9C9EA2], ink: 0xB8BABE,
                               accent: 0x7C6BFF)
        case .arcRose:
            return LighterLook(metal: [0x7A4A3E, 0xD49A86, 0xF6D2C4, 0xC2836F, 0xE2AE9C, 0x7C4C40], ink: 0x9A6050,
                               accent: 0xFFF4EE)
        case .matchRed:
            return LighterLook(metal: [0x4E0C0C, 0xB3261F, 0xD9473A, 0xA21F1A, 0xC4342B, 0x520D0D], ink: 0xF2E3C0,
                               accent: 0x7E1712)
        case .matchBlack:
            return LighterLook(metal: [0x0C0C0E, 0x1D1E21, 0x2E3034, 0x18191C, 0x24262A, 0x0D0D0F], ink: gold,
                               accent: 0x2F8F4E)
        case .matchKraft:
            return LighterLook(metal: [0x6B4E2E, 0xB58B5A, 0xDCBC8F, 0xA67E4F, 0xC49B69, 0x6D5030], ink: 0x2B2118,
                               accent: 0xC8402E)
        }
    }
}

/// 在哪抽：画面的背景和环境声。画法在 App 的 BackdropPainter，环境声在 SoundSynth.ambience。
enum Backdrop: String, CaseIterable, Codable, Sendable {
    /// 暗处：什么都没有，只有烟和火（原型的那一款）。
    case dark
    /// 夜里的天台：远处一片楼的灯，头顶有星星。
    case rooftop
    /// 下雨的窗边：玻璃上的雨、窗外化开的灯。
    case rain
    /// 夜里的海边：月亮和一道月光，浪一阵一阵地来。
    case sea
    /// 高铁上：夜里的车窗，灯光往后掠。只在走一程的时候用（Trip），不在「在哪抽」里选。
    case train
    /// 飞机上：舷窗外是云和翼尖的灯。同上。
    case plane

    /// 能在「在哪抽」里选的那几个地方。
    static let places: [Backdrop] = [.dark, .rooftop, .rain, .sea]

    /// 是在路上（高铁、飞机）：旁边坐着人，要安静地玩。
    var isTravel: Bool {
        self == .train || self == .plane
    }
}

/// 用户选的这一套：哪种烟、要不要爆珠、打火机用哪个外壳（也就定了是哪一类打火机）、火的颜色和大小、在哪抽。
struct Loadout: Equatable, Sendable {
    /// 火能调多小、多大（乘在火苗的高矮上）。
    static let flameSizes: ClosedRange<Double> = 0.6...1.6

    var kind = CigaretteKind.regular
    /// 想要爆珠。雪茄没有爆珠，选了也不算。
    var capsule = true
    var skin = LighterSkin.chrome
    var backdrop = Backdrop.dark
    /// 火的颜色。
    var flameTint = FlameTint.natural
    /// 火的大小：1 是本来的大小。
    var flameSize = 1.0
    /// 烟雾的颜色。
    var smokeTint = SmokeTint.natural
    /// 用的是自己做的哪一根、哪一个（OwnThings）；nil 是用上面选的现成的。
    var ownCigarette: UUID?
    var ownLighter: UUID?

    /// 这一套的配方：调参面板的那份数值（base）套上选的款式。「抽一根」用的是这一份。
    func recipe(from base: Tuning) -> Tuning {
        var t = kind.apply(to: base)
        t.capsule = capsule && kind.allowsCapsule && base.capsule
        t = skin.kind.apply(to: t)
        t.lighterLook = skin.look
        t.flameTint = flameTint
        // 火调大了，高矮跟着变，粗细只跟一半（不然大火是一个胖球）
        let size = Noise.clamp(flameSize, Self.flameSizes.lowerBound, Self.flameSizes.upperBound)
        if size != 1 {
            t.flameHeight *= size
            t.flameWidth *= 0.5 + 0.5 * size
        }
        t.smokeTint = smokeTint
        t.backdrop = backdrop
        return t
    }
}

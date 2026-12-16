import Foundation

/// 烟的外观：颜色和滤嘴的样子。跟尺寸、手感一起算在一款烟的配方里（Tuning.look）。
/// 原型里只有一款烟，这些颜色是写死在画法里的；默认值就是原型的那一款。
struct CigaretteLook: Codable, Equatable, Sendable {
    enum Filter: String, Codable, Sendable {
        /// 软木纹的滤嘴。
        case cork
        /// 白滤嘴。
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
}

/// 打火机外壳的样子：金属的颜色，加上刻在外壳上的花纹。尺寸还写在 Lighter 里。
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
}

/// 能选的几种烟。每一种是在调参面板那份数值上改几处：尺寸、烧得快慢、烟量、外观。
enum CigaretteKind: String, CaseIterable, Codable, Sendable {
    /// 普通的（原型的那一款）。
    case regular
    /// 细支：细、长，白滤嘴，烟少一点。
    case slim
    /// 粗支：粗、短一点，烟多一点。
    case wide
    /// 雪茄：很粗，没有滤嘴，烧得慢，烟浓，烟灰挂得久。
    case cigar

    /// 这一种能不能带爆珠。
    var allowsCapsule: Bool { self != .cigar }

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

/// 能选的几种打火机外壳。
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

    var look: LighterLook {
        let brass: [UInt32] = [0x6B4E1E, 0xC9A04E, 0xF3DC9A, 0xB58A3A, 0xDDBB6A, 0x6E5020]
        let black: [UInt32] = [0x121315, 0x2E3034, 0x4A4D52, 0x25272A, 0x383A3E, 0x131416]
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

/// 用户选的这一套：哪种烟、要不要爆珠、打火机用哪个外壳、在哪抽。
struct Loadout: Equatable, Sendable {
    var kind = CigaretteKind.regular
    /// 想要爆珠。雪茄没有爆珠，选了也不算。
    var capsule = true
    var skin = LighterSkin.chrome
    var backdrop = Backdrop.dark

    /// 这一套的配方：调参面板的那份数值（base）套上选的款式。「抽一根」用的是这一份。
    func recipe(from base: Tuning) -> Tuning {
        var t = kind.apply(to: base)
        t.capsule = capsule && kind.allowsCapsule && base.capsule
        t.lighterLook = skin.look
        t.backdrop = backdrop
        return t
    }
}

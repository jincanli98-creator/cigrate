import Foundation

/// 烟雾的颜色（选款的面板里能换），颜色到底是多少在 Kit.swift（tone）。捏破爆珠以后还是换成薄荷色。
enum SmokeTint: String, CaseIterable, Codable, Sendable {
    /// 本色：带一点蓝的灰白。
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
}

/// 能选的几种烟，每一种长什么样、手感怎样在 Kit.swift（shape）。排的先后就是选款面板上的先后。
enum CigaretteKind: String, CaseIterable, Codable, Sendable {
    /// 普通的。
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
}

/// 能选的几种打火机外壳，每一种长什么样在 Kit.swift（shape）。每一种属于一类打火机（kind）：选了哪个外壳，就是用哪一类打火机。
enum LighterSkin: String, CaseIterable, Codable, Sendable {
    /// 拉丝银。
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
}

/// 在哪抽：窗外是什么、什么风（Breeze）、什么声音（SoundSynth.ambience）。画法在 Outside 和 App 的 CloseRenderer。
enum Backdrop: String, CaseIterable, Codable, Sendable {
    /// 暗处：什么都没有，只有烟和火。
    case dark
    /// 窗边：底下是一条江，对岸是那座城，总是有月亮的夜里。界面上叫「窗边」，早先是天台，代码里还叫这个。
    case rooftop
    /// 下雨的夜里，同一扇窗：城看得清清楚楚，玻璃上淌着雨、起了雾（手指擦得开），隔一阵打一道闪电。
    case rain
    /// 夜里的海边：月亮和一道月光，浪一阵一阵地来。
    case sea
    /// 高铁上：夜里的车窗，灯光往后掠。走一程的时候（Trip）自己换成它，也能直接选。
    case train
    /// 飞机上：舷窗外是云和翼尖的灯。同上。
    case plane

    /// 「在哪抽」里排的先后。
    static let places: [Backdrop] = [.rooftop, .train, .plane, .rain, .sea, .dark]

    /// 这儿能坐哪几个位子；只有一个的不用选。
    var seats: [Seat] {
        switch self {
        case .train: [.window, .front, .back]
        case .plane: [.window, .front, .below]
        case .dark, .rooftop, .rain, .sea: [.window]
        }
    }
}

/// 在高铁、飞机上坐在哪儿看出去（2026-12-30 用户要的），别处只有一个角度。名字存在设置和记录里，别改。
enum Seat: String, CaseIterable, Codable, Sendable {
    /// 靠窗。没选过就是它。
    case window
    /// 最前头：高铁的司机位、飞机的驾驶舱。跟着坐在后头那张椅子上看，不是自己在开。
    case front
    /// 高铁的车尾：铁轨往后退，城越来越远。
    case back
    /// 飞机上贴着舷窗往下看：脚底下是一座一座的城。
    case below
}

/// 用户选的这一套：哪种烟、要不要爆珠、打火机用哪个外壳（也就定了是哪一类打火机）、火的颜色和大小、在哪抽。
struct Loadout: Equatable, Sendable {
    /// 火能调多小、多大（1 是本来的大小）。
    static let flameSizes: ClosedRange<Double> = 0.6...1.6

    var kind = CigaretteKind.regular
    /// 想要爆珠。雪茄没有爆珠，选了也不算。
    var capsule = true
    var skin = LighterSkin.chrome
    var backdrop = Backdrop.dark
    /// 高铁、飞机上各坐哪个位子。
    var trainSeat = Seat.window
    var planeSeat = Seat.window
    /// 火的颜色。
    var flameTint = FlameTint.natural
    /// 火的大小：1 是本来的大小。
    var flameSize = 1.0
    /// 烟雾的颜色。
    var smokeTint = SmokeTint.natural
    /// 用的是自己做的哪一根、哪一个（OwnThings）；nil 是用上面选的现成的。
    var ownCigarette: UUID?
    var ownLighter: UUID?

    /// 在那儿坐哪个位子。只有一个角度的地方都算靠窗。
    func seat(at place: Backdrop) -> Seat {
        let seat: Seat = place == .train ? trainSeat : place == .plane ? planeSeat : .window
        return place.seats.contains(seat) ? seat : .window
    }

    /// 在那儿换个位子坐；那儿没有的不算。
    mutating func sit(_ seat: Seat, at place: Backdrop) {
        guard place.seats.contains(seat) else { return }
        switch place {
        case .train: trainSeat = seat
        case .plane: planeSeat = seat
        case .dark, .rooftop, .rain, .sea: break
        }
    }

    /// 挪到下一个位子，转一圈回到靠窗。
    mutating func moveOver(at place: Backdrop) {
        let seats = place.seats
        guard let now = seats.firstIndex(of: seat(at: place)) else { return }
        sit(seats[(now + 1) % seats.count], at: place)
    }
}

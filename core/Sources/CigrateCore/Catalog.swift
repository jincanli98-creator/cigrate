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

/// 能选的几种打火机，长什么样在 Kit.swift（shape），选款面板上的先后看 rack。都是翻盖的，一种一样料子；
/// 只有最后那一样是火柴：跟打火机一起拿掉过，2026-12-30 用户又要了回来，合在打火机那一页里，不另开一页。
/// 火柴多大、怎么划在 Matchbox（Lighters.swift）。
/// 名字存在设置里：chrome、brass 是早先就有的，照着换了新样子；别的旧名字读不出来，落回头一种（init(saved:)）。
enum LighterSkin: String, CaseIterable, Codable, Sendable {
    /// 雾面钢。
    case chrome
    /// 幻彩。
    case spectrum
    /// 龙鳞。
    case dragon
    /// 熔岩。
    case lava
    /// 锤纹金。
    case brass
    /// 雨滴。
    case dew
    /// 金缮。
    case mended
    /// 苔藓。
    case moss
    /// 流彩。
    case resin
    /// 海浪纹。
    case waves
    /// 花纹钢。
    case folded
    /// 冰裂。
    case ice
    /// 火柴：点一下盒子抽出一根，顺着盒边往下划。
    case match

    /// 选款面板上排的先后（照效果图 prototype/loadout 排的：一打开先看见最不一样的几个）。
    static let rack: [LighterSkin] = [
        .match, .dragon, .spectrum, .moss, .resin, .chrome, .lava, .brass, .dew, .mended, .waves, .folded, .ice,
    ]

    /// 设置里存着的名字是哪一种；认不出来是 nil。早先有三种火柴，现在都算这一盒。
    init?(saved name: String) {
        let isOldMatch = ["matchRed", "matchBlack", "matchKraft"].contains(name)
        self.init(rawValue: isOldMatch ? LighterSkin.match.rawValue : name)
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

/// 用户选的这一套：哪种烟、要不要爆珠、用哪个打火机、火的颜色和大小、在哪抽。
struct Loadout: Equatable, Sendable {
    /// 火能有多小、多大（1 是本来的大小）。
    static let flameSizes: ClosedRange<Double> = 0.6...1.6
    /// 选款面板上摆着的三种大小。
    static let flameSteps = [0.7, 1, 1.4]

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

    /// 现在的火算三种大小里的第几种。早先是一根能拖的条，存下来的数归到最近的一种（存着的不动，点了才换）。
    var flameStep: Int {
        Self.flameSteps.indices.min { abs(Self.flameSteps[$0] - flameSize) < abs(Self.flameSteps[$1] - flameSize) } ?? 1
    }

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

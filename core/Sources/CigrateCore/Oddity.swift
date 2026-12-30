import Foundation

/// 「不对劲」：偶尔有一根烟，抽着抽着出一点不合常理的小事（2026-12-22 加的。用户要「猎奇」：
/// 不是再加款式，是让人想「下一根会不会又有别的」）。一根最多一样，大多数的烟什么都没有。
/// 做得轻：出来的时候不出字、不弹东西，抽完的卡片上才说它叫什么，记录页里攒着。
/// 都是物理上、在场感上的一点破绽，不是怪物，不吓人，也不给抽烟加戏（审核 1.4.3）。
/// 挑的都是一眼看得出「是故意的」的：像出毛病的（烟不跟着重力走之类）不做，不然分不清是玩法还是坏了。
/// 每一样怎么出来的写在 CloseScene 里；没安排的时候（oddityCue 是 nil）什么都不出。
/// 新的只往后加：存档里记的是名字（rawValue）。
enum Oddity: String, CaseIterable, Sendable {
    /// 弹下去的烟灰掉了一小截，在半空停住，过一会儿才碎开落下去。
    case hangingAsh
    /// 吐出去的那口烟，散到一半又倒着收了回来。
    case returningSmoke
    /// 自己动的打火机：**不再出了**（2026-12-30）。原先打火机一直摆在画面上，它只是自己开一下盖子；
    /// 改成点着以后就收走，它得从底下冒上来，用户抽到一半碰上，当成了出毛病。名字留着：以前碰上过的，记录里还认得。
    case restlessLighter
    /// 对面（屏幕顶上）来了一口不是你吐的烟。
    case otherBreath
    /// 城里一扇还没亮的窗，跟着你吸气一下一下地亮（天台上才有；就是这一根抽完会亮的那一扇）。
    case borrowedWindow
    // 2026-12-26 加的三样
    /// 没人在吸，烟头自己亮起来、烧下去一小截，像有人替你吸了一口。
    case phantomPuff
    /// 搓了一下只蹦火星，手拿开了，火自己着了（开盖搓火轮的那种才有）。
    case lateFlame
    /// 打着的火苗变成另一种颜色，一动不动地停两秒，又变回来。
    case strangeFlame

    /// 现在还会出的那几样。
    static let current: [Oddity] = Oddity.allCases.filter { $0 != .restlessLighter }

    /// 在这个地方、手上是这种打火机、火是这种颜色的时候，这一样出不出得来。
    /// windowIsFree 是「你的窗」还有没亮的（borrowedWindow 借的是下一扇）。
    func canHappen(place: Backdrop, lighter: LighterSpec, tint: FlameTint, windowIsFree: Bool) -> Bool {
        switch self {
        case .hangingAsh, .returningSmoke, .otherBreath, .phantomPuff: true
        case .restlessLighter: false
        case .borrowedWindow: place == .rooftop && windowIsFree
        case .lateFlame: lighter.ignition == .wheel
        case .strangeFlame: tint.stranger != nil
        }
    }

    /// 出在打火机上、点着烟以前就来的（别的都是点着以后才等时候）：这一根头一回碰打火机的时候就得排好。
    var comesBeforeLighting: Bool {
        self == .lateFlame || self == .strangeFlame
    }
}

/// 这一根里安排的那一样，和最早什么时候来（点着以后的秒数）。到了时候还要等合适的那一下
/// （下一次弹灰、下一口吐完、下一次吸气），所以不一定真的出得来：这一根没等到就算了。
/// 出在打火机上的那两样（comesBeforeLighting）不看 after：头一回打火就来。
struct OddityCue: Equatable, Sendable {
    var kind: Oddity
    var after: Double
    /// 这一根抽完会亮的是第几扇「你的窗」（就是以前忍住过几次）：跟着吸气亮的那扇窗从它起找一扇还黑着、看得见的。
    var window = 0
}

/// 哪一根有、有哪一样。照第几根、哪一天定的，同一根每次算出来的一样。
enum OddityPlan {
    /// 头一回是第几根（从 0 数）：头两根什么都没有，先让人知道平常是什么样；第三根一定安排一样。
    /// 安排了不一定出得来（见 OddityCue），所以一样都没碰上过的时候，后面每一根都安排，直到碰上头一样。
    static let firstAt = 2
    /// 碰上过头一样以后：上一根没有的时候，这一根有几成会有。连着两根不会都有，所以长远看是两成上下
    /// （2026-12-26 从 0.45 调低的：样数多了，还是要大多数的烟什么都没有）。
    static let chance = 0.28

    /// 这一根有没有「不对劲」、是哪一样。count 是以前一共忍住过几次（这是第 count + 1 根），
    /// day 是从 1970 年数的第几天，lighter、tint 是手上的打火机和火的颜色，
    /// seen 是碰上过哪几样（还没碰上过的先来），justHad 是上一根出过没有。
    static func cue(count: Int, day: Int, place: Backdrop, lighter: LighterSpec = LighterSpec(),
                    tint: FlameTint = .natural, seen: Set<Oddity>, justHad: Bool = false) -> OddityCue? {
        guard count >= firstAt, !justHad else { return nil }
        // 天数和根数各乘一个大数再合起来当种子：直接拿小数字相加的话，挨着的几根掷出来的数会扎堆
        // （试过：会连着十根都有）
        let dayPart: UInt64 = UInt64(truncatingIfNeeded: day) &* 0x9E37_79B9_7F4A_7C15
        let countPart: UInt64 = UInt64(truncatingIfNeeded: count) &* 0xD1B5_4A32_D192_ED03
        var random = SeededRandom(seed: dayPart &+ countPart &+ 17)
        let roll = random.unit()
        guard count == firstAt || seen.isEmpty || roll < chance else { return nil }
        let windowIsFree = count < MyWindows.count
        let possible = Oddity.allCases.filter {
            $0.canHappen(place: place, lighter: lighter, tint: tint, windowIsFree: windowIsFree)
        }
        let fresh = possible.filter { !seen.contains($0) }
        let pool = fresh.isEmpty ? possible : fresh
        guard !pool.isEmpty else { return nil }
        let pick = min(pool.count - 1, Int(random.unit() * Double(pool.count)))
        return OddityCue(kind: pool[pick], after: random.range(18, 40), window: count)
    }

    /// 点名要的，点着以后几秒就来：试的时候不想干等。
    static let requestedAfter = 4.0

    /// 测试版里点名要看的那一样（设置 → 测试版 →「下一根出哪样」）：不碰运气，也不看是第几根、上一根出过没有。
    /// 在这个地方、手上是这种打火机出不来的话是 nil：这一根什么都不出，等换好了再来。
    static func requested(_ kind: Oddity, count: Int, place: Backdrop, lighter: LighterSpec = LighterSpec(),
                          tint: FlameTint = .natural) -> OddityCue? {
        let windowIsFree = count < MyWindows.count
        guard kind.canHappen(place: place, lighter: lighter, tint: tint, windowIsFree: windowIsFree) else { return nil }
        return OddityCue(kind: kind, after: requestedAfter, window: count)
    }
}

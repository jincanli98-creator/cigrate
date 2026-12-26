import Foundation

/// 一根烟烧到哪了。只算数值，不管怎么画。整个画面的状态在 RitualScene 里，它每一帧调这里的 step。
///
/// 算法和单位跟浏览器原型（prototype/proto.js 的 update）一样，改的时候两边一起改。
/// 长度的单位是原型画面里的像素：原型画面宽 390，正好是 iPhone 上的点。
struct Cigarette: Equatable, Sendable {
    /// 火头那一圈有多高（原型里的 EH）。
    static let emberHeight = 7.0

    /// 吸的时候火头亮起来的快慢（秒）。原型里写死的，不在可调的参数里。
    private static let glowRiseTime = 0.22
    /// 烟丝烧成灰会缩短一点。
    private static let ashShrink = 0.85
    /// 烟灰短于这么多弹不下来。
    private static let shortestFlick = 3.0

    /// 尺寸是拿出来的那一刻照配方定的，抽到一半改配方不影响手上这一根。
    let tobaccoLength: Double
    let filterLength: Double
    let width: Double
    /// 滤嘴里有没有爆珠。
    let hasCapsule: Bool
    /// 外观。
    let look: CigaretteLook

    /// 烧掉了多长：0 是新的一根，快到 tobaccoLength 就烧到滤嘴了。
    private(set) var burn = 0.0
    /// 上一次掉烟灰（或者弹烟灰）的时候烧到哪了。
    private(set) var ashBase = 0.0
    /// 火头的亮度。没点着是 0；点着以后在 Tuning 的 emberIdle 和 emberInhale 之间变。
    private(set) var glow = 0.0
    private(set) var isLit = false
    /// 被火苗烤了多少，0...1，到 1 就点着（原型里的 lightProg）。
    private(set) var lightProgress = 0.0
    /// 爆珠捏破了。
    private(set) var isCapsulePopped = false

    /// 照配方拿一根新的。
    init(tuning: Tuning = Tuning()) {
        tobaccoLength = tuning.tobaccoLength
        filterLength = tuning.filterLength
        width = tuning.cigaretteWidth
        hasCapsule = tuning.capsule
        look = tuning.look
    }

    /// 整根有多长（原型里的 CL）。
    var length: Double { filterLength + tobaccoLength }

    /// 还剩多长（滤嘴底到烧着的那一圈）。
    var remainingLength: Double { length - burn }

    /// 挂在烟头上还没掉的烟灰有多长。
    var ashLength: Double { (burn - ashBase) * Self.ashShrink }

    /// 烧到滤嘴了。
    var isBurnedOut: Bool { burn >= tobaccoLength - 1.5 }

    /// 爆珠在滤嘴的正中间：离滤嘴底多远。
    var capsuleCenter: Double { filterLength * 0.5 }

    /// 捏破爆珠。一根只能捏一次，没有爆珠的捏不了；捏破了返回 true。点没点着都能捏。
    mutating func popCapsule() -> Bool {
        guard hasCapsule, !isCapsulePopped else { return false }
        isCapsulePopped = true
        return true
    }

    /// 没点着的时候：烟头在火苗里就一点点烤红，火苗拿开了又慢慢凉下去。烤够了返回 true，该点着了。
    mutating func heat(seconds: Double, inFlame: Bool, tuning: Tuning) -> Bool {
        guard !isLit, seconds > 0 else { return false }
        if inFlame {
            lightProgress += seconds / max(tuning.lightTime, 0.001)
            glow = max(glow, lightProgress * 0.5)
            return lightProgress >= 1
        }
        lightProgress = max(0, lightProgress - seconds * 0.6)
        glow = max(0, glow - seconds)
        return false
    }

    /// 点着：火头先亮一下。
    mutating func ignite() {
        guard !isLit, !isBurnedOut else { return }
        isLit = true
        lightProgress = 1
        glow = 0.9
    }

    /// 过了 seconds 秒，inhaling 是这段时间有没有在吸。flicker 是火头亮度的抖动，1 是不抖。
    mutating func step(seconds: Double, inhaling: Bool, tuning: Tuning, flicker: Double = 1) {
        guard isLit, seconds > 0 else { return }

        let rate = tobaccoLength / max(tuning.burnIdleSec, 0.001)
            * (inhaling ? tuning.burnInhaleMul : 1) * tuning.timeScale
        burn = min(tobaccoLength - 1, burn + rate * seconds)

        // 火头：吸的时候很快亮起来，松开以后慢慢暗下去
        let target = (inhaling ? tuning.emberInhale : tuning.emberIdle) * flicker
        let time = target > glow ? Self.glowRiseTime : max(tuning.emberDecay, 0.001)
        glow += (target - glow) * (1 - exp(-seconds / time))
    }

    /// 烟灰掉下来（弹的，或者太长自己掉的）。返回掉了多长；太短的弹不下来，返回 0。
    /// 掉了以后露出来的火头会亮一下。
    @discardableResult
    mutating func dropAsh() -> Double {
        let fallen = ashLength
        guard fallen >= Self.shortestFlick else { return 0 }
        ashBase = burn
        glow = max(glow, 0.8)
        return fallen
    }

    /// 一滴雨打在火头上：一下子暗到原来的 share 那么多，接着自己又亮回来（不会灭）。原型里还没有。
    mutating func dampen(to share: Double) {
        guard isLit else { return }
        glow *= Noise.clamp(share, 0, 1)
    }

    /// 掐灭或者烧完以后，火头很快暗下去。
    mutating func fade(seconds: Double) {
        glow *= exp(-seconds * 6)
    }
}

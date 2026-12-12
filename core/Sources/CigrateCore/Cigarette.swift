import Foundation

/// 一根烟烧到哪了。只算数值，不管怎么画：画面每一帧调一次 step，再照这几个数去画。
///
/// 算法和单位跟浏览器原型（prototype/proto.js 的 update）一样，改的时候两边一起改。
/// 长度的单位是原型画面里的像素：原型画面宽 390，正好是 iPhone 上的点。
struct Cigarette: Equatable, Sendable {
    /// 烟丝那一段有多长（原型里的 TL）。
    static let tobaccoLength = 214.0
    /// 滤嘴有多长（原型里的 FL）。
    static let filterLength = 78.0
    /// 吸的时候火头亮起来的快慢（秒）。原型里写死的，不在可调的参数里。
    private static let glowRiseTime = 0.22
    /// 烟丝烧成灰会缩短一点。
    private static let ashShrink = 0.85
    /// 烟灰短于这么多弹不下来。
    private static let shortestFlick = 3.0

    /// 烧掉了多长：0 是新的一根，到 tobaccoLength 就烧到滤嘴了。
    private(set) var burn: Double = 0
    /// 上一次掉烟灰（或者弹烟灰）的时候烧到哪了。
    private(set) var ashBase: Double = 0
    /// 火头的亮度。没点着是 0；点着以后在 Tuning 的 emberIdle 和 emberInhale 之间变。
    private(set) var glow: Double = 0
    private(set) var isLit = false

    /// 挂在烟头上还没掉的烟灰有多长。
    var ashLength: Double { (burn - ashBase) * Self.ashShrink }

    /// 烧到滤嘴了。
    var isBurnedOut: Bool { burn >= Self.tobaccoLength }

    /// 点着。烧完的点不着。
    mutating func light(tuning: Tuning) {
        guard !isBurnedOut else { return }
        isLit = true
        glow = max(glow, tuning.emberIdle)
    }

    /// 过了 seconds 秒，inhaling 是这段时间有没有在吸。
    /// 返回这一步里自己掉下来的烟灰长度，没掉是 0。
    @discardableResult
    mutating func step(seconds: Double, inhaling: Bool, tuning: Tuning) -> Double {
        guard isLit, seconds > 0 else { return 0 }

        let rate = Self.tobaccoLength / max(tuning.burnIdleSec, 0.001) * (inhaling ? tuning.burnInhaleMul : 1)
        burn = min(Self.tobaccoLength, burn + rate * seconds)

        // 火头：吸的时候很快亮起来，松开以后慢慢暗下去
        let target = inhaling ? tuning.emberInhale : tuning.emberIdle
        let time = target > glow ? Self.glowRiseTime : max(tuning.emberDecay, 0.001)
        glow += (target - glow) * (1 - exp(-seconds / time))

        var fallen = 0.0
        if ashLength > tuning.ashMax {
            fallen = ashLength
            ashBase = burn
        }
        if isBurnedOut {
            isLit = false
            glow = 0
        }
        return fallen
    }

    /// 弹烟灰。返回弹掉的长度；太短的弹不下来，返回 0。
    @discardableResult
    mutating func flickAsh() -> Double {
        let fallen = ashLength
        guard fallen >= Self.shortestFlick else { return 0 }
        ashBase = burn
        return fallen
    }

    /// 掐灭。
    mutating func stubOut() {
        isLit = false
        glow = 0
    }
}

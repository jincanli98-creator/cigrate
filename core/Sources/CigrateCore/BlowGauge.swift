import Foundation

/// 麦克风的读数怎么变成「吹得有多使劲」（0...1）。这里只算数；麦克风在 App 的 Breath 里，每一帧拿读数来问一次。
///
/// 气流打在麦克风上是一片很低的轰轰声：低频那一段比 floor 响才算在吹，响到 ceiling 算使足了劲
/// （配方里的 blowFloor、blowCeiling）。
///
/// 周围本来就吵（风里、空调底下、地铁口）的话，低频会一直比 floor 响。所以另外记着「周围平常有多响」，
/// 要比它再响 rise 分贝才算吹（2026-12-22 加的。早先的办法是松口以后等麦克风静下来才开始听：
/// 松手就接着吹的那一口整口都不算，周围吵的地方永远等不到，烟就一直含着）。
/// 周围有多响是慢慢跟过去的：变安静马上跟，变吵要好几秒才跟上，所以吹的那一两秒不会被当成「周围变吵了」。
struct BlowGauge: Equatable, Sendable {
    /// 要比周围响这么多分贝才算在吹。
    static let rise = 8.0
    /// 周围变吵了，这么多秒跟上一大半；变安静了，这么多秒跟上。
    static let louder = 8.0
    static let quieter = 0.3

    /// 周围平常有多响（低频那一段，分贝）；还没听过是 nil。
    private(set) var ambient: Double?
    /// 平滑过的力度，0...1。
    private(set) var strength = 0.0

    /// 听一帧，回这一帧吹得有多使劲。low、all 是低频那一段、全部各有多响（分贝），fresh 是这个读数是不是新的
    /// （麦克风卡住了就不是），seconds 是这一帧有多长。
    /// deaf 是这会儿读数不能信（RitualScene.isDeafToBlow：正吸着，手机在震；防风、电弧的火开着，喇叭在响；
    /// 刚松口，震动的余音还没过）：不听，也不算进「周围有多响」，过了以后从零听起。
    mutating func hear(low: Double, all: Double, fresh: Bool, deaf: Bool, floor: Double, ceiling: Double,
                       seconds dt: Double) -> Double {
        guard !deaf else {
            strength = 0
            return 0
        }
        var target = 0.0
        if fresh {
            let usual: Double = ambient ?? low
            let pace: Double = low < usual ? Self.quieter : Self.louder
            let settled: Double = usual + (low - usual) * (1 - exp(-dt / pace))
            ambient = settled
            // 低频要占到一成以上才算，不然是别的声音（说话、音乐）
            if low > all - 10 {
                let threshold: Double = max(floor, settled + Self.rise)
                target = Noise.clamp((low - threshold) / max(ceiling - floor, 1), 0, 1)
            }
        }
        // 麦克风一秒只报十来次，中间平滑一下，烟才不会一顿一顿的；起得快，落得慢一点
        let pace: Double = target > strength ? 18 : 9
        strength += (target - strength) * (1 - exp(-pace * dt))
        return strength < 0.02 ? 0 : strength
    }
}

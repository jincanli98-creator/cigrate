import Foundation

/// 原型开头的那几个小工具，照抄（prototype/proto.js「小工具」一节）。
/// 同样的输入得到同样的数，画出来的抖动、摆动、纹理才和原型一样。
enum Noise {
    static func clamp(_ v: Double, _ a: Double, _ b: Double) -> Double {
        v < a ? a : v > b ? b : v
    }

    static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
        a + (b - a) * t
    }

    /// x 从 a 到 b，结果从 0 平滑地变到 1。
    static func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = clamp((x - a) / (b - a), 0, 1)
        return t * t * (3 - 2 * t)
    }

    /// 0..<1 的伪随机数，同一个 n 永远得到同一个数。
    static func hash(_ n: Double) -> Double {
        let s: Double = sin(n * 127.1 + 311.7) * 43758.5453
        return s - s.rounded(.down)
    }

    /// 0...1 的平滑噪声。
    static func value(_ x: Double) -> Double {
        let i = x.rounded(.down)
        let f = x - i
        return lerp(hash(i), hash(i + 1), f * f * (3 - 2 * f))
    }

    /// -1...1 的平滑噪声（原型里的 sn）。
    static func signed(_ x: Double) -> Double {
        value(x) * 2 - 1
    }

    /// 三层叠起来的平滑噪声，大约 -1...1。
    static func fbm(_ x: Double) -> Double {
        let low: Double = signed(x) * 0.62
        let middle: Double = signed(x * 2.17 + 13.7) * 0.28
        let high: Double = signed(x * 4.61 + 71.3) * 0.10
        return low + middle + high
    }

    static func hash2(_ i: Double, _ j: Double) -> Double {
        let s: Double = sin(i * 127.1 + j * 311.7) * 43758.5453
        return s - s.rounded(.down)
    }

    /// 二维的平滑噪声，0...1。
    static func value2(_ x: Double, _ y: Double) -> Double {
        let i = x.rounded(.down), j = y.rounded(.down)
        let fx = x - i, fy = y - j
        let ux = fx * fx * (3 - 2 * fx), uy = fy * fy * (3 - 2 * fy)
        let top = lerp(hash2(i, j), hash2(i + 1, j), ux)
        let bottom = lerp(hash2(i, j + 1), hash2(i + 1, j + 1), ux)
        return lerp(top, bottom, uy)
    }

    /// 二维、三层叠起来的平滑噪声，0...1。
    static func fbm2(_ x: Double, _ y: Double) -> Double {
        let low: Double = value2(x, y) * 0.55
        let middle: Double = value2(x * 2.1 + 5.2, y * 2.1 + 1.3) * 0.3
        let high: Double = value2(x * 4.3 + 9.1, y * 4.3 + 7.7) * 0.15
        return low + middle + high
    }
}

/// 能指定种子的随机数（SplitMix64）。画面用随机的种子；测试里种子固定，结果就固定。
struct SeededRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// 0..<1。
    mutating func unit() -> Double {
        Double(next() >> 11) / 9_007_199_254_740_992
    }

    /// a..<b。
    mutating func range(_ a: Double, _ b: Double) -> Double {
        a + unit() * (b - a)
    }
}

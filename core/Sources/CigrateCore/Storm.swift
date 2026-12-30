import Foundation

/// 闪电：先从云里往下探，碰着地了一下子全亮，再闪两下，慢慢暗下去。主干拐来拐去，边上岔出去几条，只有头一下看得清。
/// 下雨的夜里隔一阵自己打一道，远近不一，有时候只有云里头亮一下；什么时候打只看钟点，
/// 画面（Outside）和雷声（CloseScene）照的是同一张表。照小样写（prototype/close/scenes.js 的 crook、strokes、storm）。
enum Storm {
    /// 正打着的一道。
    struct Strike: Equatable, Sendable {
        /// 长什么样由它定：同一道每一帧都一样。
        var seed: Double
        /// 打下来几秒了。
        var age: Double
        /// 多远：0 就在眼前，1 在天边。
        var far: Double
        /// 只在云里头亮一下，看不见那一道。
        var isInside = false
        /// 只闪一下，不连着闪（手机上开着「减弱动态效果」的）。
        var isOnce = false
    }

    /// 这一刻主干、岔出去的、它跟前的云各亮几成，往下探到几成。
    struct Glow: Equatable, Sendable {
        var trunk: Double
        var limb: Double
        var sky: Double
        var reach: Double
    }

    /// 一道从头到尾几秒。
    static let length = 1.6

    /// 隔多久轮到一道（十回里大约有一回半不打）：雨夜勤一点，窗边下雨的那几天疏一点。
    private static func gap(_ isWild: Bool) -> Double {
        isWild ? 11 : 26
    }

    /// 第 n 回：从什么时候开始打，多远。
    private static func turn(_ n: Double, every: Double) -> (start: Double, seed: Double, far: Double)? {
        let seed: Double = n * 2.7 + 5
        guard K.hash(seed + 4.4) >= 0.15 else { return nil }
        let start: Double = (n + 0.1 + 0.7 * K.hash(seed)) * every
        return (start, seed, 0.25 + 0.75 * K.hash(seed + 9.1))
    }

    /// 这一刻正打着哪一道。isWild：雨夜（不是的话就是窗边下雨的那几天）。
    static func strike(at time: Double, isWild: Bool) -> Strike? {
        let every = gap(isWild)
        guard let next = turn((time / every).rounded(.down), every: every) else { return nil }
        let age: Double = time - next.start
        guard age >= 0, age <= length else { return nil }
        return Strike(seed: next.seed, age: age, far: next.far, isInside: K.hash(next.seed + 3 * 6.7) < 0.3)
    }

    /// 雷声比闪电晚几秒到：越远越晚。
    static func delay(far: Double) -> Double {
        0.5 + 3.4 * far
    }

    /// 从 a 到 b 这一小会儿，有没有一声雷传到；有的话回那一道有多远。
    static func heard(from a: Double, to b: Double, isWild: Bool) -> Double? {
        let every = gap(isWild), last = (b / every).rounded(.down)
        for n in [last - 1, last] {
            guard let next = turn(n, every: every) else { continue }
            let at: Double = next.start + delay(far: next.far)
            if at > a, at <= b {
                return next.far
            }
        }
        return nil
    }

    static func glow(_ t: Double, isOnce: Bool = false) -> Glow {
        func fade(_ from: Double, _ slow: Double) -> Double {
            t < from ? 0 : exp(-(t - from) / slow)
        }
        let first = fade(0.10, isOnce ? 0.20 : 0.07)
        let again: Double = isOnce ? 0 : 0.85 * fade(0.24, 0.05) + 0.6 * fade(0.38, 0.13)
        let feeler: Double = t < 0.10 ? 0.30 : 0
        let sky: Double = first + again + 0.30 * fade(0.10, 0.42) + feeler * 0.4
        return Glow(trunk: first + again + feeler, limb: first + 0.22 * again + feeler, sky: sky,
                    reach: K.ss(-0.02, 0.10, t))
    }

    /// 一笔折线：两头定好，中间一层一层地往边上拐。
    static func crook(_ seed: Double, _ a: V2, _ b: V2, levels: Int, rough: Double) -> [V2] {
        var path = [a, b]
        for n in 0..<levels {
            var next = [path[0]]
            for i in 1..<path.count {
                let p = path[i - 1], q = path[i]
                let k: Double = (K.hash(seed + Double(n) * 17.3 + Double(i) * 5.1) - 0.5) * rough
                let x: Double = (p.x + q.x) / 2 - (q.y - p.y) * k, y: Double = (p.y + q.y) / 2 + (q.x - p.x) * k * 0.5
                next.append(V2(x, y))
                next.append(q)
            }
            path = next
        }
        return path
    }
}

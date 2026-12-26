import Foundation

/// 一个地方的空气是什么脾气。纯数据，一处一份（Backdrop.air）；这一刻的风有多大，看 Breeze。
///
/// 2026-12-26 加的：早先几个地方只有画面和声音不一样，烟在哪都是笔直地往上走，场景就只是一张背景。
/// 全是默认值就是一点风都没有（暗处）：那时候烟和火跟浏览器原型一模一样。原型里还没有这一块。
struct Air: Equatable, Sendable {
    /// 平常横着的风有多快（点每秒）。往哪边吹是每一根烟自己定的（Breeze.side）。
    var steady = 0.0
    /// 平常的风一起一伏占几成。海边跟着浪走。
    var swell = 0.0
    /// 左右来回晃的风最快有多快（点每秒）。不分往哪边吹：车厢晃，烟跟着晃。
    var sway = 0.0
    /// 一起一伏、来回晃，多久一个来回（秒）。
    var wave = 6.0
    /// 一阵大风最多再加多快（点每秒），0 是没有这一阵一阵的；平均多久来一阵、一阵多长（秒）。
    var gust = 0.0
    var gustEvery = 10.0
    var gustLasts = 3.0
    /// 往下压的风有多快（点每秒）：飞机上头顶的出风口。
    var sink = 0.0
    /// 细烟升得快几倍：潮的地方升不起来。
    var rise = 1.0
    /// 吐出来的烟翻卷得厉害几倍。
    var stir = 1.0
    /// 平均多久颠一下（秒），0 是不颠。飞机上才有。
    var bumpEvery = 0.0
}

extension Backdrop {
    /// 这个地方的空气。数字是照「烟往上升一秒 78 个点」配的：横着 13 是稍稍斜一点，30 一眼看得出歪着飘，
    /// 天台上来一阵的时候将近一半是横着走的。
    var air: Air {
        switch self {
        case .dark:
            // 原型那种：没有风
            Air()
        case .rooftop:
            // 楼间的风：平常一点点，过一会儿来一阵大的，把烟整个压歪
            Air(steady: 13, gust: 60, gustEvery: 9, gustLasts: 3.6, stir: 1.25)
        case .rain:
            // 雨夜：潮，几乎没有风，烟升得慢、沉沉地堆在眼前
            Air(steady: 3, rise: 0.8, stir: 0.7)
        case .sea:
            // 海风：一直往一边吹，跟着浪一起一伏（环境声里也是六秒一道浪）
            Air(steady: 30, swell: 0.4, wave: 6, stir: 1.1)
        case .train:
            // 高铁：窗是封死的，没有风；车身轻轻地晃，烟跟着左右摆
            Air(sway: 22, wave: 3.4, stir: 0.9)
        case .plane:
            // 飞机：头顶的出风口往下、往一边吹，隔一阵颠一下
            Air(steady: 22, sink: 14, stir: 1.15, bumpEvery: 32)
        }
    }
}

/// 这一刻的风。默认值是没有风：拿它去算，跟没有这回事一模一样（加 0、乘 1）。
struct Draft: Equatable, Sendable {
    /// 横着、竖着有多快（点每秒，x 往右、y 往下）。
    var x = 0.0
    var y = 0.0
    /// 细烟升得快几倍；烟团翻卷得厉害几倍。
    var rise = 1.0
    var stir = 1.0
    /// 正来着的那一阵大风有多猛，0...1。风声看它。
    var gust = 0.0

    /// 横着的风有多大，0...1（一秒六十个点以上都算 1）：火苗抖、烟头被吹亮看它。
    var strength: Double {
        min(1, abs(x) / 60)
    }

    /// 风调到几成（调参面板里的「场景自己的风」）。
    func scaled(by share: Double) -> Draft {
        Draft(x: x * share, y: y * share, rise: 1 + (rise - 1) * share, stir: 1 + (stir - 1) * share,
              gust: min(1, gust * share))
    }

    /// 往 goal 走 share 那么多（0...1）：换了地方，风不是一下子就变的。
    func eased(to goal: Draft, by share: Double) -> Draft {
        let next = Draft(x: Noise.lerp(x, goal.x, share), y: Noise.lerp(y, goal.y, share),
                         rise: Noise.lerp(rise, goal.rise, share), stir: Noise.lerp(stir, goal.stir, share),
                         gust: Noise.lerp(gust, goal.gust, share))
        // 到了没有风的地方：快停的时候就算停了
        if goal == Draft(), abs(next.x) < 0.05, abs(next.y) < 0.05, abs(next.rise - 1) < 0.002,
           abs(next.stir - 1) < 0.002 {
            return goal
        }
        return next
    }
}

/// 一根烟的工夫里，这个地方的风：往哪边吹、几时来一阵。每换一根都重新定一个；
/// 同一个 Breeze 问同一个时刻，答案总是一样的。
struct Breeze: Equatable, Sendable {
    /// 是哪个地方的。
    let place: Backdrop
    /// 往哪边吹：1 是往右（从左边来），-1 是往左（从右边来）。
    let side: Double
    /// 几时来一阵、多大，照它算。
    let seed: Double

    init(place: Backdrop = .dark, side: Double = 1, seed: Double = 0) {
        self.place = place
        self.side = side
        self.seed = seed
    }

    /// 重新定一个。往右吹的多一点：烟头在画面左边，往左吹的话烟一会儿就飘出画面了。
    init(place: Backdrop, random: inout SeededRandom) {
        let side: Double = random.unit() < 0.65 ? 1 : -1
        self.init(place: place, side: side, seed: random.range(0, 1000))
    }

    var air: Air {
        place.air
    }

    /// 第 time 秒，那一阵大风有多猛，0...1。每 gustEvery 秒里来一阵，几时起、多猛都不一样；起得快，落得慢。
    func gust(at time: Double) -> Double {
        let air = self.air
        guard air.gust > 0, air.gustEvery > 0, air.gustLasts > 0, time >= 0 else { return 0 }
        let turn: Double = (time / air.gustEvery).rounded(.down)
        let spare: Double = max(0, air.gustEvery - air.gustLasts)
        let start: Double = turn * air.gustEvery + spare * Noise.hash(seed + turn * 1.37)
        let u: Double = (time - start) / air.gustLasts
        guard u > 0, u < 1 else { return 0 }
        let strength: Double = 0.6 + 0.4 * Noise.hash(seed * 1.7 + turn * 2.11 + 5)
        return strength * Noise.smooth(0, 0.3, u) * (1 - Noise.smooth(0.4, 1, u))
    }

    /// 第 time 秒的风。
    func draft(at time: Double) -> Draft {
        let air = self.air
        guard air != Air() else { return Draft() }
        let gust = self.gust(at: time)
        let phase: Double = 2 * Double.pi * time / max(air.wave, 0.1) + seed
        // 平常的风也不是死的：一起一伏，再加一点说不准的
        let wander: Double = 1 + 0.3 * Noise.fbm(time * 0.4 + seed)
        let steady: Double = air.steady * (1 + air.swell * sin(phase)) * wander
        let across: Double = side * (steady + air.gust * gust) + air.sway * sin(phase)
        return Draft(x: across, y: air.sink * wander, rise: air.rise, stir: air.stir * (1 + 0.6 * gust), gust: gust)
    }

    /// 从第 start 秒到第 end 秒这一小段里，有没有颠一下。
    func bumps(from start: Double, to end: Double) -> Bool {
        let every = air.bumpEvery
        guard every > 0, end > start, start >= 0 else { return false }
        // 每 every 秒里颠一下，落在这一段的中间，不挨着头尾
        let turn: Double = (end / every).rounded(.down)
        let at: Double = (turn + 0.25 + 0.6 * Noise.hash(seed * 0.7 + turn * 3.3)) * every
        return at > start && at <= end
    }

    /// 风从左边来还是右边来；没有一直往一边吹的风（暗处、车厢里）是 nil。抽完的那张卡片上写。
    var isFromLeft: Bool? {
        guard air.steady >= 10 else { return nil }
        return side > 0
    }
}

extension Sighting {
    /// 来的那一下，车厢里的空气连着手上的烟被推了多大一把（点每秒）：对面来车的气浪、进隧道的那一下。
    var shove: Double {
        switch self {
        case .passingTrain: 150
        case .tunnel: 90
        case .bridge: 40
        default: 0
        }
    }
}

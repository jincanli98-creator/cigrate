import Foundation

/// 天台上看出去的那片城：三排楼，每栋楼的窗排成格子。画法在 App 的 BackdropPainter，这里只算楼和窗摆在哪、哪一扇亮。
/// 楼和窗都是照编号算出来的（Noise.hash），跟画面多高没关系：竖着的位置都从地平线量起（往下是正），
/// 画面多高只决定地平线在哪、最底下截到哪。横着的是原型画面的单位（宽 390）。
///
/// 「你的窗」：每忍住一次，城里就有一扇窗专门为这一次亮起来，以后在记录页点它还能看是哪一晚。
/// 挑的是在哪个画面里都看得见的那些：不被前排的楼挡住，也不太靠下（记录页顶上、小组件里的画面矮，底下会被截掉）。
/// 按它们原来（照「亮几成」）亮起来的先后排好：第 n 次忍住，亮的就是第 n 扇。别的窗还照「亮几成」来。
enum Skyline {
    /// 一排楼：最矮的楼顶离地平线多远（往上是负的）、最多再高出多少、窗亮的倍数（远的一排暗一点，近的亮一点）。
    struct Row: Sendable {
        let top: Double
        let tall: Double
        let litFactor: Double
    }

    /// 从远到近三排。数字跟 BackdropPainter 原来写死的一样。
    static let rows = [
        Row(top: -46, tall: 44, litFactor: 0.9),
        Row(top: -18, tall: 60, litFactor: 1.2),
        Row(top: 34, tall: 70, litFactor: 0.6),
    ]

    /// 一栋楼。
    struct Building: Sendable {
        let row: Int
        let index: Int
        /// 这栋楼的编号：高矮宽窄、哪扇窗亮都照它算。
        let seed: Double
        /// 左边在哪。
        let x: Double
        let wide: Double
        /// 楼顶离地平线多远（往上是负的）。
        let roof: Double
        /// 特别高的几栋，顶上有一盏一闪一闪的红灯。
        let isTower: Bool

        /// 一层有几扇窗。
        var columns: Int {
            max(0, Int((wide - 6) / 6))
        }

        /// 第 column 列、从楼顶往下第 floor 层那扇窗的骰子：小于「亮几成 × 这一排的倍数」就亮着。
        func dice(column: Int, floor: Int) -> Double {
            Noise.hash2(seed * 3.7 + Double(column), Double(floor) * 1.3 + seed)
        }

        /// 那扇窗的左上角（竖着从地平线量）。
        func window(column: Int, floor: Int) -> Vec {
            Vec(x: x + 4 + Double(column) * 6, y: roof + 5 + Double(floor) * 8)
        }
    }

    /// 一扇窗：哪一排、第几栋、第几列、从楼顶往下第几层。
    struct Window: Hashable, Sendable {
        let row: Int
        let building: Int
        let column: Int
        let floor: Int
    }

    /// 窗有多大。
    static let windowWidth = 2.6
    static let windowHeight = 3.4
    /// 一栋楼的窗最多往下排这么深（从楼顶量）。
    static let windowDepth = 130.0
    /// 什么都没忍住的时候城里也零星亮着几成（Journal.litShare 的起点）：这些不是谁点的。
    static let baseShare = 0.06
    /// 「你的窗」只挑这一条以上的（从地平线往下量）：记录页顶上、小组件里的画面矮，再往下会被截掉。
    static let mineLimit = 40.0
    /// 地平线在画面高的几成处（BackdropPainter 画天台照这个数；RitualScene 算一扇窗在画面上哪里也用它）。
    static let horizonShare = 0.64

    /// 三排楼，从左到右。
    static let buildings: [[Building]] = rows.indices.map(layout)

    /// 一排楼：从左到右一栋挨一栋，高矮宽窄照编号定。
    private static func layout(_ row: Int) -> [Building] {
        let spec = rows[row]
        var result: [Building] = []
        var x: Double = -10 - Noise.hash(Double(row) * 7.3) * 20
        var index = 0
        while x < Stage.width, index < 40 {
            let seed: Double = Double(row) * 100 + Double(index)
            let wide: Double = 22 + Noise.hash(seed + 0.1) * 30
            let isTower = Noise.hash(seed + 0.3) > 0.85
            let rise: Double = Noise.hash(seed + 0.2) * spec.tall + (isTower ? spec.tall * 0.7 : 0)
            let roof: Double = spec.top + spec.tall - rise
            result.append(Building(row: row, index: index, seed: seed, x: x, wide: wide, roof: roof, isTower: isTower))
            x += wide + 1 + Noise.hash(seed + 0.4) * 5
            index += 1
        }
        return result
    }

    /// 这扇窗亮起来的门槛：「亮几成」超过它就亮（远的一排要亮得多一点才轮到它）。
    static func threshold(_ window: Window) -> Double {
        let building = buildings[window.row][window.building]
        return building.dice(column: window.column, floor: window.floor) / rows[window.row].litFactor
    }

    /// 这扇窗的左上角（竖着从地平线量）。
    static func origin(of window: Window) -> Vec {
        buildings[window.row][window.building].window(column: window.column, floor: window.floor)
    }

    /// 你的窗，按亮起来的先后排好：第 0 扇是第一次忍住点亮的。
    static let mine: [Window] = {
        var found: [(threshold: Double, window: Window)] = []
        for (row, line) in buildings.enumerated() {
            for building in line where building.columns > 0 {
                var floor = 0
                while Double(floor) * 8 + 5 < windowDepth {
                    for column in 0..<building.columns {
                        let window = Window(row: row, building: building.index, column: column, floor: floor)
                        let corner = building.window(column: column, floor: floor)
                        let rank = threshold(window)
                        guard rank >= baseShare, corner.y + windowHeight <= mineLimit,
                              corner.x >= 4, corner.x + windowWidth <= Stage.width - 4,
                              corner.y + windowHeight <= frontRoof(row: row, from: corner.x,
                                                                    to: corner.x + windowWidth)
                        else { continue }
                        found.append((rank, window))
                    }
                    floor += 1
                }
            }
        }
        return found.sorted { $0.threshold < $1.threshold }.map(\.window)
    }()

    /// 你的窗是第几扇。不是你的窗是 nil。
    static let mineRank: [Window: Int] = Dictionary(uniqueKeysWithValues: mine.enumerated().map { ($1, $0) })

    /// 前面几排楼在 [from, to] 这一段上最高的楼顶；没有楼挡着是无穷大。
    private static func frontRoof(row: Int, from: Double, to: Double) -> Double {
        var best = Double.infinity
        for front in buildings.dropFirst(row + 1) {
            for building in front where building.x < to && building.x + building.wide > from {
                best = min(best, building.roof)
            }
        }
        return best
    }

    /// 这扇窗现在亮没亮。lit 是城里亮了几成（Scenery.lit），resisted 是一共忍住了几次（Scenery.resisted）。
    /// 你的窗：刚开始就亮着的那些，加上排在前 resisted 扇的；别的窗照「亮几成」。
    static func isLit(_ window: Window, building: Building, lit: Double, resisted: Int) -> Bool {
        let dice = building.dice(column: window.column, floor: window.floor)
        let factor = rows[window.row].litFactor
        if dice < baseShare * factor {
            return true
        }
        if let rank = mineRank[window] {
            return rank < resisted
        }
        return dice < lit * factor
    }

    /// 离 (x, y)（竖着从地平线量）最近的、已经亮了的你的窗是第几扇；reach 以内一扇都没有是 nil。
    static func nearestMine(x: Double, y: Double, resisted: Int, reach: Double = 10) -> Int? {
        var best: Int?
        var bestDistance = reach
        for rank in 0..<min(resisted, mine.count) {
            let corner = origin(of: mine[rank])
            let dx: Double = corner.x + windowWidth / 2 - x
            let dy: Double = corner.y + windowHeight / 2 - y
            let distance = (dx * dx + dy * dy).squareRoot()
            if distance < bestDistance {
                best = rank
                bestDistance = distance
            }
        }
        return best
    }
}

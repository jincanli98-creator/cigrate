import CoreGraphics
import CoreText
import Foundation

/// 把一根烟、一个打火机、一盒火柴的外皮画成两张图，再由着色器包到东西上：一张是颜色，一张说明这块是什么料。
/// 照小样写（prototype/close/kit.js 的 art、pattern、paintCig、paintLighter、paintBox）：改一边要改另一边。
/// 不碰 UIKit：云端的命令行小工具也编这个文件（tools/shoot）。
enum CloseArt {
    /// 画好的两张，一个点四个字节，头一行在上。
    struct Pair: Sendable {
        let width: Int
        let height: Int
        let skin: [UInt8]
        let stuff: [UInt8]
    }

    /// 这块是什么料：金属几成；（烟）水松纸的斑、（打火机）糙几成；是不是印上去的（底下的纹理不透出来）。
    private typealias Stuff = SIMD3<Double>
    private static let foil = Stuff(1, 0, 1)
    private static let printed = Stuff(0, 0, 1)

    // MARK: - 烟

    /// 一根烟的外皮。横着是绕一圈（正中朝着人），竖着从嘴到火头。
    static func cigarette(_ s: CigaretteShape, photo: CGImage? = nil) -> Pair {
        let round: Double = 2 * .pi * s.radius
        let board = Board(512, 2048, round, s.length, isUpward: true)
        let mid = round / 2, f: Double = s.isLeaf ? 0 : s.filterLength, long: Double = s.length - f, print = s.print
        board.rect(0, 0, round, s.length, s.paper)
        if print.motif != .plain {
            let cell: Double = round / (print.motif == .stripes ? 10 : print.motif == .marble ? 3 : 5)
            pattern(board, print.motif, 0, f, round, long, s.paper, print.color, .zero, print.isFoil ? foil : printed, cell)
        }
        if let photo {
            board.photo(photo, 0, f, round, long, print)
        }
        if !s.isLeaf {
            let isCork = s.filter == .cork
            board.rect(0, 0, round, f, s.filterColor, isCork ? Stuff(0, 1, 0) : printed)
            if isCork {
                board.rect(0, f - 0.075, round, 0.03, 0xD8B46A, foil)
                board.rect(0, f - 0.16, round, 0.016, 0xD8B46A, foil)
            }
            if let trim = s.trim {
                board.rect(0, f - 0.10, round, 0.065, trim, foil)
                board.rect(0, f - 0.20, round, 0.022, trim, foil)
            }
            if s.isPerforated {
                let n = Int((round / 0.11).rounded())
                for i in 0..<n {
                    let x: Double = (Double(i) + 0.5) / Double(n) * round
                    board.dot(x, f - 1.02, 0.012, isCork ? 0x5E3D1C : 0xB9B2A6, printed)
                    board.dot(x, f - 0.94, 0.012, isCork ? 0x5E3D1C : 0xB9B2A6, printed)
                }
            }
            if s.hasCapsule {
                // 爆珠在哪：顺着烟看过去是压扁的，所以画长一点
                let edge: UInt32 = s.trim ?? (isCork ? 0x6B4826 : 0x9FB7A8), middle: Double = f - 1.55
                func oval(_ r: Double) -> [V2] {
                    (0..<40).map { i -> V2 in
                        let a: Double = Double(i) / 40 * 2 * .pi
                        return V2(mid + cos(a) * r, middle + sin(a) * r * 2.2)
                    }
                }
                board.line(oval(0.17), 0.026, edge, printed, isClosed: true)
                board.shape(oval(0.10), 0x7FDDB4, printed)
            }
        }
        if s.hasMark, print.isBlank {
            board.text("NOT A CIG", mid, f + 0.34, 0.115, 0x8F8670, printed)
            board.rect(mid - 0.42, f + 0.44, 0.84, 0.010, 0xB39A62, foil)
        }
        // 印的字在滤嘴和烟草相接的那一圈，横着排，像真的烟上印牌子的地方；雪茄的印在套着的那圈纸上
        let (words, wide) = rows(print.text), tall: Double = s.radius > 0.5 ? 1.25 : 0.8, most: Double = s.radius * 1.92
        let room: Double = s.band == nil ? 9 : (tall - 0.36) / (Double(max(words.count, 1)) * 1.16)
        let q = min(s.radius * 0.85, most / max(wide, 1), room), block: Double = Double(words.count) * q * 1.16
        let stuff = print.isFoil ? foil : printed
        var foot: Double = s.filterLength + 0.15
        if let band = s.band {
            sleeve(board, band, at: s.filterLength - 0.1, tall: tall, round: round, isPlain: !words.isEmpty)
            foot = s.filterLength - 0.1 + (tall - block) / 2
        } else if !words.isEmpty, photo != nil || print.motif != .plain {
            // 底下有花、有照片的，垫一圈素纸，字才看得清
            board.rect(0, s.filterLength, round, block + 0.30, s.paper)
            board.rect(0, s.filterLength + block + 0.27, round, 0.03, print.ink, stuff)
        }
        for (i, row) in words.enumerated() {
            board.text(row, mid - s.radius * 0.13, foot + block - (Double(i) + 0.5) * q * 1.16, q, print.ink, stuff, most: most)
        }
        return board.pair
    }

    /// 印在烟上的字怎么分行：中日韩的字三个以内一行，四到六个两行（四个字是两行两列，像盖了个章），再多三行；别的长了就在最靠中间的空格那里断开。
    /// wide 是最宽的一行有几个字高那么宽。
    static func rows(_ text: String) -> (rows: [String], wide: Double) {
        let letters = Array(text.trimmingCharacters(in: .whitespaces)), n = letters.count
        guard n > 0 else { return ([], 1) }
        if isEastern(text) {
            let lines: Double = n <= 3 ? 1 : n <= 6 ? 2 : 3, each = Int((Double(n) / lines).rounded(.up))
            return (stride(from: 0, to: n, by: each).map { String(letters[$0..<min($0 + each, n)]) }, Double(each))
        }
        let middle: Double = Double(n - 1) / 2, gaps = letters.indices.filter { letters[$0] == " " }
        guard n > 6, let cut = gaps.min(by: { abs(Double($0) - middle) < abs(Double($1) - middle) }) else {
            return ([String(letters)], Double(n) * 0.66)
        }
        let long = max(cut, n - cut - 1)
        return ([String(letters[..<cut]), String(letters[(cut + 1)...])], Double(long) * 0.66)
    }

    /// 雪茄上套的那一圈纸。isPlain：当中要印字，花就不画了。
    private static func sleeve(_ board: Board, _ color: UInt32, at y: Double, tall h: Double, round: Double, isPlain: Bool) {
        let gold: UInt32 = 0xD9B45F, mid = round / 2, center: Double = y + h / 2
        board.rect(0, y, round, h, color, printed)
        for (off, wide) in [(0.03, 0.05), (0.12, 0.018), (h - 0.08, 0.05), (h - 0.14, 0.018)] {
            board.rect(0, y + off, round, wide, gold, foil)
        }
        guard !isPlain else { return }
        board.ring(mid, center, h * 0.27, 0.03, gold, foil)
        board.dot(mid, center, h * 0.13, gold, foil)
        for i in 0..<12 {
            let a: Double = Double(i) / 12 * 2 * .pi
            board.dot(mid + cos(a) * h * 0.20, center + sin(a) * h * 0.20, 0.018, gold, foil)
        }
        for side in [-1.0, 1] {
            for i in 1..<5 {
                board.dot(mid + side * (h * 0.32 + Double(i) * 0.11), center, 0.022, gold, foil)
            }
        }
    }

    // MARK: - 打火机

    /// 打火机外皮上画的那一层。左边 w 宽的是正面（背面也是它），右边多出来的一条是侧面，绕一圈都接得上。
    /// 料子自己的纹理不在这儿（着色器的 stuff 现算）：光面的整张都是画的，别的只在印了东西的地方才盖上去（料的第三样）。
    static func lighter(_ s: LighterShape, photo: CGImage? = nil) -> Pair {
        let w = Lighter.skin.z, h = Lighter.skin.w, all = Lighter.round, mid = w / 2, print = s.print
        let board = Board(Int((768 * all / w).rounded()), Int((768 * h / w).rounded()), all, h, isUpward: false)
        let metal: Double = s.stuff == .plain ? s.metal : 0, ground = Stuff(metal, s.stuff == .plain ? s.matte : 0, 0)
        let stuff = print.isFoil ? foil : Stuff(metal, 0.6, 1)
        board.rect(0, 0, all, h, s.base, ground)
        if print.motif != .plain {
            // 花纹绕机身一圈；错开一点，让正面的正中落在一格的正中或者边上，左右才对称
            let size: Double = w / (print.motif == .marble ? 2.2 : 5), cell: Double = all / max(2, (all / size).rounded())
            let off: Double = mid - (w / cell).rounded() / 2 * cell
            for x in [off, off > 0 ? off - all : off + all] {
                pattern(board, print.motif, x, 0, all, h, s.base, print.color, ground, stuff, size)
            }
        }
        if let photo {
            board.photo(photo, 0, 0, w, h, print)
        }
        if !print.text.isEmpty {
            let top = Lighter.skin.y
            board.text(print.text, mid, top + (h - top) * 0.46, min(w * 0.34, 1.2), print.ink, stuff, most: w * 0.8)
        }
        return board.pair
    }

    // MARK: - 花纹

    /// 花纹：左右接得上（包在烟上要绕一圈），size 是一格多大。
    private static func pattern(_ board: Board, _ motif: Motif, _ x: Double, _ y: Double, _ w: Double, _ h: Double,
                                _ ground: UInt32, _ color: UInt32, _ groundStuff: Stuff, _ stuff: Stuff, _ size: Double) {
        if motif == .fade {
            board.fade(x, y, w, h, [ground, ground, color, color], groundStuff)
            return
        }
        board.rect(x, y, w, h, ground, groundStuff)
        board.clipped(x, y, w, h) {
            let n = max(2, Int((w / size).rounded())), s: Double = w / Double(n)
            switch motif {
            case .stripes:
                for i in 0..<n {
                    board.rect(x + Double(i) * s, y, s * 0.42, h, color, stuff)
                }
            case .diamonds:
                let far: Double = h / (s * 1.5) * s, before = Int((h / (s * 1.5)).rounded(.up)) + 1
                for i in -before...(n + 1) {
                    let a: Double = x + Double(i) * s, b: Double = x + w - Double(i) * s
                    board.line([V2(a, y), V2(a + far, y + h)], size * 0.075, color, stuff)
                    board.line([V2(b, y), V2(b - far, y + h)], size * 0.075, color, stuff)
                }
            case .dots:
                var j = 0
                while Double(j) * s * 0.87 < h + s {
                    for i in -1...n {
                        let off: Double = j % 2 == 1 ? 0.5 : 0
                        board.dot(x + (Double(i) + off) * s, y + Double(j) * s * 0.87, s * 0.21, color, stuff)
                    }
                    j += 1
                }
            case .waves:
                var j = -1
                while Double(j) * s * 0.55 < h + s {
                    let row = Double(j)
                    let points = (0...(n * 12)).map { i -> V2 in
                        let u: Double = Double(i) / 12
                        return V2(x + u * s, y + row * s * 0.55 + sin(u * 2 * .pi) * s * 0.16)
                    }
                    board.line(points, s * 0.09, color, stuff)
                    j += 1
                }
            case .stars:
                for k in 0..<Int((w * h / (size * size) * 7).rounded(.up)) {
                    // 压在接缝上的，另一头也画一份
                    for off in [-w, 0, w] {
                        star(board, Double(k), off, x, y, w, h, size, color, stuff)
                    }
                }
            case .marble:
                let veins = (0..<9).map { vein(Double($0), x, y, w, h, size) }
                // 每道纹粗细沿路变；底下先一层一层晕开，再画细的那一道，纹才像长在石头里
                for step in (0...7).reversed() {
                    let n = Double(step), much: Double = step > 0 ? 0.30 * pow(1 - n / 8, 1.6) : 1
                    let ink = blend(ground, color, much)
                    for vein in veins {
                        let more: Double = vein.thick * n * 0.9 + size * n * 0.006
                        for off in [-w, 0, w] {
                            board.shape(ribbon(vein.points, vein.thick, more, off), ink, step > 0 ? groundStuff : stuff,
                                        isSolid: true)
                        }
                    }
                }
            case .plain, .fade:
                break
            }
        }
    }

    /// 一颗星：大多是个小点，偶尔有一颗带芒。
    private static func star(_ board: Board, _ i: Double, _ off: Double, _ x: Double, _ y: Double, _ w: Double, _ h: Double,
                             _ size: Double, _ color: UInt32, _ stuff: Stuff) {
        let u: Double = x + K.hash(i * 1.7 + 3) * w + off, v: Double = y + K.hash(i * 2.3 + 9) * h
        let r: Double = size * (0.018 + 0.06 * pow(K.hash(i * 3.1), 5))
        let q: Double = size * 0.26, c: Double = q * 0.16
        guard u > x - q, u < x + w + q else { return }
        board.dot(u, v, r, color, stuff)
        guard K.hash(i * 5.3) > 0.93 else { return }
        board.shape([V2(u, v - q), V2(u + c, v - c), V2(u + q, v), V2(u + c, v + c), V2(u, v + q), V2(u - c, v + c),
                     V2(u - q, v), V2(u - c, v - c)], color, stuff)
    }

    /// 大理石的一道纹：歪歪扭扭往下走，每个点的第三个数是那儿有多粗。画的时候左右各多画一道，绕一圈接得上。
    private static func vein(_ i: Double, _ x: Double, _ y: Double, _ w: Double, _ h: Double,
                             _ size: Double) -> (points: [V3], thick: Double) {
        var u: Double = x + K.hash(i * 7.1) * w, v: Double = y - size, points: [V3] = [], j = 0.0
        let lean: Double = (K.hash(i * 3.7) - 0.35) * 1.1
        while v < y + h + size {
            points.append(V3(u, v, 0.25 + 1.5 * pow(K.hash(i * 17.3 + j * 2.7), 2)))
            u += (lean + (K.hash(i * 31 + j * 1.9) - 0.5) * 1.5) * size * 0.28
            v += size * 0.28
            j += 1
        }
        return (smooth(points), size * (0.012 + 0.055 * pow(K.hash(i * 9.3), 3)))
    }

    /// 一串点中间补圆：每个点都经过，拐弯的地方不留尖角。
    private static func smooth(_ p: [V3]) -> [V3] {
        var out: [V3] = []
        for i in 0..<(p.count - 1) {
            let a = p[max(0, i - 1)], b = p[i], c = p[i + 1], d = p[min(p.count - 1, i + 2)]
            func at(_ a: Double, _ b: Double, _ c: Double, _ d: Double, _ t: Double) -> Double {
                let one: Double = (c - a) * t
                let two: Double = (2 * a - 5 * b + 4 * c - d) * t * t
                let three: Double = (3 * b - a - 3 * c + d) * t * t * t
                return 0.5 * (2 * b + one + two + three)
            }
            for j in 0..<6 {
                let t: Double = Double(j) / 6
                out.append(V3(at(a.x, b.x, c.x, d.x, t), at(a.y, b.y, c.y, d.y, t), at(a.z, b.z, c.z, d.z, t)))
            }
        }
        out.append(p[p.count - 1])
        return out
    }

    /// 沿着一串点的一条带子：粗细照每个点的第三个数，两边一共再放宽 more。
    private static func ribbon(_ p: [V3], _ thick: Double, _ more: Double, _ off: Double) -> [V2] {
        var left: [V2] = [], right: [V2] = []
        for i in p.indices {
            let a = p[max(0, i - 1)], b = p[min(p.count - 1, i + 1)], dx: Double = b.x - a.x, dy: Double = b.y - a.y
            let d: Double = max((dx * dx + dy * dy).squareRoot(), 1e-9)
            let q: Double = (thick * max(p[i].z, 0.15) + more) / 2
            let nx: Double = -dy / d * q, ny: Double = dx / d * q
            left.append(V2(p[i].x + off + nx, p[i].y + ny))
            right.append(V2(p[i].x + off - nx, p[i].y - ny))
        }
        return left + right.reversed()
    }

    /// 两个颜色掺一掺。
    private static func blend(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
        [16, 8, 0].reduce(UInt32(0)) { all, shift in
            let from = Double((a >> shift) & 0xFF), to = Double((b >> shift) & 0xFF)
            return all | UInt32((from + (to - from) * t).rounded()) << shift
        }
    }

    /// 有中日韩的字。
    private static func isEastern(_ text: String) -> Bool {
        text.unicodeScalars.contains {
            (0x3040...0x30FF).contains($0.value) || (0x3400...0x9FFF).contains($0.value) || (0xAC00...0xD7AF).contains($0.value)
        }
    }

    // MARK: - 火柴盒

    private static let gold: UInt32 = 0xE9C47C
    private static let gilt = Stuff(1, 0.22, 1)
    private static let paper = Stuff(0, 0.9, 0)
    private static let night: UInt32 = 0x080D22

    /// 火柴盒外面的纸：左边是正面（夜里的城上一弯烫金的月亮），右边多出来一条是侧面的擦皮。
    static func box() -> Pair {
        let w: Double = Matchbox.half.x * 2, h: Double = Matchbox.half.y * 2, d: Double = Matchbox.half.z * 2
        let board = Board(1224, 1344, w + d, h, isUpward: false), mid: Double = w / 2
        board.fade(0, 0, w + d, h, [0x0A0F28, 0x0F183A, 0x19254E, 0x2D3F70], paper)
        moon(board, V2(mid, 1.70))
        for s in [V3(0.66, 0.84, 0.15), V3(2.98, 2.62, 0.13), V3(0.70, 2.86, 0.09), V3(2.90, 0.72, 0.08)] {
            let x = s.x, y = s.y, r = s.z, q: Double = s.z * 0.14
            board.shape([V2(x, y - r), V2(x + q, y - q), V2(x + r, y), V2(x + q, y + q), V2(x, y + r), V2(x - q, y + q),
                         V2(x - r, y), V2(x - q, y - q)], gold, gilt)
        }
        for i in 0..<26 {
            let n = Double(i), x: Double = 0.45 + K.hash(n * 3.3 + 1) * (w - 0.9), y: Double = 0.45 + K.hash(n * 5.7 + 2) * 2.9
            if K.hypot(x - mid, y - 1.70) > 1.12 {
                board.dot(x, y, 0.010 + 0.012 * K.hash(n * 7.9), gold, gilt)
            }
        }
        let foot = 4.76
        skyline(board, foot)

        // 底下一条，印着名字
        let inner = notched(w, h, 0.25), outer = notched(w, h, 0.16)
        board.shape([V2(0.25, foot), V2(w - 0.25, foot)] + inner[22..<44], night, paper)
        board.rect(0.25, foot - 0.012, w - 0.5, 0.024, gold, gilt)
        board.text("N O T   A   C I G", mid, (foot + h - 0.25) / 2, 0.215, gold, gilt, most: w - 1)
        board.line(outer, 0.048, gold, gilt, isClosed: true)
        board.line(inner, 0.014, gold, gilt, isClosed: true)
        strip(board, w, d, h)
        return board.pair
    }

    /// 烫金的一弯月亮：两个圆叠着，大的减去小的；外面一圈细线、一圈小点。
    private static func moon(_ board: Board, _ at: V2) {
        let big = 0.60, small = 0.50, off = V2(0.20, -0.13), far = K.hypot(off.x, off.y), way: Double = atan2(off.y, off.x)
        let q: Double = (big * big - small * small + far * far) / (2 * far)
        let a: Double = acos(q / big), b: Double = acos((far - q) / small)
        var points: [V2] = []
        for i in 0...60 {
            let t: Double = way + a + (K.tau - 2 * a) * Double(i) / 60
            points.append(V2(at.x + cos(t) * big, at.y + sin(t) * big))
        }
        for i in 0...40 {
            let t: Double = way + .pi + b - 2 * b * Double(i) / 40
            points.append(V2(at.x + off.x + cos(t) * small, at.y + off.y + sin(t) * small))
        }
        board.shape(points, gold, gilt)
        board.ring(at.x, at.y, 0.86, 0.014, gold, gilt)
        for i in 0..<40 {
            let t: Double = Double(i) / 40 * K.tau
            board.dot(at.x + cos(t), at.y + sin(t), i % 5 == 0 ? 0.026 : 0.013, gold, gilt)
        }
    }

    /// 一栋楼：左边在哪、楼顶在哪、多宽；顶上什么都没有、一根天线、一个水箱加天线。
    private typealias Tower = (x: Double, top: Double, wide: Double, crown: Int)

    /// 城：远的一排浅，近的一排深，亮着烫金的灯；有一扇大一点、暖一点，是你的那扇。
    private static func skyline(_ board: Board, _ foot: Double) {
        let far: [Tower] = [
            (0.25, 3.74, 0.40, 0), (0.65, 3.42, 0.26, 1), (0.91, 3.82, 0.36, 0), (1.27, 3.32, 0.30, 1), (1.57, 3.70, 0.42, 0),
            (1.99, 3.40, 0.28, 0), (2.27, 3.76, 0.34, 0), (2.61, 3.24, 0.26, 1), (2.87, 3.62, 0.48, 0),
        ]
        let near: [Tower] = [
            (0.25, 4.28, 0.32, 0), (0.57, 3.98, 0.32, 1), (0.89, 4.36, 0.24, 0), (1.13, 3.74, 0.38, 2), (1.51, 4.12, 0.30, 0),
            (1.81, 4.40, 0.24, 0), (2.05, 3.86, 0.34, 1), (2.39, 4.20, 0.30, 0), (2.69, 3.66, 0.32, 2), (3.01, 4.10, 0.34, 0),
        ]
        func raise(_ t: Tower, _ color: UInt32) {
            board.rect(t.x, t.top, t.wide + 0.01, foot - t.top, color, paper)
            if t.crown == 2 {
                board.rect(t.x + t.wide * 0.22, t.top - 0.09, t.wide * 0.56, 0.10, color, paper)
            }
            if t.crown > 0 {
                board.rect(t.x + t.wide * 0.5 - 0.011, t.top - 0.30, 0.022, 0.3, color, paper)
            }
        }
        for (i, t) in far.enumerated() {
            raise(t, 0x3A4C80)
            var y: Double = t.top + 0.10
            while y < foot {
                var x: Double = t.x + 0.06
                while x < t.x + t.wide - 0.07 {
                    if K.hash(Double(i) * 7.7 + y * 31 + x * 17) > 0.55 {
                        board.rect(x, y, 0.035, 0.055, 0x7688BC, paper)
                    }
                    x += 0.11
                }
                y += 0.15
            }
        }
        for (i, t) in near.enumerated() {
            raise(t, night)
            var y: Double = t.top + 0.11
            while y < foot - 0.10 {
                var x: Double = t.x + 0.055
                while x < t.x + t.wide - 0.07 {
                    if K.hash(Double(i) * 3.1 + y * 23 + x * 41) > 0.46 {
                        board.rect(x, y, 0.048, 0.070, gold, gilt)
                    }
                    x += 0.095
                }
                y += 0.138
            }
        }
        board.rect(2.09, 4.22, 0.175, 0.25, night, paper)
        board.rect(2.105, 4.246, 0.143, 0.208, 0xFF9E3D, Stuff(0.5, 0.3, 1))
    }

    /// 四角往里收的一道框：离边 o，角上缺一块四分之一圆。从左上角起，一个角十一个点。
    private static func notched(_ w: Double, _ h: Double, _ o: Double) -> [V2] {
        let corners: [(V2, Double)] = [(V2(o, o), 0.25), (V2(w - o, o), 0.5), (V2(w - o, h - o), 0.75), (V2(o, h - o), 1)]
        return corners.flatMap { at, from in
            (0...10).map { i -> V2 in
                let t: Double = (from - Double(i) / 40) * K.tau
                return V2(at.x + cos(t) * 0.26, at.y + sin(t) * 0.26)
            }
        }
    }

    /// 侧面的擦皮：一格一格的小点，划过的地方留着几道白印子。
    private static func strip(_ board: Board, _ w: Double, _ d: Double, _ h: Double) {
        let rough = Stuff(0, 1, 1)
        board.rect(w + 0.16, 0, d - 0.32, h, 0x3A211C, rough)
        var row = 0
        while Double(row) * 0.085 < h {
            for i in 0..<11 {
                let x: Double = w + 0.225 + (Double(i) + (row % 2 == 1 ? 0.5 : 0)) * 0.10
                board.dot(x, 0.03 + Double(row) * 0.085, 0.030, 0x6A4236, rough)
            }
            row += 1
        }
        for i in 0..<16 {
            let n = Double(i), x: Double = w + 0.3 + K.hash(n * 2.9) * (d - 0.6), y: Double = 0.5 + K.hash(n * 4.3) * (h - 2.6)
            let long: Double = 0.5 + K.hash(n * 6.1) * 1.6, aside: Double = (K.hash(n * 8.7) - 0.5) * 0.12
            board.line([V2(x, y), V2(x + aside, y + long)], 0.012 + 0.02 * K.hash(n * 9.9),
                       i % 3 == 0 ? 0xB49488 : 0x8A6458, rough)
        }
    }

    // MARK: - 画布

    /// 两张一起画的画布：坐标是厘米，y 往下。每画一笔，颜色那张上是颜色，料那张上是料。
    private final class Board {
        let w: Double
        let h: Double
        /// 这张画布的下沿朝上（烟的那张：从嘴往火头排），字和照片要倒过来画才是正的。
        private let isUpward: Bool
        private let space: CGColorSpace
        private let skin: CGContext
        private let stuff: CGContext
        private lazy var font = Self.serif()

        init(_ width: Int, _ height: Int, _ w: Double, _ h: Double, isUpward: Bool) {
            self.w = w
            self.h = h
            self.isUpward = isUpward
            let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
            self.space = space
            func open() -> CGContext {
                guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                              bytesPerRow: width * 4, space: space,
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
                    fatalError("开不出画布")  // 原样显示
                }
                context.translateBy(x: 0, y: CGFloat(height))
                context.scaleBy(x: CGFloat(Double(width) / w), y: CGFloat(-Double(height) / h))
                return context
            }
            skin = open()
            stuff = open()
        }

        var pair: Pair {
            func bytes(_ context: CGContext) -> [UInt8] {
                guard let data = context.data else { return [] }
                return [UInt8](UnsafeRawBufferPointer(start: data, count: context.bytesPerRow * context.height))
            }
            return Pair(width: skin.width, height: skin.height, skin: bytes(skin), stuff: bytes(stuff))
        }

        private func ink(_ hex: UInt32) -> CGColor {
            func one(_ shift: UInt32) -> CGFloat {
                CGFloat((hex >> shift) & 0xFF) / 255
            }
            return CGColor(colorSpace: space, components: [one(16), one(8), one(0), 1]) ?? CGColor(gray: 0, alpha: 1)
        }

        private func ink(_ stuff: Stuff) -> CGColor {
            CGColor(colorSpace: space, components: [CGFloat(stuff.x), CGFloat(stuff.y), CGFloat(stuff.z), 1])
                ?? CGColor(gray: 0, alpha: 1)
        }

        private func both(_ color: UInt32, _ stuff: Stuff, _ draw: (CGContext) -> Void) {
            for (context, ink) in [(skin, ink(color)), (self.stuff, ink(stuff))] {
                context.saveGState()
                context.setFillColor(ink)
                context.setStrokeColor(ink)
                draw(context)
                context.restoreGState()
            }
        }

        private static func path(_ points: [V2], isClosed: Bool) -> CGPath {
            let path = CGMutablePath()
            path.addLines(between: points.map { CGPoint(x: $0.x, y: $0.y) })
            if isClosed {
                path.closeSubpath()
            }
            return path
        }

        func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: UInt32, _ stuff: Stuff = .zero) {
            both(color, stuff) { $0.fill(CGRect(x: x, y: y, width: w, height: h)) }
        }

        /// 从上到下慢慢换颜色。
        func fade(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ colors: [UInt32], _ stuff: Stuff) {
            rect(x, y, w, h, colors[0], stuff)
            guard let gradient = CGGradient(colorsSpace: space, colors: colors.map { ink($0) } as CFArray,
                                            locations: nil) else { return }
            skin.saveGState()
            skin.clip(to: CGRect(x: x, y: y, width: w, height: h))
            skin.drawLinearGradient(gradient, start: CGPoint(x: x, y: y), end: CGPoint(x: x, y: y + h), options: [])
            skin.restoreGState()
        }

        func line(_ points: [V2], _ wide: Double, _ color: UInt32, _ stuff: Stuff, isClosed: Bool = false) {
            let path = Self.path(points, isClosed: isClosed)
            both(color, stuff) {
                $0.setLineWidth(CGFloat(wide))
                $0.setLineCap(.round)
                $0.setLineJoin(.round)
                $0.addPath(path)
                $0.strokePath()
            }
        }

        /// 一块面：默认叠着的地方掏空，isSolid 是全填满。
        func shape(_ points: [V2], _ color: UInt32, _ stuff: Stuff, isSolid: Bool = false) {
            let path = Self.path(points, isClosed: true)
            both(color, stuff) {
                $0.addPath(path)
                $0.fillPath(using: isSolid ? .winding : .evenOdd)
            }
        }

        func dot(_ x: Double, _ y: Double, _ r: Double, _ color: UInt32, _ stuff: Stuff) {
            both(color, stuff) { $0.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)) }
        }

        func ring(_ x: Double, _ y: Double, _ r: Double, _ wide: Double, _ color: UInt32, _ stuff: Stuff) {
            both(color, stuff) {
                $0.setLineWidth(CGFloat(wide))
                $0.strokeEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            }
        }

        /// 衬线字；中文用宋体。
        private static func serif() -> CTFont {
            let others = ["STSongti-SC-Bold", "PingFangSC-Semibold"].map { CTFontDescriptorCreateWithNameAndSize($0 as CFString, 100) }
            let descriptor = CTFontDescriptorCreateWithAttributes([
                kCTFontNameAttribute: "Georgia-Bold", kCTFontCascadeListAttribute: others,
            ] as CFDictionary)
            return CTFontCreateWithFontDescriptor(descriptor, 100, nil)
        }

        /// 字：正中放在 (x, y)，size 是字高，turn 转多少，最宽不超过 most。
        func text(_ text: String, _ x: Double, _ y: Double, _ size: Double, _ color: UInt32, _ stuff: Stuff,
                  turn: Double = 0, most: Double = 99) {
            let string = NSAttributedString(string: text, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
            ])
            let line = CTLineCreateWithAttributedString(string)
            var ascent: CGFloat = 0, descent: CGFloat = 0
            let width = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
            let z = min(size / 100, most / max(width, 1)), flips = isUpward
            both(color, stuff) {
                $0.translateBy(x: CGFloat(x), y: CGFloat(y))
                if flips {
                    $0.scaleBy(x: 1, y: -1)
                }
                $0.rotate(by: CGFloat(turn))
                // 字是朝上长的，这张画布 y 朝下
                $0.scaleBy(x: CGFloat(z), y: CGFloat(-z))
                $0.textMatrix = .identity
                $0.textPosition = CGPoint(x: CGFloat(-width / 2), y: -4 - (ascent - descent) / 2)
                CTLineDraw(line, $0)
            }
        }

        /// 照片：铺满这一块（多出来的裁掉），看的是 (cx, cy) 那一处，放大 zoom 倍。
        func photo(_ image: CGImage, _ x: Double, _ y: Double, _ w: Double, _ h: Double, _ print: Print) {
            let iw = Double(image.width), ih = Double(image.height)
            let z: Double = max(w / iw, h / ih) * print.zoom, sw: Double = w / z, sh: Double = h / z
            let sx = min(iw - sw, max(0, iw * print.cx - sw / 2)), sy = min(ih - sh, max(0, ih * print.cy - sh / 2))
            guard let part = image.cropping(to: CGRect(x: sx, y: sy, width: sw, height: sh)) else { return }
            skin.saveGState()
            skin.interpolationQuality = .high
            if !isUpward {
                skin.translateBy(x: 0, y: CGFloat(y * 2 + h))
                skin.scaleBy(x: 1, y: -1)
            }
            skin.draw(part, in: CGRect(x: x, y: y, width: w, height: h))
            skin.restoreGState()
            stuff.setFillColor(ink(Stuff(0, 0.35, 1)))
            stuff.fill(CGRect(x: x, y: y, width: w, height: h))
        }

        func clipped(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ draw: () -> Void) {
            for context in [skin, stuff] {
                context.saveGState()
                context.clip(to: CGRect(x: x, y: y, width: w, height: h))
            }
            draw()
            for context in [skin, stuff] {
                context.restoreGState()
            }
        }
    }
}

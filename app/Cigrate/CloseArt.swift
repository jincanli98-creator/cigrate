import CoreGraphics
import CoreText
import Foundation

/// 把一根烟、一个打火机的外皮画成两张图，再由着色器包到东西上：一张是颜色，一张说明这块是什么料。
/// 照小样写（prototype/close/kit.js 的 art、pattern、paintCig、paintLighter）：改一边要改另一边。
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
        if let band = s.band {
            sleeve(board, band, at: s.filterLength - 0.1, tall: s.radius > 0.5 ? 1.25 : 0.8, round: round)
        }
        if !print.text.isEmpty {
            // 印的字：中日韩的字一个个竖着往下排，别的转过来顺着烟写
            let y0: Double = f + (s.band != nil ? 1.5 : 0.45), y1: Double = s.length - 0.5
            let z = min(s.radius * 0.95, 0.46), stuff = print.isFoil ? foil : printed
            if standsUpright(print.text) {
                let letters = Array(print.text), count = Double(letters.count)
                let q = min(z, (y1 - y0) / count), top: Double = (y0 + y1 + count * q) / 2
                for (i, letter) in letters.enumerated() {
                    board.text(String(letter), mid, top - (Double(i) + 0.5) * q, q * 0.92, print.ink, stuff)
                }
            } else {
                board.text(print.text, mid, (y0 + y1) / 2, z, print.ink, stuff, turn: -.pi / 2, most: y1 - y0)
            }
        }
        return board.pair
    }

    /// 雪茄上套的那一圈纸。
    private static func sleeve(_ board: Board, _ color: UInt32, at y: Double, tall h: Double, round: Double) {
        let gold: UInt32 = 0xD9B45F, mid = round / 2, center: Double = y + h / 2
        board.rect(0, y, round, h, color, printed)
        for (off, wide) in [(0.03, 0.05), (0.12, 0.018), (h - 0.08, 0.05), (h - 0.14, 0.018)] {
            board.rect(0, y + off, round, wide, gold, foil)
        }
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

    /// 一个打火机的外壳（火柴是盒面）。左边 w 宽的是正面（背面也是它），右边多出来的一条是侧面，绕一圈都接得上。
    static func lighter(_ s: LighterShape, photo: CGImage? = nil) -> Pair {
        let build = s.kind.build, w = build.skin.z, all = w + build.side
        let board = Board(Int((512 * all / w).rounded()), 1024, all, build.skin.w, isUpward: false)
        if s.kind == .match {
            matchbox(board, s, photo, w)
        } else {
            shell(board, s, photo, w)
        }
        return board.pair
    }

    /// 花纹绕机身一圈。w 是正面多宽：错开一点，让正面的正中落在一格的正中或者边上，左右才对称。
    private static func around(_ board: Board, _ s: LighterShape, _ w: Double, _ ground: Stuff, _ stuff: Stuff,
                               _ size: Double) {
        let all = board.w, cell: Double = all / max(2, (all / size).rounded())
        let off: Double = w / 2 - (w / cell).rounded() / 2 * cell
        for x in [off, off > 0 ? off - all : off + all] {
            pattern(board, s.print.motif, x, 0, all, board.h, s.base, s.print.color, ground, stuff, size)
        }
    }

    /// 盒面：两道框、一个圆、一朵火。
    private static func matchbox(_ board: Board, _ s: LighterShape, _ photo: CGImage?, _ w: Double) {
        let h = board.h, mid = w / 2, print = s.print, paper = Stuff(0, 0.7, 1)
        let stuff = print.isFoil ? Stuff(1, 0.2, 1) : paper
        board.rect(0, 0, board.w, h, s.base, paper)
        if print.motif != .plain {
            around(board, s, w, paper, stuff, 0.62)
        }
        if let photo {
            board.photo(photo, 0.2, 0.2, w - 0.4, h - 0.4, print)
        } else if print.motif == .plain {
            func box(_ inset: Double, _ wide: Double) {
                board.line([V2(inset, inset), V2(w - inset, inset), V2(w - inset, h - inset), V2(inset, h - inset)], wide,
                           print.color, stuff, isClosed: true)
            }
            box(0.24, 0.06)
            box(0.38, 0.025)
            if print.text.isEmpty {
                board.ring(mid, h / 2, 0.72, 0.06, print.color, stuff)
                let (outer, inner) = emblem(mid, h / 2 - 0.52, 1.02)
                board.shape(outer, print.color, stuff)
                board.shape(inner, s.base, paper)
                for side in [-1.0, 1] {
                    board.rect(mid + side * 1.45 - 0.42, h / 2 - 0.03, 0.84, 0.06, print.color, stuff)
                }
            }
        }
        if !print.text.isEmpty {
            board.text(print.text, mid, h / 2, 1.05, print.ink, stuff, most: w * 0.74)
        }
    }

    private static func shell(_ board: Board, _ s: LighterShape, _ photo: CGImage?, _ w: Double) {
        let all = board.w, h = board.h, mid = w / 2, print = s.print, isPlastic = s.kind == .plastic
        // 漆面的比金属糙一点
        let stuff = Stuff(s.metal, s.metal > 0 ? s.matte : max(s.matte, 0.2), 0)
        let engraved = print.isFoil ? foil : Stuff(s.metal, 0.9, 1)
        // 盖子那一截多高
        let top: Double = s.kind == .flip ? 1.93 : s.kind == .arc ? 1.43 : 0
        switch print.motif {
        case .titanium:
            board.fade(0, 0, all, h, [0x3A5FE0, 0x6FA8F2, 0x8A5BD8, 0xC9793A, 0xD9A548, 0x5A3FA8, 0x2F56C8],
                       Stuff(1, 0.1, 0))
        case .pins:
            board.rect(0, 0, all, h, s.base, stuff)
            var x = 0.28
            while x < w - 0.2 {
                board.rect(x, 0.35, 0.045, h - 0.7, print.color, engraved)
                x += 0.20
            }
        case .plain, .flame:
            board.rect(0, 0, all, h, s.base, stuff)
        case .fade, .stripes, .diamonds, .dots, .waves, .stars, .marble:
            around(board, s, w, isPlastic ? Stuff(0, 0.2, 0) : stuff, engraved, w / (print.motif == .marble ? 2.2 : 5))
        }
        if let photo {
            board.photo(photo, 0, isPlastic ? 0.3 : 0, w, h, print)
        }
        if print.motif == .flame {
            let (outer, inner) = emblem(mid, top + 0.5, 4.2)
            board.shape(outer, print.color, Stuff(1, 0.8, 1))
            board.shape(inner, s.base, Stuff(1, 0, 0))
        }
        if let trim = s.trim {
            for (y, wide) in [(0.55, 0.07), (0.70, 0.03), (h - 0.75, 0.03), (h - 0.60, 0.07)] {
                board.rect(0, y, all, wide, trim, foil)
            }
        }
        if s.kind == .flip {
            board.rect(0, h - 0.42, all, 0.03, 0x000000, Stuff(s.metal, 0.9, 1))
        }
        guard !print.text.isEmpty else { return }
        let letters = Array(print.text), count = Double(letters.count)
        if standsUpright(print.text), letters.count > 2, w < 3 {
            // 窄的外壳：中日韩的字竖着排
            let y0: Double = top + (s.kind == .arc ? 2.3 : 0.7), q = min(w * 0.46, (h - y0 - 0.8) / count)
            let y1: Double = y0 + max(0, h - 0.8 - y0 - q * count) * 0.4
            for (i, letter) in letters.enumerated() {
                board.text(String(letter), mid, y1 + (Double(i) + 0.5) * q, q * 0.9, print.ink, engraved)
            }
        } else {
            board.text(print.text, mid, top + (h - top) * 0.46, min(w * 0.34, 1.2), print.ink, engraved, most: w * 0.8)
        }
    }

    /// 一朵火焰的花样：外圈一瓣，里头掏空一瓣。size 是多大，(x, y) 是上尖。
    private static func emblem(_ x: Double, _ y: Double, _ size: Double) -> ([V2], [V2]) {
        let outer: [V2] = [
            V2(0, 0), V2(0.066, 0.25), V2(0.283, 0.35), V2(0.25, 0.65), V2(0.233, 0.87), V2(0.133, 1), V2(0, 1),
            V2(-0.133, 1), V2(-0.233, 0.87), V2(-0.25, 0.65), V2(-0.283, 0.38), V2(-0.033, 0.32), V2(0, 0),
        ]
        let inner: [V2] = [
            V2(0.016, 0.416), V2(0.05, 0.55), V2(0.133, 0.6), V2(0.116, 0.733), V2(0.1, 0.83), V2(0.05, 0.9), V2(0, 0.9),
            V2(-0.05, 0.9), V2(-0.1, 0.83), V2(-0.1, 0.733), V2(-0.116, 0.616), V2(0, 0.566), V2(0.016, 0.416),
        ]
        func round(_ points: [V2]) -> [V2] {
            curve(points.map { V2(x + $0.x * size, y + $0.y * size) })
        }
        return (round(outer), round(inner))
    }

    /// 一段一段接起来的曲线（每段四个点，头尾共用），拆成一串短线。
    private static func curve(_ p: [V2]) -> [V2] {
        var out: [V2] = []
        for i in stride(from: 0, to: p.count - 3, by: 3) {
            for j in 0..<14 {
                let t: Double = Double(j) / 14, u: Double = 1 - t
                let a: Double = u * u * u, b: Double = 3 * u * u * t, c: Double = 3 * u * t * t, d: Double = t * t * t
                let x: Double = a * p[i].x + b * p[i + 1].x + c * p[i + 2].x + d * p[i + 3].x
                let y: Double = a * p[i].y + b * p[i + 1].y + c * p[i + 2].y + d * p[i + 3].y
                out.append(V2(x, y))
            }
        }
        return out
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
            case .plain, .fade, .titanium, .pins, .flame:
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

    /// 有中日韩的字：竖着排。
    private static func standsUpright(_ text: String) -> Bool {
        text.unicodeScalars.contains {
            (0x3040...0x30FF).contains($0.value) || (0x3400...0x9FFF).contains($0.value) || (0xAC00...0xD7AF).contains($0.value)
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

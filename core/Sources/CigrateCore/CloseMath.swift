import Foundation

// 「窗边」那个近景画面（第一人称，屏幕底边就是嘴）的公用小工具。
// 近景这一套照着网页小样写：prototype/close/ 里的一个文件对着这里的一两个文件，算法、数字、名字都一样，改一边要改另一边。
// 画面高 844，宽照屏幕的比例算；x 从画面正中算起，y 从上往下。镜头里的长度是厘米：x 右、y 下、z 往前。

typealias V2 = SIMD2<Double>
typealias V3 = SIMD3<Double>
typealias V4 = SIMD4<Double>

/// 小样里的那几个小工具（prototype/close/smoke.js 的 K）。
enum K {
    /// 画面多高。
    static let height = 844.0
    /// 镜头的焦距：离得 z 厘米远的一厘米，画出来是 focal / z。
    static let focal = 900.0
    static let tau = Double.pi * 2

    static func clamp(_ x: Double, _ a: Double = 0, _ b: Double = 1) -> Double {
        x < a ? a : x > b ? b : x
    }

    static func mix(_ a: Double, _ b: Double, _ t: Double) -> Double {
        a + (b - a) * t
    }

    static func mix(_ a: V3, _ b: V3, _ t: Double) -> V3 {
        a + (b - a) * V3(repeating: t)
    }

    /// x 从 a 到 b，结果从 0 平滑地变到 1（a 比 b 大的时候反过来）。
    static func ss(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t: Double = clamp((x - a) / (b - a))
        return t * t * (3 - 2 * t)
    }

    /// 0..<1 的伪随机数，同一个 n 永远得到同一个数。
    static func hash(_ n: Double) -> Double {
        Noise.hash(n)
    }

    /// 往 to 走，k 是走得多快（每秒）：跟一帧有多长没关系。
    static func go(_ v: Double, _ to: Double, _ k: Double, _ dt: Double) -> Double {
        v + (to - v) * (1 - exp(-dt * k))
    }

    /// a 加上 k 倍的 b。
    static func add(_ a: V3, _ b: V3, _ k: Double = 1) -> V3 {
        a + b * V3(repeating: k)
    }

    static func mul(_ a: V3, _ k: Double) -> V3 {
        a * V3(repeating: k)
    }

    static func dot(_ a: V3, _ b: V3) -> Double {
        a.x * b.x + a.y * b.y + a.z * b.z
    }

    static func length(_ a: V3) -> Double {
        dot(a, a).squareRoot()
    }

    static func norm(_ a: V3) -> V3 {
        let l = length(a)
        return a / V3(repeating: l)
    }

    static func cross(_ a: V3, _ b: V3) -> V3 {
        V3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
    }

    static func hypot(_ x: Double, _ y: Double) -> Double {
        (x * x + y * y).squareRoot()
    }

    /// x 绕着 n 转圈，落在 0..<n。
    static func wrap(_ x: Double, _ n: Double) -> Double {
        x - (x / n).rounded(.down) * n
    }

    /// 镜头里的一点落在画面哪；第三个数是一厘米缩成多少（1 / 多远）。
    static func screen(_ p: V3) -> V3 {
        V3(p.x / p.z * focal, 422 + p.y / p.z * focal, 1 / p.z)
    }

    /// 镜头里的一点落在画面哪，只要位置。
    static func spot(_ p: V3) -> V2 {
        let q = screen(p)
        return V2(q.x, q.y)
    }

    /// 画面上的一点离线段 a-b 多远。
    static func away(_ p: V2, _ a: V2, _ b: V2) -> Double {
        let d = b - a, long: Double = d.x * d.x + d.y * d.y
        let along: Double = (p.x - a.x) * d.x + (p.y - a.y) * d.y
        let t: Double = long > 0 ? clamp(along / long) : 0
        return hypot(p.x - a.x - d.x * t, p.y - a.y - d.y * t)
    }

    /// 0xRRGGBB 换成着色器里用的线性颜色。
    static func linear(_ hex: UInt32) -> V3 {
        func one(_ shift: UInt32) -> Double {
            let v: Double = Double((hex >> shift) & 0xFF) / 255
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return V3(one(16), one(8), one(0))
    }
}

/// 小样里用的随机数（mulberry32）：同一颗种子，网页和 App 里掷出来的是同一串，长出来的才是同一座城。
struct Mulberry: Sendable {
    private var state: UInt32

    init(_ seed: UInt32) {
        state = seed
    }

    /// 0..<1。
    mutating func callAsFunction() -> Double {
        state = state &+ 0x6D2B_79F5
        let s = state
        var t: UInt32 = (s ^ (s >> 15)) &* (1 | s)
        let u: UInt32 = (t ^ (t >> 7)) &* (61 | t)
        t = (t &+ u) ^ t
        return Double(t ^ (t >> 14)) / 4_294_967_296
    }

    /// 0..<n 里的一个。
    mutating func pick(_ n: Int) -> Int {
        min(n - 1, Int(self() * Double(n)))
    }

    /// 钟形的随机数（均值 0、标准差 1）。
    mutating func bell() -> Double {
        let r: Double = (-2 * log(1 - self())).squareRoot()
        return r * cos(K.tau * self())
    }
}

/// 一批小方片：每片十二个数（着色器里的 l、e、m），一起交给显卡画。装满了就不再收。
struct Sprites: Sendable {
    let limit: Int
    /// 三个一片，排着放。
    private(set) var data: [SIMD4<Float>] = []

    init(limit: Int) {
        self.limit = limit
        data.reserveCapacity(min(limit, 512) * 3)
    }

    var count: Int {
        data.count / 3
    }

    mutating func reset() {
        data.removeAll(keepingCapacity: true)
    }

    mutating func put(_ l: SIMD4<Float>, _ e: SIMD4<Float>, _ m: SIMD4<Float> = .zero) {
        guard data.count < limit * 3 else { return }
        data.append(l)
        data.append(e)
        data.append(m)
    }

    /// 四个数一组地给。
    static func four(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> SIMD4<Float> {
        SIMD4<Float>(Float(a), Float(b), Float(c), Float(d))
    }
}

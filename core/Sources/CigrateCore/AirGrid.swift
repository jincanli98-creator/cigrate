import Foundation

/// 窗边的气流：铺在画面上的一张粗格子（八个点一格），嘴里吹的、手指搅的、火烤热的、窗缝里进来的风都往里加，
/// 烟跟着它走。算法是 Jos Stam 的 Stable Fluids（自己写的）：带着自己走一步，再把聚在一起的、空出来的抹平。
/// 照小样写（prototype/close/smoke.js 的 makeAir）。
struct AirGrid: Sendable {
    /// 一格多大。
    static let cell = 8.0
    /// 格子的上沿在画面上哪儿（比画面高一点）。
    static let top = -30.0

    private(set) var nx = 0
    private(set) var ny = 0
    /// 格子的左沿。
    private(set) var left = 0.0
    /// 八张小格子接着排在一起：横着、竖着的速度各两张（轮着用），压力、散度、涡度、要膨胀多少。
    private var cells: [Float] = []
    private var u = 0
    private var v = 0
    private var a = 0
    private var b = 0
    private var p = 0
    private var q = 0
    private var w = 0
    private var swelling = 0

    /// 格子里有几格。
    var count: Int {
        nx * ny
    }

    /// width 是画面多宽。
    init(width: Double) {
        resize(width: width)
    }

    /// 屏幕的比例变了：重新铺一张，里头的风清掉。
    mutating func resize(width: Double) {
        nx = Int(((width + 60) / Self.cell).rounded())
        ny = Int(((K.height + 70) / Self.cell).rounded())
        left = -Double(nx) * Self.cell / 2
        let n = nx * ny
        cells = [Float](repeating: 0, count: n * 8)
        (u, v, a, b) = (0, n, n * 2, n * 3)
        (p, q, w, swelling) = (n * 4, n * 5, n * 6, n * 7)
    }

    /// 风全停了。
    mutating func still() {
        for k in cells.indices {
            cells[k] = 0
        }
    }

    // MARK: - 问风

    /// 画面上 (x, y) 这一点的风，点每秒。
    func wind(_ x: Double, _ y: Double) -> (x: Double, y: Double) {
        cells.withUnsafeBufferPointer { sampler($0).wind(x, y) }
    }

    /// 一口气问很多点的时候用：body 里拿着它问，不用每一次都查数组。
    func sampling<R>(_ body: (Sampler) -> R) -> R {
        cells.withUnsafeBufferPointer { body(sampler($0)) }
    }

    private func sampler(_ cells: UnsafeBufferPointer<Float>) -> Sampler {
        Sampler(cells: cells, u: u, v: v, nx: nx, maxX: Double(nx) - 1.001, maxY: Double(ny) - 1.001, left: left)
    }

    struct Sampler {
        fileprivate let cells: UnsafeBufferPointer<Float>
        fileprivate let u: Int
        fileprivate let v: Int
        fileprivate let nx: Int
        fileprivate let maxX: Double
        fileprivate let maxY: Double
        fileprivate let left: Double

        func wind(_ x: Double, _ y: Double) -> (x: Double, y: Double) {
            let gx: Double = K.clamp((x - left) / AirGrid.cell - 0.5, 0, maxX)
            let gy: Double = K.clamp((y - AirGrid.top) / AirGrid.cell - 0.5, 0, maxY)
            let i = Int(gx), j = Int(gy)
            let s: Double = gx - Double(i), t: Double = gy - Double(j)
            let k = j * nx + i
            return (look(u + k, s, t), look(v + k, s, t))
        }

        private func look(_ k: Int, _ s: Double, _ t: Double) -> Double {
            let top: Double = Double(cells[k]) * (1 - s) + Double(cells[k + 1]) * s
            let low: Double = Double(cells[k + nx]) * (1 - s) + Double(cells[k + nx + 1]) * s
            return top * (1 - t) + low * t
        }
    }

    /// 横着、竖着的速度一对一对排好，交给显卡。
    func pairs(into out: inout [SIMD2<Float>]) {
        let n = count
        if out.count != n {
            out = [SIMD2<Float>](repeating: .zero, count: n)
        }
        for k in 0..<n {
            out[k] = SIMD2(cells[u + k], cells[v + k])
        }
    }

    // MARK: - 往里加

    private func near(_ x: Double, _ y: Double, _ r: Double, _ edge: Int) -> (ClosedRange<Int>, ClosedRange<Int>)? {
        let c = Self.cell
        let i0 = max(edge, Int(((x - r - left) / c).rounded(.down)))
        let i1 = min(nx - 1 - edge, Int(((x + r - left) / c).rounded(.up)))
        let j0 = max(edge, Int(((y - r - Self.top) / c).rounded(.down)))
        let j1 = min(ny - 1 - edge, Int(((y + r - Self.top) / c).rounded(.up)))
        guard i0 <= i1, j0 <= j1 else { return nil }
        return (i0...i1, j0...j1)
    }

    /// 离 (x, y) 多近：正中是 1，往外变小。
    private func weight(_ i: Int, _ j: Int, _ x: Double, _ y: Double, _ r: Double) -> Float {
        let dx: Double = (left + (Double(i) + 0.5) * Self.cell - x) / r
        let dy: Double = (Self.top + (Double(j) + 0.5) * Self.cell - y) / r
        return Float(exp(-(dx * dx + dy * dy) * 2.2))
    }

    /// 在 (x, y) 周围 r 这么大一块加一把力。
    mutating func push(_ x: Double, _ y: Double, _ r: Double, _ fx: Double, _ fy: Double) {
        guard let (across, down) = near(x, y, r, 0) else { return }
        for j in down {
            for i in across {
                let g = weight(i, j, x, y, r), k = j * nx + i
                cells[u + k] += Float(fx) * g
                cells[v + k] += Float(fy) * g
            }
        }
    }

    /// 直接把这一块往这个速度拉（嘴里吹出来的），share 是拉过去几成。
    mutating func drive(_ x: Double, _ y: Double, _ r: Double, _ vx: Double, _ vy: Double, share: Double) {
        guard share > 0, let (across, down) = near(x, y, r, 0) else { return }
        for j in down {
            for i in across {
                let g = weight(i, j, x, y, r) * Float(share), k = j * nx + i
                cells[u + k] += (Float(vx) - cells[u + k]) * g
                cells[v + k] += (Float(vy) - cells[v + k]) * g
            }
        }
    }

    /// 这一块的空气在膨胀：往四面八方推开（吐出来的一口烟）。
    mutating func swell(_ x: Double, _ y: Double, _ r: Double, _ much: Double) {
        guard let (across, down) = near(x, y, r, 1) else { return }
        for j in down {
            for i in across {
                cells[swelling + j * nx + i] += Float(much * Self.cell) * weight(i, j, x, y, r)
            }
        }
    }

    // MARK: - 走一步

    mutating func step(_ seconds: Double) {
        let nx = self.nx, ny = self.ny
        let dt = Float(seconds), c = Float(Self.cell)
        let h: Float = 1 / (2 * c), scale: Float = dt / c
        let keep: Float = Float(exp(-seconds * 0.55))
        let (u, v, a, b, p, q, w, swelling) = (self.u, self.v, self.a, self.b, self.p, self.q, self.w, self.swelling)
        cells.withUnsafeMutableBufferPointer { cells in
            guard let base = cells.baseAddress else { return }
            let U = base + u, V = base + v, A = base + a, B = base + b
            let P = base + p, Q = base + q, O = base + w, E = base + swelling
            // 涡：把被格子抹掉的小卷儿补一点回来
            for j in 1..<(ny - 1) {
                for k in (j * nx + 1)..<(j * nx + nx - 1) {
                    let across: Float = V[k + 1] - V[k - 1]
                    let down: Float = U[k + nx] - U[k - nx]
                    O[k] = (across - down) * h
                }
            }
            let spin: Float = 0.9 * c * dt
            for j in 2..<(ny - 2) {
                for k in (j * nx + 2)..<(j * nx + nx - 2) {
                    let gx: Float = abs(O[k + 1]) - abs(O[k - 1])
                    let gy: Float = abs(O[k + nx]) - abs(O[k - nx])
                    let e: Float = spin * O[k] / ((gx * gx + gy * gy).squareRoot() + 1e-3)
                    U[k] += e * gy
                    V[k] -= e * gx
                }
            }
            // 带着自己走
            let mx = Float(nx) - 1.001, my = Float(ny) - 1.001
            var k = 0
            for j in 0..<ny {
                for i in 0..<nx {
                    let x: Float = min(max(Float(i) - U[k] * scale, 0), mx)
                    let y: Float = min(max(Float(j) - V[k] * scale, 0), my)
                    let I = Int(x), J = Int(y), m = J * nx + I
                    let s: Float = x - Float(I), t: Float = y - Float(J)
                    let s0: Float = (1 - s) * (1 - t) * keep, s1: Float = s * (1 - t) * keep
                    let s2: Float = (1 - s) * t * keep, s3: Float = s * t * keep
                    let uTop: Float = U[m] * s0 + U[m + 1] * s1
                    let uLow: Float = U[m + nx] * s2 + U[m + nx + 1] * s3
                    let vTop: Float = V[m] * s0 + V[m + 1] * s1
                    let vLow: Float = V[m + nx] * s2 + V[m + nx + 1] * s3
                    A[k] = uTop + uLow
                    B[k] = vTop + vLow
                    k += 1
                }
            }
            // 抹平：哪儿聚在一起了、哪儿空出来了，照压力推开
            for j in 1..<(ny - 1) {
                for k in (j * nx + 1)..<(j * nx + nx - 1) {
                    let spread: Float = A[k + 1] - A[k - 1] + B[k + nx] - B[k - nx]
                    Q[k] = (spread * 0.5 - E[k]) * 0.25
                    P[k] *= 0.85
                }
            }
            for k in 0..<(nx * ny) {
                E[k] = 0
            }
            for _ in 0..<14 {
                for j in 1..<(ny - 1) {
                    for k in (j * nx + 1)..<(j * nx + nx - 1) {
                        let around: Float = P[k - 1] + P[k + 1] + P[k - nx] + P[k + nx]
                        P[k] += 1.62 * (around * 0.25 - Q[k] - P[k])
                    }
                }
            }
            for j in 1..<(ny - 1) {
                for k in (j * nx + 1)..<(j * nx + nx - 1) {
                    A[k] -= (P[k + 1] - P[k - 1]) * 0.5
                    B[k] -= (P[k + nx] - P[k - nx]) * 0.5
                }
            }
        }
        // 算好的那两张换上来
        swap(&self.u, &self.a)
        swap(&self.v, &self.b)
    }
}

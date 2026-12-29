import Foundation

/// 烟头那缕细烟：一圈一圈地从烟头冒出来，每一圈是一串点，连起来是一张薄片；卷起来、叠在一起的地方自己就浓，
/// 看着是一缕一缕的丝。照小样写（prototype/close/smoke.js 的 makeWisp）。
struct WispSheet: Sendable {
    /// 一圈几个点、活几秒、一秒冒几圈。
    static let around = 28
    static let life = 4.4
    static let rate = 45.0

    /// 一圈：冒出来多久了、多浓。gap 是断开的地方（烟头灭过）；loss 是断开以后化得多快。
    private struct Row {
        var isGap = false
        var age = 0.0
        var strength = 0.0
        var loss = 0.0
    }

    /// 一张薄片。三张叠着：一张正的，两张细一点、淡一点的偏在旁边。
    private struct Sheet {
        let dx: Double
        let share: Double
        let z: Double
        var rows: [Row] = []
        /// 每个点三个数（x、y、z），一圈接一圈地排。
        var points: [Float] = []
        var due = 0.0

        mutating func emit(_ dt: Double, clock: Double, at: V2, before: V2, on: Bool, strength: Double, lean: V2,
                           thick: Double) {
            let n = WispSheet.around
            due += dt * WispSheet.rate
            while due >= 1 {
                due -= 1
                guard on else {
                    if let last = rows.last, !last.isGap {
                        // 断了源，底下那一截慢慢化开，不是一刀切断的平口
                        for i in rows.indices.reversed() {
                            if rows[i].isGap || rows[i].age >= 0.9 {
                                break
                            }
                            rows[i].loss = 1 - K.ss(0, 0.9, rows[i].age)
                        }
                        rows.append(Row(isGap: true))
                        points.append(contentsOf: repeatElement(0, count: n * 3))
                    }
                    continue
                }
                // 这一圈其实是在这一帧里稍早一点冒出来的：照那一刻烟头在哪摆，烟头动得快也不断
                let late: Double = due / WispSheet.rate
                let h: Double = K.clamp(late / dt)
                let ax: Double = K.mix(at.x, before.x, h) + lean.x * 46 * late
                let ay: Double = K.mix(at.y, before.y, h) + lean.y * 46 * late
                let wide: Double = 9.5 * share * thick
                let pulse: Double = 0.8 + 0.4 * sin(clock * 1.7 + z)
                rows.append(Row(age: late, strength: strength * share * pulse))
                for k in 0..<n {
                    let a: Double = Double(k) / Double(n) * K.tau
                    let j: Double = 1 + 0.25 * sin(a * 3 + clock * 2.1 + z)
                    points.append(Float(ax + dx * thick + cos(a) * wide * j))
                    points.append(Float(ay + sin(a) * 2.5))
                    points.append(Float(z + sin(a) * wide * j))
                }
            }
        }

        /// 上下挨着的几圈互相拉一把：不然一圈一圈各走各的，会起毛
        mutating func relax() {
            let n = WispSheet.around * 3, count = rows.count
            guard count > 2 else { return }
            let list = rows
            points.withUnsafeMutableBufferPointer { p in
                for i in 1..<(count - 1) {
                    let row = list[i]
                    if row.isGap || list[i - 1].isGap || list[i + 1].isGap || row.age < 0.22 {
                        continue
                    }
                    let q = Float(min(0.26, 0.06 + 0.06 * row.age))
                    let o = i * n
                    var k = 0
                    while k < n {
                        let x: Float = (p[o - n + k] + p[o + n + k]) * 0.5
                        let y: Float = (p[o - n + k + 1] + p[o + n + k + 1]) * 0.5
                        p[o + k] += (x - p[o + k]) * q
                        p[o + k + 1] += (y - p[o + k + 1]) * q
                        k += 3
                    }
                }
            }
        }

        /// 散没了的从头上拿掉
        mutating func trim() {
            var gone = 0
            while gone < rows.count, rows[gone].isGap || rows[gone].age > WispSheet.life {
                gone += 1
            }
            if gone > 0 {
                rows.removeFirst(gone)
                points.removeFirst(gone * WispSheet.around * 3)
            }
        }

        mutating func move(_ dt: Double, clock: Double, lean: V2, rise: Double, drift: V2, air: AirGrid) {
            let n = WispSheet.around, z0 = z
            guard !rows.isEmpty else { return }
            var list = rows
            air.sampling { air in
                Curl.shared.withUnsafeBufferPointer { curl in
                    points.withUnsafeMutableBufferPointer { p in
                        for i in list.indices where !list[i].isGap {
                            let o = i * n * 3
                            let at = air.wind(Double(p[o]), Double(p[o + 1]))
                            if list[i].loss > 0 {
                                list[i].strength *= exp(-list[i].loss * 6 * dt)
                            }
                            // 被风吹开的老得快一点：散在风里
                            list[i].age += dt * (1 + min(K.hypot(at.x, at.y) / 150, 2))
                            let t = list[i].age
                            let up: Double = (46 + 118 * K.ss(0, 0.75, t) - 18 * K.ss(2, 4.5, t)) * rise
                            let wild: Double = K.ss(0.5, 2.6, t)
                            let n1: Double = 7 + 38 * wild, n2: Double = 1.2 + 17 * wild * wild
                            let pull: Double = 2.4 * exp(-t * 2.6)
                            let caught: Double = K.ss(0, 0.8, t)
                            var cx = 0.0
                            for k in 0..<n {
                                cx += Double(p[o + k * 3])
                            }
                            cx /= Double(n)
                            for k in 0..<n {
                                let at = o + k * 3
                                let x = Double(p[at]), y = Double(p[at + 1]), z = Double(p[at + 2])
                                let c = Curl.look(curl, x * 0.062, y * 0.046 + clock * 3.9, z * 0.062 + clock * 0.9)
                                let e = Curl.look(curl, x * 0.155 + 7, y * 0.125 + clock * 10.5,
                                                  z * 0.155 + 3 - clock * 1.7)
                                let g = air.wind(x, y)
                                let slow: Double = up * (1 - 0.5 * K.clamp(K.hypot(g.x, g.y) / 220))
                                let vx: Double = c.x * n1 + e.x * n2 - (x - cx) * pull + g.x * 1.05
                                let vy: Double = c.y * n1 * 0.55 + e.y * n2 * 0.6 + g.y
                                let vz: Double = c.z * n1 + e.z * n2 - (z - z0) * pull
                                p[at] = Float(x + (vx + lean.x * slow + drift.x * caught) * dt)
                                p[at + 1] = Float(y + (vy + lean.y * slow + drift.y * caught) * dt)
                                p[at + 2] = Float(z + vz * dt)
                            }
                        }
                    }
                }
            }
            rows = list
        }
    }

    private var sheets = [
        Sheet(dx: -3, share: 1, z: 0), Sheet(dx: 4, share: 0.62, z: 9), Sheet(dx: 9, share: 0.34, z: 40),
    ]
    private var clock = 0.0
    private var was: V2?

    /// 一共几圈。
    var rowCount: Int {
        sheets.reduce(0) { $0 + $1.rows.count }
    }

    mutating func clear() {
        for i in sheets.indices {
            sheets[i].rows.removeAll()
            sheets[i].points.removeAll()
            sheets[i].due = 0
        }
        was = nil
    }

    /// 走一步。at 是烟头在哪，on 是还冒不冒，strength 是多浓；lean 是往真的上面走的方向
    /// （手机拿歪了的时候不是正上方），thick 是这一款烟的细烟粗细，rise 是升得快几倍（潮的地方升不起来），
    /// drift 是风把整缕烟往哪边带（点每秒）。
    mutating func step(_ dt: Double, at: V2, on: Bool, strength: Double, lean: V2 = V2(0, -1), thick: Double = 1,
                       rise: Double = 1, drift: V2 = .zero, air: AirGrid) {
        guard dt > 0 else { return }
        clock += dt
        if !on || was == nil {
            was = at
        }
        let before = was ?? at
        for i in sheets.indices {
            sheets[i].emit(dt, clock: clock, at: at, before: before, on: on, strength: strength, lean: lean, thick: thick)
            sheets[i].relax()
            sheets[i].trim()
            sheets[i].move(dt, clock: clock, lean: lean, rise: rise, drift: drift, air: air)
        }
        was = at
    }

    // MARK: - 交给显卡

    /// 断开的地方在序号里写这个数。
    static let cut: UInt32 = 0xFFFF_FFFF

    /// 每一串点画成一条窄带子（三角带）：每个顶点四个数（在哪、带子的哪一边、多浓）。
    func strips(vertices: inout [SIMD4<Float>], indices: inout [UInt32]) {
        vertices.removeAll(keepingCapacity: true)
        indices.removeAll(keepingCapacity: true)
        let n = Self.around
        var id: UInt32 = 0
        for s in sheets where !s.rows.isEmpty {
            let count = s.rows.count
            var wide = [Double](repeating: 0, count: count), bright = [Double](repeating: 0, count: count)
            // 老了以后被顶着挤在一起、折回来的地方压暗：不然是一道起毛的白线
            var old = [Double](repeating: 0, count: count)
            for (i, row) in s.rows.enumerated() where !row.isGap {
                let t = row.age
                let h: Double = 1.9 + 1.5 * t + 0.55 * t * t
                let fade: Double = K.ss(0, 0.16, t) * (1 - K.ss(Self.life * 0.35, Self.life, t))
                wide[i] = h
                bright[i] = row.strength * 0.17 * (2.2 / h) * fade
                old[i] = K.ss(0.5, 1.3, t)
            }
            s.points.withUnsafeBufferPointer { p in
                for k in 0..<n {
                    for i in 0..<count {
                        if s.rows[i].isGap {
                            indices.append(Self.cut)
                            continue
                        }
                        let o = (i * n + k) * 3
                        let a = i > 0 && !s.rows[i - 1].isGap ? o - n * 3 : o
                        let b = i + 1 < count && !s.rows[i + 1].isGap ? o + n * 3 : o
                        var tx = Double(p[b] - p[a]), ty = Double(p[b + 1] - p[a + 1])
                        let x = Double(p[o]), y = Double(p[o + 1])
                        let l: Double = K.hypot(tx, ty) + 1e-3
                        // 直着走是 1，折回来的地方接近 0
                        let path: Double = K.hypot(x - Double(p[a]), y - Double(p[a + 1]))
                            + K.hypot(Double(p[b]) - x, Double(p[b + 1]) - y) + 1e-3
                        let spread: Double = K.ss(1, 5.6, l) * K.ss(0.35, 0.9, l / path)
                        let e: Double = bright[i] * min(1.5, 6.2 / l) * K.mix(1, spread, old[i])
                        tx *= wide[i] / l
                        ty *= wide[i] / l
                        vertices.append(Sprites.four(x - ty, y + tx, -1, e))
                        vertices.append(Sprites.four(x + ty, y - tx, 1, e))
                        indices.append(id)
                        indices.append(id + 1)
                        id += 2
                    }
                    indices.append(Self.cut)
                }
            }
        }
    }
}

/// 一块能平铺的、只打转不聚不散的乱流（32 格见方，每格三个数）：细烟靠它卷起来。
private enum Curl {
    static let size = 32

    static let shared: [Float] = {
        let n = size
        var r = Mulberry(99)
        var modes: [(k: V3, c: V3, h: Double)] = []
        for _ in 0..<26 {
            func whole() -> Double {
                // 跟小样的 Math.round 一样：正好一半的往上
                ((r() - 0.5) * 7 + 0.5).rounded(.down)
            }
            var k = V3(whole(), whole(), whole())
            if k == .zero {
                k.x = 1
            }
            let a = V3(r() - 0.5, r() - 0.5, r() - 0.5)
            let l = K.length(k)
            let c = K.cross(k, a) / V3(repeating: pow(l, 1.9))
            modes.append((k, c, r() * K.tau))
        }
        // 每个波在三个方向上的角度可以拆开先算好，不然三万多格一格一格求余弦太慢
        var field = [Float](repeating: 0, count: n * n * n * 3)
        for mode in modes {
            var o = 0
            let cx = Float(mode.c.x), cy = Float(mode.c.y), cz = Float(mode.c.z)
            for z in 0..<n {
                for y in 0..<n {
                    let base: Double = (mode.k.y * Double(y) + mode.k.z * Double(z)) / Double(n) * K.tau + mode.h
                    let turn: Double = mode.k.x / Double(n) * K.tau
                    // 转一格：cos(a + t) = cos a cos t - sin a sin t
                    var c = cos(base), s = sin(base)
                    let ct = cos(turn), st = sin(turn)
                    for _ in 0..<n {
                        let v = Float(c)
                        field[o] += cx * v
                        field[o + 1] += cy * v
                        field[o + 2] += cz * v
                        o += 3
                        let next: Double = c * ct - s * st
                        s = s * ct + c * st
                        c = next
                    }
                }
            }
        }
        var e = 0.0
        for v in field {
            e += Double(v) * Double(v)
        }
        let scale = Float(1 / (e / Double(n * n * n)).squareRoot())
        return field.map { $0 * scale }
    }()

    @inline(__always)
    static func look(_ f: UnsafeBufferPointer<Float>, _ x: Double, _ y: Double, _ z: Double) -> V3 {
        let fx = x.rounded(.down), fy = y.rounded(.down), fz = z.rounded(.down)
        let a = Float(x - fx), b = Float(y - fy), c = Float(z - fz)
        let mask = size - 1, line = size * 3, sheet = size * size * 3
        let X = Int(fx), Y = Int(fy), Z = Int(fz)
        let i0 = (X & mask) * 3, i1 = ((X + 1) & mask) * 3
        let j0 = (Y & mask) * line, j1 = ((Y + 1) & mask) * line
        let k0 = (Z & mask) * sheet, k1 = ((Z + 1) & mask) * sheet
        let A: Float = 1 - a, B: Float = 1 - b, C: Float = 1 - c
        func at(_ o: Int) -> SIMD3<Float> {
            SIMD3(f[o], f[o + 1], f[o + 2])
        }
        let near: SIMD3<Float> = (at(i0 + j0 + k0) * A + at(i1 + j0 + k0) * a) * B
            + (at(i0 + j1 + k0) * A + at(i1 + j1 + k0) * a) * b
        let far: SIMD3<Float> = (at(i0 + j0 + k1) * A + at(i1 + j0 + k1) * a) * B
            + (at(i0 + j1 + k1) * A + at(i1 + j1 + k1) * a) * b
        let v: SIMD3<Float> = near * C + far * c
        return V3(Double(v.x), Double(v.y), Double(v.z))
    }
}

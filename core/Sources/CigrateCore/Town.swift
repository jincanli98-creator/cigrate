import Foundation

/// 窗外那座夜里的城：一条江从中间流过去，楼照真的透视摆，灯各有各的亮。只算出「画什么」，画在显卡上做。
/// 照小样写（prototype/close/town.js）：掷的随机数一个都不能多、不能少，先后也不能动。
/// 同一颗种子，网页和 App 里长出来的是同一座城，「你的窗」（MyWindows）才对得上；TownTests 守着。
struct Town: Sendable {
    /// 一盏灯、一扇窗。
    struct Light: Sendable {
        var x: Double
        var y: Double
        var z: Double
        var w: Double
        var h: Double
        var color: V3
        var bright: Double
        var soft = 0.0
        /// 没亮的窗：映着天色的一点蓝。
        var isDark = false
        var isWindow = false
        var isHome = false
        var isCrown = false
        var isQuay = false
        var isLamp = false
        /// 离江心多远、多高（米）：倒影照它算。
        var across = 0.0
        var up = 0.0
        /// 单独拿出来画的（光斑、你的窗），不跟着大片的一起画。
        var isBig = false
    }

    /// 单独画的一盏：虚了以后是一个光斑。
    struct Point: Sendable {
        var x: Double
        var y: Double
        var color: V3
        var bright: Double
        var phase: Double
        var k: Double
        /// 是水面上的倒影。
        var isWet = false
    }

    /// 高楼顶上一闪一闪的红灯。
    struct Beacon: Sendable {
        var x: Double
        var y: Double
        var phase: Double
    }

    /// 圣诞那几天立着的那棵树上的一盏。
    struct TreeLight: Sendable {
        var x: Double
        var y: Double
        var color: V3
        var phase: Double
        var isFront: Bool
    }

    static let width = 620
    static let horizon = 392.0
    /// 我们在多高的地方（米）。
    static let eye = 132.0
    /// 江有多宽（一半）。
    static let bank = 44.0
    static let bridgeZ = 840.0
    static let bridgeUp = 14.0

    /// 三角形，每个顶点两组四个数：在哪、多远、是什么（墙、楼顶、江、地面）；颜色。
    private(set) var triangles: [SIMD4<Float>] = []
    /// 看得见的灯和窗（一起画的）。
    private(set) var lights: [Light] = []
    /// 江面上的倒影：在哪、多宽多长、什么颜色。
    private(set) var streaks: [(at: V4, color: V3)] = []
    /// 下雨的时候，路面上映着的灯。
    private(set) var wet: [(at: V4, color: V3)] = []
    private(set) var points: [Point] = []
    private(set) var beacons: [Beacon] = []
    /// 你的窗：第 n 次忍住亮第 n 扇。
    private(set) var mine: [Light] = []
    private(set) var tree: [TreeLight] = []
    private(set) var star = V2.zero
    private var depth: [Float] = []

    /// 只长一次。要算一会儿，头一回用最好别在主线程上。
    static let shared = Town()

    static func px(_ x: Double, _ z: Double) -> Double {
        x / z * K.focal
    }

    static func py(_ y: Double, _ z: Double) -> Double {
        horizon + (eye - y) / z * K.focal
    }

    /// 江心在哪：近处偏右，远处往左拐。
    static func river(_ z: Double) -> Double {
        let far: Double = max(0, z - 1250)
        return (1250 - z) * 0.022 - far * far * 0.00016
    }

    /// 画面上这一点看不看得见 z 这么远的东西（有没有楼挡着）。
    func seen(_ x: Double, _ y: Double, _ z: Double) -> Bool {
        let i = Int((x + Double(Self.width) / 2).rounded(.down)), j = Int(y.rounded(.down))
        guard i >= 0, i < Self.width, j >= 0, j < Int(K.height) else { return false }
        return Double(depth[j * Self.width + i]) > z - 4
    }

    static let warm = [V3(1, 0.42, 0.11), V3(1, 0.50, 0.17), V3(1, 0.58, 0.25), V3(1, 0.70, 0.40)]
    static let cool = [V3(0.95, 0.93, 0.86), V3(0.74, 0.90, 1), V3(0.42, 0.62, 1)]
    static let sign = [V3(0.06, 0.62, 0.72), V3(1, 0.34, 0.05), V3(0.26, 0.40, 1), V3(1, 0.44, 0.10),
                       V3(0.95, 0.88, 0.74)]

    // MARK: - 长出来

    /// 一栋楼：左右、前后、多高。
    private struct Box {
        var a = 0.0
        var b = 0.0
        var z0 = 0.0
        var deep = 0.0
        var h = 0.0
        var tone = 0.0
        /// 0 住家，1 写字楼，2 黑着的。
        var kind = 0
        var isBridge = false
        var index = 0
    }

    private struct Corner {
        var x: Double
        var y: Double
        var z: Double
        var c: V3
    }

    private var r = Mulberry(20_261_229)
    private var small: [Light] = []
    private var boxes: [Box] = []
    private var rows: [(z: Double, st: Double)] = []

    init() {
        depth = [Float](repeating: 1e9, count: Self.width * Int(K.height))
        layGround()
        layBlocks()
        for box in boxes {
            if box.isBridge {
                buildBridge()
            } else {
                build(box)
            }
        }
        lightStreets()
        var vis = small.filter { s in
            s.x > -Double(Self.width) / 2 && s.x < Double(Self.width) / 2 && s.y > 0 && s.y < K.height
                && seen(s.x, s.y, s.z)
        }
        reflect(vis)
        pickPoints(&vis)
        pickMine(&vis)
        plantTree()
        lights = vis.filter { !$0.isBig }
        small = []
        boxes = []
        rows = []
    }

    private mutating func quad(_ kind: Double, _ a: Corner, _ b: Corner, _ c: Corner, _ d: Corner) {
        for p in [a, b, c, a, c, d] {
            triangles.append(Sprites.four(p.x, p.y, p.z, kind))
            triangles.append(Sprites.four(p.c.x, p.c.y, p.c.z, 0))
        }
    }

    /// 地上 (x, z)、高 y 的一点落在画面哪。
    private static func corner(_ x: Double, _ y: Double, _ z: Double, _ c: V3) -> Corner {
        Corner(x: px(x, z), y: py(y, z), z: z, c: c)
    }

    /// 地面：天边亮一点，越近越黑；江是挖空的一条（着色器里映着天）。
    private mutating func layGround() {
        let far = V3(0.030, 0.025, 0.033), mid = V3(0.022, 0.016, 0.015), near = V3(0.007, 0.0055, 0.005)
        let hor = Self.horizon, half = Double(Self.width) / 2
        let yg: Double = hor + (K.height - hor) * 0.12
        quad(3, Corner(x: -half, y: hor, z: 0, c: far), Corner(x: half, y: hor, z: 0, c: far),
             Corner(x: half, y: yg, z: 60, c: mid), Corner(x: -half, y: yg, z: 60, c: mid))
        quad(3, Corner(x: -half, y: yg, z: 60, c: mid), Corner(x: half, y: yg, z: 60, c: mid),
             Corner(x: half, y: K.height, z: 400, c: near), Corner(x: -half, y: K.height, z: 400, c: near))
        var zs: [Double] = []
        var z = 225.0
        while z < 7000 {
            zs.append(z)
            z *= 1.03
        }
        let bank = Self.bank
        for i in 0..<(zs.count - 1) {
            let z = zs[i], y = zs[i + 1]
            quad(2, Self.corner(Self.river(z) - bank, 0, z, .zero), Self.corner(Self.river(z) + bank, 0, z, .zero),
                 Self.corner(Self.river(y) + bank, 0, y, .zero), Self.corner(Self.river(y) - bank, 0, y, .zero))
        }
    }

    /// 哪几处是热闹的地方（楼高、写字楼多）。
    private static let hubs: [(x: Double, z: Double, s: Double, t: Double, k: Double)] = [
        (-128, 880, 46, 210, 1), (178, 1240, 62, 250, 1.12), (-560, 2500, 190, 420, 0.95), (430, 2900, 260, 500, 0.85),
    ]

    private static func hub(_ x: Double, _ z: Double) -> Double {
        var best = 0.0
        for h in hubs {
            let dx: Double = x - h.x, dz: Double = z - h.z
            let far: Double = dx * dx / (2 * h.s * h.s) + dz * dz / (2 * h.t * h.t)
            best = max(best, h.k * exp(-far))
        }
        return best
    }

    /// 一块一块的街区，块里一两栋楼。
    private mutating func layBlocks() {
        let bank = Self.bank
        var z = 204.0
        while z < 6400 {
            let isNear = z < 1700
            let st: Double = isNear ? 58 : 58 + (z - 1700) * 0.035
            let road: Double = isNear ? 17 : 14
            let n = Int(((0.36 * z + 60) / st).rounded(.up))
            rows.append((z, st))
            for s in [-1.0, 1.0] {
                for i in 0...n {
                    if r() < 0.06 {
                        continue
                    }
                    let parts = isNear && r() < 0.5 ? 2 : 1
                    let x0: Double = Self.river(z + st / 2) + s * (bank + 20 + Double(i) * st)
                    let w: Double = st - road
                    for k in 0..<parts {
                        let share: Double = w / Double(parts)
                        let e0: Double = x0 + s * (share * Double(k) + 1 + r() * 2)
                        let e1: Double = x0 + s * (share * Double(k + 1) - 1 - r() * 2)
                        let a = min(e0, e1), b = max(e0, e1)
                        let t = Self.hub((a + b) / 2, z)
                        var h: Double = 9
                        let h1 = r(), h2 = r(), h3 = r(), h4 = r()
                        h += 34 * h1 * h2
                        h += t * (34 + 185 * pow(h3, 1.25))
                        if h4 < 0.05, z > 700 {
                            h += 45 * r()
                        }
                        let deep: Double = w * (0.6 + 0.4 * r())
                        let k3 = r()
                        let z0: Double = z + (w - deep) * r()
                        let tone: Double = 0.5 + 0.8 * r()
                        let kind: Int
                        if t > 0.35 {
                            kind = k3 < 0.5 ? 1 : k3 < 0.85 ? 0 : 2
                        } else {
                            kind = k3 < 0.12 ? 1 : k3 < 0.8 ? 0 : 2
                        }
                        boxes.append(Box(a: a, b: b, z0: z0, deep: deep, h: h, tone: tone, kind: kind))
                    }
                }
            }
            z += st
        }
        boxes.append(Box(z0: Self.bridgeZ, isBridge: true))
        for i in boxes.indices {
            boxes[i].index = i
        }
        // 从远到近画：近的盖住远的
        boxes.sort { p, q in
            if p.z0 != q.z0 {
                return p.z0 > q.z0
            }
            let pa = abs(p.a + p.b), qa = abs(q.a + q.b)
            return pa != qa ? pa > qa : p.index < q.index
        }
    }

    private mutating func plot(_ x: Double, _ y: Double, _ z: Double) {
        let i = Int((x + Double(Self.width) / 2).rounded(.down)), j = Int(y.rounded(.down))
        if i >= 0, i < Self.width, j >= 0, j < Int(K.height) {
            depth[j * Self.width + i] = Float(z)
        }
    }

    /// 两种颜色的正中（照眼睛看的亮度取中）。
    private static func halfway(_ a: V3, _ b: V3) -> V3 {
        func sg(_ v: Double) -> Double {
            v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055
        }
        func lg(_ v: Double) -> Double {
            v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        func one(_ p: Double, _ q: Double) -> Double {
            lg((sg(p) + sg(q)) / 2)
        }
        return V3(one(a.x, b.x), one(a.y, b.y), one(a.z, b.z))
    }

    /// 一面墙：顶上是夜色，底下被街上的灯照着，暖的。
    private mutating func wall(_ k: Double, _ x0: Double, _ zA: Double, _ x1: Double, _ zB: Double, _ h: Double) {
        let top = V3(0.0036 * k, 0.0044 * k, 0.0074 * k)
        let mid = top + V3(0.0026, 0.0015, 0.0007), low = top + V3(0.024, 0.0125, 0.0045)
        let between = Self.halfway(mid, low)
        let up: Double = K.clamp(24 / h)
        var last = 0.0
        let steps: [(u: Double, a: V3, b: V3)] = [(1 - up, top, mid), (1 - up / 2, mid, between), (1, between, low)]
        for step in steps where step.u - last >= 1e-3 {
            let y0: Double = h * (1 - last), y1: Double = h * (1 - step.u)
            quad(0, Self.corner(x0, y0, zA, step.a), Self.corner(x1, y0, zB, step.a),
                 Self.corner(x1, y1, zB, step.b), Self.corner(x0, y1, zA, step.b))
            last = step.u
        }
    }

    private mutating func buildBridge() {
        let bz = Self.bridgeZ, bh = Self.bridgeUp, mid = Self.river(bz)
        let a: Double = mid - Self.bank - 12, e: Double = mid + Self.bank + 12
        let pier = V3(0.010, 0.009, 0.010), deck = V3(0.050, 0.030, 0.014), side = V3(0.013, 0.010, 0.010)
        for d in [-24.0, 24.0] {
            quad(0, Self.corner(mid + d - 1.6, bh, bz, pier), Self.corner(mid + d + 1.6, bh, bz, pier),
                 Self.corner(mid + d + 1.6, 0, bz, pier), Self.corner(mid + d - 1.6, 0, bz, pier))
        }
        quad(0, Self.corner(a, bh, bz, deck), Self.corner(e, bh, bz, deck), Self.corner(e, bh, bz + 16, deck),
             Self.corner(a, bh, bz + 16, deck))
        quad(0, Self.corner(a, bh, bz, side), Self.corner(e, bh, bz, side), Self.corner(e, bh - 3, bz, side),
             Self.corner(a, bh - 3, bz, side))
    }

    private mutating func build(_ b: Box) {
        let a = b.a, e = b.b, z0 = b.z0, h = b.h, z1: Double = b.z0 + b.deep
        let left = Self.px(a, z0), right = Self.px(e, z0), topY = Self.py(h, z0), lowY = Self.py(0, z0)
        // 朝着江的那一面看得见侧墙
        let side: Double? = a > 0 ? a : e < 0 ? e : nil
        if h < Self.eye {
            buildRoof(b, z1: z1, topY: topY)
        }
        if let xs = side {
            let x0 = Self.px(xs, z0), x1 = Self.px(xs, z1)
            wall(b.tone * 1.6, xs, z0, xs, z1, h)
            var x = min(x0, x1)
            while x <= max(x0, x1) {
                let z: Double = K.clamp(xs * K.focal / (x == 0 ? 1e-3 : x), z0, z1)
                var y = Self.py(h, z)
                let low = Self.py(0, z)
                while y <= low {
                    plot(x, y, z)
                    y += 1
                }
                x += 1
            }
        }
        wall(b.tone, a, z0, e, z0, h)
        var y = topY
        while y <= lowY {
            var x = left
            while x <= right {
                plot(x, y, z0)
                x += 1
            }
            y += 1
        }
        if h > 160, z0 < 3200 {
            beacons.append(Beacon(x: Self.px((a + e) / 2, z0), y: topY - 2, phase: r() * 3))
        }
        lightWindows(b, z1: z1, side: side)
        lightShops(b, z1: z1, side: side)
    }

    private mutating func buildRoof(_ b: Box, z1: Double, topY: Double) {
        let a = b.a, e = b.b, z0 = b.z0, h = b.h
        let t1 = Self.py(h, z1)
        let c = V3(0.0021 * b.tone, 0.0025 * b.tone, 0.0040 * b.tone)
        quad(1, Self.corner(a, h, z0, c), Self.corner(e, h, z0, c), Self.corner(e, h, z1, c), Self.corner(a, h, z1, c))
        if z0 < 1100 {
            // 楼顶上的水箱、机房
            let k = V3(0.0040 * b.tone, 0.0044 * b.tone, 0.0064 * b.tone)
            for _ in 0..<3 {
                let x: Double = K.mix(a, e, 0.15 + 0.6 * r())
                let z: Double = K.mix(z0, z1, 0.2 + 0.5 * r())
                let w: Double = 2 + 4 * r()
                let u: Double = 1.5 + 2.5 * r()
                quad(0, Self.corner(x, h + u, z, k), Self.corner(x + w, h + u, z, k), Self.corner(x + w, h, z, k),
                     Self.corner(x, h, z, k))
            }
        }
        var y = t1
        while y <= topY {
            let z: Double = (Self.eye - h) * K.focal / (y - Self.horizon)
            var x = Self.px(a, z)
            let right = Self.px(e, z)
            while x <= right {
                plot(x, y, z)
                x += 1
            }
            y += 1
        }
    }

    /// 窗：住家是一扇一扇散着的暖色，写字楼整层整层亮；近处的楼连没亮的窗也看得见。
    private mutating func lightWindows(_ b: Box, z1: Double, side: Double?) {
        let z0 = b.z0, a = b.a, e = b.b, f = K.focal
        let floors = Int(((b.h - 5) / 3.5).rounded(.down))
        let few: Double = z0 > 2600 ? 3 : 1
        var share: Double = b.kind == 2 ? 0.035 : b.kind == 1 ? 0.03 : 0.08 + 0.2 * r()
        share = share / few * (z0 < 620 ? 1.5 : 1)
        // 正面和侧面
        var faces: [(n: Int, isSide: Bool, w: Double)] = [
            (Int(((e - a - 1.6) / 3.1).rounded(.down)), false, 1.5 / z0 * f),
        ]
        if let xs = side {
            faces.append((Int(((b.deep - 1.6) / 3.1).rounded(.down)), true, abs(xs) * 1.5 / (z0 * z0) * f))
        }
        let cold = Self.cool[r() < 0.55 ? 0 : 1], warm = Self.warm[3]
        for face in faces {
            guard floors > 0 else { continue }
            for j in 0..<floors {
                let isOffice = b.kind == 1 && r() < 0.32
                let tint = r() < 0.6 ? cold : warm
                let dim: Double = 0.30 + 0.45 * r()
                guard face.n > 0 else { continue }
                for i in 0..<face.n {
                    let u: Double = (Double(i) + 0.5) / Double(face.n)
                    let x: Double = face.isSide ? (side ?? 0) : K.mix(a + 0.8, e - 0.8, u)
                    let z: Double = face.isSide ? K.mix(z0 + 0.8, z1 - 0.8, u) : z0
                    let up: Double = 5 + Double(j) * 3.5
                    let y = Self.py(up + 1.4, z)
                    let high: Double = 1.75 / z * f
                    let isLit = isOffice ? r() < 0.82 / few : r() < share
                    if !isLit {
                        if z < 950, face.w > 0.5 {
                            let v1 = r(), v2 = r()
                            small.append(Light(x: Self.px(x, z), y: y, z: z, w: face.w, h: high,
                                               color: V3(0.045, 0.055, 0.150), bright: 0.02 + 0.07 * v1 * v2,
                                               isDark: true))
                        }
                        continue
                    }
                    let bright: Double = isOffice ? dim * (0.8 + 0.4 * r()) : 0.42 * exp(0.75 * r.bell())
                    let color: V3
                    if isOffice {
                        color = tint
                    } else if r() < 0.92 {
                        color = Self.warm[r.pick(4)]
                    } else {
                        color = Self.cool[r.pick(3)]
                    }
                    small.append(Light(x: Self.px(x, z), y: y, z: z, w: face.w, h: high, color: color,
                                       bright: bright * few, isWindow: z < 1500, isHome: !isOffice, across: x, up: up))
                }
            }
        }
    }

    /// 沿江的店面，矮楼顶上拉着的灯串，高楼顶上一道灯。
    private mutating func lightShops(_ b: Box, z1: Double, side: Double?) {
        let z0 = b.z0, a = b.a, e = b.b, h = b.h, f = K.focal
        if let xs = side, abs(xs - Self.river(z0)) < Self.bank + 27, z0 < 2400 {
            var z: Double = z0 + 3
            while z < z1 - 2 {
                if r() < 0.66 {
                    let color: V3
                    if r() < 0.72 {
                        color = Self.warm[1 + r.pick(3)]
                    } else if r() < 0.6 {
                        color = Self.cool[0]
                    } else {
                        color = Self.sign[r.pick(3)]
                    }
                    small.append(Light(x: Self.px(xs, z), y: Self.py(2.4, z), z: z - 3, w: abs(xs) * 5.2 / (z * z) * f,
                                       h: 3.4 / z * f, color: color, bright: 0.5 + 1.1 * r()))
                }
                z += 6.5
            }
        }
        if h < 62, z0 < 900, r() < 0.24 {
            let n = 5 + r.pick(5)
            let z: Double = K.mix(z0, z1, 0.15 + 0.6 * r())
            for i in 0..<n {
                let u: Double = Double(i) / Double(n - 1)
                let up: Double = h + 2.6 - 1.1 * sin(u * Double.pi)
                small.append(Light(x: Self.px(K.mix(a + 1.5, e - 1.5, u), z), y: Self.py(up, z), z: z - 6,
                                   w: 0.6 / z * f, h: 0.6 / z * f, color: Self.warm[2], bright: 5, soft: 1))
            }
        }
        if h > 105, z0 < 2200, r() < 0.62 {
            let color = Self.sign[r.pick(Self.sign.count)]
            let n = Int(((e - a) / 3.4).rounded(.down))
            for i in 0...n {
                let x: Double = K.mix(a, e, Double(i) / Double(n))
                small.append(Light(x: Self.px(x, z0), y: Self.py(h - 2, z0), z: z0, w: 1.3 / z0 * f, h: 2.4 / z0 * f,
                                   color: color, bright: 2.6, isCrown: true, across: x, up: h - 2))
            }
        }
    }

    /// 路灯：沿江两排、桥上两排、横街和背街上一盏一盏，地上还有一摊光；再远是天边的一片碎灯。
    private mutating func lightStreets() {
        struct Post {
            var x, y, z: Double
            var street: String
            var much: Double
        }
        let bank = Self.bank, f = K.focal
        var posts: [Post] = []
        var z = 250.0
        while z < 5200 {
            for s in [-1.0, 1.0] {
                posts.append(Post(x: Self.river(z) + s * (bank + 3), y: 8, z: z, street: s < 0 ? "q-1" : "q1", much: 1.15))
            }
            z += z < 1700 ? 25 : 60
        }
        var x = -bank
        while x <= bank {
            for d in [1.0, 15.0] {
                posts.append(Post(x: Self.river(Self.bridgeZ) + x, y: Self.bridgeUp + 7, z: Self.bridgeZ + d,
                                  street: "b", much: 1))
            }
            x += 14.6
        }
        for (z, st) in rows {
            let reach: Double = 0.36 * z + 60
            let n = Int((reach / 36).rounded(.up))
            for s in [-1.0, 1.0] where n >= 1 {
                for i in 1...n {
                    posts.append(Post(x: Self.river(z) + s * (bank + 6 + Double(i) * 36), y: 9, z: z - 8,
                                      street: "x\(Int((z + 0.5).rounded(.down)))", much: 0.8))
                }
            }
            for s in [-1.0, 1.0] {
                var i = 1
                while Double(i) * st < reach {
                    posts.append(Post(x: Self.river(z) + s * (bank + 12 + Double(i) * st), y: 9, z: z + st * 0.4,
                                      street: "z\(Int(s) * i)", much: 0.8))
                    i += 1
                }
            }
        }
        var hue: [String: V3] = ["q-1": V3(1, 0.52, 0.17), "q1": V3(1, 0.46, 0.12), "b": V3(1, 0.60, 0.26)]
        for post in posts {
            let color: V3
            if let known = hue[post.street] {
                color = known
            } else {
                color = r() < 0.5 ? V3(1, 0.40, 0.08) : r() < 0.75 ? V3(1, 0.60, 0.28) : V3(0.95, 0.93, 0.86)
                hue[post.street] = color
            }
            let z = post.z, x1 = Self.px(post.x, z)
            let e: Double = post.much * (0.7 + 0.6 * r())
            let isBridge = post.street == "b", isQuay = post.street.hasPrefix("q")
            small.append(Light(x: x1, y: Self.py(post.y, z), z: z, w: 0.75 / z * f, h: 0.75 / z * f, color: color,
                               bright: 8.5 * e, soft: 1, isQuay: isQuay || isBridge, isLamp: z < 2600, across: post.x,
                               up: post.y))
            if z < 2400, !isBridge {
                let ground = Self.py(0, z)
                small.append(Light(x: x1, y: ground, z: z - 3, w: 22 / z * f, h: 22 * Self.eye / (z * z) * f,
                                   color: color, bright: 0.036 * e, soft: 1))
                if z < 1700, !isQuay, seen(x1, ground, z - 3) {
                    wet.append((V4(x1, ground - 1, max(4.6 / z * f, 1.4), Self.eye / z * f * 0.34), K.mul(color, 0.30 * e)))
                }
            }
        }
        for _ in 0..<2200 {
            let z: Double = 5600 * (1 + 2.2 * r())
            let x: Double = (r() - 0.5) * 0.72 * z
            let y = Self.py(14 * r(), z)
            let color = r() < 0.8 ? Self.warm[r.pick(4)] : Self.cool[r.pick(2)]
            small.append(Light(x: Self.px(x, z), y: y, z: 5000, w: 0.5, h: 0.5, color: color,
                               bright: 0.8 * exp(0.8 * r.bell())))
        }
    }

    /// 江面上的倒影：一盏灯在水里拖成一道，往我们这边淌过来。
    private mutating func reflect(_ vis: [Light]) {
        let f = K.focal, eye = Self.eye
        for s in vis {
            let isBrightWindow = s.isWindow && s.bright > 0.8 && s.up > 40
            guard s.isQuay || s.isCrown || isBrightWindow, s.z <= 3600 else { continue }
            let k: Double = eye / (eye + s.up), zw: Double = s.z * k, xw: Double = s.across * k
            if abs(xw - Self.river(zw)) > Self.bank - 1 {
                continue
            }
            let top: Double = Self.horizon + eye / zw * f
            let long: Double = eye / zw * f * (s.isQuay ? 0.95 : 1.3)
            let w: Double = max((s.isQuay ? 5.5 : 5) / zw * f, 1.6)
            let much: Double = (s.isQuay ? 0.25 : 0.16) * min(s.bright / 8, 1.4) * min(1, 0.25 + s.z / 1100)
            streaks.append((V4(s.x, top, w, long), K.mul(s.color, much)))
            guard s.isQuay, s.z < 2300 else { continue }
            for _ in 0..<2 {
                let y1 = r(), y2 = r()
                let y: Double = top + long * (0.05 + 0.5 * y1 * y2)
                guard points.allSatisfy({ K.hypot($0.x - s.x, $0.y - y) > 9 }) else { continue }
                let x: Double = s.x + (r() - 0.5) * w * 0.7
                let bright: Double = 22 * exp(0.5 * r.bell())
                let phase: Double = r() * 60, k = r()
                points.append(Point(x: x, y: y, color: s.color, bright: bright, phase: phase, k: k, isWet: true))
            }
        }
    }

    /// 挑一两百盏单独画：虚了以后是一个个光斑。彼此隔开，不然糊成一片。
    private mutating func pickPoints(_ vis: inout [Light]) {
        pick(&vis, 11, 17, 74) { $0.isCrown }
        pick(&vis, 26, 16, 64) { $0.isQuay && $0.z > 520 }
        pick(&vis, 9, 46, 78) { $0.isQuay && $0.z <= 520 }
        pick(&vis, 46, 21, 66) { $0.isLamp && !$0.isQuay }
        pick(&vis, 60, 19, 48) { $0.isWindow && $0.bright > 0.5 }
        for i in points.indices where !points[i].isWet {
            if r() < 0.06 {
                points[i].color = Self.sign[r.pick(4)]
            }
        }
    }

    private mutating func pick(_ vis: inout [Light], _ want: Int, _ gap: Double, _ f: Double,
                               where fits: (Light) -> Bool) {
        var list = vis.indices.filter { fits(vis[$0]) }
        var left = want
        var tries = want * 14
        while tries > 0, left > 0, !list.isEmpty {
            tries -= 1
            let index = list.remove(at: r.pick(list.count))
            let s = vis[index]
            let isMiddle = abs(s.x) < 40 && s.y > 405 && s.y < 520
            let mid: Double = isMiddle ? 1.7 : 1
            var isCrowded = false
            for q in points where !q.isWet {
                let room: Double = gap * mid * (0.75 + 0.5 * r())
                if K.hypot(q.x - s.x, q.y - s.y) < room {
                    isCrowded = true
                    break
                }
            }
            if isCrowded {
                continue
            }
            vis[index].isBig = true
            left -= 1
            var bright: Double = f * exp(0.55 * r.bell())
            bright /= isMiddle ? 1.8 : 1
            bright *= K.clamp(pow(760 / s.z, 0.7), 0.35, 1.25)
            let phase: Double = r() * 50, k = r()
            points.append(Point(x: s.x, y: s.y, color: s.color, bright: bright, phase: phase, k: k))
        }
    }

    /// 你的窗：都是住家。头几扇在左岸半高处，抽完镜头推过去就看得清；往后的散在全城，彼此先隔得远、再慢慢补密。
    private mutating func pickMine(_ vis: inout [Light]) {
        let home = vis.indices.filter { i in
            let s = vis[i]
            return s.isWindow && s.isHome && !s.isBig && s.z > 300 && s.z < 1250 && abs(s.x) < 178 && s.y > 400
                && s.y < 590
        }
        func far(_ i: Int) -> Double {
            K.hypot(vis[i].x + 112, vis[i].y - 480)
        }
        let first = home.filter { i in
            let s = vis[i]
            return s.z > 380 && s.z < 900 && s.y > 420 && s.y < 560 && abs(s.x + 118) < 46
        }.sorted { p, q in
            let a = far(p), b = far(q)
            return a != b ? a < b : vis[p].z < vis[q].z
        }
        for i in first.prefix(9) {
            vis[i].isBig = true
            mine.append(vis[i])
        }
        var rest = home.filter { !vis[$0].isBig }
        var i = rest.count - 1
        while i > 0 {
            rest.swapAt(i, r.pick(i + 1))
            i -= 1
        }
        for gap in [17, 12, 8, 5.5, 3.6, 2.4] {
            for i in rest {
                if mine.count >= MyWindows.count {
                    break
                }
                let s = vis[i]
                if !s.isBig, mine.allSatisfy({ K.hypot($0.x - s.x, $0.y - s.y) > gap }) {
                    vis[i].isBig = true
                    mine.append(vis[i])
                }
            }
        }
    }

    /// 圣诞那几天立在左岸的一棵树。
    private mutating func plantTree() {
        let z = 560.0
        let x: Double = Self.river(z) - Self.bank - 27
        let colors = [V3(1, 0.16, 0.06), V3(1, 0.62, 0.14), V3(0.10, 0.75, 0.22), V3(0.22, 0.42, 1), V3(1, 0.55, 0.20)]
        for i in 0..<74 {
            let u: Double = (Double(i) + 0.5) / 74
            let a: Double = Double(i) * 2.39996
            let w: Double = 8.5 * (1 - u) + 0.4
            tree.append(TreeLight(x: Self.px(x + cos(a) * w, z), y: Self.py(3 + 31 * u, z) + sin(a) * w * 0.25,
                                  color: colors[i % 5], phase: Double(i) * 1.7, isFront: sin(a) > -0.3))
        }
        star = V2(Self.px(x, z), Self.py(36, z))
    }
}

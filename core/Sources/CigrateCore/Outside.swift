import Foundation

/// 窗外这一刻画什么。灯一盏一盏放进 lamps，黑影和光线一笔一笔放进 far、near，雪片放进 flakes；
/// 天、地、水、云在着色器里，要的几个数在 cloth 里。哪一盏在哪只看现在几点、走了多远，自己不存东西
/// （雨珠和雨刷在 WetGlass 里）。照小样写（prototype/close/scenes.js）。
struct Outside: Sendable {
    /// 一批黑影和光线：一头粗一头细的一笔（着色器 ink）。
    struct Ink: Sendable {
        private(set) var sprites: Sprites

        init(limit: Int) {
            sprites = Sprites(limit: limit)
        }

        mutating func reset() {
            sprites.reset()
        }

        /// 从 a 到 b 一笔：颜色，盖住几成（0 是只加光），两头多粗，边上多虚。
        mutating func line(_ a: V2, _ b: V2, _ color: V3, _ cover: Double, _ r0: Double, _ r1: Double,
                           _ soft: Double = 0) {
            sprites.put(Sprites.four(a.x, a.y, b.x, b.y), Sprites.four(color.x, color.y, color.z, cover),
                        Sprites.four(r0, r1, soft, 0))
        }
    }

    /// 天色。
    struct Sky: Equatable, Sendable {
        var dawn = 0.0
        /// 在下雨。
        var isWet = false
        var sun = 0.0
        var moon = 0.0
        var cloud = 0.0
        /// 下雪：.4 是飘小雪，1 是大雪。
        var snow = 0.0
        /// 天边的颜色。
        var horizon = V3(0.030, 0.025, 0.033)
    }

    /// 屋里的光：照在烟、打火机、烟雾上的。
    struct Light: Sendable {
        var rim = V3.zero
        var key = V3.zero
        var env = V3.zero
        var sky = V3.zero
        /// 玻璃上映出来的火有多清楚。
        var reflection = 0.0
        /// 车厢顶上的灯映在玻璃上。
        var ceiling = V3.zero
    }

    /// 最里头那一层（天、地、水、云）交给哪段着色器、给它哪几个数。
    enum Cloth: Sendable {
        case town
        case train(dim: Double, glow: Double, snow: Double, water: Double)
        case plane(open: Double, aurora: Double, moon: V3, storm: V4)
        case sea(wash: Double, cloud: Double, moon: V3)
        case dark
    }

    /// 窗外碰上的一件小事，这会儿走到哪了。
    struct Happening: Equatable, Sendable {
        var kind: Sighting
        /// 出来几秒了。
        var time: Double
        var seed: Double
        /// 点中它以后过了几秒；没点过是 nil。
        var tapped: Double?
        /// 点在哪了（烟花在那儿再放一朵）。
        var spot = V2(0, 300)

        var duration: Double {
            kind.duration
        }

        fileprivate func dice(_ k: Double) -> Double {
            K.hash(seed * 1.7 + k * 13.3)
        }
    }

    /// 要画的这一刻：小样里叫 v。
    struct View: Sendable {
        var place = Backdrop.rooftop
        var days = 0.0
        var isRaining = false
        var isChristmas = false
        /// 这一程走了多远。
        var progress = 0.0
        var width = 390.0
        var time = 0.0
        /// 走了多少米、这会儿一秒多少米。
        var distance = 0.0
        var speed = 0.0
        /// 虚掉的光斑多大；对焦在近处几成。
        var blur = 0.55
        var focus = 0.0
        var shift = V2.zero
        /// 推近：绕着哪一点、几倍。
        var zoom = V3(0, 430, 1)
        /// 窗外有多亮。
        var dim = 1.0
        /// 烟头：在哪、多亮、光照多远；火：在哪、多亮、什么颜色。
        var ember = V4(0, 0, 0, 34)
        var fire = 0.0
        var fireColor = V3(1, 1, 1)
        var firePoint = V2.zero
        /// 亮了几扇你的窗；新亮的那扇亮起来几成；别的时候它是不是已经亮着。
        var lit = 0
        var fresh = 0.0
        var shown = 1.0
        var festive: Set<Int> = []
        /// 跟着你吸气亮的那扇窗（「不对劲」）：第几扇、多亮。
        var borrowed: (index: Int, glow: Double)?
        var happening: Happening?
        /// 正吸着几成。
        var draw = 0.0
        /// 隧道里的灯灭了几成。
        var blackout = 0.0
        /// 手机歪了多少（弧度，正的是右边低）：雨、雪往真的下面落。
        var tilt = 0.0
    }

    private(set) var lamps = Sprites(limit: 2400)
    private(set) var far = Ink(limit: 700)
    private(set) var near = Ink(limit: 300)
    private(set) var flakes = Ink(limit: 700)
    private(set) var sky = Sky()
    private(set) var light = Light()
    private(set) var cloth = Cloth.town
    /// 闪了一下（闪电、烟花）。
    private(set) var flash = 0.0
    /// 外头掠过去的灯照进来的光。
    private(set) var pass = V3.zero
    /// 窗外那件小事在哪、多大一块点得中；没有是 nil。
    private(set) var spot: V3?
    /// 玻璃上淌着雨。
    private(set) var isWetGlass = false
    /// 在隧道里几成。
    private(set) var tunnel = 0.0

    private var half = 195.0
    private var town: Town

    init(town: Town) {
        self.town = town
    }

    // MARK: - 颜色

    private static let warm = [V3(1, 0.42, 0.11), V3(1, 0.52, 0.19), V3(1, 0.62, 0.28), V3(1, 0.72, 0.42)]
    private static let white = V3(0.95, 0.93, 0.86)
    private static let blue = V3(0.70, 0.86, 1)
    private static let red = V3(1, 0.06, 0.03)
    private static let green = V3(0.10, 1, 0.42)
    /// 圣诞那几天亮起来的窗。
    static let gifts = [V3(1, 0.16, 0.06), V3(1, 0.66, 0.16), V3(0.10, 0.85, 0.26), V3(0.22, 0.46, 1),
                        V3(1, 0.30, 0.55)]

    // MARK: - 笔

    private mutating func lamp(_ x: Double, _ y: Double, _ size: Double, _ c: V3, _ f: Double, drag: Double = 0) {
        guard f > 0.05, abs(x) < half + 60 + drag else { return }
        lamps.put(Sprites.four(x, y, size, drag), Sprites.four(c.x, c.y, c.z, f))
    }

    private mutating func ink(_ ax: Double, _ ay: Double, _ bx: Double, _ by: Double, _ c: V3, _ a: Double,
                              _ r0: Double, _ r1: Double? = nil, _ soft: Double = 0) {
        far.line(V2(ax, ay), V2(bx, by), c, a, r0, r1 ?? r0, soft)
    }

    /// 一段一段接起来的平滑的随机数。
    private static func wave(_ x: Double, _ s: Double = 0) -> Double {
        let i = x.rounded(.down)
        let f: Double = x - i
        return K.mix(K.hash(i + s * 57.3), K.hash(i + 1 + s * 57.3), f * f * (3 - 2 * f))
    }

    private static func bump(_ x: Double, _ at: Double, _ wide: Double) -> Double {
        let u: Double = (x - at) / wide
        return exp(-u * u)
    }

    // MARK: - 天色、屋里的光

    static func sky(_ v: View) -> Sky {
        let isWet = v.place == .rain || (v.isRaining && !v.isChristmas)
        let isGrey = isWet || v.isRaining
        let day: Double = v.place == .rain ? 0 : v.days
        var sky = Sky()
        sky.isWet = isWet
        if !isGrey {
            sky.dawn = K.ss(14, 30, day)
            sky.sun = K.ss(27, 30, day)
            sky.moon = K.ss(5, 7, day) * (1 - 0.9 * K.ss(18, 27, day))
        }
        sky.cloud = isGrey ? 1 : day < 7 ? 0.5 : 0
        if v.isChristmas, v.place != .rain {
            sky.snow = v.isRaining ? 1 : 0.4
        }
        sky.horizon = K.mix(V3(0.030, 0.025, 0.033), V3(0.40, 0.19, 0.135), pow(sky.dawn, 1.4))
        return sky
    }

    static func light(_ place: Backdrop, dawn: Double) -> Light {
        switch place {
        case .rooftop:
            return Light(rim: K.mix(V3(0.42, 0.29, 0.21), V3(1.05, 0.56, 0.36), dawn),
                         key: K.mix(V3(0.036, 0.046, 0.070), V3(0.105, 0.085, 0.095), dawn),
                         env: K.mix(V3(1, 1, 1), V3(2.1, 1.35, 1.15), dawn),
                         sky: K.mix(V3(0.092, 0.108, 0.148), V3(0.26, 0.20, 0.20), dawn), reflection: 1)
        case .rain:
            return Light(rim: V3(0.30, 0.23, 0.20), key: V3(0.026, 0.033, 0.050), env: V3(0.72, 0.74, 0.85),
                         sky: V3(0.078, 0.092, 0.125), reflection: 0.8)
        case .sea:
            return Light(rim: V3(0.17, 0.20, 0.28), key: V3(0.062, 0.076, 0.108), env: V3(0.42, 0.52, 0.82),
                         sky: V3(0.085, 0.104, 0.150), reflection: 0)
        case .train:
            return Light(rim: V3(0.21, 0.185, 0.175), key: V3(0.040, 0.042, 0.050), env: V3(0.50, 0.50, 0.55),
                         sky: V3(0.078, 0.084, 0.104), reflection: 1)
        case .plane:
            return Light(rim: V3(0.21, 0.25, 0.35), key: V3(0.056, 0.068, 0.098), env: V3(0.45, 0.56, 0.86),
                         sky: V3(0.082, 0.100, 0.142), reflection: 0.55)
        case .dark:
            return Light(rim: V3(0.034, 0.029, 0.030), key: V3(0.013, 0.013, 0.017), env: V3(0.13, 0.12, 0.14),
                         sky: V3(0.030, 0.032, 0.042), reflection: 0)
        }
    }

    // MARK: - 一帧

    /// 把这一刻窗外的东西都摆好。glass 是湿玻璃（雨刷画在近处那一批里）。
    mutating func look(_ v: View, glass: WetGlass) {
        half = v.width / 2
        lamps.reset()
        far.reset()
        near.reset()
        flakes.reset()
        flash = 0
        pass = .zero
        spot = nil
        tunnel = 0
        sky = Self.sky(v)
        light = Self.light(v.place, dawn: sky.dawn)
        isWetGlass = sky.isWet && (v.place == .rain || v.place == .rooftop)
        if let s = v.happening {
            happen(s, v)
        }
        switch v.place {
        case .rooftop, .rain: lookAtTown(v)
        case .train: lookFromTrain(v)
        case .plane: lookFromPlane(v)
        case .sea: lookAtSea(v)
        case .dark: cloth = .dark
        }
        if isWetGlass {
            rain(v, count: 90, slant: -0.10)
        }
        if sky.snow > 0, v.place == .rooftop || v.place == .sea {
            snow(v, count: sky.snow > 0.7 ? 420 : 150, slant: -0.25)
        }
        if v.isChristmas, v.place == .train, tunnel < 0.5 {
            snow(v, count: 170, slant: 0, side: 620)
        }
        if sky.snow > 0, v.place == .rooftop {
            garland(v)
        }
        if v.place == .train {
            light.ceiling = K.mul(V3(0.0105, 0.0100, 0.0092), (1 + 4.5 * tunnel) * (1 - v.blackout))
            light.reflection = 1 + 2.2 * tunnel
        }
        light.rim += K.mul(pass, 0.5)
        light.env += K.mul(pass, 0.7)
        if v.place == .rain {
            glass.arms(&near)
        }
    }

    // MARK: - 城

    private struct Car: Sendable {
        var isOnBridge = false
        var side = 1.0
        var off = 0.0
        var start: Double
        var speed: Double
        var isAway = false
    }

    /// 沿江路上的车（去的红、来的白）、桥上的车。
    private static let cars: [Car] = {
        var r = Mulberry(5)
        var out: [Car] = []
        for _ in 0..<46 {
            let side: Double = r() < 0.5 ? -1 : 1
            let isAway = r() < 0.5
            let start: Double = r() * 2338
            let speed: Double = (isAway ? 1 : -1) * (9 + 8 * r())
            out.append(Car(side: side, off: Town.bank + 9 + (isAway ? 3 : -3), start: start, speed: speed,
                           isAway: isAway))
        }
        for _ in 0..<7 {
            let start: Double = r() * 2 * (Town.bank + 10)
            let speed: Double = (r() < 0.5 ? 1 : -1) * (7 + 5 * r())
            out.append(Car(isOnBridge: true, start: start, speed: speed))
        }
        return out
    }()

    private mutating func lookAtTown(_ v: View) {
        cloth = .town
        let t = v.time, lit: Double = 1 - 0.80 * sky.dawn
        for p in town.points {
            let k: Double
            if p.isWet {
                let a: Double = sin(t * (1.6 + p.k * 1.9) + p.phase)
                let b: Double = sin(t * (2.7 + p.k) + p.phase * 2)
                k = 1.7 * max(0, a * b)
            } else {
                k = p.k > 0.7 ? 1 - 0.18 * (0.5 + 0.5 * sin(t * (1 + p.k * 3) + p.phase)) : 1
            }
            if k > 0.02 {
                lamp(p.x, p.y, 1.2, K.mul(p.color, k), p.bright * lit)
            }
        }
        for c in Self.cars {
            drive(c, t: t, lit: lit)
        }
        // 江里一条慢慢开的船
        let bz: Double = 300 + K.wrap(390 - t * 5, 880)
        let mid: Double = Town.river(bz) + 9
        lamp(Town.px(mid, bz), Town.py(4, bz), 1.3, V3(1, 0.62, 0.28), 120)
        lamp(Town.px(mid - 3, bz), Town.py(3, bz), 1.3, V3(1, 0.10, 0.05), 40)
        lamp(Town.px(mid + 1, bz), Town.py(9, bz), 1.3, V3(0.9, 0.95, 1), 60)
        lamp(Town.px(mid, bz), Town.py(-5, bz), 1.3, V3(1, 0.58, 0.24), 34 + 20 * sin(t * 3.1))
        for b in town.beacons {
            let q = K.wrap(t + b.phase, 2.6)
            let k: Double = K.ss(0, 0.2, q) * K.ss(1.1, 0.5, q)
            if k > 0.01 {
                lamp(b.x, b.y, 1.1, V3(k, 0.04 * k, 0.02 * k), 58)
            }
        }
        lightYours(v)
        if v.isChristmas {
            for b in town.tree {
                let f: Double = (b.isFront ? 34 : 16) * (0.6 + 0.4 * sin(t * 1.6 + b.phase))
                lamp(b.x, b.y, 0.9, b.color, f)
            }
            lamp(town.star.x, town.star.y, 1.5, V3(1, 0.86, 0.55), 150)
        }
    }

    private mutating func drive(_ c: Car, t: Double, lit: Double) {
        let bank = Town.bank
        let z: Double = c.isOnBridge ? Town.bridgeZ + 5 : 262 + K.wrap(c.start + c.speed * t, 2338)
        let across: Double = c.isOnBridge ? K.wrap(c.start + c.speed * t, 2 * (bank + 10)) - bank - 10 : c.side * c.off
        let x = Town.px(Town.river(z) + across, z)
        let y = Town.py(c.isOnBridge ? Town.bridgeUp + 1 : 0.8, z)
        guard abs(x) <= half + 30, town.seen(x, y, z) else { return }
        let isRed = c.isOnBridge ? c.speed > 0 : c.isAway
        let f: Double = (isRed ? 62 : 84) * K.clamp(620 / z, 0.16, 1.2) * lit
        lamp(x, y, 1, isRed ? V3(1, 0.05, 0.025) : V3(1, 0.74, 0.46), f)
    }

    /// 你的窗：越早亮的越安静，不然几百扇一起亮成一片。
    private mutating func lightYours(_ v: View) {
        let mine = town.mine, count = min(v.lit, mine.count)
        // 三百多扇都亮过一遍以后，从头再来：最新的那扇是第几扇绕着圈数
        let newest = max(0, v.lit - 1) % mine.count
        for i in 0..<count {
            let m = mine[i], age = (newest - i + mine.count) % mine.count
            let quiet: Double = exp(-Double(age) / 14)
            var f: Double = 45 * (0.40 + 0.60 * quiet)
            if age == 0 {
                f = f * K.clamp(v.fresh * 2 + v.shown) + 290 * v.fresh
            }
            lamp(m.x, m.y, -2.6, v.festive.contains(i) ? Self.gifts[i % 5] : V3(1, 0.60, 0.25), f)
        }
        if let (index, glow) = v.borrowed, mine.indices.contains(index), glow > 0 {
            lamp(mine[index].x, mine[index].y, -2.6, V3(1, 0.60, 0.25), 420 * glow)
        }
    }

    // MARK: - 高铁

    /// 一排按里程摆的灯：第几盏在哪由它的编号定，车开过去它就过去了。each 收到编号的骰子、画面上的 x、多远、里程。
    private static func along(_ distance: Double, _ id: Double, step: Double, _ z0: Double, _ z1: Double, half: Double,
                              _ each: (_ n: Double, _ x: Double, _ z: Double, _ mile: Double) -> Void) {
        let reach: Double = (half + 60) * z1 / K.focal
        let first = Int(((distance - reach) / step).rounded(.down)), last = Int(((distance + reach) / step).rounded(.up))
        guard last >= first else { return }
        for k in first...last {
            let n: Double = Double(k) * 1.37 + id * 91.7
            let z: Double = K.mix(z0, z1, K.hash(n))
            let mile: Double = (Double(k) + K.hash(n + 5.1)) * step
            let x: Double = (mile - distance) * K.focal / z
            if abs(x) < half + 60 {
                each(n, x, z, mile)
            }
        }
    }

    /// 高铁窗外，高 h（米）、多远 z 的东西落在画面多高。
    private static func trainY(_ h: Double, _ z: Double) -> Double {
        446 + (15 - h) * K.focal / z
    }

    /// 两头淡进淡出：头一段、尾一段各占几秒（或者几成）。
    private static func inAndOut(_ s: Happening, _ edge: Double) -> Double {
        K.ss(0, edge, s.time) * K.ss(s.duration, s.duration - edge, s.time)
    }

    private mutating func lookFromTrain(_ v: View) {
        let p = v.progress, d = v.distance, half = self.half
        var water = 0.0
        if let s = v.happening {
            if s.kind == .tunnel {
                tunnel = Self.inAndOut(s, 0.10)
            } else if s.kind == .bridge {
                water = Self.inAndOut(s, 0.12)
            }
        }
        let day: Double = 1 - tunnel, g: Double = v.dim * day
        cloth = .train(dim: g, glow: 0.15 + 0.85 * K.ss(0.15, 1, p), snow: v.isChristmas ? 1 : 0, water: water)
        if day > 0.02 {
            let much: Double = 0.45 + 0.55 * K.ss(0, 0.8, p)
            // 远处的村子
            Self.along(d, 1, step: 15, 1500, 5200, half: half) { n, x, z, mile in
                let c: Double = K.ss(0.46, 0.80, Self.wave(mile / 540, 3)) * much + 0.10 * much
                if K.hash(n + 2.3) > c * (1 - water * 0.6) {
                    return
                }
                let q = K.hash(n + 3.7), e = K.hash(n + 4.4)
                let color = q < 0.82 ? Self.warm[min(3, Int(q * 4.8))] : q < 0.95 ? Self.white : Self.red
                lamp(x, Self.trainY(3 + 7 * K.hash(n + 8.1), z), 1.1, color, (22 + 46 * e * e) * g)
            }
            if water < 0.5 {
                passFields(v, much: much, g: g)
            } else {
                passRiver(v, g: g)
            }
            let city: Double = K.ss(0.74, 0.97, p)
            if city > 0.01 {
                Self.along(d, 9, step: 13, 2300, 4600, half: half) { n, x, z, mile in
                    let q: Double = (mile / 74).rounded(.down)
                    let tall = K.hash(q * 3.1 + 4)
                    let top: Double = 16 + 120 * tall * tall * city
                    if K.hash(n + 2.3) > city * 0.8 {
                        return
                    }
                    let a = K.hash(n + 3.7), b = K.hash(n + 4.9), e = K.hash(n + 6.1)
                    let color = a < 0.7 ? Self.warm[min(3, Int(b * 4))] : b < 0.8 ? Self.white : Self.blue
                    lamp(x, Self.trainY(4 + (top - 4) * K.hash(n + 8.1), z), 1.1, color, (26 + 40 * e * e) * g)
                }
            }
        } else {
            // 隧道壁上一盏一盏的灯
            for k in 0..<2 {
                let q: Double = K.wrap(d + Double(k) * 25, 50) / 50
                let x: Double = half + 120 - q * 1600
                if x > -v.width {
                    lamp(x, 212, 3, V3(1, 0.82, 0.56), 300 * v.dim * (1 - v.blackout * 0.6), drag: 90)
                    pass += K.mul(V3(1, 0.82, 0.56), 0.30 * Self.bump(x, 0, 190))
                }
            }
        }
        if water > 0.5 {
            // 桥上的钢梁，一格一格掠过去
            for k in 0..<3 {
                let u: Double = K.wrap(d * 0.86 + Double(k) * 15, 45) / 45 - 0.5
                let x: Double = -u * (v.width + 460)
                ink(x, -20, x + (k % 2 == 1 ? 120 : -120), 760, V3(0.0016, 0.0016, 0.0021), 0.62, 11, 11, 26)
            }
        }
        if let s = v.happening, s.kind == .passingTrain {
            passTrain(s, v)
        }
    }

    /// 田野：顺着铁路的公路和车，近一点的院子，贴着线路掠过去的灯。
    private mutating func passFields(_ v: View, much: Double, g: Double) {
        let d = v.distance, sp = v.speed, f = K.focal, half = self.half, t = v.time
        Self.along(d, 2, step: 38, 560, 600, half: half) { n, x, _, mile in
            let u = Self.wave(mile / 860, 7), from: Double = 0.60 - 0.18 * much
            if u < from {
                return
            }
            let color = Self.wave(mile / 2600, 2) < 0.5 ? V3(1, 0.46, 0.12) : V3(0.98, 0.88, 0.70)
            let e: Double = (52 + 26 * K.hash(n + 4.4)) * K.ss(from, 0.72, u) * g
            lamp(x, Self.trainY(9, 575), 1.2, color, e, drag: sp / 575 * f / 110)
        }
        for way in [1.0, -1.0] {
            let moved: Double = way * 27 * t
            Self.along(d - moved, 3 + way, step: 96, 566, 584, half: half) { n, x, _, mile in
                if Self.wave((mile + moved) / 860, 7) < 0.64 - 0.18 * much || K.hash(n + 2.3) > 0.7 {
                    return
                }
                lamp(x, Self.trainY(0.9, 575), 1, way > 0 ? Self.red : V3(1, 0.90, 0.74), (way > 0 ? 34 : 62) * g,
                     drag: 0.8)
            }
        }
        Self.along(d, 6, step: 120, 95, 260, half: half) { n, x, z, mile in
            if K.hash(n + 2.3) > 0.20 + 0.5 * K.ss(0.45, 0.7, Self.wave(mile / 900, 11)) {
                return
            }
            lamp(x, Self.trainY(4 + 4 * K.hash(n + 6.6), z), 1.6, K.hash(n + 3.7) < 0.75 ? Self.warm[1] : Self.white,
                 150 * g, drag: sp / z * f / 100)
        }
        Self.along(d, 7, step: 520, 38, 60, half: half) { n, x, z, _ in
            if K.hash(n + 2.3) > 0.6 {
                return
            }
            let c = K.hash(n + 3.7) < 0.6 ? V3(1, 0.58, 0.24) : V3(0.86, 0.93, 1)
            lamp(x, Self.trainY(7, z), 2.4, c, 420 * g, drag: sp / z * f / 90)
            pass += K.mul(c, 0.85 * Self.bump(x, 0, 150) * g)
        }
    }

    /// 过江：对岸的灯和它们在水里的影子，江面上一粒一粒的闪光。
    private mutating func passRiver(_ v: View, g: Double) {
        let t = v.time, blur = v.blur
        Self.along(v.distance, 8, step: 26, 1050, 1150, half: half) { n, x, _, _ in
            if K.hash(n + 2.3) > 0.72 {
                return
            }
            let c = K.hash(n + 3.7) < 0.7 ? Self.warm[1] : K.hash(n + 9.1) < 0.6 ? Self.white : V3(0.3, 0.85, 0.8)
            let f: Double = 60 + 60 * K.hash(n + 4.4), y0 = Self.trainY(7, 1100)
            lamp(x, y0, 1.2, c, f * g)
            let k: Double = 0.055 * g * f / 90 / (1 + blur * 0.12)
            let low: Double = y0 + 46 + 40 * K.hash(n + 6.6)
            ink(x, y0 + 9, x + 2 * sin(t * 2 + n), low, K.mul(c, k), 0, 1.6 + blur * 0.5, 2.6 + blur * 0.5, 2)
        }
        for j in 0..<90 {
            let i = Double(j), q = K.hash(i * 3.3)
            let y: Double = 456 + 250 * pow(K.hash(i * 1.9), 1.7)
            let z: Double = 15 * K.focal / (y - 446)
            let x: Double = (K.wrap(K.hash(i * 7.7) * 900 - v.distance, 900) - 450) * K.focal / z
            let s: Double = max(0, sin(t * (2 + 3 * q) + i))
            lamp(x, y, 1, Self.warm[2], 24 * s * s * s * g)
        }
    }

    /// 对面来车：一整条亮着的窗，快得连成一片。
    private mutating func passTrain(_ s: Happening, _ v: View) {
        let a: Double = K.ss(0.10, 0.16, s.time) * K.ss(s.duration - 0.55, s.duration - 0.62, s.time)
        guard a > 0.01 else { return }
        let q = K.wrap(s.time * 6.4 + s.seed, 1), w = v.width
        let k: Double = a * (q < 0.10 ? 0.12 : 1) * (0.82 + 0.18 * sin(s.time * 71))
        ink(-w, 452, w, 452, V3(0.0060, 0.0058, 0.0065), 0.97 * a, 214, 214, 6)
        ink(-w, 384, w, 384, K.mul(V3(0.20, 0.165, 0.12), k * v.dim), 0, 41, 41, 9)
        for j in 0..<9 {
            let i = Double(j)
            let y: Double = 352 + 64 * K.hash(i * 3.7 + s.seed), wide: Double = 1.5 + 9 * K.hash(i * 5.1)
            let flicker: Double = (s.time * 9).rounded(.down) * 0.7
            let b: Double = 0.10 + 0.55 * K.hash(i * 7.9 + flicker)
            let c = K.hash(i * 2.3) < 0.75 ? V3(0.92, 0.76, 0.54) : V3(0.72, 0.84, 0.95)
            ink(-w, y, w, y, K.mul(c, b * k * v.dim), 0, wide, wide, 3 + wide * 0.6)
        }
        ink(-w, 440, w, 440, K.mul(V3(0.10, 0.085, 0.06), k), 0, 3, 3, 14)
        ink(-w, 560, w, 560, K.mul(V3(0.030, 0.034, 0.045), a), 0, 5, 5, 10)
        pass += K.mul(V3(1, 0.86, 0.64), 0.95 * k)
    }

    // MARK: - 飞机

    private mutating func lookFromPlane(_ v: View) {
        let t = v.time, g = v.dim, half = self.half
        let open: Double = K.ss(0.70, 0.95, v.progress)
        var storm = 0.0, aurora = 0.0, bolt = 0.0, sx = 0.0
        if let s = v.happening, s.kind == .storm {
            storm = Self.inAndOut(s, 2.5)
            sx = -58 + 44 * K.hash(s.seed) - 24 * s.time / s.duration
            let beat: Double = s.time * 1.15 + s.seed
            let q = beat.rounded(.down), u = K.wrap(beat, 1)
            if K.hash(q * 3.3) < 0.75 {
                let three: Double = Self.bump(u, 0.2, 0.035) + 0.7 * Self.bump(u, 0.31, 0.035)
                    + 0.5 * Self.bump(u, 0.38, 0.035)
                bolt = three * (0.4 + 0.6 * K.hash(q * 1.7))
            }
            if let tap = s.tapped {
                bolt = max(bolt, 1.5 * exp(-tap * 5) * (0.6 + 0.4 * sin(tap * 60)))
                if tap < 0.5 {
                    zigzag(V2(sx + 4, 416), V2(sx - 14 + 20 * K.hash(s.seed + 4), 470), 7,
                           K.mul(V3(1.5, 1.4, 2.0), exp(-tap * 7) * g), 1.0, s.seed)
                }
            }
        } else if let s = v.happening, s.kind == .aurora {
            aurora = Self.inAndOut(s, 5)
            if let tap = s.tapped {
                aurora *= 1 + 1.3 * exp(-tap * 1.5)
            }
        }
        // 雷暴云、极光是着色器里画的，点得中的地方在这儿记
        if storm > 0.3 {
            spot = V3(sx, 445, 70)
        } else if aurora > 0.3 {
            spot = V3(0, 300, 150)
        }
        cloth = .plane(open: open, aurora: aurora, moon: V3(62, 215, 9), storm: V4(sx, 452, bolt, storm))
        if open > 0.02 {
            lookDown(v, open: open)
        }
        // 机翼：贴着右下角伸出去的一片，翼尖翘着；红灯一直亮，白灯一下一下双闪
        let st = K.wrap(t, 1.25)
        let blink: Double = Self.bump(st, 0.1, 0.028) + Self.bump(st, 0.26, 0.028)
        let wing = V3(0.0105, 0.0135, 0.0215), seam = V3(0.0040, 0.0050, 0.0085)
        let up = K.mul(V3(0.040, 0.050, 0.078), 0.9 + 0.96 * blink)
        ink(28, 482, half + 60, 640, wing, 1, 5, 96, 0.4)
        ink(30, 480, 16, 412, wing, 1, 8.5, 3.0, 0.3)
        ink(40, 478, half + 50, 545, up, 0.45, 1.5, 11, 4)
        ink(70, 500, half + 50, 596, seam, 0.8, 0.5, 1.8, 0.5)
        ink(110, 540, half + 50, 672, seam, 0.8, 0.5, 1.8, 0.5)
        ink(26, 474, 15, 414, K.mul(V3(0.05, 0.062, 0.095), 1 + blink), 0.5, 1.8, 1.0, 0.8)
        lamp(15.5, 411, 1.2, Self.red, 74 * g)
        lamp(17, 419, 1.6, V3(0.92, 0.96, 1), 620 * blink * g)
        pass = K.mul(V3(0.75, 0.85, 1), blink * 0.10)
    }

    /// 云开的地方，底下一座城。
    private mutating func lookDown(_ v: View, open: Double) {
        let f = K.focal
        for j in 0..<420 {
            let i = Double(j)
            let z: Double = 9500 + 46000 * pow(K.hash(i * 1.7 + 0.3), 1.35)
            let across: Double = K.wrap(K.hash(i * 3.1) * 34000 - v.distance, 34000) - 17000
            let x: Double = across * f / z, y: Double = 452 + 4300 * f / z
            guard abs(x) <= 150 else { continue }
            let road: Double = K.hash(i * 5.7) < 0.5 ? (across / 900).rounded() * 900 * f / z : x
            let color = K.hash(i * 2.9) < 0.8 ? Self.warm[min(3, Int(K.hash(i * 4.3) * 4))] : Self.white
            let thick: Double = 0.25 + 0.75 * K.ss(0.35, 0.7, Self.wave((across + v.distance) / 5200, 4))
            let e: Double = 15 * open * v.dim * thick * (0.7 + 0.5 * K.hash(i * 9.1)) * K.ss(0, 14, y - 456)
            lamp(road, y, 0.8, color, e)
        }
    }

    // MARK: - 海边

    private mutating func lookAtSea(_ v: View) {
        let t = v.time, g = v.dim, moon = V3(64, 196, 13), grey: Double = sky.cloud * 0.6
        let w: Double = K.wrap(t, 11) / 11
        cloth = .sea(wash: w < 0.42 ? K.ss(0, 0.42, w) : 1 - K.ss(0.42, 1, w), cloud: grey, moon: moon)
        // 月亮底下的水面上，一颗一颗闪的光点
        for j in 0..<300 {
            let i = Double(j), q = K.hash(i * 1.3 + 0.7)
            let y: Double = 433 + 232 * pow(K.hash(i * 2.1), 1.9), wide: Double = 5 + (y - 430) * 0.20
            let a: Double = K.hash(i * 3.7) + K.hash(i * 4.9) + K.hash(i * 6.1) - 1.5
            let s: Double = sin(t * (0.9 + 2.1 * q) + i * 2.4) * sin(t * (1.7 + q) + i * 5.1)
            let k: Double = pow(max(0, s), 1.4)
            let x: Double = moon.x + a * wide * 1.25 + 3 * sin(t * 0.7 + i)
            let e: Double = 34 * k * g * (1 - 0.6 * grey) * (0.5 + 0.5 * K.ss(660, 480, y))
            lamp(x, y, 0.8 + (y - 430) * 0.003, V3(1, 0.95, 0.84), e)
        }
        // 灯塔，远处的几点灯
        let lh: Double = K.wrap(t, 6.5) - 2
        let beam: Double = Self.bump(lh, 0, 0.11) + 0.5 * Self.bump(lh, 0.55, 0.10)
        lamp(-152, 425.5, 1.2, V3(1, 0.96, 0.84), (26 + 640 * beam) * g)
        let drift: Double = 6 * sin(t * 0.02)
        lamp(-60 + drift, 428.5, 1, V3(1, 0.86, 0.60), 44 * g)
        lamp(-54 + drift, 427.6, 0.9, Self.red, 20 * g)
        lamp(128, 428.8, 1, Self.warm[2], 26 * g)
        lamp(136, 429, 0.9, V3(0.5, 1, 0.7), 14 * g)
        if let s = v.happening, s.kind == .boat {
            // 一条小渔船，挂着灯，慢慢开过去
            let x: Double = -110 + 150 * K.hash(s.seed) + 60 * s.time / s.duration
            let y: Double = 447 + 1.2 * sin(t * 1.1), a = Self.inAndOut(s, 3)
            var hi = 1.0
            if let tap = s.tapped, tap < s.kind.reactionSeconds {
                hi = sin(tap * 12) > 0 ? 2.2 : 0.3
            }
            let d = V3(0.0030, 0.0036, 0.0055)
            ink(x - 15, y, x + 14, y - 0.5, d, 0.96 * a, 2.6, 3.4)
            ink(x + 12, y - 1, x + 21, y - 5, d, 0.96 * a, 3, 1)
            ink(x - 7, y - 6, x - 1, y - 6, d, 0.96 * a, 3.4)
            ink(x + 2, y, x + 2, y - 23, d, 0.9 * a, 0.6)
            lamp(x + 2, y - 23, 1.5, V3(1, 0.80, 0.50), 170 * a * g * hi)
            lamp(x - 4, y - 7, 1, Self.warm[2], 40 * a * g)
            ink(x + 1, y + 6, x + 4 * sin(t * 1.4), y + 48, K.mul(V3(0.11, 0.080, 0.045), a * g * hi), 0,
                1.6 + v.blur * 0.4, 4 + v.blur * 0.5, 3)
            spot = V3(x, y - 10, 40)
        }
    }

    // MARK: - 雨、雪、灯串

    /// 照手机歪了多少，把落下来的一点转到真的下面那个方向去。没歪的时候原样不动。
    private static func fall(_ x: Double, _ y: Double, _ tilt: Double) -> V2 {
        guard tilt != 0 else { return V2(x, y) }
        let c = cos(tilt), s = sin(tilt), up: Double = y - 422
        return V2(x * c + up * s, 422 - x * s + up * c)
    }

    private mutating func rain(_ v: View, count: Int, slant: Double) {
        let span: Double = K.height + 200, wide: Double = v.width + 160 + 700 * abs(sin(v.tilt))
        for j in 0..<count {
            let i = Double(j)
            let speed: Double = 1150 + 800 * K.hash(i * 1.1), long: Double = speed * 0.030
            let q: Double = v.time * speed / span + K.hash(i * 7.3)
            let x: Double = (K.hash(i * 13.1 + q.rounded(.down) * 3.7) - 0.5) * wide
            let y: Double = K.wrap(q, 1) * span - 100
            let a: Double = (0.35 + 0.65 * K.hash(i * 5.9)) / (1 + v.blur * 0.10)
            far.line(Self.fall(x, y, v.tilt), Self.fall(x + slant * long, y + long, v.tilt),
                     K.mul(V3(0.115, 0.125, 0.150), a), 0, 0.35, 0.55, 0.1 + v.blur * 0.10)
        }
    }

    /// 雪。side 不是 0 的时候是坐在车里：雪横着往后掠。
    private mutating func snow(_ v: View, count: Int, slant: Double, side: Double = 0) {
        let lit = K.mul(K.mul(light.rim, 0.42) + K.mul(light.sky, 0.55), v.dim)
        let span: Double = K.height + 80, w = v.width, extra: Double = 700 * abs(sin(v.tilt))
        for j in 0..<count {
            let i = Double(j), z = K.hash(i * 2.7), isNear = z > 0.90
            let speed: Double = (isNear ? 96 : 24 + 42 * z) * (1 + 0.3 * K.hash(i))
            var x: Double, y: Double, drag = 0.0
            if side != 0 {
                let q: Double = v.time * side * (0.35 + z) + K.hash(i * 7.3) * 1200
                x = w / 2 + 60 - K.wrap(q, w + 120)
                y = K.wrap(K.hash(i * 3.1) * span + v.time * speed * 0.7, span) - 40
                drag = side * (0.35 + z) / 70
            } else {
                let q: Double = v.time * speed / span + K.hash(i * 7.3)
                let c = q.rounded(.down), down = K.wrap(q, 1)
                x = (K.hash(i * 13.1 + c * 3.7) - 0.5) * (w + 80 + extra)
                x += 15 * sin(v.time * 0.7 + i) + slant * down * 160
                y = down * span - 40
                let p = Self.fall(x, y, v.tilt)
                x = p.x
                y = p.y
            }
            let r: Double = isNear ? 2.2 + 2.2 * K.hash(i * 5.1) : 0.45 + 1.0 * z * z
            let k: Double = isNear ? 0.50 : 0.55 + 0.75 * K.hash(i * 9.7)
            flakes.line(V2(x, y), V2(x + drag + 0.01, y), K.mul(lit, k), 0.10 * k, r, r, isNear ? 2.6 : 0.25)
        }
    }

    /// 圣诞那几天窗上挂着的一串灯，虚着；吸气的时候跟着更亮。
    private mutating func garland(_ v: View) {
        let gap: Double = v.width / 9
        for i in 0..<10 {
            let x: Double = (Double(i) - 4.5) * gap, y: Double = 26 + 13 * sin(Double(i % 3) * 1.9 + 1)
            let glow: Double = 0.75 + 0.25 * sin(v.time * 1.1 + Double(i) * 2)
            near.line(V2(x, y), V2(x + 0.1, y), K.mul(Self.gifts[i % 5], 0.20 * glow * (1 + 0.7 * v.draw)), 0, 13, 13, 4)
            near.line(V2(x - gap / 2, 8), V2(x, y - 8), V3(0.0012, 0.0012, 0.0014), 0.6, 0.8, 0.8, 2)
        }
    }

    // MARK: - 窗外的小事

    /// 闪电：折来折去的一道。
    private mutating func zigzag(_ a: V2, _ b: V2, _ n: Int, _ c: V3, _ r: Double, _ seed: Double) {
        var p = a
        let tall: Double = b.y - a.y
        for j in 1...n {
            let i = Double(j), u: Double = i / Double(n)
            let off: Double = j < n ? (K.hash(seed + i * 3.7) - 0.5) * tall * 0.22 : 0
            let q = V2(K.mix(a.x, b.x, u) + off, K.mix(a.y, b.y, u))
            far.line(p, q, c, 0, r * (1.1 - 0.6 * u), r * (1.05 - 0.6 * u), 0.4)
            if j > 2, K.hash(seed + i * 9.1) < 0.34 {
                let side: Double = (K.hash(seed + i * 5.3) - 0.5) * tall * 0.34
                far.line(q, V2(q.x + side, q.y + tall * 0.16), K.mul(c, 0.4), 0, r * 0.5, r * 0.15, 0.4)
            }
            p = q
        }
    }

    private mutating func happen(_ s: Happening, _ v: View) {
        switch s.kind {
        case .shootingStar: shootingStar(s, v)
        case .nightFlight: nightFlight(s, v)
        case .lantern: lantern(s, v)
        case .fireworks: fireworks(s, v)
        case .birds: birds(s, v)
        case .lightning: lightning(s, v)
        case .cat: cat(s, v)
        case .sleigh: sleigh(s, v)
        case .boat, .passingTrain, .tunnel, .bridge, .storm, .aurora: break
        }
    }

    private mutating func shootingStar(_ s: Happening, _ v: View) {
        let isPlane = v.place == .plane, g = v.dim
        let x0: Double = isPlane ? -90 + 90 * s.dice(1) : -120 + 190 * s.dice(1)
        let y0: Double = isPlane ? 196 + 50 * s.dice(2) : 70 + 110 * s.dice(2)
        let way: Double = x0 > 0 ? -1 : 1, reach: Double = isPlane ? 150 : 250
        func along(_ t: Double) -> V2 {
            let q: Double = reach * (1 - pow(1 - K.clamp(t / 1.15), 1.7))
            return V2(x0 + way * q * 0.90, y0 + q * 0.43)
        }
        let tap = s.tapped
        let extra: Double = tap.map { 2 * exp(-$0 * 3) } ?? 0
        let k: Double = K.ss(0.4, 0.55, s.time) * K.ss(2.0, 1.2, s.time) * g * (1 + extra)
        let head = along(s.time - 0.4), tail = along(s.time - 0.66)
        if k > 0.01 {
            far.line(head, tail, K.mul(V3(1.5, 1.45, 1.35), k / (1 + v.blur * 0.16)), 0, 1.2, 0.25, 0.2)
            lamp(head.x, head.y, 1.2, V3(1, 0.97, 0.90), 130 * k)
        }
        let trace: Double = K.ss(0.5, 0.9, s.time) * K.ss(s.duration, 1.2, s.time) * 0.06 * g
        if trace > 0.002 {
            far.line(V2(x0, y0), head, K.mul(V3(0.8, 0.9, 1.1), trace), 0, 0.8, 1.0, 1.4)
        }
        if let tap {
            lamp(head.x, head.y, 1.5, V3(1, 0.92, 0.74), 260 * exp(-tap * 2.4) * g)
        }
        spot = V3(head.x, head.y, 60)
    }

    private mutating func nightFlight(_ s: Happening, _ v: View) {
        let isPlane = v.place == .plane, g = v.dim, u: Double = s.time / s.duration
        let x: Double = isPlane ? K.mix(130, -140, u) : K.mix(half + 24, -half - 40, u)
        let high: Double = isPlane ? 196 + 66 * s.dice(1) : 92 + 96 * s.dice(1)
        let y: Double = high + 14 * u
        var b = Self.bump(K.wrap(v.time, 1.3), 0.1, 0.03)
        if let tap = s.tapped, tap < 1.4 {
            b += 1.4 * max(0, sin(tap * 13))
        }
        lamp(x - 4, y, 1, Self.red, 42 * g)
        lamp(x + 4.5, y - 0.6, 1, Self.green, 30 * g)
        lamp(x, y - 0.3, 1.1, V3(1, 0.95, 0.88), (16 + 420 * b) * g)
        spot = V3(x, y, 46)
    }

    private mutating func lantern(_ s: Happening, _ v: View) {
        let u: Double = s.time / s.duration, t = v.time
        let x: Double = -118 + 236 * s.dice(1) + 15 * sin(s.time * 0.35 + s.dice(2) * 6), y: Double = K.mix(388, 96, u)
        let edge: Double = K.ss(0, 1.5, s.time) * K.ss(s.duration, s.duration - 3, s.time)
        let flicker: Double = 0.86 + 0.14 * sin(t * 9) * sin(t * 5.3)
        let extra: Double = s.tapped.map { 1.6 * exp(-$0 * 1.6) } ?? 0
        let a: Double = edge * flicker * (1 + extra) * v.dim
        lamp(x, y, 3.4, V3(1, 0.46, 0.13), 330 * a)
        lamp(x, y + 2.6, 1.3, V3(1, 0.74, 0.34), 130 * a)
        spot = V3(x, y, 46)
    }

    private mutating func fireworks(_ s: Happening, _ v: View) {
        for j in 0..<3 {
            let i = Double(j)
            burst(s, v, i, V2(-110 + 220 * s.dice(10 + i), 262 + 82 * s.dice(20 + i)), from: i * 2.1,
                  size: 46 + 22 * s.dice(40 + i))
        }
        if let tap = s.tapped {
            burst(s, v, 7, s.spot, from: s.time - tap, size: 60)
        }
        spot = V3(0, 310, 170)
    }

    /// 一朵烟花：一个光点升上去，炸开，掉下来，闪着灭掉。
    private mutating func burst(_ s: Happening, _ v: View, _ i: Double, _ at: V2, from: Double, size: Double) {
        let t: Double = s.time - from, g = v.dim
        guard t >= 0, t <= 2.4 else { return }
        let c = Self.gifts[min(4, Int(s.dice(30 + i) * 5))], up: Double = K.clamp(t / 0.55)
        if up < 1 {
            lamp(at.x, K.mix(392, at.y, pow(up, 0.7)), 0.9, V3(1, 0.8, 0.5), 40 * g)
            return
        }
        let q: Double = t - 0.55, wide: Double = size * (1 - exp(-q * 3.1)), k: Double = K.ss(1.85, 0.5, q) * g
        flash = max(flash, 0.22 * exp(-q * 5))
        for n in 0..<46 {
            let j = Double(n), a: Double = j * 2.39996, m: Double = ((j + 0.5) / 46).squareRoot()
            let twinkle: Double = q > 0.9 ? 0.5 + 0.5 * sin(v.time * 24 + j * 9) : 1
            let color = q < 0.12 ? V3(1, 0.95, 0.85) : K.mix(c, V3(1, 0.8, 0.5), K.hash(j + i) * 0.5)
            lamp(at.x + cos(a) * wide * m, at.y + sin(a) * wide * m + 13 * q * q, 0.9, color, 46 * k * twinkle)
        }
    }

    private mutating func birds(_ s: Happening, _ v: View) {
        let u: Double = s.time / s.duration, tap = s.tapped
        var x: Double = K.mix(-half - 50, half + 60, u), y: Double = 322 - 44 * s.dice(1) + 8 * sin(u * 4)
        if let tap {
            x += 30 * K.ss(0, 1, tap)
            y -= 20 * K.ss(0, 1.2, tap)
        }
        let c = V3(0.020, 0.014, 0.016), pace: Double = tap == nil ? 8.5 : 14
        for j in 0..<9 {
            let i = Double(j)
            let a: Double = j == 0 ? 0 : (j % 2 == 1 ? 1 : -1) * (i / 2).rounded(.up)
            let bx: Double = x - abs(a) * 13 - 5 * s.dice(50 + i), by: Double = y + a * 6 + 4 * s.dice(60 + i)
            let f: Double = sin(v.time * pace + i * 1.3) * 4.6, w: Double = 8.6 - 0.4 * abs(a)
            ink(bx, by, bx - w, by - 1.5 - f, c, 0.95, 1.3, 0.5)
            ink(bx, by, bx + w, by - 1.5 - f, c, 0.95, 1.3, 0.5)
        }
        spot = V3(x - 20, y, 60)
    }

    private mutating func lightning(_ s: Happening, _ v: View) {
        let t = s.time
        var k: Double = Self.bump(t, 0.12, 0.035) + 0.8 * Self.bump(t, 0.24, 0.03) + 0.5 * Self.bump(t, 0.40, 0.09)
        k += 0.3 * K.ss(1.2, 0.3, t) * K.ss(0.1, 0.14, t)
        // 只照到一半亮：整块天一下全白的话晃眼
        flash = max(flash, k * 0.5)
        if k > 0.15 {
            zigzag(V2(-90 + 180 * s.dice(1), 30), V2(-110 + 220 * s.dice(3), 390), 13,
                   K.mul(V3(1.5, 1.6, 2.1), min(k, 1.2) * v.dim / (1 + v.blur * 0.10)), 1.5, s.seed)
        }
    }

    /// 猫：从窗台上走过去的一团黑影，虚着，只有毛边上勾着一点光。眼睛映着烟头的亮。
    private mutating func cat(_ s: Happening, _ v: View) {
        let u: Double = s.time / s.duration, isWalking = u < 0.24 || u > 0.78, face: Double = u < 0.78 ? 1 : -1
        let x: Double = u < 0.24 ? K.mix(-300, -104, u / 0.24) : u > 0.78 ? K.mix(-104, -310, (u - 0.78) / 0.22) : -104
        let up: Double = K.ss(0.24, 0.29, u) * K.ss(0.78, 0.74, u)
        let bob: Double = isWalking ? 2.2 * abs(sin(s.time * 5.2)) : 0.8 * sin(s.time * 1.6)
        let y: Double = 812 - bob
        var parts: [(a: V2, b: V2, r0: Double, r1: Double)] = []
        func part(_ ax: Double, _ ay: Double, _ bx: Double, _ by: Double, _ r0: Double, _ r1: Double) {
            parts.append((V2(x + ax * face, y + ay), V2(x + bx * face, y + by), r0, r1))
        }
        let hx = K.mix(100, 26, up), hy = K.mix(-62, -156, up)
        if up < 1 {
            part(-66, 0, 62, -12, 46, 40)
        }
        part(K.mix(62, 0, up), K.mix(-12, -14, up), K.mix(66, 12, up), K.mix(-14, -86, up), K.mix(40, 56, up),
             K.mix(38, 34, up))
        part(K.mix(70, 14, up), K.mix(-24, -92, up), hx, hy, 30, 27)
        part(hx - 5, hy, hx + 10, hy + 3, 28, 22)
        part(hx - 17, hy - 20, hx - 21, hy - 41, 11, 2.2)
        part(hx + 11, hy - 21, hx + 14, hy - 41, 11, 2.2)
        var tx = K.mix(-98, -48, up), ty = K.mix(-8, 26, up), angle = K.mix(-2.2, -2.9, up)
        for j in 0..<6 {
            let i = Double(j)
            let nx: Double = tx + cos(angle) * 22, ny: Double = ty + sin(angle) * 22
            part(tx, ty, nx, ny, 9.5 - i * 0.9, 8.6 - i * 0.9)
            tx = nx
            ty = ny
            angle += K.mix(0.32, 0.20, up) + 0.16 * sin(s.time * 1.3 + i * 0.7)
        }
        let edge = V3(0.075, 0.054, 0.045) * (V3(repeating: 0.5) + K.mul(light.rim, 0.9 / 0.4))
        for p in parts {
            near.line(p.a - V2(0, 2.4), p.b - V2(0, 2.4), edge, 0.9, p.r0 + 0.6, p.r1 + 0.6)
        }
        for p in parts {
            near.line(p.a, p.b, V3(0.0042, 0.0036, 0.0040), 1, p.r0, p.r1)
        }
        if v.isChristmas {
            // 圣诞那几天戴着一顶小红帽，虚着
            let top = V2(x + (hx - 4) * face, y + hy - 26)
            near.line(top, V2(top.x - 26 * face, top.y - 30), K.mul(V3(0.10, 0.010, 0.008), 1), 1, 20, 5)
            near.line(V2(top.x - 27 * face, top.y - 31), V2(top.x - 27 * face + 0.1, top.y - 31),
                      V3(0.075, 0.070, 0.066), 1, 7, 7)
            near.line(V2(top.x - 20 * face, top.y + 7), V2(top.x + 20 * face, top.y + 9), V3(0.075, 0.070, 0.066), 1, 6, 6)
        }
        let looking: Double = s.tapped != nil ? 1 : up * K.ss(0.38, 0.42, u) * K.ss(0.74, 0.70, u)
        let blink: Double = K.wrap(s.time, 3.7) < 0.13 ? 0 : 1
        if looking * blink > 0.02 {
            let shine: Double = looking * blink * (0.32 + 1.5 * v.ember.z + v.fire)
            for e in [-8.5, 9.5] {
                let ex: Double = x + (hx + e) * face
                near.line(V2(ex, y + hy + 1), V2(ex + 0.1, y + hy + 1), K.mul(V3(0.34, 0.50, 0.15), shine), 0, 3.0, 3.0,
                          0.6)
            }
        }
        spot = V3(x + hx * face, y + hy, 90)
    }

    /// 四头鹿拉着一架雪橇，从月亮前面过去；身后一路碎光，没有月亮的地方也看得见。
    private mutating func sleigh(_ s: Happening, _ v: View) {
        let isPlane = v.place == .plane, t = v.time, g = v.dim, u: Double = s.time / s.duration
        let moon: V2
        switch v.place {
        case .plane: moon = V2(62, 215)
        case .sea: moon = V2(64, 196)
        case .train: moon = V2(40, 150)
        default: moon = V2(112, 96)
        }
        let span: Double = isPlane ? 170 : half + 90, x: Double = K.mix(-span, span + 40, u)
        let climb: Double = isPlane ? 52 : 26, z: Double = isPlane ? 0.72 : 1
        func high(_ q: Double) -> Double {
            moon.y - climb * (q - moon.x) / 195 + 3 * sin((q - moon.x) * 0.034)
        }
        func dark(_ ax: Double, _ ay: Double, _ bx: Double, _ by: Double, _ r0: Double, _ r1: Double,
                  _ a: Double = 0.97) {
            far.line(V2(ax, ay), V2(bx, by), V3(0.0042, 0.0042, 0.0056), a, r0 * z, r1 * z)
        }
        for i in 0..<4 {
            let dx: Double = x - Double(i) * 14 * z, y = high(dx), f: Double = sin(t * 9 + Double(i) * 1.7) * 2.6 * z
            dark(dx - 4 * z, y, dx + 3 * z, y - 0.6 * z, 1.9, 1.6)
            dark(dx + 3 * z, y - 1 * z, dx + 6 * z, y - 4.6 * z, 1.1, 0.9)
            dark(dx + 6 * z, y - 5 * z, dx + 8.2 * z, y - 4.4 * z, 1.1, 0.7)
            dark(dx + 5.6 * z, y - 5.6 * z, dx + 4 * z, y - 10 * z, 0.5, 0.3)
            dark(dx + 5 * z, y - 7.6 * z, dx + 7 * z, y - 10 * z, 0.4, 0.25)
            dark(dx + 3 * z, y + 1 * z, dx + 5 * z + f, y + 6 * z, 0.7, 0.4)
            dark(dx - 3.6 * z, y + 1 * z, dx - 5 * z - f, y + 6 * z, 0.7, 0.4)
        }
        let bx: Double = x - 66 * z, by: Double = high(bx) + 1, rope: Double = x - 46 * z
        dark(rope, high(rope) - 1, bx + 8 * z, by - 1, 0.35, 0.35, 0.8)
        dark(bx - 7 * z, by + 1, bx + 6 * z, by + 1, 3.0, 2.4)
        dark(bx - 8 * z, by - 1, bx - 9 * z, by - 8 * z, 1.6, 1.0)
        dark(bx - 8 * z, by + 6 * z, bx + 10 * z, by + 6 * z, 0.55, 0.5)
        dark(bx - 1 * z, by - 3 * z, bx - 0.5 * z, by - 7 * z, 2.6, 1.8)
        dark(bx - 0.5 * z, by - 9.5 * z, bx - 2 * z, by - 12.5 * z, 1.5, 0.6)
        dark(bx - 5 * z, by - 4 * z, bx - 5 * z, by - 6 * z, 3.2, 2.6)
        let burst: Double = s.tapped.map { exp(-$0 * 1.4) } ?? 0
        for j in 0..<40 {
            let i = Double(j), q = K.wrap(K.hash(i * 1.9) + t * 0.42, 1), sx: Double = bx - 10 * z - q * 92 * z
            let k: Double = pow(1 - q, 1.6) * (0.4 + 0.6 * abs(sin(t * 7 + i * 4.1)))
            let y: Double = high(sx) + (K.hash(i * 3.3) - 0.5) * 14 * q + 9 * q * q
            lamp(sx, y, 0.8, j % 3 != 0 ? V3(1, 0.78, 0.40) : V3(0.9, 0.95, 1), (24 + 90 * burst) * k * g)
        }
        let middle: Double = x - 34 * z
        spot = V3(middle, high(middle), 62)
    }
}

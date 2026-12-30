import Foundation

/// 窗外这一刻画什么。灯一盏一盏放进 lamps，黑影和光线一笔一笔放进 far、near，雪片放进 flakes；
/// 天、地、水、云在着色器里，要的几个数在 cloth 里。哪一盏在哪只看现在几点、走了多远，自己不存东西
/// （玻璃上的水和雾在 WetGlass 里，闪电什么时候打在 Storm 里）。照小样写（prototype/close/scenes.js）。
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
        /// 司机位、车尾：glow 天边多亮，tunnel 是洞从多远到多远，lines 是两条线路和两边的矮墙离眼睛多远。
        case rails(glow: Double, snow: Double, water: Double, isLead: Bool, hill: Double, tunnel: V2, lines: V4)
        /// 驾驶舱：一排一排的云头迎面过来。
        case ahead(open: Double, aurora: Double, moon: V3, storm: V4)
        /// 贴着舷窗往下看。
        case below(distance: Double, much: Double, storm: V4)
        /// 荧光海。lighthouse：灯塔的灯在哪、转到哪了（弧度，0 是正对着这边）。
        case sea(wash: Double, cloud: Double, moon: V3, lighthouse: V3)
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

    /// 荧光海：手指碰过、划过的一小片水，亮一下，慢慢散开、灭掉。
    struct Glimmer: Equatable, Sendable {
        /// 多少秒以后看不见了；一次最多留几片。
        static let life = 3.2
        static let limit = 48

        var at: V2
        /// 划过去多宽，搅得多厉害。
        var wide: Double
        var force: Double
        /// 旁边溅起来的几粒亮点怎么摆。
        var seed: Double
        /// 亮了几秒了。
        var time = 0.0

        /// by 是手指挪了多少。碰在天上、对岸的不算。
        init?(at p: V2, by: V2) {
            guard p.y >= 444 else { return nil }
            at = p
            wide = abs(by.x) * 0.6
            force = 0.55 + 0.45 * K.clamp(K.hypot(by.x, by.y) / 16)
            seed = K.hash(p.x * 0.37 + p.y * 0.11)
        }
    }

    /// 要画的这一刻：小样里叫 v。
    struct View: Sendable {
        var place = Backdrop.rooftop
        /// 高铁、飞机上坐在哪个位子。
        var seat = Seat.window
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
        /// 其中有多少是抽完以后眼睛自己移过去的：窗框、台子跟着走。
        var lean = V2.zero
        /// 推近：绕着哪一点、几倍。
        var zoom = V3(0, 430, 1)
        /// 窗外有多亮。
        var dim = 1.0
        /// 烟头：在哪、多亮、光照多远；火：在哪、多亮、什么颜色。
        var ember = V4(0, 0, 0, 34)
        var fire = 0.0
        var fireColor = V3(1, 1, 1)
        var firePoint = V2.zero
        /// 亮了几扇你的窗；新亮的那扇（不在那座城里的时候，是远处那盏灯）亮起来几成；别的时候它是不是已经亮着。
        var lit = 0
        var fresh = 0.0
        var shown = 1.0
        var festive: Set<Int> = []
        /// 跟着你吸气亮的那扇窗（「不对劲」）：第几扇、多亮。
        var borrowed: (index: Int, glow: Double)?
        var happening: Happening?
        /// 正打着的那一道闪电。
        var strike: Storm.Strike?
        /// 手指搅亮的海水。
        var glimmers: [Glimmer] = []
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
    /// 烟花照亮了天。
    private(set) var flash = 0.0
    /// 闪电：上头在哪、下头的 x、跟前的云这一刻多亮；玻璃上的雾跟着亮几成。
    private(set) var bolt = V4.zero
    private(set) var gleam = 0.0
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

    /// 把这一刻窗外的东西都摆好。
    mutating func look(_ v: View) {
        half = v.width / 2
        lamps.reset()
        far.reset()
        near.reset()
        flakes.reset()
        flash = 0
        bolt = .zero
        gleam = 0
        pass = .zero
        spot = nil
        tunnel = 0
        sky = Self.sky(v)
        light = Self.light(v.place, dawn: sky.dawn)
        isWetGlass = sky.isWet && (v.place == .rain || v.place == .rooftop)
        if isWetGlass, let strike = v.strike {
            storm(strike, v)
        }
        if let s = v.happening {
            happen(s, v)
        }
        switch v.place {
        case .rooftop, .rain: lookAtTown(v)
        case .train:
            switch v.seat {
            case .front, .back: lookAlongRails(v)
            case .window, .below: lookFromTrain(v)
            }
        case .plane:
            switch v.seat {
            case .front: lookAhead(v)
            case .below: lookBelow(v)
            case .window, .back: lookFromPlane(v)
            }
        case .sea: lookAtSea(v)
        case .dark: cloth = .dark
        }
        lightAfar(v)
        if isWetGlass {
            rain(v, count: 90, slant: -0.10)
        }
        if sky.snow > 0, v.place == .rooftop || v.place == .sea {
            snow(v, count: sky.snow > 0.7 ? 420 : 150, slant: -0.25)
        }
        if v.isChristmas, v.place == .train, v.seat == .window, tunnel < 0.5 {
            snow(v, count: 170, slant: 0, side: 620)
        }
        if sky.snow > 0, v.place == .rooftop {
            garland(v)
        }
        if v.place == .train {
            light.ceiling = K.mul(V3(0.0105, 0.0100, 0.0092), (1 + 4.5 * tunnel) * (1 - v.blackout))
            // 最前头、最后头的大玻璃是斜的，映不出多少车厢里的灯
            light.reflection = v.seat == .window ? 1 + 2.2 * tunnel : 0.30 + 0.5 * tunnel
        } else if v.place == .plane, v.seat != .window {
            light.reflection = 0.25
        }
        light.rim += K.mul(pass, 0.5)
        light.env += K.mul(pass, 0.7)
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

    // MARK: - 高铁的司机位、车尾

    /// 线路正对着眼睛，汇到画面上的这一点；眼睛离钢轨三米高。
    private static let railsEnd = V2(-66, 436)
    private static let railsEye = 3.1

    /// 离眼睛左右 x 米、离钢轨 h 米高、z 米远的东西落在画面哪。
    private static func onRails(_ x: Double, _ h: Double, _ z: Double) -> V2 {
        V2(railsEnd.x + x * K.focal / z, railsEnd.y + (railsEye - h) * K.focal / z)
    }

    /// 车头、车尾看出去的这一刻：两条线路摆在哪，隧道和桥现在从多远到多远。
    private struct Rails {
        let isLead: Bool
        /// 1 是往前开，-1 是坐在车尾往回看（左右也跟着反过来）。
        let way: Double
        /// 自己这条、旁边那条线路，左边、右边的矮墙，离眼睛左右多少米。
        let own: Double
        let other: Double
        let left: Double
        let right: Double
        /// 隧道、桥从多远到多远；没有的时候是两个 0。
        var tunnel = V2.zero
        var bridge = V2.zero
        /// 在洞里几成；前头那座山、底下的水出来几成。
        var inside = 0.0
        var hill = 0.0
        var water = 0.0

        init(_ v: View) {
            isLead = v.seat == .front
            way = isLead ? 1 : -1
            own = isLead ? -0.9 : 0.35
            other = own + 5 * way
            left = isLead ? own - 3.8 : other - 3.7
            right = isLead ? other + 3.7 : own + 3.8
            guard let s = v.happening else { return }
            let t = s.time, long = s.duration, first = s.kind.delay(from: v.seat)
            if s.kind == .tunnel {
                let last: Double = isLead ? long - 0.5 : long - 2.8
                tunnel = span(first, last, at: t, v.speed)
                inside = K.ss(first - 0.05, first + 0.10, t) * K.ss(last + 0.05, last - 0.10, t)
                hill = K.ss(0, 1.2, t) * K.ss(long, long - 0.8, t)
            } else if s.kind == .bridge {
                let last: Double = isLead ? long - 0.4 : long - 2.6
                bridge = span(first, last, at: t, v.speed)
                water = K.ss(0, 1.6, t) * K.ss(long, long - 1.6, t)
            }
        }

        /// 从第 a 秒到第 b 秒经过的那一段，这会儿在多远。
        private func span(_ a: Double, _ b: Double, at t: Double, _ speed: Double) -> V2 {
            isLead ? V2(speed * (a - t), speed * (b - t)) : V2(speed * (t - b), speed * (t - a))
        }

        /// 两条线路的正中。
        var middle: Double {
            (own + other) / 2
        }

        var isInside: Bool {
            tunnel.x < 0 && tunnel.y > 0
        }

        func isInTunnel(_ z: Double) -> Bool {
            z > tunnel.x && z < tunnel.y
        }

        func isOnBridge(_ z: Double) -> Bool {
            z > bridge.x && z < bridge.y
        }

        /// 外头那一处看不看得见：在洞里只看得见洞口那一圈，前面的山挡着后面的。
        func sees(_ p: V2, _ z: Double) -> Bool {
            guard tunnel.y > 0, z >= tunnel.x else { return true }
            let mouth: Double = isInside ? tunnel.y : tunnel.x
            let c = Outside.onRails(middle, 2.1, mouth), hole: Double = 6.9 * K.focal / tunnel.y
            let isThrough = z > tunnel.y && K.hypot(p.x - c.x, p.y - c.y) < hole
            if isInside || isThrough {
                return isThrough
            }
            let above: Double = (Outside.railsEnd.y - p.y) * mouth / K.focal + Outside.railsEye
            return above > 34 * hill
        }
    }

    /// 线路边上按里程摆的东西，从远到近：每一样收到编号的骰子、多远、里程、第几个。
    /// jitter 是在自己那一格里挪开多少（0 是一格一个，摆得整整齐齐）。
    private static func beside(_ distance: Double, _ way: Double, _ id: Double, step: Double, _ z0: Double, _ z1: Double,
                               jitter: Double = 0,
                               _ each: (_ n: Double, _ z: Double, _ mile: Double, _ k: Int) -> Void) {
        let near: Double = way > 0 ? distance + z0 : distance - z1, far: Double = way > 0 ? distance + z1 : distance - z0
        let first = Int((near / step).rounded(.down)) - 1, last = Int((far / step).rounded(.up))
        guard last >= first else { return }
        for i in 0...(last - first) {
            let k = way > 0 ? last - i : first + i
            let n: Double = Double(k) * 1.37 + id * 91.7
            let mile: Double = (Double(k) + jitter * K.hash(n + 5.1)) * step
            let z: Double = way * (mile - distance)
            if z >= z0, z <= z1 {
                each(n, z, mile, k)
            }
        }
    }

    /// 线路边上的一盏灯：山和洞壁挡着的不画。
    private mutating func railLamp(_ r: Rails, _ x: Double, _ h: Double, _ z: Double, _ size: Double, _ c: V3,
                                   _ f: Double, drag: Double = 0) {
        let p = Self.onRails(x, h, z)
        if r.sees(p, z) {
            lamp(p.x, p.y, size, c, f, drag: drag)
        }
    }

    /// 线路边上的一根钢（立柱、横梁、门架）：两头各在左右多少米、多高。近处让车灯照亮一点。
    private mutating func beam(_ r: Rails, _ a: V2, _ b: V2, _ z0: Double, _ z1: Double, _ thick: Double,
                               _ soft: Double = 0) {
        let p = Self.onRails(a.x, a.y, z0), q = Self.onRails(b.x, b.y, z1)
        guard r.sees(p, z0), r.sees(q, z1) else { return }
        let z: Double = (z0 + z1) / 2
        let lit: Double = r.isLead ? 0.060 * exp(-z / 62) * K.ss(8, 26, z) : 0
        let steel = V3(0.0018 + lit, 0.0020 + lit * 0.94, 0.0027 + lit * 0.80)
        far.line(p, q, steel, 0.97, max(0.3, thick * K.focal / z0), max(0.3, thick * K.focal / z1), soft)
    }

    /// 头顶上的一段电线。
    private mutating func wire(_ x: Double, _ h0: Double, _ z0: Double, _ h1: Double, _ z1: Double, _ thick: Double) {
        far.line(Self.onRails(x, h0, z0), Self.onRails(x, h1, z1), V3(0.0022, 0.0024, 0.0032), 0.75,
                 max(0.32, thick * K.focal / z0), 0.28)
    }

    /// 坐在最前头（或者最后头）：铁轨、矮墙、立柱迎面过来，桥底下的村子，前面（或者背后）那座城。
    private mutating func lookAlongRails(_ v: View) {
        let r = Rails(v), p = v.progress
        tunnel = r.inside
        let city: Double = r.isLead ? K.ss(0.72, 0.99, p) : 1 - K.ss(0.02, 0.34, p)
        let much: Double = 0.45 + 0.55 * K.ss(0, 0.8, p), glow: Double = max(0.12 + 0.5 * K.ss(0.15, 1, p), city)
        cloth = .rails(glow: glow, snow: v.isChristmas ? 1 : 0, water: r.water, isLead: r.isLead, hill: r.hill,
                       tunnel: r.tunnel, lines: V4(r.own, r.other, r.left, r.right))
        passVillages(r, v, much: much)
        if r.water < 0.5 {
            passRoad(r, v, much: much)
        }
        if city > 0.01 {
            raiseCity(r, v, city)
        }
        passSignals(r, v)
        passMasts(r, v)
        if let s = v.happening, s.kind == .passingTrain {
            meetTrain(r, s, v)
        }
        if v.isChristmas, !r.isInside {
            // 雪迎着车灯扑过来
            let d = v.distance, long: Double = v.speed / 45
            for i in 0..<240 {
                let j = Double(i)
                let z: Double = K.wrap(K.hash(j * 1.7) * 60 - d * r.way, 60) + 3
                let x: Double = (K.hash(j * 3.1) - 0.5) * 26, h: Double = -1 + 12 * K.hash(j * 5.3)
                let k: Double = r.isLead ? 2 * exp(-z / 26) + 0.2 : 0.22
                far.line(Self.onRails(x, h, z), Self.onRails(x, h, z + long), K.mul(V3(0.075, 0.078, 0.088), k), 0.1,
                         0.5 + 9 / z, 0.4 + 4 / z, 0.4)
            }
        }
    }

    /// 桥底下的村子。
    private mutating func passVillages(_ r: Rails, _ v: View, much: Double) {
        let sp = v.speed, g = v.dim, f = K.focal
        Self.beside(v.distance, r.way, 11, step: 8, 70, 2900, jitter: 1) { n, z, mile, _ in
            let side: Double = K.hash(n + 2.2) < 0.5 ? -1 : 1, q = K.hash(n + 3.3), e = K.hash(n + 4.4)
            let c: Double = K.ss(0.40, 0.78, Self.wave(mile / 420 + side * 9, 3)) * much + 0.12 * much
            if K.hash(n + 2.3) > c * (1 - 0.8 * r.water) {
                return
            }
            let x: Double = side * (18 + 980 * q * q), a = K.hash(n + 3.7)
            let color = a < 0.80 ? Self.warm[min(3, Int(a * 4.9))] : a < 0.95 ? Self.white : Self.red
            let bright: Double = (24 + 40 * e * e + 5200 / z) * g
            let drag: Double = sp * abs(x) * f / (z * z) / 90
            railLamp(r, x, -8 + 5 * K.hash(n + 8.1), z, 1 + 50 / z, color, bright, drag: drag)
        }
    }

    /// 一条顺着铁路的公路：路灯一盏一盏排到天边，车一红一白。
    private mutating func passRoad(_ r: Rails, _ v: View, much: Double) {
        let sp = v.speed, g = v.dim, f = K.focal, road: Double = r.way * -34
        Self.beside(v.distance, r.way, 12, step: 40, 60, 1700) { _, z, mile, _ in
            let u = Self.wave(mile / 900, 7), from: Double = 0.52 - 0.18 * much
            if u < from {
                return
            }
            let color = Self.wave(mile / 2600, 2) < 0.5 ? V3(1, 0.46, 0.12) : V3(0.98, 0.88, 0.70)
            let bright: Double = (40 + 7000 / z) * K.ss(from, 0.66, u) * g
            railLamp(r, road, -4, z, 1.1 + 40 / z, color, bright, drag: sp * 34 * f / (z * z) / 90)
        }
        for to in [1.0, -1.0] {
            let moved: Double = r.way * to * 27 * v.time, isRed = (to > 0) == r.isLead
            let color = isRed ? Self.red : V3(1, 0.90, 0.74), lane: Double = road + to * 3 * r.way
            Self.beside(v.distance - moved, r.way, 13 + to, step: 70, 60, 1500, jitter: 0.8) { n, z, mile, _ in
                if Self.wave((mile + moved) / 900, 7) < 0.56 - 0.18 * much || K.hash(n + 2.3) > 0.6 {
                    return
                }
                let bright: Double = ((isRed ? 22 : 44) + 3000 / z) * g
                railLamp(r, lane - 0.8, -11, z, 1 + 20 / z, color, bright, drag: 0.8)
                railLamp(r, lane + 0.8, -11, z, 1 + 20 / z, color, bright, drag: 0.8)
            }
        }
    }

    /// 前面（或者背后）那座城，一栋一栋。
    private mutating func raiseCity(_ r: Rails, _ v: View, _ city: Double) {
        let g: Double = v.dim * K.ss(0, 0.35, city), away: Double = K.mix(5600, 1500, city)
        for i in 0..<380 {
            let j = Double(i), q = Double(i / 7)
            let z: Double = away * (0.75 + 0.6 * K.hash(q * 1.7)), x: Double = (K.hash(q * 3.3 + 1) - 0.5) * 2300
            let near = Self.bump(x, 0, 520), top: Double = 14 + (40 + 190 * near) * pow(K.hash(q * 3.1 + 4), 1.6)
            let a = K.hash(j * 3.7), b = K.hash(j * 4.9), e = K.hash(j * 6.1)
            let color = a < 0.7 ? Self.warm[min(3, Int(b * 4))] : b < 0.8 ? Self.white : Self.blue
            railLamp(r, x + (K.hash(j * 7.7) - 0.5) * 46, -8 + top * K.hash(j * 2.9), z, 1.05, color,
                     (24 + 46 * e * e) * g)
        }
    }

    /// 信号灯；隧道里洞壁上的灯。
    private mutating func passSignals(_ r: Rails, _ v: View) {
        let sp = v.speed, f = K.focal, g = v.dim, on: Double = v.dim * (1 - v.blackout)
        let post: Double = r.isLead ? r.left + 1 : r.right - 1, light = r.isLead ? Self.green : Self.red
        Self.beside(v.distance, r.way, 15, step: 900, 40, 1500) { _, z, _, _ in
            railLamp(r, post, 3.4, z, 1.3 + 20 / z, light, (90 + 9000 / z) * g)
        }
        let warm = V3(1, 0.80, 0.52)
        Self.beside(v.distance, r.way, 16, step: 25, 7, 520) { _, z, _, _ in
            guard r.isInTunnel(z) else { return }
            let bright: Double = min(60 + 5200 / z, 900) * on, drag: Double = sp * 6.3 * f / (z * z) / 110
            for side in [-6.3, 6.3] {
                let p = Self.onRails(r.middle + side, 3.5, z)
                lamp(p.x, p.y, 1 + 30 / z, warm, bright, drag: drag)
            }
            pass += K.mul(warm, 0.20 * Self.bump(z, 9, 8) * (1 - v.blackout))
        }
    }

    /// 立柱和电线，一根一根过去；钢桥的门架。
    private mutating func passMasts(_ r: Rails, _ v: View) {
        let sp = v.speed, f = K.focal, high = 9.2, a: Double = r.left - 0.7, b: Double = r.right + 0.7
        let mine: Double = r.isLead ? r.left + 0.5 : r.right - 0.5, theirs: Double = r.isLead ? r.right - 0.5 : r.left + 0.5
        Self.beside(v.distance, r.way, 17, step: 25, 11, 560) { _, z, _, k in
            let soft: Double = sp * 5 * f / (z * z) / 130
            if r.isOnBridge(z) {
                beam(r, V2(a, -2), V2(a, high), z, z, 0.26, soft)
                beam(r, V2(b, -2), V2(b, high), z, z, 0.26, soft)
                beam(r, V2(a, high), V2(b, high), z, z, 0.24, soft * 0.4)
                beam(r, V2(a, high - 2.4), V2(r.middle, high), z, z, 0.12, soft * 0.4)
                beam(r, V2(b, high - 2.4), V2(r.middle, high), z, z, 0.12, soft * 0.4)
                return
            }
            // 五十米一根；洞里没有
            guard k % 2 == 0, !r.isInTunnel(z) else { return }
            for (x, to) in [(mine, r.own), (theirs, r.other)] {
                beam(r, V2(x, -0.4), V2(x, 7.7), z, z, 0.13, soft)
                beam(r, V2(x, 7.3), V2(to, 6.75), z, z, 0.045, soft * 0.5)
                beam(r, V2(x, 5.6), V2(to, 6.5), z, z, 0.045, soft * 0.5)
                beam(r, V2(to - 0.3, 5.6), V2(to + 0.3, 5.6), z, z, 0.035, soft * 0.5)
            }
        }
        if r.bridge.y > 9 {
            // 门架上下两道长梁
            let z0 = max(6, r.bridge.x)
            for at in [V2(a, -1), V2(b, -1), V2(a, high), V2(b, high)] {
                beam(r, at, at, z0, r.bridge.y, 0.24, 1.5)
            }
        }
        for x in [r.own, r.other] {
            let end: Double = r.isInside ? r.tunnel.y : 700
            if end > 5 {
                wire(x, 5.35, 4, 5.35, end, 0.006)
            }
            // 上头那一根一跨一跨垂下来
            Self.beside(v.distance, r.way, 18, step: 50, -50, 260) { _, z, _, _ in
                for j in 0..<6 {
                    let u0: Double = Double(j) / 6, u1: Double = Double(j + 1) / 6, z0: Double = z + 50 * u0
                    let h0: Double = 6.75 - 1.76 * u0 * (1 - u0), h1: Double = 6.75 - 1.76 * u1 * (1 - u1)
                    if z0 > 4 {
                        wire(x, h0, z0, h1, z + 50 * u1, 0.005)
                    }
                }
            }
        }
    }

    /// 对面来车：车头先是远远几盏灯，到跟前一整排窗贴着过去；坐在车尾的，看着它的尾灯越来越远。
    private mutating func meetTrain(_ r: Rails, _ s: Happening, _ v: View) {
        let g = v.dim, f = K.focal, long = 200.0, first = s.kind.delay(from: v.seat)
        // 快到站的时候自己开得慢，它不慢：不然这几秒里过不完
        let pace: Double = 2 * max(v.speed, 70)
        let nose: Double = r.isLead ? pace * (first - s.time) : pace * (s.time - first)
        let z0: Double = r.isLead ? nose : nose - long, z1: Double = r.isLead ? nose + long : nose
        guard z1 > 5 else { return }
        let x: Double = r.other - r.way * 1.7, a = max(z0, 5), dark = V3(0.0050, 0.0051, 0.0060)
        /// 车身上的一条：离钢轨多高、多宽，从多远到多远。
        func stripe(_ h: Double, _ wide: Double, _ c: V3, _ cover: Double, _ from: Double, _ to: Double, soft: Double = 0) {
            guard to > from else { return }
            far.line(Self.onRails(x, h, from), Self.onRails(x, h, to), c, cover, wide * f / from, wide * f / to, soft)
        }
        if a < 400 {
            stripe(1.9, 2.0, dark, 0.97 * K.ss(420, 300, a), a, z1)
            stripe(1.0, 0.10, V3(0.05, 0.012, 0.010), 0.5, a, z1)
        }
        // 一整排亮着的窗，两节车之间隔一道
        stripe(2.25, 0.40, K.mul(V3(1.05, 0.88, 0.62), 0.55 * g), 0.6, max(z0 + 5, a), z1 - 5, soft: 1.2)
        for j in 1..<8 {
            let z: Double = z0 + Double(j) * 25
            if z > a, z < 260 {
                far.line(Self.onRails(x, 1.6, z), Self.onRails(x, 2.9, z), dark, 0.97, 0.16 * f / z, 0.16 * f / z,
                         1 + 260 / z)
            }
        }
        if z0 > 5 {
            faceOfTrain(r, z0, g)
        }
        if z0 < 9, z1 > 9 {
            pass += K.mul(V3(1, 0.86, 0.64), 0.55 * (0.72 + 0.28 * sin(s.time * 41)))
        } else if r.isLead, z0 > 9 {
            pass += K.mul(V3(1, 0.95, 0.84), 0.5 * exp(-z0 / 60))
        }
    }

    /// 那趟车冲着这边的那一头和上面的灯：迎面来的是车头（白的），背后走远的是车尾（红的）。
    private mutating func faceOfTrain(_ r: Rails, _ z: Double, _ g: Double) {
        let f = K.focal, wide: Double = 1.45 * f / z, white = V3(1, 0.95, 0.84)
        if z < 400 {
            let paint = r.isLead ? V3(0.0105, 0.0108, 0.0122) : V3(0.0046, 0.0047, 0.0056)
            far.line(Self.onRails(r.other, 1.3, z), Self.onRails(r.other, 2.5, z), paint, 0.97, wide, wide * 0.9, 0.5)
        }
        func eye(_ across: Double, _ h: Double, _ c: V3, _ k: Double, _ size: Double) {
            let p = Self.onRails(r.other + across, h, z), q = V2(p.x + 0.1, p.y)
            let core: Double = size * f / z + 0.9, halo: Double = 7 + size * 4.5 * f / z
            far.line(p, q, K.mul(c, k * g), 0, core, core, 0.5)
            far.line(p, q, K.mul(c, 0.22 * k * g), 0, halo * 0.3, halo * 0.3, halo)
        }
        eye(-0.95, 1.05, r.isLead ? white : Self.red, r.isLead ? 3.4 : 1.5, 0.11)
        eye(0.95, 1.05, r.isLead ? white : Self.red, r.isLead ? 3.4 : 1.5, 0.11)
        if r.isLead {
            eye(0, 3.05, white, 2.4, 0.09)
        }
    }

    // MARK: - 飞机

    /// 天上的雷暴云和极光这一刻：云在哪、出来几成、里头闪得多亮；极光几成。三个位子都用得上。
    private struct Weather {
        var x = 0.0
        var on = 0.0
        var spark = 0.0
        var aurora = 0.0
    }

    private static func weather(_ v: View) -> Weather {
        var w = Weather()
        guard let s = v.happening else { return w }
        if s.kind == .storm {
            w.on = inAndOut(s, 2.5)
            w.x = -58 + 44 * K.hash(s.seed) - 24 * s.time / s.duration
            let beat: Double = s.time * 1.15 + s.seed
            let q = beat.rounded(.down), u = K.wrap(beat, 1)
            if K.hash(q * 3.3) < 0.75 {
                let three: Double = bump(u, 0.2, 0.035) + 0.7 * bump(u, 0.31, 0.035) + 0.5 * bump(u, 0.38, 0.035)
                w.spark = three * (0.4 + 0.6 * K.hash(q * 1.7))
            }
            if let tap = s.tapped {
                w.spark = max(w.spark, 1.5 * exp(-tap * 5) * (0.6 + 0.4 * sin(tap * 60)))
            }
        } else if s.kind == .aurora {
            let more: Double = s.tapped.map { 1 + 1.3 * exp(-$0 * 1.5) } ?? 1
            w.aurora = inAndOut(s, 5) * more
        }
        return w
    }

    /// 雷暴云、极光是着色器里画的：点得中的地方在这儿记；点中了雷暴云，劈一道闪电下来。
    private mutating func watch(_ w: Weather, _ v: View) {
        if w.on > 0.3 {
            spot = V3(w.x, 445, 70)
        } else if w.aurora > 0.3 {
            spot = V3(0, 300, 150)
        }
        if w.on > 0, let s = v.happening, let tap = s.tapped, tap < 1.2 {
            let foot = V2(w.x - 14 + 20 * K.hash(s.seed + 4), 474)
            strike(s.seed * 2.3 + 1, V2(w.x + 4, 414), foot, Storm.glow(tap), v.dim, wide: 0.62) { _ in true }
        }
    }

    private mutating func lookFromPlane(_ v: View) {
        let t = v.time, g = v.dim, half = self.half
        let open: Double = K.ss(0.70, 0.95, v.progress), w = Self.weather(v)
        watch(w, v)
        cloth = .plane(open: open, aurora: w.aurora, moon: V3(62, 215, 9), storm: V4(w.x, 452, w.spark, w.on))
        if open > 0.02 {
            lookDown(v, open: open)
        }
        // 机翼：贴着右下角伸出去的一片，翼尖翘着；红灯一直亮，白灯一下一下双闪
        let blink = Self.wingLight(t)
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

    /// 驾驶舱：云头一排一排迎面过来；快到的时候云散了，底下是城，前面是跑道。
    private mutating func lookAhead(_ v: View) {
        let g = v.dim, p = v.progress, f = K.focal, w = Self.weather(v), open: Double = K.ss(0.80, 0.92, p)
        watch(w, v)
        cloth = .ahead(open: open, aurora: w.aurora, moon: V3(-126, 190, 9), storm: V4(w.x, 452, w.spark, w.on))
        guard open > 0.01 else { return }
        let near: Double = K.ss(0.86, 1, p)
        /// 离地多高；跑道的头在多远。
        let high: Double = K.mix(1900, 430, near), runway: Double = K.mix(16000, 2300, pow(near, 0.7))
        func here(_ x: Double, _ z: Double) -> V2 {
            V2(-66 + x * f / z, 452 + high * f / z)
        }
        // 底下的城：一条街一条街迎面过来
        for i in 0..<760 {
            let j = Double(i), isFar = i % 2 == 0, deep: Double = isFar ? 15000 : 4200, wide: Double = isFar ? 9000 : 1900
            let z: Double = K.wrap(K.hash(j * 1.7 + 0.3) * deep - v.distance * 0.45, deep) + 900
            let x0: Double = (K.hash(j * 3.1) - 0.5) * wide
            let x: Double = K.hash(j * 5.7) < 0.5 ? (x0 / 310).rounded() * 310 : x0
            // 跑道那一带空着
            if abs(x) < 230, z > runway - 1100, z < runway + 3600 { continue }
            let at = here(x, z)
            guard at.y < 700 else { continue }
            let a = K.hash(j * 2.9), b = K.hash(j * 4.3)
            let color = a < 0.76 ? Self.warm[min(3, Int(b * 4))] : b < 0.7 ? Self.white : Self.blue
            let thick: Double = 0.35 + 0.65 * K.ss(0.35, 0.65, Self.wave((x + 9000) / 1500, 4))
            let bright: Double = (18 + 50000 / z) * open * g * (0.35 + 0.65 * K.hash(j * 9.1))
            lamp(at.x, at.y, 0.9 + 500 / z, color, bright * thick * K.ss(deep + 900, deep * 0.6, z))
        }
        // 天边那一带
        for i in 0..<150 {
            let j = Double(i), z: Double = 14000 + 40000 * pow(K.hash(j * 2.3), 1.6)
            let at = here((K.hash(j * 4.7) - 0.5) * z * 0.5, z)
            let color = K.hash(j * 2.9) < 0.8 ? Self.warm[min(3, Int(K.hash(j * 4.3) * 4))] : Self.white
            let thick: Double = 0.3 + 0.7 * K.ss(0.35, 0.65, Self.wave(at.x / 40 + 9, 4))
            lamp(at.x, at.y, 0.7, color, (7 + 9 * K.hash(j * 9.1)) * open * g * thick)
        }
        lightRunway(K.ss(0.86, 0.92, p) * g, from: runway, time: v.time, here)
    }

    /// 跑道：两排白边灯（最后一截是黄的），绿的是入口，进近灯一颗接一颗往前跑，左边四盏看高低的灯两白两红。
    private mutating func lightRunway(_ on: Double, from z0: Double, time: Double, _ here: (Double, Double) -> V2) {
        guard on > 0.01 else { return }
        func bright(_ z: Double) -> Double {
            min(56 * pow(2600 / z, 1.7), 70) * on
        }
        for i in 0...50 {
            let z: Double = z0 + Double(i) * 60, color = i > 40 ? V3(1, 0.62, 0.22) : V3(1, 0.93, 0.78)
            for side in [-30.0, 30.0] {
                let at = here(side, z)
                lamp(at.x, at.y, 0.8, color, bright(z))
            }
        }
        for i in 0...8 {
            let at = here(-30 + Double(i) * 7.5, z0)
            lamp(at.x, at.y, 0.8, Self.green, bright(z0) * 1.2)
        }
        let run = K.wrap(time * 2, 1)
        for i in 1...30 {
            let z: Double = z0 - Double(i) * 30
            if z < 500 { break }
            // 五排里有一排宽的
            let half = i % 5 == 0 ? 5 : 1, gap: Double = i % 5 == 0 ? 5.1 : 3.4
            for j in -half...half {
                let at = here(Double(j) * gap, z)
                lamp(at.x, at.y, 0.8, V3(1, 0.95, 0.84), bright(z) * 0.8)
            }
            let past: Double = run - (1 - Double(i) / 30)
            if past > 0, past < 0.12 {
                let at = here(0, z)
                lamp(at.x, at.y, 1.6, V3(0.95, 0.97, 1), 620 * on)
            }
        }
        for j in 0..<4 {
            let at = here(-52 - Double(j) * 9, z0 + 300)
            lamp(at.x, at.y, 1, j < 2 ? V3(1, 0.96, 0.90) : Self.red, bright(z0) * 1.6)
        }
    }

    /// 贴着舷窗往下看：一座一座的城从脚底下过去，路上的车，云里的闪电。地面（街、河、云）是着色器里画的。
    private mutating func lookBelow(_ v: View) {
        let t = v.time, g = v.dim, w = Self.weather(v), d: Double = v.distance / 11.1
        let much: Double = K.mix(0.12, 1, K.ss(0.05, 0.95, v.progress))
        var cloud = V2(0, 130)
        if let s = v.happening, s.kind == .storm {
            cloud = V2(-96 + 60 * K.hash(s.seed), 130 + s.time * 26)
            if w.on > 0.3 {
                spot = V3(cloud.x, cloud.y, 110)
            }
            if let tap = s.tapped, tap < 1.2 {
                let from = V2(cloud.x - 40, cloud.y - 60), to = V2(cloud.x + 46, cloud.y + 66)
                strike(s.seed * 2.3 + 1, from, to, Storm.glow(tap), g, wide: 0.8) { _ in true }
            }
        }
        cloth = .below(distance: d, much: much, storm: V4(cloud.x, cloud.y, w.spark, w.on))
        // 四条高速，白灯过来、红灯过去
        for i in 0..<4 {
            let r = Double(i)
            func road(_ y: Double) -> Double {
                let wide: Double = 60 * sin((y + r * 700) / 410), fine: Double = 22 * sin((y + r * 91) / 97)
                return (r - 1.5) * 128 + wide + fine
            }
            for to in [1.0, -1.0] {
                for k in 0..<46 {
                    let j = Double(k)
                    if K.hash(j * 1.3 + r * 7 + to) > 0.30 + 0.55 * much { continue }
                    let start: Double = K.hash(j * 3.7 + r * 11 + to) * 960
                    let y: Double = K.wrap(start + to * 2.6 * t + d, 960) - 58
                    lamp(road(y - d) + to * 1.6, y, 0.7, to > 0 ? Self.red : V3(1, 0.92, 0.78), (to > 0 ? 9 : 17) * g)
                }
            }
        }
        // 零星几处亮的：油站、球场、工地
        for i in 0..<90 {
            let j = Double(i), y: Double = K.wrap(K.hash(j * 2.3) * 1500 + d, 1500) - 60
            if y > 860 || K.hash(j * 8.3) > 0.2 + 0.8 * much { continue }
            let q = K.hash(j * 6.7), e = K.hash(j * 9.9), x: Double = (K.hash(j * 4.1) - 0.5) * (v.width + 60)
            let color = q < 0.6 ? Self.warm[min(3, Int(q * 6))] : q < 0.9 ? Self.white : V3(0.35, 0.9, 0.8)
            lamp(x, y, 1, color, (16 + 60 * e * e * e) * g)
        }
        // 机翼的前沿从右上角探出来
        let blink = Self.wingLight(t), wing = V3(0.0105, 0.0135, 0.0215), edge = K.mul(V3(0.050, 0.062, 0.096), 0.8 + 1.1 * blink)
        ink(half + 96, -60, half - 92, 236, wing, 1, 118, 5, 0.5)
        ink(half - 9, -70, half - 97, 232, edge, 0.7, 2.6, 1.2, 1)
        ink(half + 20, 20, half - 66, 188, V3(0.0040, 0.0050, 0.0085), 0.8, 0.8, 0.5, 0.5)
        lamp(half - 94, 238, 1.3, Self.green, 70 * g)
        lamp(half - 91, 242, 1.8, V3(0.92, 0.96, 1), 620 * blink * g)
        pass = K.mul(V3(0.75, 0.85, 1), blink * 0.10)
    }

    /// 翼尖的白灯这一刻多亮：一下一下双闪。
    private static func wingLight(_ t: Double) -> Double {
        let q = K.wrap(t, 1.25)
        return bump(q, 0.1, 0.028) + bump(q, 0.26, 0.028)
    }

    // MARK: - 挑「在哪抽」的时候往下看多少

    /// 面板挡着画面的底下半截，海、远处的灯、云海都在那儿：眼睛往下看这么多，才露得出来。
    /// 窗边只看一点点，月亮还留在画面里；雨夜一点不动（照用户点过头的效果图）；往下看的本来就满是灯，暗处没有窗外。
    static func glance(_ place: Backdrop, _ seat: Seat) -> Double {
        switch place {
        case .rooftop: 50
        case .sea: 120
        case .train: 140
        case .plane: seat == .below ? 0 : 150
        case .rain, .dark: 0
        }
    }

    // MARK: - 抽完的时候，远处亮起来的那盏灯

    /// 它在哪：天边、云底下、对岸。那座城里不用它，亮的是你的窗（MyWindows）。
    static func home(_ place: Backdrop, _ seat: Seat) -> V2? {
        switch place {
        case .rooftop, .rain: nil
        case .train: seat == .front ? V2(-34, 398) : seat == .back ? V2(-96, 402) : V2(34, 424)
        case .plane: seat == .front ? V2(-42, 490) : seat == .below ? V2(-74, 318) : V2(-46, 494)
        case .sea: V2(30, 427)
        case .dark: V2(22, 372)
        }
    }

    private mutating func lightAfar(_ v: View) {
        // 还在隧道里的看不见它
        let lit: Double = v.fresh * (1 - tunnel)
        guard lit > 0.003, let at = Self.home(v.place, v.seat) else { return }
        // 隔着云的是透上来的一团光；云散开了，就是一扇窗
        var deep = 0.0
        if v.place == .plane, v.seat != .below {
            deep = 1 - (v.seat == .front ? K.ss(0.80, 0.92, v.progress) : K.ss(0.70, 0.95, v.progress))
        }
        let clear: Double = 1 - deep, c = K.mul(V3(1, 0.58, 0.23), lit * (1 + 0.06 * sin(v.time * 1.9)))
        func glow(_ k: Double, _ r: Double, _ soft: Double, _ dx: Double = 0.1, _ dy: Double = 0) {
            guard k > 0.004 else { return }
            far.line(V2(at.x, at.y + dy), V2(at.x + dx, at.y + dy), K.mul(c, k), 0, r, r, soft)
        }
        glow(0.20 * deep, 14, 62, 30, 6)
        glow(0.42 * deep, 5, 24, 8, 3)
        glow(1.1 * deep, 1.5, 8)
        glow(0.15 * clear, 10, 60)
        glow(0.36 * clear, 3, 22)
        if v.place == .sea {
            // 水里拖着一道倒影
            far.line(V2(at.x, at.y + 4), V2(at.x + 1.5 * sin(v.time * 1.3), at.y + 58), K.mul(c, 0.16), 0, 1.6, 3.4, 2.6)
        }
        lamp(at.x, at.y, deep > 0.5 ? 2.0 : -2.7, V3(1, 0.62, 0.27), 680 * lit)
    }

    // MARK: - 海边

    private mutating func lookAtSea(_ v: View) {
        let t = v.time, g = v.dim, moon = V3(-112, 268, 11), tower = V2(-124, 379), grey: Double = sky.cloud * 0.6
        let w: Double = K.wrap(t, 11) / 11
        // 银河、浪、冲上沙滩的水都在着色器里算（bgSea）；灯塔六秒半转一圈
        cloth = .sea(wash: w < 0.42 ? K.ss(0, 0.42, w) : 1 - K.ss(0.42, 1, w), cloud: grey, moon: moon,
                     lighthouse: V3(tower.x, tower.y, 2 * .pi * (t - 2) / 6.5))
        // 灯塔，远处的几点灯
        let lh: Double = K.wrap(t, 6.5) - 2
        let beam: Double = Self.bump(lh, 0, 0.11) + 0.5 * Self.bump(lh, 0.55, 0.10)
        lamp(tower.x, tower.y, 1.2, V3(1, 0.92, 0.74), (30 + 520 * beam) * g)
        let drift: Double = 6 * sin(t * 0.02)
        lamp(46 + drift, 428.5, 1, V3(1, 0.86, 0.60), 44 * g)
        lamp(52 + drift, 427.6, 0.9, Self.red, 20 * g)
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
        for q in v.glimmers {
            glimmer(q, g)
        }
        // 浪碎开的时候，那片蓝光也照在烟、打火机和烟雾上
        var glow = 0.0
        for j in [1.0, 2.0] {
            let on: Double = w + j - 1.62
            guard on > 0 else { continue }
            glow += K.ss(0, 0.30, on) * exp(-on * 0.9) * K.ss(3.05, 2.75, w + j)
        }
        light.rim += K.mul(V3(0.01, 0.15, 0.24), glow * g)
        light.sky += K.mul(V3(0, 0.024, 0.040), glow * g)
    }

    /// 荧光有多亮：搅得越厉害越亮，弱的是深蓝，强的发青（跟着色器 bgSea 里的 lume 一样）。
    private static func lume(_ e: Double) -> V3 {
        let two: Double = e * e, four: Double = two * two
        return V3(0.012 * two + 0.13 * four, 0.028 * e + 0.215 * two + 0.40 * four,
                  0.100 * e + 0.430 * two + 0.36 * four)
    }

    /// 手指搅过的那一片：顺着水面散开，旁边溅起来几粒，一闪一闪地灭掉。
    private mutating func glimmer(_ q: Glimmer, _ g: Double) {
        // 离得近的一米有多大
        let k: Double = (q.at.y - 430) / 2.8, e: Double = q.force * K.ss(0, 0.06, q.time) * exp(-q.time * 1.7)
        let wide: Double = q.wide + k * (0.07 + 0.12 * q.time), r: Double = k * (0.030 + 0.026 * q.time)
        ink(q.at.x - wide, q.at.y, q.at.x + wide, q.at.y, K.mul(Self.lume(e), g), 0, r, r, r)
        for i in 0..<3 {
            let n = Double(i), blink: Double = sin(q.time * (5 + 4 * n) + n * 2)
            let bright: Double = K.hash(q.seed * 33 + n), away: Double = (K.hash(q.seed * 91 + n) - 0.5) * k
            let down: Double = (K.hash(q.seed * 57 + n) - 0.5) * k * 0.24
            lamp(q.at.x + away * (0.7 + 0.3 * q.time), q.at.y + down, 0.6, V3(0.30, 0.86, 1),
                 9 * bright * bright * e.squareRoot() * g * (0.3 + 0.7 * blink * blink))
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

    /// 雪。side 不是 0 的时候是坐在高铁上：雪横着往后掠。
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

    /// 画一道闪电：从 a 到 b，主干、五条岔、岔上再分一点。isOpen 说那一处看不看得见（楼挡着的不画）。
    private mutating func strike(_ seed: Double, _ a: V2, _ b: V2, _ glow: Storm.Glow, _ k: Double, wide: Double,
                                 isOpen: (V2) -> Bool) {
        guard glow.trunk >= 0.02 else { return }
        let color = V3(1.9, 2.0, 2.9), tall: Double = b.y - a.y
        /// 从主干的第几成开始长出来，两头多粗，亮几成。
        func run(_ path: [V2], from: Double, _ w0: Double, _ w1: Double, _ m: Double) {
            let count = Double(path.count - 1), cover: Double = K.clamp(m * k) * 0.8
            for i in 0..<(path.count - 1) {
                let u: Double = Double(i) / count, p = path[i], q = path[i + 1]
                guard from + (1 - from) * u <= glow.reach, isOpen(V2((p.x + q.x) / 2, (p.y + q.y) / 2)) else { continue }
                far.line(p, q, K.mul(color, m * k), cover, K.mix(w0, w1, u) * wide, K.mix(w0, w1, u + 1 / count) * wide)
            }
        }
        let trunk = Storm.crook(seed, a, b, levels: 5, rough: 0.46), last = Double(trunk.count - 1)
        for n in 0..<5 {
            let j = Double(n)
            func dice(_ i: Double) -> Double {
                K.hash(seed * 1.3 + j * 11.7 + i * 3.9)
            }
            let at: Double = ((0.10 + 0.16 * j + 0.10 * dice(1)) * last + 0.5).rounded(.down), u: Double = at / last
            let root = trunk[min(trunk.count - 1, Int(at))], side: Double = dice(2) < 0.5 ? -1 : 1
            let lean: Double = side * (0.45 + 0.55 * dice(3))
            let long: Double = tall * (0.20 + 0.28 * dice(4)) * (1 - 0.55 * u)
            let tip = V2(root.x + sin(lean) * long, root.y + cos(lean) * long)
            let limb = Storm.crook(seed + j * 7 + 40, root, tip, levels: 3, rough: 0.66)
            run(limb, from: u, 0.52, 0.16, glow.limb * 0.55)
            if dice(5) < 0.7 {
                let knee = limb[2 + min(3, Int(dice(6) * 4))], bent: Double = lean + side * (0.25 + 0.5 * dice(7))
                let short: Double = long * (0.34 + 0.3 * dice(8))
                let end = V2(knee.x + sin(bent) * short, knee.y + cos(bent) * short)
                run(Storm.crook(seed + j * 7 + 60, knee, end, levels: 3, rough: 0.66), from: min(u + 0.1, 0.9), 0.32,
                    0.10, glow.limb * 0.36)
            }
        }
        run(trunk, from: 0, 1.05, 0.62, glow.trunk)
    }

    /// 城那边打下来的一道：照亮跟前的云，楼是一片剪影，玻璃上的雾、手里的烟也跟着亮一下。
    private mutating func storm(_ s: Storm.Strike, _ v: View) {
        func dice(_ i: Double) -> Double {
            K.hash(s.seed + i * 6.7)
        }
        let x0: Double = (dice(1) - 0.5) * (v.width - 60) * (s.far == 0 ? 0.55 : 1), y0: Double = K.mix(44, 236, s.far)
        let slide: Double = (dice(2) - 0.5) * 190 * (1 - 0.6 * s.far)
        let x1: Double = K.clamp(x0 + slide, 40 - v.width / 2, v.width / 2 - 40)
        let k: Double = 1 - 0.45 * s.far, glow = Storm.glow(s.age, isOnce: s.isOnce), town = self.town
        if !s.isInside {
            strike(s.seed, V2(x0, y0), V2(x1, 391), glow, k * v.dim / (1 + v.blur * 0.10), wide: 1.25 - 0.6 * s.far) {
                town.seen($0.x, $0.y, 2600)
            }
        }
        bolt = V4(x0, y0, x1, glow.sky * k * v.dim * (s.isInside ? 0.8 : 1))
        gleam = glow.sky * k * (1 - 0.8 * s.far)
        pass = K.mul(V3(0.55, 0.60, 0.95), gleam * 0.55)
    }

    private mutating func happen(_ s: Happening, _ v: View) {
        switch s.kind {
        case .shootingStar: shootingStar(s, v)
        case .nightFlight: nightFlight(s, v)
        case .lantern: lantern(s, v)
        case .fireworks: fireworks(s, v)
        case .birds: birds(s, v)
        case .cat: cat(s, v)
        case .sleigh: sleigh(s, v)
        // 闪电照 View.strike 画；别的在各自那一处里画
        case .lightning, .boat, .passingTrain, .tunnel, .bridge, .storm, .aurora: break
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
        if v.seat == .below {
            flightBelow(s, v)
            return
        }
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

    /// 往下看的时候：低一层有一架飞机从脚底下过去，看得见它的翅膀。
    private mutating func flightBelow(_ s: Happening, _ v: View) {
        let g = v.dim, u: Double = s.time / s.duration, dark = V3(0.0016, 0.0018, 0.0026)
        let x: Double = K.mix(-150, 70, u) + 30 * s.dice(2), y: Double = K.mix(-30, 880, u)
        var b = Self.bump(K.wrap(v.time, 1.3), 0.1, 0.03)
        if let tap = s.tapped, tap < 1.4 {
            b += 1.4 * max(0, sin(tap * 13))
        }
        ink(x, y - 15, x, y + 15, dark, 0.9, 2.0, 1.6)
        for side in [-1.0, 1.0] {
            ink(x, y + 1, x + side * 16, y - 7, dark, 0.9, 1.9, 0.7)
            ink(x, y - 14, x + side * 6, y - 17, dark, 0.9, 1, 0.5)
        }
        lamp(x + 16, y - 7, 1.2, Self.red, 80 * g)
        lamp(x - 16, y - 7, 1.2, Self.green, 60 * g)
        lamp(x, y + 2, 1.4, V3(1, 0.95, 0.88), (26 + 620 * b) * g)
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
        case .sea: moon = V2(-112, 268)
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

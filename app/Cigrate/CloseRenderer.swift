import CoreGraphics
import Foundation
import Metal
import simd

/// 「窗边」的一帧怎么画出来：照 CloseScene 给的数，一遍一遍交给显卡。
/// 次序照小样写（prototype/close/close.js 的 draw、scenes.js 的 draw）：改一边要改另一边。
/// 不碰 UIKit：云端的命令行小工具也编这个文件（tools/shoot）。
@MainActor
final class CloseRenderer {
    /// 最多画这么多个点：再多看不出来，手机先烫了。
    static let most = 1.5e6

    /// 外皮的两张贴图：颜色、料。
    struct Skins {
        let skin: any MTLTexture
        let stuff: any MTLTexture
    }

    /// 打火机的料子，算一遍存着（着色器的 stuff、relief）：颜色和高低一张，斜面、金属、糙一张。
    struct Shell {
        let look: any MTLTexture
        let rough: any MTLTexture
        /// 几样光、最高的地方鼓出来多少厘米（LighterShape.finish、LighterStuff.rise）；一厘米几个点。
        let finish: V4
        let rise: Double
        let fine: Double
    }

    /// 跟屏幕一样大的几张，和一级一级缩小的。
    private struct Sheets {
        let width: Int
        let height: Int
        let back: CloseGPU.Canvas
        /// 窗外缩小、化开以后的那张：照烟雾。
        let blurs: [CloseGPU.Canvas]
        /// 合好的一帧。透明度那一格记着哪儿是打火机（着色器的 mix：那儿泛光收着点），所以不能用没有透明度的格式。
        let mixed: CloseGPU.Canvas
        let object: CloseGPU.Canvas
        let soft: CloseGPU.Canvas
        let lighter: CloseGPU.Canvas
        let wisp: CloseGPU.Canvas
        /// 泛光：缩小、再放回来。
        let down: [CloseGPU.Canvas]
        let up: [CloseGPU.Canvas]
    }

    /// 吐出来的烟：四张浓淡图轮着用，一张是合起来的浓淡，一张是照亮以后的。大小跟着画面的比例走，跟屏幕多细没关系。
    private struct Haze {
        let width: Double
        var steps: [CloseGPU.Canvas]
        let dense: CloseGPU.Canvas
        let lit: CloseGPU.Canvas
    }

    /// 湿玻璃：隔着它看的窗外、化开的几级、水膜（两张轮着）、水珠。不下雨不开。
    private struct Pane {
        let width: Double
        let source: CloseGPU.Canvas
        let blurs: [CloseGPU.Canvas]
        var film: [CloseGPU.Canvas]
        let drops: CloseGPU.Canvas
    }

    let gpu: CloseGPU
    private let town: Town
    private let walls: (any MTLBuffer)?
    private let noise: any MTLTexture
    private(set) var outside: Outside

    private var sheets: Sheets?
    private var haze: Haze?
    private var pane: Pane?
    /// 玻璃上那张图是新的：头一步先走一分钟，水和雾已经在那儿了。
    private var isPaneNew = true
    /// 那座城照现在的天色画好的一幅，和虚三档的。
    private var city: [CloseGPU.Canvas] = []
    private var baked: Outside.Sky?
    private var cigarette: Skins?
    private var lighter: Shell?
    /// 火柴盒外面的纸。
    private var box: Skins?

    // 每一帧重新填的几批
    private var puffs = Sprites(limit: 900)
    private var drops = Sprites(limit: 420)
    private var bits = Sprites(limit: 400)
    private var strands: [SIMD4<Float>] = []
    private var order: [UInt32] = []
    private var wind: [SIMD2<Float>] = []
    /// 气流：三帧轮着用，显卡还在看的那张不去动它。
    private var airs: [any MTLTexture] = []
    private var turn = 0

    init(gpu: CloseGPU, town: Town, noise: [UInt8]) {
        self.gpu = gpu
        self.town = town
        outside = Outside(town: town)
        walls = gpu.buffer(town.triangles)
        self.noise = noise.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { fatalError("没有噪声") }  // 原样显示
            return gpu.image(base, width: Self.grain, height: Self.grain)
        }
    }

    // MARK: - 准备

    private static var making: Task<CloseRenderer?, Never>?

    /// 全 App 就这一个：城、噪声、每一段程序都只准备一遍，在后台做。这台手机画不了的话是 nil。
    static func shared() async -> CloseRenderer? {
        if let making { return await making.value }
        let task = Task { await make() }
        making = task
        return await task.value
    }

    private static func make() async -> CloseRenderer? {
        guard let gpu = CloseGPU() else { return nil }
        async let town = Task.detached(priority: .userInitiated) { Town.shared }.value
        async let noise = Task.detached(priority: .userInitiated) { Self.grains() }.value
        await gpu.warm()
        return await CloseRenderer(gpu: gpu, town: town, noise: noise)
    }

    nonisolated static let grain = 256

    /// 一张能平铺的噪声：红的粗、绿的中、蓝的细，透明那一路是一粒一粒的。
    nonisolated static func grains() -> [UInt8] {
        let n = grain
        var dice = Mulberry(7)
        /// 一层：每一格的角上有一个方向，格子里平滑地过渡。
        func layer(_ per: Int) -> [Double] {
            var way: [V2] = []
            way.reserveCapacity(per * per)
            for _ in 0..<(per * per) {
                let a: Double = dice() * K.tau
                way.append(V2(cos(a), sin(a)))
            }
            func soft(_ t: Double) -> Double {
                t * t * t * (t * (t * 6 - 15) + 10)
            }
            var out = [Double](repeating: 0, count: n * n)
            for y in 0..<n {
                let v: Double = Double(y) / Double(n) * Double(per), j = Int(v), fy: Double = v - Double(j)
                let sy = soft(fy), low = (j % per) * per, high = ((j + 1) % per) * per
                for x in 0..<n {
                    let u: Double = Double(x) / Double(n) * Double(per), i = Int(u), fx: Double = u - Double(i)
                    let sx = soft(fx), here = i % per, next = (i + 1) % per
                    let a: Double = way[low + here].x * fx + way[low + here].y * fy
                    let b: Double = way[low + next].x * (fx - 1) + way[low + next].y * fy
                    let c: Double = way[high + here].x * fx + way[high + here].y * (fy - 1)
                    let d: Double = way[high + next].x * (fx - 1) + way[high + next].y * (fy - 1)
                    out[y * n + x] = K.mix(K.mix(a, b, sx), K.mix(c, d, sx), sy)
                }
            }
            return out
        }
        let layers = [5, 10, 18, 36, 60, 120].map(layer)
        var out = [UInt8](repeating: 0, count: n * n * 4)
        for k in 0..<(n * n) {
            for c in 0..<3 {
                let v: Double = 0.5 + layers[c * 2][k] * 0.72 + layers[c * 2 + 1][k] * 0.36
                out[k * 4 + c] = UInt8(255 * K.clamp(v))
            }
            out[k * 4 + 3] = UInt8(min(255, dice() * 256))
        }
        return out
    }

    /// 把画好的外皮交给显卡。
    func skins(_ pair: CloseArt.Pair) -> Skins {
        func load(_ bytes: [UInt8]) -> any MTLTexture {
            bytes.withUnsafeBytes { raw in
                guard let base = raw.baseAddress else { fatalError("外皮是空的") }  // 原样显示
                return gpu.image(base, width: pair.width, height: pair.height)
            }
        }
        return Skins(skin: load(pair.skin), stuff: load(pair.stuff))
    }

    /// 打火机的料子算一遍：pair 是画上去的那一层（底色、花纹、照片、字），wide 是绕机身一圈多少个点。
    /// 照小样写（close.js 的 bake）。跟下一帧一起交给显卡。
    func shell(_ shape: LighterShape, _ pair: CloseArt.Pair, wide: Int = 1024) -> Shell {
        let drawn = skins(pair), size = SIMD2(Lighter.round.f, Lighter.skin.w.f)
        let high = Int((Double(wide) * Lighter.skin.w / Lighter.round).rounded())
        func stuff(_ way: Float) -> CloseGPU.Canvas {
            let sheet = gpu.canvas(Double(wide), Double(high))
            gpu.screen(StuffShader(uKd: shape.stuff.code.f, uWay: way, uTop: Lighter.skin.y.f, uSz: size,
                                   uC0: K.linear(shape.base).f, uC1: K.linear(shape.second).f,
                                   uC2: K.linear(shape.third).f, noi: noise, skin: drawn.skin, mat: drawn.stuff),
                       to: sheet)
            return sheet
        }
        let color = stuff(0), rest = stuff(1)
        func relief(_ way: Float) -> any MTLTexture {
            let sheet = gpu.sheet(wide, high)
            gpu.screen(ReliefShader(uWay: way, uSz: size, uRes: SIMD2(Float(wide), Float(high)), src: color.texture,
                                    two: rest.texture), to: sheet)
            gpu.shrink(sheet)
            return sheet.texture
        }
        return Shell(look: relief(0), rough: relief(1), finish: shape.finish, rise: shape.stuff.rise,
                     fine: Double(wide) / Lighter.round)
    }

    /// 换上这一套：给了哪样换哪样。手上是打火机还是火柴，看 CloseScene 给的那一帧。
    func wear(cigarette: Skins? = nil, lighter: Shell? = nil, box: Skins? = nil) {
        if let cigarette {
            self.cigarette = cigarette
        }
        if let lighter {
            self.lighter = lighter
        }
        if let box {
            self.box = box
        }
    }

    var isDressed: Bool {
        cigarette != nil && (lighter != nil || box != nil)
    }

    /// 屋里的烟全散了，玻璃也干了：从头来一根、换了地方。
    func air() {
        for canvas in (haze?.steps ?? []) + (pane?.film ?? []) {
            gpu.clear(canvas)
        }
        isPaneNew = true
    }

    /// 屏幕大小变了：重新开画布。
    private func fit(_ width: Int, _ height: Int, _ across: Double) {
        if sheets?.width != width || sheets?.height != height {
            let w = Double(width), h = Double(height), dull = MTLPixelFormat.rg11b10Float
            func chain(_ steps: [Double]) -> [CloseGPU.Canvas] {
                steps.map { gpu.canvas(w / pow(2, $0), h / pow(2, $0), dull) }
            }
            sheets = Sheets(width: width, height: height, back: gpu.canvas(w, h, dull), blurs: chain([1, 2, 3, 2]),
                            mixed: gpu.canvas(w, h), object: gpu.canvas(w, h), soft: gpu.canvas(w, h),
                            lighter: gpu.canvas(w, h), wisp: gpu.canvas(w, h, .r16Float),
                            down: chain([1, 2, 3, 4, 5, 6]), up: chain([1, 2, 3, 4, 5, 6]))
            pane = nil
        }
        if abs((haze?.width ?? 0) - across) > 1 {
            let tall = K.height
            haze = Haze(width: across,
                        steps: (0..<4).map { _ in gpu.canvas(across * 0.7, tall * 0.7, .r16Float) },
                        dense: gpu.canvas(across * 0.6, tall * 0.6, .r16Float),
                        lit: gpu.canvas(across * 0.6, tall * 0.6))
            airs = []
            pane = nil
        }
    }

    // MARK: - 一帧

    /// 画一帧。seconds 是这一帧走了几秒：烟雾、水膜往前推这么多，0 是停着不动的一张。
    /// 前后要有 gpu.begin() 和 gpu.end()；scene.width 先照屏幕的比例设好。
    func draw(_ scene: CloseScene, seconds: Double, to target: any MTLTexture) {
        fit(target.width, target.height, scene.width)
        guard let sheets, let cigarette else { return }
        gpu.width = scene.width
        let frame = scene.frame()
        outside.look(frame.view)
        paintOutside(scene, frame, seconds, sheets)

        let blurs = sheets.blurs
        halve(sheets.back, blurs[0])
        halve(blurs[0], blurs[1])
        halve(blurs[1], blurs[2])
        spread(blurs[2], blurs[3])
        let haze = paintHaze(scene, frame, seconds, blurs[3])

        gpu.clear(sheets.wisp)
        scene.wisp.strips(vertices: &strands, indices: &order)
        gpu.strips(WispShader(), strands, order, to: sheets.wisp, .add)
        if frame.hasLighter {
            gpu.clear(sheets.lighter)
            paintLighter(frame, sheets.lighter)
        }
        paintCigarette(scene, frame, cigarette, sheets)
        combine(frame, sheets, haze)

        bits.reset()
        scene.fillBits(&bits)
        gpu.sprites(SparkShader(), bits.data, to: sheets.mixed, .over)
        glow(sheets)
        gpu.screen(OutShader(uExp: frame.exposure.f, uT: frame.view.time.f, uVig: frame.vignette.f, uBlm: 0.115,
                             uE2: SIMD3(frame.ember.x.f, frame.ember.y.f, frame.blackout.f),
                             src: sheets.mixed.texture, blm: sheets.up[0].texture, noi: noise),
                   to: CloseGPU.Canvas(texture: target))
    }

    /// 缩小一半。
    private func halve(_ from: CloseGPU.Canvas, _ to: CloseGPU.Canvas) {
        gpu.screen(DownShader(uTx: from.texel, src: from.texture), to: to)
    }

    /// 放大一倍，顺便抹开。
    private func spread(_ from: CloseGPU.Canvas, _ to: CloseGPU.Canvas) {
        gpu.screen(UpShader(uTx: from.texel, src: from.texture), to: to)
    }

    /// 泛光：亮的地方往外漫一圈。
    private func glow(_ sheets: Sheets) {
        var from = sheets.mixed
        for to in sheets.down {
            halve(from, to)
            from = to
        }
        for i in stride(from: 4, through: 0, by: -1) {
            let to = sheets.up[i], here = sheets.down[i]
            spread(from, to)
            gpu.screen(UpShader(uTx: here.texel * 0.5, src: here.texture), to: to, .add)
            from = to
        }
    }

    // MARK: - 窗外

    /// 那座城：先照天色画好一幅，再虚三档备着。天色没变就用原来的。
    private func bake(_ sky: Outside.Sky) {
        guard baked != sky, let walls else { return }
        baked = sky
        let keep = gpu.width, w = Double(Town.width), h = K.height, dull = MTLPixelFormat.rg11b10Float
        gpu.width = w
        defer { gpu.width = keep }
        if city.isEmpty {
            city = [gpu.canvas(w * 2, h * 2), gpu.canvas(w, h, dull), gpu.canvas(w, h, dull), gpu.canvas(w, h, dull)]
        }
        let plain = gpu.canvas(w * 2, h * 2, samples: 4)
        gpu.mesh(WallShader(uDawn: sky.dawn.f, uSnow: sky.snow.f, uHz: sky.horizon.f), walls,
                 count: town.triangles.count / 2, to: plain)
        gpu.screen(BaseShader(uDawn: sky.dawn.f, uMoon: sky.moon.f, uCloud: sky.cloud.f, uSun: sky.sun.f,
                              uHz: sky.horizon.f, pic: plain.texture, noi: noise), to: city[0])
        let night: Double = 1 - 0.72 * sky.dawn
        var few = Sprites(limit: town.lights.count)
        for s in town.lights {
            let a = max(s.w, 0.5), b = max(s.h, 0.5), shade: Double = s.isDark ? 1 - sky.dawn : night
            let e: Double = s.bright * (s.w / a) * (s.h / b) * shade
            few.put(Sprites.four(s.x, s.y, a, b), Sprites.four(s.color.x * e, s.color.y * e, s.color.z * e, s.soft))
        }
        gpu.sprites(SmallShader(), few.data, to: city[0], .add)
        var trails = Sprites(limit: town.streaks.count + town.wet.count)
        for s in town.streaks {
            trails.put(s.at.f, Sprites.four(s.color.x * night, s.color.y * night, s.color.z * night, 0))
        }
        if sky.isWet {
            for s in town.wet {
                trails.put(s.at.f, Sprites.four(s.color.x, s.color.y, s.color.z, 1))
            }
        }
        gpu.sprites(StreakShader(pic: plain.texture, noi: noise), trails.data, to: city[0], .add)
        gpu.screen(DiscShader(uR: 4.5, uN: 90, src: city[0].texture), to: city[1])
        gpu.screen(DiscShader(uR: 10, uN: 140, src: city[1].texture), to: city[2])
        gpu.screen(DiscShader(uR: 20, uN: 200, src: city[2].texture), to: city[3])
    }

    /// 最里头那一层：天、地、水、云。
    private func paintCloth(_ v: Outside.View, window: V3, to canvas: CloseGPU.Canvas) {
        let blur = v.blur.f, t = v.time.f, shift = v.shift.f
        switch outside.cloth {
        case .town:
            bake(outside.sky)
            guard city.count == 4 else { return }
            gpu.screen(BgTownShader(uC: blur, uT: t, uG: v.dim.f, uFlash: outside.flash.f, uS: shift, uZ: v.zoom.f,
                                    uMine: window.f, uBolt: outside.bolt.f, b0: city[0].texture, b1: city[1].texture, b2: city[2].texture,
                                    b3: city[3].texture, noi: noise), to: canvas)
        case let .train(dim, glow, snow, water):
            gpu.screen(BgTrainShader(uC: blur, uT: t, uG: dim.f, uD: v.distance.f, uGlow: glow.f, uSnow: snow.f,
                                     uWater: water.f, uS: shift, noi: noise), to: canvas)
        case let .plane(open, aurora, moon, storm):
            gpu.screen(BgPlaneShader(uC: blur, uT: t, uG: v.dim.f, uD: v.distance.f, uK: open.f, uAu: aurora.f,
                                     uS: shift, uMo: moon.f, uSt: storm.f, noi: noise), to: canvas)
        case let .rails(glow, snow, water, isLead, hill, tunnel, lines):
            // 坐在车尾往回看，地面是往远处走的
            let way: Double = isLead ? v.distance : -v.distance, lead: Float = isLead ? 1 : 0
            gpu.screen(BgRailsShader(uC: blur, uT: t, uG: v.dim.f, uD: way.f, uGlow: glow.f, uSnow: snow.f,
                                     uWater: water.f, uLead: lead, uHill: hill.f, uS: shift, uTu: tunnel.f,
                                     uTr: lines.f, noi: noise), to: canvas)
        case let .ahead(open, aurora, moon, storm):
            gpu.screen(BgAheadShader(uC: blur, uT: t, uG: v.dim.f, uD: v.distance.f, uK: open.f, uAu: aurora.f,
                                     uS: shift, uMo: moon.f, uSt: storm.f, noi: noise), to: canvas)
        case let .below(distance, much, storm):
            gpu.screen(BgBelowShader(uC: blur, uT: t, uG: v.dim.f, uD: distance.f, uK: much.f, uS: shift,
                                     uSt: storm.f, noi: noise), to: canvas)
        case let .sea(wash, cloud, moon, lighthouse):
            gpu.screen(BgSeaShader(uC: blur, uT: t, uG: v.dim.f, uWash: wash.f, uCloud: cloud.f, uS: shift,
                                   uMo: moon.f, uLh: lighthouse.f, noi: noise), to: canvas)
        case .dark:
            gpu.screen(BgDarkShader(uT: t, uG: 1, uFI: v.fire.f, uE: v.ember.f, uFc: v.fireColor.f, uS: shift,
                                    uFp: v.firePoint.f, noi: noise), to: canvas)
        }
    }

    /// 窗外的灯、黑影、雪，都盖在那一层上。
    private func paintLamps(_ v: Outside.View, to canvas: CloseGPU.Canvas) {
        var dim = 1.0
        if case .town = outside.cloth {
            dim = v.dim
        }
        let flat = SIMD3<Float>(0, 422, 1), shift = v.shift.f
        gpu.sprites(LampShader(uC: v.blur.f, uG: dim.f, uS: shift, uZ: v.zoom.f), outside.lamps.data, to: canvas, .add)
        gpu.sprites(InkShader(uS: shift, uZ: v.zoom.f, uC: (v.blur * 0.8).f), outside.far.sprites.data, to: canvas,
                    .over)
        gpu.sprites(InkShader(uS: shift, uZ: flat, uC: (0.2 + v.focus * 3.2).f), outside.flakes.sprites.data,
                    to: canvas, .over)
    }

    /// 近处的框是哪一种：车窗、舷窗的边，司机位和车尾的大玻璃，驾驶舱，贴着往下看的舷窗。别处没有框。
    private static func frame(_ place: Backdrop, _ seat: Seat) -> Float? {
        switch place {
        case .train: seat == .window ? 1 : 3
        case .plane: seat == .front ? 4 : seat == .below ? 5 : 2
        case .rooftop, .rain, .sea, .dark: nil
        }
    }

    private func paintOutside(_ scene: CloseScene, _ frame: CloseScene.Frame, _ dt: Double, _ sheets: Sheets) {
        let v = frame.view
        if outside.isWetGlass {
            if pane == nil {
                pane = openPane(sheets, v.width)
                isPaneNew = true
            }
        }
        let isWet = outside.isWetGlass, canvas = isWet ? pane?.source ?? sheets.back : sheets.back
        paintCloth(v, window: frame.window, to: canvas)
        paintLamps(v, to: canvas)
        if isWet {
            if dt > 0 {
                soak(scene, v, dt)
            }
            throughGlass(v, sheets.back)
        }
        if let kind = Self.frame(v.place, v.seat) {
            let inside: Double = (v.place == .plane ? 0.85 : 1) * (1 - 0.9 * v.blackout)
            // 坐在最前头的，底下一排仪表的光：灯灭了、抽完了都暗下去；高铁的速度表照真的速度转
            let dash: Double = v.seat == .front ? (1 - 0.9 * v.blackout) * (1 - 0.8 * v.fresh) : 0
            let speed: Double = v.place == .train ? v.speed / 100 : 0.5
            gpu.screen(FrameShader(uKd: kind, uB: (1.6 + 6.5 * v.focus).f, uIn: inside.f, uFI: v.fire.f, uShut: 30,
                                   uDash: dash.f, uSp: speed.f, uPass: outside.pass.f, uFc: v.fireColor.f,
                                   uFp: v.firePoint.f, uLean: v.lean.f, uE: v.ember.f, noi: noise),
                       to: sheets.back, .over)
        }
        gpu.sprites(InkShader(uS: v.shift.f * 1.6, uZ: SIMD3(0, 422, 1), uC: (2.4 + 5.5 * v.focus).f),
                    outside.near.sprites.data, to: sheets.back, .over)
    }

    // MARK: - 湿玻璃

    private func openPane(_ sheets: Sheets, _ width: Double) -> Pane {
        let w = Double(sheets.width), h = Double(sheets.height), dull = MTLPixelFormat.rg11b10Float
        let steps: [Double] = [1, 2, 3, 4, 3, 2]
        return Pane(width: width, source: gpu.canvas(w, h, dull),
                    blurs: steps.map { gpu.canvas(w / pow(2, $0), h / pow(2, $0), dull) },
                    film: (0..<2).map { _ in gpu.canvas(width * 0.75, K.height * 0.75, .rg16Float) },
                    drops: gpu.canvas(width * 1.5, K.height * 1.5))
    }

    /// 把水膜往前推一步：雨打上来，雾起来，手指擦掉；水珠画一层。
    private func soak(_ scene: CloseScene, _ v: Outside.View, _ dt: Double) {
        guard var pane else { return }
        let isWild = v.place == .rain, glass = scene.glass, seconds: Double = isPaneNew ? 60 : dt
        if isPaneNew {
            gpu.clear(pane.film[0])
        }
        gpu.screen(FilmShader(uDt: seconds.f, uT: v.time.f, uRain: 1, uCap: isWild ? 0.15 : 0.10,
                              uFog: isWild ? 1 : 0.6, uPuff: isPaneNew ? 0 : scene.puff.f,
                              uPc: SIMD2((sin(v.time * 1.3) * 24).f, 318), wet: pane.film[0].texture, noi: noise),
                   to: pane.film[1])
        isPaneNew = false
        pane.film.swapAt(0, 1)
        gpu.sprites(WipeShader(), glass.wipes.data, to: pane.film[0], .wipe)
        drops.reset()
        glass.fill(&drops)
        gpu.clear(pane.drops)
        gpu.sprites(DropShader(), drops.data, to: pane.drops, .over)
        self.pane = pane
    }

    /// 隔着湿玻璃看出去。
    private func throughGlass(_ v: Outside.View, _ to: CloseGPU.Canvas) {
        guard let pane else { return }
        let b = pane.blurs
        halve(pane.source, b[0])
        halve(b[0], b[1])
        halve(b[1], b[2])
        halve(b[2], b[3])
        spread(b[3], b[4])
        spread(b[4], b[5])
        gpu.screen(GlassShader(uC: v.blur.f, uFlash: outside.gleam.f, uFog: outside.light.sky.f * 0.16,
                               src: pane.source.texture, bl1: b[1].texture, bl2: b[5].texture,
                               wet: pane.film[0].texture, drp: pane.drops.texture, noi: noise), to: to)
    }

    // MARK: - 吐出来的烟

    /// 气流的格子交给显卡。
    private func send(_ air: AirGrid) -> any MTLTexture {
        if airs.first?.width != air.nx || airs.first?.height != air.ny {
            airs = (0..<3).map { _ in gpu.grid(width: air.nx, height: air.ny) }
        }
        turn = (turn + 1) % 3
        air.pairs(into: &wind)
        let half = wind.map { SIMD2<Float16>($0) }, texture = airs[turn]
        half.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            texture.replace(region: MTLRegionMake2D(0, 0, air.nx, air.ny), mipmapLevel: 0, withBytes: base,
                            bytesPerRow: air.nx * MemoryLayout<SIMD2<Float16>>.stride)
        }
        return texture
    }

    /// 浓淡图跟着气流走一步，加上刚吐的几团，再照亮。
    private func paintHaze(_ scene: CloseScene, _ frame: CloseScene.Frame, _ dt: Double,
                           _ back: CloseGPU.Canvas) -> CloseGPU.Canvas? {
        guard var haze else { return nil }
        let t = frame.view.time.f
        if dt > 0 {
            let air = send(scene.air), d = haze.steps
            let grid = SIMD4<Float>(Float(scene.air.nx), Float(scene.air.ny), scene.air.left.f, AirGrid.top.f)
            // 来回各走一遍，把走糊的那一点补回来
            gpu.screen(GoShader(uG: grid, uDt: dt.f, uT: t, src: d[0].texture, air: air, noi: noise), to: d[1])
            gpu.screen(GoShader(uG: grid, uDt: -dt.f, uT: t, src: d[1].texture, air: air, noi: noise), to: d[2])
            gpu.screen(FixShader(uG: grid, uDt: dt.f, uT: t, uM: frame.jet.f, uK: frame.haze.f,
                                 uRes: SIMD2(Float(d[0].width), Float(d[0].height)), src: d[0].texture,
                                 fwd: d[1].texture, bak: d[2].texture, air: air, noi: noise), to: d[3])
            haze.steps = [d[3], d[1], d[2], d[0]]
            self.haze = haze
        }
        gpu.screen(CopyShader(uK: 0.17, src: haze.steps[0].texture), to: haze.dense)
        puffs.reset()
        scene.mouth.fill(&puffs)
        gpu.sprites(PuffShader(noi: noise), puffs.data, to: haze.dense, .add)
        let spot = SIMD4<Float>(frame.flameSpot.x.f, frame.flameSpot.y.f, (frame.fire * 0.5).f, 0)
        gpu.screen(LitShader(uE: frame.ember.f, uFl: spot, uFc: frame.colors.light.f, uSm: frame.tone.f,
                             uSky: outside.light.sky.f, uRb: frame.rainbow.f, uT: t, den: haze.dense.texture,
                             bgs: back.texture), to: haze.lit)
        return haze.lit
    }

    // MARK: - 烟、打火机

    private func paintCigarette(_ scene: CloseScene, _ frame: CloseScene.Frame, _ skins: Skins, _ sheets: Sheets) {
        let shape = scene.kit.cigarette, q = frame.hold, light = outside.light, studio = frame.studio
        // 举起来看的时候四周亮一些：看得清纸和花纹
        let rim = K.mix(light.rim, V3(0.89, 0.72, 0.60), studio), key = K.mix(light.key, V3(0.43, 0.45, 0.50), studio)
        gpu.screen(CigShader(
            uTip: q.tip.f, uAx: q.axis.f, uU: q.u.f, uV: q.v.f, uFl: frame.lamp.f, uFc: frame.lampColor.f,
            uRim: rim.f, uKey: key.f, uFill: frame.lift.f,
            uKi: SIMD3(shape.isLeaf ? 1 : 0, shape.isRolled ? 1 : 0, 0),
            uCap: SIMD2((shape.filterLength - 1.55).f, frame.popped.f), uR: shape.radius.f, uLen: shape.length.f, uAsh: frame.ash.f, uDraw: frame.draw.f, uHeat: frame.heat.f,
            uLit: frame.isLit.f, uBase: q.left.f, uFI: frame.lampPower.f, uT: frame.view.time.f,
            uPx: (K.height / Double(sheets.height)).f, uWm: 1, uCut: (2.2 * K.ss(0.5, 0.8, frame.closeness)).f, noi: noise, skin: skins.skin,
            mat: skins.stuff), to: sheets.object)
        // 拿到嘴边以后，离嘴近的那一截虚着；没点着的时候整根都看得清（爆珠在滤嘴里）
        let tip = K.screen(q.tip), low = K.screen(K.add(q.tip, q.axis, -4)), depth: Double = 190 * frame.closeness
        gpu.screen(SoftShader(uA: tip.f, uB: low.f, uFz: (tip.z * 0.985).f, uK: depth.f, uNear: frame.near.f,
                              uR: shape.radius.f, src: sheets.object.texture), to: sheets.soft)
    }

    /// 打火机这会儿什么姿势、什么光照着它。
    private struct Pose {
        var origin: V3
        var axes: (x: V3, y: V3, z: V3)
        /// 火在哪、什么颜色、多亮。
        var lamp: V3
        var lampColor: V3
        var lampPower = 0.0
        /// 窗外的灯；屋里的两块亮板。
        var env: V3
        var fill: V3
        var lid = 0.0
        var wheel = 0.0
        var time = 0.0
        var scale = 1.0
        /// 一个点在画面上多大。
        var pixel = 1.0
    }

    private func paint(_ shell: Shell, _ p: Pose, to canvas: CloseGPU.Canvas) {
        let box = p.lid > 0.01 ? Lighter.openBox : Lighter.shutBox
        gpu.screen(FlipShader(
            uO: p.origin.f, uFl: p.lamp.f, uFc: p.lampColor.f, uEnv: p.env.f, uFill: p.fill.f, uSk: Lighter.skin.f,
            uBx: box.f, uFin: shell.finish.f, uM: Self.matrix(p.axes), uLid: p.lid.f, uFI: p.lampPower.f,
            uT: p.time.f, uWheel: p.wheel.f, uSc: p.scale.f, uPx: p.pixel.f, uRel: shell.rise.f, uGr: shell.fine.f,
            noi: noise, skin: shell.look, mat: shell.rough), to: canvas, .over)
    }

    /// 三个轴横过来放：着色器里拿它把镜头里的方向换成机身上的方向。
    private static func matrix(_ a: (x: V3, y: V3, z: V3)) -> simd_float3x3 {
        simd_float3x3(columns: (V3(a.x.x, a.y.x, a.z.x).f, V3(a.x.y, a.y.y, a.z.y).f, V3(a.x.z, a.y.z, a.z.z).f))
    }

    /// 手里点火的那一样：打火机，或者一盒火柴。
    private func paintLighter(_ frame: CloseScene.Frame, _ canvas: CloseGPU.Canvas) {
        let grip = frame.grip
        // 窗外的灯照着它，比外头亮一点，不然只剩一个黑影；举起来看的时候换成一间亮着的屋子
        let env = K.mix(K.mul(outside.light.env, 1.7), V3(2.2, 2.05, 2.0), frame.studio)
        let pose = Pose(origin: grip.origin, axes: (grip.x, grip.y, grip.z), lamp: frame.flamePoint,
                        lampColor: frame.colors.light, lampPower: frame.fire, env: env, fill: frame.fill,
                        lid: frame.lid, wheel: frame.wheel, time: frame.view.time, scale: grip.big,
                        pixel: Double(canvas.height) / K.height)
        if let matches = frame.matches {
            if let box {
                paint(matches, box, pose, to: canvas)
            }
        } else if let lighter {
            paint(lighter, pose, to: canvas)
        }
    }

    /// 火柴：先画盒子，再画抽出来的那一根（它总在盒子前头）。光照 p 的，摆在哪照 m 的。
    private func paint(_ m: CloseScene.Matches, _ paper: Skins, _ p: Pose, to canvas: CloseGPU.Canvas) {
        let half = Matchbox.half, box = m.box, rise: Double = m.slid / 2
        gpu.screen(BoxShader(
            uO: box.origin.f, uFl: p.lamp.f, uFc: p.lampColor.f, uEnv: p.env.f, uFill: p.fill.f,
            uMid: SIMD3(0, rise.f, 0), uHalf: V3(half.x + 0.03, half.y + 0.03 + rise, half.z + 0.03).f,
            uBx: V4(half.x, half.y, half.z, m.slid).f, uM: Self.matrix((box.x, box.y, box.z)), uGap: m.gap.f,
            uFI: p.lampPower.f, uT: p.time.f, uSc: box.big.f, uPx: p.pixel.f, noi: noise, skin: paper.skin,
            mat: paper.stuff), to: canvas, .over)
        guard let stick = m.stick else { return }
        let long: Double = Matchbox.stick / 2
        gpu.screen(StickShader(
            uO: stick.origin.f, uFl: p.lamp.f, uFc: p.lampColor.f, uEnv: p.env.f, uFill: p.fill.f,
            uMid: V3(-0.30, 0.30 - long, 0).f, uHalf: V3(0.62, long + 0.34, 0.40).f,
            uM: Self.matrix((stick.x, stick.y, stick.z)), uBurn: m.burnt.f, uGlow: m.glow.f, uLong: m.long.f,
            uFI: p.lampPower.f, uT: p.time.f, uSc: stick.big.f, uPx: p.pixel.f, noi: noise), to: canvas, .over)
    }

    // MARK: - 合

    /// 合到一起：窗外、玻璃上的倒影、远处的烟、细烟、打火机、火、烟、近处的烟。
    private func combine(_ f: CloseScene.Frame, _ sheets: Sheets, _ haze: CloseGPU.Canvas?) {
        let light = outside.light
        gpu.screen(MixShader(
            uE: f.ember.f, uTipS: SIMD3(f.smokeRoot.x.f, f.smokeRoot.y.f, 0), uFc: f.colors.light.f, uSm: f.tone.f,
            uSky: light.sky.f, uGl: light.ceiling.f, uT: f.view.time.f, uLt: f.hasLighter ? 1 : 0,
            uRf: (light.reflection * K.mix(0.4, 1, f.closeness)).f, uRb: f.rainbow.f, uTx: sheets.mixed.texel, uFs: f.flame.f, uBend: f.bend.f,
            uFI: f.shine.f, uFt: f.flameTime.f, uFoot: f.foot.f, uF0: f.colors.outer.f,
            uF1: f.colors.inner.f, uF2: f.colors.root.f, noi: noise, bg: sheets.back.texture,
            bgs: sheets.blurs[3].texture, smk: (haze ?? sheets.soft).texture, wsp: sheets.wisp.texture,
            litr: sheets.lighter.texture, obj: sheets.soft.texture), to: sheets.mixed)
    }
}

// MARK: - 单独摆出来看

extension CloseRenderer {
    /// 单独拿起来看：离多远、偏多少、怎么歪着；盖子开几成、火多大。
    struct Look {
        var x = 0.0
        var y = 0.0
        var z: Double?
        var yaw: Double?
        var pitch: Double?
        var roll = 0.0
        var lid = 0.0
        var fire = 0.0
        /// 只要正中那一块，放大几倍：离得远、又占得满，看着才不变形。
        var zoom = 1.0
    }

    /// 左上方打一盏灯。
    private static let lamp = V3(-5.5, -6, 3.5)
    private static let lampColor = V3(10.5, 10.2, 10.4)

    /// 一根烟拿在手里，画到 canvas 上（透明底）。画面高 844，烟的正中在画面正中。
    private func paint(_ shape: CigaretteShape, _ skins: Skins, _ look: Look, to canvas: CloseGPU.Canvas) {
        let lean = look.roll, back = look.pitch ?? 0, turn = look.yaw ?? 0
        let axis = K.norm(V3(sin(lean), -cos(lean) * cos(back), sin(back)))
        let tip = K.add(V3(look.x, look.y, look.z ?? 13), axis, shape.length / 2)
        let u0 = K.norm(K.cross(axis, V3(0, 0, -1))), v0 = K.cross(u0, axis)
        let u = K.add(K.mul(u0, cos(turn)), v0, sin(turn)), v = K.cross(u, axis)
        gpu.screen(CigShader(
            uTip: tip.f, uAx: axis.f, uU: u.f, uV: v.f, uFl: Self.lamp.f, uFc: Self.lampColor.f,
            uRim: SIMD3(0.62, 0.50, 0.42), uKey: SIMD3(0.30, 0.31, 0.35), uFill: .zero,
            uKi: SIMD3(shape.isLeaf ? 1 : 0, shape.isRolled ? 1 : 0, 0), uCap: SIMD2(0, 0), uR: shape.radius.f,
            uLen: shape.length.f,
            uAsh: 0, uDraw: 0, uHeat: 0, uLit: 0, uBase: shape.length.f, uFI: 1, uT: 0,
            uPx: (K.height / Double(canvas.height)).f, uWm: 1, uCut: 0, noi: noise, skin: skins.skin,
            mat: skins.stuff), to: canvas)
    }

    /// 一个打火机拿在手里，正着摆在画面正中（close.js 的 still）。
    private func paint(_ shell: Shell, _ look: Look, to canvas: CloseGPU.Canvas) {
        let axes = CloseScene.axes(pitch: look.pitch ?? 0.05, yaw: look.yaw ?? -0.18, roll: look.roll)
        let lid: Double = Lighter.lid * look.lid, box = lid > 0.01 ? Lighter.openBox : Lighter.shutBox
        var origin = K.add(V3(look.x, look.y, look.z ?? 13), axes.y, -box.y)
        origin = K.add(origin, axes.x, -box.x)
        let fire = K.add(K.add(origin, axes.x, Lighter.root.x), axes.y, Lighter.root.y + 1.2)
        paint(shell, Pose(origin: origin, axes: axes, lamp: fire, lampColor: V3(1, 0.52, 0.20), lampPower: look.fire,
                          env: V3(2.2, 2.05, 2.0), fill: V3(0.98, 0.98, 1), lid: lid, time: 1.2,
                          pixel: Double(canvas.height) / K.height), to: canvas)
    }

    /// 一盒火柴正着摆在画面正中，抽屉推开一截（close.js 的 still）。
    private func paint(box paper: Skins, _ look: Look, to canvas: CloseGPU.Canvas) {
        let axes = CloseScene.axes(pitch: look.pitch ?? 0.10, yaw: look.yaw ?? 0.42, roll: look.roll)
        let slid: Double = Matchbox.slide * look.lid
        let origin = K.add(V3(look.x, look.y, look.z ?? 13), axes.y, -slid / 2)
        let grip = CloseScene.Grip(origin: origin, x: axes.x, y: axes.y, z: axes.z, wick: origin, lean: 0, big: 1)
        let matches = CloseScene.Matches(box: grip, slid: slid, gap: -9, stick: nil, long: 0, burnt: 0, glow: 0)
        let light = Pose(origin: origin, axes: axes, lamp: V3(0, -4, 9), lampColor: V3(1, 0.52, 0.20),
                         env: V3(2.2, 2.05, 2.0), fill: V3(0.98, 0.98, 1), time: 1.2,
                         pixel: Double(canvas.height) / K.height)
        paint(matches, paper, light, to: canvas)
    }

    /// 选款的小样：透明底的一张图。width、height 是多少个点。
    func picture(cigarette shape: CigaretteShape, _ skins: Skins, _ look: Look, width: Int,
                 height: Int) async -> CGImage? {
        await picture(width, height, exposure: 1.9, zoom: look.zoom) { paint(shape, skins, look, to: $0) }
    }

    func picture(lighter shell: Shell, _ look: Look, width: Int, height: Int) async -> CGImage? {
        await picture(width, height, exposure: 1.36, zoom: look.zoom) { paint(shell, look, to: $0) }
    }

    func picture(box paper: Skins, _ look: Look, width: Int, height: Int) async -> CGImage? {
        await picture(width, height, exposure: 1.36, zoom: look.zoom) { paint(box: paper, look, to: $0) }
    }

    /// 两倍大小画，再收成一张：边上不起锯齿。
    private func picture(_ width: Int, _ height: Int, exposure: Double, zoom: Double,
                         _ paint: (CloseGPU.Canvas) -> Void) async -> CGImage? {
        gpu.begin()
        let keep = gpu.width, w = Double(width), h = Double(height)
        gpu.width = K.height * w / h
        let raw = gpu.canvas(w * 2 * zoom, h * 2 * zoom), small = gpu.canvas(w, h, .rgba8Unorm)
        paint(raw)
        gpu.screen(StillShader(uExp: exposure.f, uZm: zoom.f, src: raw.texture), to: small)
        gpu.width = keep
        return await gpu.readLater(small)
    }
}

/// 交给显卡的都是单精度的。
private extension Double {
    var f: Float { Float(self) }
}

private extension SIMD2<Double> {
    var f: SIMD2<Float> { SIMD2<Float>(self) }
}

private extension SIMD3<Double> {
    var f: SIMD3<Float> { SIMD3<Float>(self) }
}

private extension SIMD4<Double> {
    var f: SIMD4<Float> { SIMD4<Float>(self) }
}

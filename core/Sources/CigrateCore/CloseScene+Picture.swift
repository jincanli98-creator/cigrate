import Foundation

// 「窗边」这一帧画什么：烟和打火机在镜头里的哪儿、火多大、眼睛对在哪、窗外什么样。
// 显卡那边（App 的 CloseRenderer）只照这里给的数画，自己不算。
// 照小样写（prototype/close/close.js 的 pose、lighterPose、draw）：改一边要改另一边。

extension CloseScene {
    /// 烟：火头在哪、朝哪（从嘴指到火头）、绕着自己转到哪了。
    struct Hold: Equatable, Sendable {
        var tip: V3
        var axis: V3
        var u: V3
        var v: V3
        /// 从嘴到火头还剩多长。
        var left: Double
    }

    /// 手里的打火机（火柴）：机身上沿的正中在哪、三个轴朝哪、火从哪冒。
    struct Grip: Equatable, Sendable {
        var origin: V3
        var x: V3
        var y: V3
        var z: V3
        var wick: V3
        /// 歪着多少；画成真的几成大。
        var lean: Double
        var big: Double
        /// 火柴盒冒上来几成；在哪、朝哪、画成真的几成大。
        var box = 0.0
        var boxOrigin = CloseScene.boxOrigin
        var boxX = CloseScene.boxAxes.x
        var boxY = CloseScene.boxAxes.y
        var boxZ = CloseScene.boxAxes.z
        var boxBig = CloseScene.boxBig

        /// 机身上的一点（厘米，从机身上沿的正中量起）落在画面哪。
        func spot(_ p: V3) -> V2 {
            var q = K.add(origin, x, p.x * big)
            q = K.add(q, y, p.y * big)
            return K.spot(K.add(q, z, p.z * big))
        }
    }

    /// 显卡要的一帧。画面上的位置：x 从正中算，y 从上往下，高 844；镜头里的是厘米。
    struct Frame: Sendable {
        var hold: Hold
        var grip: Grip
        var hasLighter: Bool
        var view: Outside.View
        /// 新亮的那扇窗：在哪、亮起来几成。
        var window: V3
        /// 烟头：在画面哪、照出去多亮、光照多远。
        var ember: V4
        /// 细烟从哪冒的。
        var smokeRoot: V2
        /// 火：根在画面哪、多高、往左歪多少；被吸过去、吹过去弯多少；火苗自己多亮。
        var flame: V4
        var bend: Double
        var shine: Double
        /// 火照出去的光：从镜头里哪一点、落在画面哪、多亮。
        var flamePoint: V3
        var flameSpot: V2
        var fire: Double
        var colors: FireColors
        var flameTime: Double
        /// 照在烟和打火机上的那盏灯：平时就是火；举起来看的时候，左上方另有一盏。
        var lamp: V3
        var lampColor: V3
        var lampPower: Double
        /// 举起来看几成：四周的光跟着亮起来，烟嘴那头整个露出来。
        var studio: Double
        /// 两道电弧的两头。
        var arcs: V4
        /// 烟上：灰多长、吸着几成、火头多亮、点着了没有（正烤着的时候在中间）。
        var ash: Double
        var draw: Double
        var heat: Double
        var isLit: Double
        /// 打火机上会动的三样：盖子（塑料的是液面）、火轮（防风的是按钮）、火柴烧掉多少。
        var lid: Double
        var wheel: Double
        var burnt: Double
        /// 烟雾：颜色、彩虹几成、这一帧留下几成、嘴边冒出来的那一团在哪、多粗、多浓。
        var tone: V3
        var rainbow: Double
        var haze: Double
        var jet: V4
        /// 近处虚多少（点着以后眼睛看窗外的时候）。
        var near: Double
        /// 烟拿近几成：0 是没点着、整根摆在眼前，1 是落到底下、拿到嘴边了。
        var closeness: Double
        /// 屋里从身后来的一点光：照在打火机上的、照在没点着的烟上的。
        var fill: V3
        var lift: V3
        /// 爆珠捏破以后，滤嘴上洇开几成。
        var popped: Double
        /// 整个画面多亮；四角暗多少；灯灭了几成。
        var exposure: Double
        var vignette: Double
        var blackout: Double
    }

    /// 叼着的时候、拿在手里的时候，烟朝哪；嘴在哪；拿着的时候火头在哪。
    static let lips = K.norm(V3(0.004, -0.365, 0.931))
    private static let hand = K.norm(V3(-0.42, -0.62, 0.66))
    static let mouthPoint = V3(0.02, 3.95, 7.4)
    private static let heldPoint = V3(1.0, 1.55, 12.5)
    /// 没点着的时候整根烟斜着摆在眼前：烟头在画面上哪、离眼睛几厘米；朝哪。
    static let tipPlace = V3(-44, 346, 24.6)
    private static let across = K.norm(V3(-0.53, -0.83, -0.10))
    /// 没点着的时候打火机离眼睛几厘米；它的火画成 LighterBuild.flame 的几成高。
    static let deep = 24.9
    static let low = 0.62
    /// 举起来看的打火机画成真的几成大。
    static let big = 1.02
    /// 火柴盒在左下角。
    static let boxOrigin = V3(-2.75, 7.75, 25.3)
    static let boxAxes = axes(pitch: 0.50, yaw: 0.20, roll: -0.05)
    static let boxBig = 0.80

    /// 手里那样东西朝哪：往后仰、侧过来、歪着。
    static func axes(pitch: Double, yaw: Double, roll: Double) -> (x: V3, y: V3, z: V3) {
        let x0 = V3(1, 0, 0), y0 = V3(0, -cos(pitch), -sin(pitch))
        let z0 = K.cross(x0, y0)
        let c = cos(yaw), s = sin(yaw)
        let x1 = K.add(K.mul(x0, c), z0, s), z1 = K.add(K.mul(z0, c), x0, -s)
        let cr = cos(roll), sr = sin(roll)
        func turn(_ v: V3) -> V3 {
            V3(v.x * cr - v.y * sr, v.x * sr + v.y * cr, v.z)
        }
        return (turn(x1), turn(y0), turn(z1))
    }

    /// 颠了一下的时候，手跟着抖。
    private var tremble: V3 {
        V3(sin(time * 37) * 0.09, sin(time * 43 + 1) * 0.12, 0) * V3(repeating: jolt)
    }

    /// 烟这会儿在哪：没点着的时候整根斜在眼前（手指推得动），点着以后落下来、拿到嘴边。
    func hold() -> Hold {
        let p = pose, long = kit.cigarette.length, calm: Double = isCalm ? 0.25 : 1, near = closeness
        let w: Double = (1 - p * 0.6) * calm
        let sx: Double = sin(time * 0.83) * 0.035 + sin(time * 1.91 + 1) * 0.014
        let sy: Double = sin(time * 0.67 + 2) * 0.040
        let nod = V3(sx * 0.16 * w, sy * 0.16 * w + jerk * 0.10, 0)
        var axis = K.norm(K.mix(Self.hand, Self.lips, p) + nod)
        let full = K.mix(Self.heldPoint, K.add(Self.mouthPoint, Self.lips, long), p)
        var tip = K.add(full, axis, -burnt * 0.72)
        tip = K.add(tip, V3(sx, sy, 0), w)
        tip += V3(look.x * 0.10, gone * 6 + jerk * 0.22, 0)
        if near < 1 {
            // 刚打开的时候从底下拿上来；举着打火机看的时候收下去，不挡在它前头
            let z = Self.tipPlace.z, low: Double = min(1, 1 - K.ss(0, 1, show) + K.ss(0, 1, raised.y))
            let px: Double = (Self.tipPlace.x + moved.x) / K.focal * z
            let py: Double = (Self.tipPlace.y + moved.y - 422) / K.focal * z
            let x: Double = px + sx * 0.6 * calm + low * 4
            let y: Double = py + sy * 0.6 * calm + low * 13 + jerk * 0.10
            let slant = K.norm(Self.across + V3(sx * 0.12 * calm, 0, sy * 0.3 * calm))
            tip = K.mix(V3(x, y, z), tip, near)
            axis = K.norm(K.mix(slant, axis, near))
        }
        tip += tremble
        // 绕着自己转到哪：v 朝着眼睛（拿到嘴边以后朝上）
        let back = K.mix(V3(0, 0, -1), V3(0, -1, 0), near)
        guard raised.x > 0 else {
            let u = K.norm(K.cross(axis, back))
            return Hold(tip: tip, axis: axis, u: u, v: K.cross(u, axis), left: long - burnt)
        }
        // 举到眼前来看，手指拨着绕自己转
        let k = K.ss(0, 1, raised.x), shown = shownCigarette()
        let way = K.norm(K.mix(axis, shown.axis, k))
        let u0 = K.norm(K.cross(way, back)), v0 = K.cross(u0, way), a: Double = turn.x * k
        let u = K.add(K.mul(u0, cos(a)), v0, sin(a))
        return Hold(tip: K.mix(tip, shown.tip, k), axis: way, u: u, v: K.cross(u, way), left: long - burnt)
    }

    /// 举起来看的烟：斜着摆在露出来的那半截正中，最长的也两头都看得见（改长短的时候才看得出来）；
    /// 点着看的时候竖起来，底下那头让面板挡着，上面留出冒烟的地方。
    private func shownCigarette() -> (tip: V3, axis: V3) {
        let low = K.ss(0, 1, lowered), far: Double = K.clamp(400 / room, 0.8, 1.7)
        let z: Double = K.mix(21, 15.5, low) * far, a: Double = K.mix(0.98, 1.18, low), lean: Double = 0.10 + turn.y
        let axis = K.norm(V3(cos(a) * cos(lean), -sin(a) * cos(lean), sin(lean)))
        let flat = K.add(V3(0, (room * 0.53 - 422) / K.focal * z, z), axis, kit.cigarette.length / 2)
        let up = V3(0.5, (room * 0.70 - 422) / K.focal * z, z)
        return (K.mix(flat, up, low), axis)
    }

    /// 举起来看的打火机：合着的时候整个看得见，手指拨着转；打着火的时候往下让一截，给火苗腾地方。
    /// 火柴是一盒摆在那，点着看的时候从底下拿上来一根。
    private func shownLighter() -> Grip {
        let kind = kit.lighter.kind, build = kind.build, body = kind.shut, big = Self.big
        let low = K.ss(0, 1, lowered), far: Double = K.clamp(400 / room, 0.8, 1.7)
        let sink: Double = (1 - K.ss(0, 1, raised.y)) * 10 * far
        let whole: Double = max(body.w * 2 / 320, body.z * 2 / 300) * K.focal
        let axes = Self.axes(pitch: 0.16 + turn.y, yaw: -0.42 + turn.x, roll: 0)
        func at(_ y: Double, _ z: Double) -> Double {
            (y - 422) / K.focal * z + sink
        }
        if kind == .match {
            let z: Double = max(whole, 17) * far, near: Double = 15 * far
            let middle = V3(-1.5 * low, at(room * K.mix(0.55, 0.90, low), z), z)
            let (x, y, back) = Self.axes(pitch: 0.24, yaw: -0.24, roll: 0.26)
            let head = V3(0.7, at(room * 0.58, near) + (1 - low) * 8, near)
            let wick = K.add(head, y, -matchBurnt * big)
            return Grip(origin: K.add(head, y, -build.root.y * big), x: x, y: y, z: back, wick: wick, lean: 0.26,
                        big: big, box: 1, boxOrigin: middle, boxX: axes.x, boxY: axes.y, boxZ: axes.z, boxBig: big)
        }
        let z: Double = K.mix(max(whole, 17), 21, low) * far
        let middle = V3(0, at(room * K.mix(0.56, 0.66, low), z), z)
        let origin = K.add(middle, axes.y, -body.y * (1 - low) * big)
        var wick = K.add(origin, axes.x, build.root.x * big)
        wick = K.add(wick, axes.y, build.root.y * big)
        wick = K.add(wick, axes.z, build.root.z * big)
        return Grip(origin: origin, x: axes.x, y: axes.y, z: axes.z, wick: wick, lean: 0, big: big)
    }

    /// 火柴盒边上那一道擦皮：u 从左到右（厘米，从盒子正中量起）。
    static func strip(_ u: Double) -> V3 {
        var p = K.add(boxOrigin, boxAxes.x, u * boxBig)
        p = K.add(p, boxAxes.y, 1.84 * boxBig)
        return K.add(p, boxAxes.z, 0.40)
    }

    /// 火柴烧短了几厘米：火顺着杆子往下走。
    var matchBurnt: Double {
        kit.lighter.kind == .match ? min(flameAge * 0.12, 1.9) : 0
    }

    /// 打火机这会儿在哪：火的根跟着手指走（at），横着走快了身子跟着歪；没点着以前从底下上来，点着以后收下去。
    func grip() -> Grip {
        guard raised.y <= 0 else { return shownLighter() }
        let kind = kit.lighter.kind, root = kind.build.root, rest = kind.rest, big = rest.z, deep = Self.deep
        let below: Double = (1 - K.ss(0, 1, lifted)) * 12
        let roll: Double = rest.w + K.clamp(sway * 0.00035, -0.16, 0.16) + wag * 0.5
        let (x, y, z) = Self.axes(pitch: 0.15, yaw: kind == .match ? -0.24 : -0.36, roll: roll)
        var fire = V3(at.x / K.focal * deep + wag * 0.4, (at.y - 422) / K.focal * deep + below, deep)
        fire += tremble
        var origin = K.add(fire, x, -root.x * big)
        origin = K.add(origin, y, -root.y * big)
        origin = K.add(origin, z, -root.z * big)
        return Grip(origin: origin, x: x, y: y, z: z, wick: K.add(fire, y, -matchBurnt * big), lean: roll, big: big,
                    box: boxShown)
    }

    /// 火苗这会儿多高（画面的单位）。
    func flameHeight(_ l: Grip) -> Double {
        let kind = kit.lighter.kind, scale: Double = raised.y > 0 ? 15.4 / l.wick.z : Self.low
        let jump: Double = 1 + flare * (kind == .match ? 0.5 : 0.1)
        return kind.build.flame * scale * kit.flameSize * jump * (0.55 + 0.45 * flame)
    }

    /// 火往左歪多少（弧度）：软的朝真的上面，直火朝喷嘴指的那边。
    func flameLean(_ l: Grip) -> Double {
        guard kit.lighter.kind.build.fire == .jet else { return tilt }
        let f = K.spot(l.wick), above = K.spot(K.add(l.wick, l.y, 0.8))
        return -atan2(above.x - f.x, f.y - above.y)
    }

    /// 玻璃上淌着雨、起了雾：雨夜，或者窗边下雨的那几天。手指擦得开，能在上面写写画画。
    var isGlassWet: Bool {
        place == .rain || (place == .rooftop && scenery.isRaining && !scenery.isChristmas)
    }

    /// 窗外虚着几成：刚打开的那一下、举着东西看的时候虚；点着以后虚不虚看设置（softens）。
    var blurred: Double {
        max(veil, softens ? focus : 0, K.ss(0, 1, max(raised.x, raised.y)))
    }

    /// 窗外虚成多大的光斑。
    private var blur: Double {
        0.55 + 21.5 * pow(blurred, 1.15)
    }

    /// 画面整个偏多少：眼睛跟着手指、自己轻轻晃、车在开。
    private var shift: V2 {
        var x: Double = -look.x * 3 - sin(time * 0.4) * 0.8 - zoom.x * pan + lean.x
        var y: Double = -look.y * 2 + (430 - zoom.y) * pan + rise + lean.y
        if place == .train {
            let calm: Double = isCalm ? 0.25 : 1
            x += 1.1 * sin(time * 5.3) * sin(time * 1.9) * calm
            y += 0.8 * sin(time * 7.1 + 1) * sin(time * 2.3) * calm
        }
        let shake = tremble
        x += shake.x * 26
        y += shake.y * 26
        return V2(x, y)
    }

    /// 火的几种颜色：变了颜色的时候往另一种走。
    private func colors(_ fire: Fire) -> FireColors {
        let usual = kit.flameTint.fire(fire, time: flameClock)
        guard strange > 0, let other = kit.flameTint.stranger else { return usual }
        return usual.mixed(with: other.fire(fire, time: flameClock), share: strange)
    }

    /// 这一帧的数。
    func frame() -> Frame {
        let q = hold(), l = grip(), kind = kit.lighter.kind, build = kind.build, isMatch = kind == .match
        let f = K.spot(l.wick), smokeRoot = K.spot(K.add(q.tip, q.axis, 0.1)), coal = K.spot(K.add(q.tip, q.axis, 0.12))
        let ft = flameClock
        let wild: Double
        if build.fire == .arc {
            wild = 0.75 + 0.4 * sin(ft * 91) * sin(ft * 57)
        } else {
            wild = 0.90 + 0.10 * sin(ft * 13.1) + 0.06 * sin(ft * 29.7)
        }
        let size = kit.flameSize, strength: Double = build.fire == .soft ? 1 : build.fire == .jet ? 0.62 : 0.5
        let fire: Double = flame * wild * strength * (0.6 + 0.4 * size) * (1 + flare * (isMatch ? 1.5 : 0.25))
        let shine: Double = flame * wild * (1 + flare * 0.3)
        let ember = V4(coal.x, coal.y, isLit ? heat * (0.10 + 1.25 * draw) : embers * 0.05, 34 + 46 * draw)
        // 火照出去的光从火苗中间来
        let tall: Double = flameHeight(l), middle: Double = tall * (build.fire == .jet ? 0.30 : 0.42)
        let up: Double = build.fire == .arc ? 0.05 : middle / K.focal * l.wick.z
        let above = build.fire == .soft ? V3(-sin(tilt), -cos(tilt), 0) : V3(0, -1, 0)
        let point = K.add(l.wick, above, up), spot = K.spot(point)
        let fc = colors(build.fire)
        let pa = l.spot(V3(-0.46, 0.62, 0.17)), pb = l.spot(V3(0.46, 0.62, -0.17))

        // 举起来看：左上方打一盏灯；火打着了，就换成火照着它
        let studio = K.ss(0, 1, max(raised.x, raised.y)), other: Double = studio * (1 - min(1, flame * 1.5))
        let isUp = raised.y > raised.x
        let body: V3 = !isUp ? K.add(q.tip, q.axis, -q.left / 2)
            : isMatch ? l.boxOrigin : K.add(l.origin, l.y, kind.shut.y)
        let lamp = K.add(body, V3(-5.5, -6, isUp ? -13.5 : -9.5), 1)
        let power: Double = isUp && kind == .plastic ? 0.22 : 1

        let view = outside(ember: ember, fire: fire, color: fc.light, spot: spot, studio: studio)
        let newest = MyWindows.all[max(0, view.lit - 1) % MyWindows.count]
        let window = V3(newest.x, newest.y, fresh * (1 + 0.10 * sin(time * 1.9)))
        let isEnding = phase == .ending
        let fade: Double = isEnding ? 0.75 : 0.30 + 0.65 * thin
        let wide: Double = K.clamp(0.4 + 0.6 * plume.spread, 0.6, 1.5)
        // 吐得又宽又慢的，一处就淡一点：一口烟就那么多，摊开了自然薄
        let much: Double = puff * 13 * kit.cigarette.puff * plume.dense * min(1, plume.power / wide)
        let exposure: Double = 1.32 * light * (1 - 0.20 * flame) * (1 - 0.06 * draw)
        // 屋里从身后来的一点光：没点着的时候烟和打火机整个摆在眼前，要看得清；火着了就让给火
        let fill = K.mul(V3(0.32, 0.31, 0.32), (1 - 0.5 * flame) * (1 - studio))
        let lift = K.mul(V3(0.42, 0.41, 0.415), (1 - closeness) * (1 - 0.35 * flame) * (1 - studio))
        return Frame(
            hold: q, grip: l, hasLighter: lifted > 0.001 || boxShown > 0.01 || raised.y > 0, view: view, window: window,
            ember: ember, smokeRoot: smokeRoot, flame: V4(f.x, f.y, tall, flameLean(l)), bend: bend, shine: shine,
            flamePoint: point, flameSpot: spot, fire: fire, colors: fc, flameTime: ft,
            lamp: K.mix(point, lamp, other), lampColor: K.mix(fc.light, V3(15, 14.6, 14.9), other),
            lampPower: K.mix(fire, power, other), studio: studio,
            arcs: V4(pa.x, pa.y, pb.x, pb.y), ash: isLit ? ash : 0.45 * embers, draw: draw,
            heat: isLit ? heat : 0.5 * embers,
            isLit: isLit ? 1 : max(K.ss(0.2, 1, catching) * 0.6, embers), lid: kind == .plastic ? slosh : lid,
            wheel: kind == .torch ? flameTo : wheel,
            burnt: isMatch ? max(flameAge > 0 ? 0.02 : 0, matchBurnt) : 0,
            tone: K.mix(kit.smokeTint.tone, SmokeTint.mint, mint),
            rainbow: kit.smokeTint == .rainbow ? 1 - mint : 0, haze: exp(-frameSeconds * fade),
            jet: V4(sin(time * 2.3) * 14, K.height + 6, max(78 * wide, 82 + 20 * K.ss(0.8, 4, still)), much),
            near: 2.6 * (1 - focus) * closeness, closeness: closeness, fill: fill, lift: lift, popped: popped,
            exposure: exposure, vignette: 0.55 + 0.35 * draw, blackout: blackout)
    }

    /// 窗外这会儿的样子，交给 Outside 摆。
    private func outside(ember: V4, fire: Double, color: V3, spot: V2, studio: Double) -> Outside.View {
        var v = Outside.View()
        v.place = place
        v.seat = seat
        v.days = scenery.days
        v.isRaining = scenery.isRaining
        v.isChristmas = scenery.isChristmas
        v.progress = journey
        v.width = width
        v.time = time
        v.distance = distance
        v.speed = speed
        v.blur = blur
        v.focus = blurred
        v.shift = shift
        v.lean = lean
        v.zoom = zoom
        // 眼睛在火头上的时候，窗外暗一点（虚着的时候多暗一点）；举着东西看的时候再暗一点
        let shade: Double = softens ? 0.24 : 0.08, inward: Double = softens ? 0.22 : 0.12
        v.dim = (1 - shade * focus) * (1 - inward * draw) * (1 - 0.35 * studio)
        if Outside.home(place, seat) != nil {
            // 远处那盏灯亮起来的时候，别的灯都暗下去一截，好让它显出来
            v.dim *= 1 - 0.5 * fresh
        }
        v.ember = ember
        v.fire = fire
        v.fireColor = color
        v.firePoint = spot
        v.lit = windowsBefore + (isWindowLit ? 1 : 0)
        v.fresh = fresh
        v.shown = phase == .ending ? 0 : 1
        v.festive = scenery.festive
        v.borrowed = borrowed
        v.happening = happening
        v.strike = strike
        v.draw = draw
        v.blackout = blackout
        v.tilt = tilt
        return v
    }

    /// 火星、烟灰，每粒一片（着色器 spark）。
    func fillBits(_ out: inout Sprites) {
        for p in bits {
            let k: Double = 1 - p.t / p.life
            if p.isHot {
                let long: Double = p.isStreak ? 0.012 : 0
                out.put(Sprites.four(p.x, p.y, p.vx * long, p.vy * long),
                        Sprites.four(9 * k, 3.4 * k * k, 0.7 * k * k, p.r))
            } else {
                let a: Double = K.ss(1, 0.7, p.t / p.life)
                out.put(Sprites.four(p.x, p.y, p.vx * 0.008, p.vy * 0.008),
                        Sprites.four(0.11 * a, 0.10 * a, 0.092 * a, p.r), Sprites.four(0.55 * a, 0, 0, 0))
            }
        }
    }
}

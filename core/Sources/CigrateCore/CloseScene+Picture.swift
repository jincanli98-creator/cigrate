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

    /// 手里的打火机：机身上沿的正中在哪、三个轴朝哪、火从哪冒。火柴盒是套子的正中，捏着的那根火柴是头的正中。
    struct Grip: Equatable, Sendable {
        var origin: V3
        var x: V3
        var y: V3
        var z: V3
        var wick: V3
        /// 歪着多少；画成真的几成大。
        var lean: Double
        var big: Double

        /// 机身上的一点（厘米，从机身上沿的正中量起）落在画面哪。
        func spot(_ p: V3) -> V2 {
            K.spot(inside(p))
        }

        /// 那一点在镜头里哪儿。
        func inside(_ p: V3) -> V3 {
            var q = K.add(origin, x, p.x * big)
            q = K.add(q, y, p.y * big)
            return K.add(q, z, p.z * big)
        }
    }

    /// 手上是火柴的时候画的两样：盒子，和抽出来的那一根。
    struct Matches: Sendable {
        var box: Grip
        /// 抽屉推出来几厘米；前排抽走了第几根（还没抽过的是个够不着的数）。
        var slid: Double
        var gap: Double
        /// 抽出来的那根在哪、露出来多长；还在抽屉里的是 nil。
        var stick: Grip?
        var long: Double
        /// 从头往下烧黑了几厘米、头上还多亮。
        var burnt: Double
        var glow: Double
    }

    /// 显卡要的一帧。画面上的位置：x 从正中算，y 从上往下，高 844；镜头里的是厘米。
    struct Frame: Sendable {
        var hold: Hold
        var grip: Grip
        var hasLighter: Bool
        /// 手上是火柴的话，盒子和那一根；是打火机就是 nil。
        var matches: Matches?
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
        /// 火根往下化开几成：火柴的火包着头烧，不是从一道平的火口里冒出来。
        var foot: Double
        /// 火照出去的光：从镜头里哪一点、落在画面哪、多亮。
        var flamePoint: V3
        var flameSpot: V2
        var fire: Double
        var colors: FireColors
        var flameTime: Double
        /// 照在烟上的那盏灯：平时就是火；举起来看的时候，左上方另有一盏。
        var lamp: V3
        var lampColor: V3
        var lampPower: Double
        /// 举起来看几成：四周的光跟着亮起来，烟嘴那头整个露出来。
        var studio: Double
        /// 烟上：灰多长、吸着几成、火头多亮、点着了没有（正烤着的时候在中间）。
        var ash: Double
        var draw: Double
        var heat: Double
        var isLit: Double
        /// 打火机上会动的两样：盖子翻开多少、火轮转到哪。
        var lid: Double
        var wheel: Double
        /// 烟雾：颜色、彩虹几成、这一帧留下几成、嘴边冒出来的那一团在哪、多粗、多浓。
        var tone: V3
        var rainbow: Double
        var haze: Double
        var jet: V4
        /// 近处虚多少（点着以后眼睛看窗外的时候）。
        var near: Double
        /// 烟拿近几成：0 是没点着、整根摆在眼前，1 是落到底下、拿到嘴边了。
        var closeness: Double
        /// 屋里的光：照在打火机上的（两块亮板有多亮）、照在没点着的烟上的。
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
    /// 没点着的时候打火机离眼睛几厘米；它的火画成 Lighter.flame 的几成高。
    static let deep = 24.9
    static let low = 0.62
    /// 举起来看的打火机画成真的几成大。
    static let big = 1.02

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
            // 刚打开的时候从底下拿上来；举着打火机看、只看窗外的时候收下去，整根都到屏幕底边以下
            let z = Self.tipPlace.z, away: Double = K.ss(0, 1, max(raised.y, stowed))
            let low: Double = min(1, 1 - K.ss(0, 1, show) + away)
            let px: Double = (Self.tipPlace.x + moved.x) / K.focal * z
            let py: Double = (Self.tipPlace.y + moved.y - 422) / K.focal * z
            let x: Double = px + sx * 0.6 * calm + low * 4
            let y: Double = py + sy * 0.6 * calm + low * 13 + away * 3 + jerk * 0.10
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
        let low = K.ss(0, 1, lowered)
        let z: Double = K.mix(21, 15.5, low) * showFar, a: Double = K.mix(0.98, 1.18, low), lean: Double = 0.10 + turn.y
        let axis = K.norm(V3(cos(a) * cos(lean), -sin(a) * cos(lean), sin(lean)))
        let flat = K.add(V3(0, (room * 0.53 - 422) / K.focal * z, z), axis, kit.cigarette.length / 2)
        let up = V3(0.5, (room * 0.70 - 422) / K.focal * z, z)
        return (K.mix(flat, up, low), axis)
    }

    /// 举起来看的打火机：合着的时候整个看得见，手指拨着转；打着火的时候退远一点、往右下让一截，
    /// 翻开的盖子和火苗才都看得见（照 prototype/loadout 的效果图摆的）。
    private func shownLighter() -> Grip {
        let body = Lighter.shutBox, big = Self.big
        let low = K.ss(0, 1, lowered), sink: Double = (1 - K.ss(0, 1, raised.y)) * 10 * showFar
        let whole: Double = max(body.w * 2 / 300, body.z * 2 / 300) * K.focal
        let axes = Self.axes(pitch: 0.12 + turn.y, yaw: -0.34 + turn.x, roll: 0)
        let z: Double = K.mix(max(whole, 15), 23.9, low) * showFar
        let middle = V3(38 * low / K.focal * z, (room * K.mix(0.56, 0.68, low) - 422) / K.focal * z + sink, z)
        let origin = K.add(middle, axes.y, -body.y * (1 - low) * big)
        var wick = K.add(origin, axes.x, Lighter.root.x * big)
        wick = K.add(wick, axes.y, Lighter.root.y * big)
        wick = K.add(wick, axes.z, Lighter.root.z * big)
        return Grip(origin: origin, x: axes.x, y: axes.y, z: axes.z, wick: wick, lean: 0, big: big)
    }

    // 火柴（close.js 的 boxPose、strip、matchPose、charred）。尺寸在 Matchbox 里。

    /// 盒子站好了的时候在哪：没点着的时候在烟的下边，侧着一点；举起来看的时候在露出来的那半截正中，点着看的时候给右边那根让一点地方。
    private func boxInPlace() -> Grip {
        let isShown = raised.y > 0, low = K.ss(0, 1, lowered), z: Double = isShown ? 22 * showFar : Self.deep
        let x: Double = isShown ? 14 * low : Matchbox.place.x
        let y: Double = isShown ? room * K.mix(0.64, 0.615, low) : Matchbox.place.y
        let middle = V3(x / K.focal * z, (y - 422) / K.focal * z, z)
        let axes = Self.axes(pitch: boxPitch, yaw: boxYaw, roll: isShown ? 0 : 0.02)
        return Grip(origin: middle, x: axes.x, y: axes.y, z: axes.z, wick: middle, lean: 0,
                    big: isShown ? 1 : Matchbox.big)
    }

    private var boxPitch: Double {
        raised.y > 0 ? 0.12 + turn.y : 0.13
    }

    private var boxYaw: Double {
        raised.y > 0 ? Matchbox.place.z + turn.x : Matchbox.place.z
    }

    /// 举起来看的时候退多远：露出来的地方矮，就退远一点。
    private var showFar: Double {
        K.clamp(400 / room, 0.8, 1.7)
    }

    /// 从底下上来、收下去的时候，盒子和火柴还在底下多深（厘米）。
    private var boxBelow: Double {
        raised.y > 0 ? (1 - K.ss(0, 1, raised.y)) * 10 * showFar : (1 - K.ss(0, 1, lifted)) * 12
    }

    /// 火柴盒这会儿在哪。
    func matchbox() -> Grip {
        var box = boxInPlace()
        box.origin += V3(0, boxBelow, 0) + tremble
        box.wick = box.origin
        return box
    }

    /// 抽屉推出来几厘米：头一根抽出来以后退回去一点，就停在那儿，再抽的从那儿抽。举着看的一直退着，不然顶上够得到手机的小岛。
    var slid: Double {
        let back: Double = stick.used > 0 || raised.y > 0 ? 1 : K.ss(0.5, 1, stick.out)
        return Matchbox.slide * lid * (1 - 0.40 * back)
    }

    /// 盒边的擦皮划得着的一段，火柴头挨着它的时候在画面上哪：上头、下头。举着看的时候盒子在转，用转到右手边的那一面。
    var strip: (top: V2, foot: V2) {
        let box = boxInPlace(), side: Double = box.x.x - box.x.z >= 0 ? Matchbox.half.x : -Matchbox.half.x
        func edge(_ up: Double) -> V2 {
            let p = box.spot(V3(side, up, 0))
            return V2(p.x + 5, p.y)
        }
        return (edge(Matchbox.strip.x), edge(Matchbox.strip.y))
    }

    /// 从头往下烧掉几厘米了。举着看的那根一直着着，只烧黑一小截。
    var charred: Double {
        guard flameAge > 0 else { return 0 }
        return min(0.05 + flameAge * Matchbox.burn, raised.y > 0 ? 0.5 : Matchbox.burnt)
    }

    /// 举着点给人看的那根捏在哪：盒子的右边，火苗在盒子上沿那么高。
    var shownHand: V2 {
        let box = boxInPlace(), unit: Double = K.focal / box.origin.z * box.big, middle = K.spot(box.origin)
        return V2(middle.x + 2.8 * unit, middle.y - 0.9 * unit)
    }

    /// 捏着的那根：先从抽屉里直着抽出来，再斜到手上。火从烧到的地方冒；long 是露出来多长。
    func held() -> (grip: Grip, long: Double) {
        let box = matchbox(), up = K.ss(0, 0.55, stick.out), over = K.ss(0.40, 1, stick.out)
        // 头一根本来就跟别的一样高，用掉了再抽的从底下冒上来；盒子转过去了，抽的是朝着人的那一排
        let deep: Double = stick.used > 0 ? 1.5 * (1 - up) : 0, high: Double = Matchbox.slot.y + slid - deep + 2.4 * up
        let side: Double = box.z.z > 0 ? -1 : 1, near: Double = box.origin.z - 0.75
        let from = box.inside(V3(Matchbox.slot.x * side, Matchbox.half.y + high, Matchbox.slot.z * side))
        let below: Double = boxBelow + K.ss(0.42, 1.15, stick.fall) * 26
        let to = V3(at.x / K.focal * near, (at.y - 422) / K.focal * near + below, near) + tremble
        let head = K.mix(from, to, over)
        // 方的杆，转过四分之一圈是一个样子：别跟着盒子一圈一圈地拧回来
        let yaw: Double = 0.25 + (boxYaw - 0.25).remainder(dividingBy: .pi / 2) * (1 - over)
        let lean: Double = K.mix(0.02, stick.tilt + K.clamp(sway * 0.00035, -0.2, 0.2), over) + stick.wag
        let axes = Self.axes(pitch: K.mix(boxPitch, 0.13, over), yaw: yaw, roll: lean)
        let wick = K.add(head, axes.y, -(0.10 + charred * 0.7) * box.big)
        let grip = Grip(origin: head, x: axes.x, y: axes.y, z: axes.z, wick: wick, lean: lean, big: box.big)
        return (grip, K.mix(K.clamp(high, 0.05, Matchbox.stick), Matchbox.stick, over))
    }

    /// 这一帧火柴怎么画。wild 是火苗跳到哪了。
    private func matches(_ wild: Double) -> Matches {
        let (grip, long) = held(), isOut = stick.out > 0
        let glow: Double = flameAge > 0 ? max(flare * 0.8, 0.07 * flame * wild) : (fuse > 0 ? 0.5 : 0)
        return Matches(box: matchbox(), slid: slid, gap: isOut || stick.used > 0 ? Matchbox.gap : -9,
                       stick: isOut ? grip : nil, long: long, burnt: charred, glow: glow)
    }

    /// 打火机这会儿在哪：火的根跟着手指走（at），横着走快了身子跟着歪；没点着以前从底下上来，点着以后收下去。
    /// 手上是火柴的话，是捏着的那一根。
    func grip() -> Grip {
        guard !kit.isMatch else { return held().grip }
        guard raised.y <= 0 else { return shownLighter() }
        let root = Lighter.root, big = Lighter.rest.z, deep = Self.deep
        let below: Double = (1 - K.ss(0, 1, lifted)) * 12
        let roll: Double = Lighter.rest.w + K.clamp(sway * 0.00035, -0.16, 0.16)
        let (x, y, z) = Self.axes(pitch: 0.13, yaw: -0.30, roll: roll)
        let fire = V3(at.x / K.focal * deep, (at.y - 422) / K.focal * deep + below, deep) + tremble
        var origin = K.add(fire, x, -root.x * big)
        origin = K.add(origin, y, -root.y * big)
        origin = K.add(origin, z, -root.z * big)
        return Grip(origin: origin, x: x, y: y, z: z, wick: fire, lean: roll, big: big)
    }

    /// 火苗这会儿多高（画面的单位）。
    func flameHeight(_ l: Grip) -> Double {
        if kit.isMatch {
            // 刚着的那一下蹿得高，快烧完了矮下去；举起来看的画得大一点，火跟着大
            let usual: Double = Matchbox.big / (Self.deep - 0.75), scale: Double = l.big / l.origin.z / usual
            let last: Double = raised.y > 0 ? 1 : 1 - 0.4 * K.ss(0.86, 1, flameAge / Matchbox.lasts)
            let tall: Double = Matchbox.flame * Self.low * scale * kit.flameSize
            return tall * (1 + flare * 0.55) * last * (0.55 + 0.45 * flame)
        }
        let scale: Double = raised.y > 0 ? 16.9 / l.wick.z : Self.low
        return Lighter.flame * scale * kit.flameSize * (1 + flare * 0.1) * (0.55 + 0.45 * flame)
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
        return V2(x, y) + glance
    }

    /// 挑「在哪抽」的时候往下看（Outside.glance）：手上的东西收下去几成，就看下去几成。
    private var glance: V2 {
        V2(0, -Outside.glance(place, seat) * K.ss(0, 1, stowed))
    }

    /// 火的几种颜色：变了颜色的时候往另一种走。
    private var fireColors: FireColors {
        let usual = kit.flameTint.fire(at: flameClock)
        guard strange > 0, let other = kit.flameTint.stranger else { return usual }
        return usual.mixed(with: other.fire(at: flameClock), share: strange)
    }

    /// 这一帧的数。
    func frame() -> Frame {
        let q = hold(), l = grip()
        let f = K.spot(l.wick), smokeRoot = K.spot(K.add(q.tip, q.axis, 0.1)), coal = K.spot(K.add(q.tip, q.axis, 0.12))
        let ft = flameClock
        let wild: Double = 0.90 + 0.10 * sin(ft * 13.1) + 0.06 * sin(ft * 29.7)
        let burst: Double = kit.isMatch ? 1.4 : 0.25
        let fire: Double = flame * wild * (0.6 + 0.4 * kit.flameSize) * (1 + flare * burst)
        let shine: Double = flame * wild * (1 + flare * 0.3)
        let ember = V4(coal.x, coal.y, isLit ? heat * (0.10 + 1.25 * draw) : embers * 0.05, 34 + 46 * draw)
        // 火照出去的光从火苗中间来
        let tall: Double = flameHeight(l), up: Double = tall * 0.42 / K.focal * l.wick.z
        let point = K.add(l.wick, V3(-sin(tilt), -cos(tilt), 0), up), spot = K.spot(point)
        var fc = fireColors
        if kit.isMatch {
            // 木头烧的火，根上没有那么蓝
            fc.root = K.mul(fc.root, 0.30)
        }

        // 举起来看：左上方打一盏灯照着烟；火打着了，就换成火照着它
        let studio = K.ss(0, 1, max(raised.x, raised.y)), other: Double = studio * (1 - min(1, flame * 1.5))
        let lamp = K.add(K.add(q.tip, q.axis, -q.left / 2), V3(-5.5, -6, -9.5), 1)

        let view = outside(ember: ember, fire: fire, color: fc.light, spot: spot, studio: studio)
        let newest = MyWindows.all[max(0, view.lit - 1) % MyWindows.count]
        let window = V3(newest.x, newest.y, fresh * (1 + 0.10 * sin(time * 1.9)))
        let isEnding = phase == .ending
        let fade: Double = isEnding ? 0.75 : 0.30 + 0.65 * thin
        let wide: Double = K.clamp(0.4 + 0.6 * plume.spread, 0.6, 1.5)
        // 吐得又宽又慢的，一处就淡一点：一口烟就那么多，摊开了自然薄
        let much: Double = puff * 13 * kit.cigarette.puff * plume.dense * min(1, plume.power / wide)
        let exposure: Double = 1.32 * light * (1 - 0.20 * flame) * (1 - 0.06 * draw)
        // 屋里的光：没点着的时候烟和打火机整个摆在眼前，要看得清；火着了就让给火
        let fill = K.mul(K.mix(V3(0.92, 0.92, 0.94), V3(0.98, 0.98, 1), studio), 1 - 0.42 * flame)
        let lift = K.mul(V3(0.42, 0.41, 0.415), (1 - closeness) * (1 - 0.35 * flame) * (1 - studio))
        return Frame(
            hold: q, grip: l, hasLighter: lifted > 0.001 || raised.y > 0,
            matches: kit.isMatch ? matches(wild) : nil, view: view, window: window,
            ember: ember, smokeRoot: smokeRoot, flame: V4(f.x, f.y, tall, tilt), bend: bend, shine: shine,
            foot: kit.isMatch ? 1 : 0,
            flamePoint: point, flameSpot: spot, fire: fire, colors: fc, flameTime: ft,
            lamp: K.mix(point, lamp, other), lampColor: K.mix(fc.light, V3(15, 14.6, 14.9), other),
            lampPower: K.mix(fire, 1, other), studio: studio, ash: isLit ? ash : 0.45 * embers, draw: draw,
            heat: isLit ? heat : 0.5 * embers,
            isLit: isLit ? 1 : max(K.ss(0.2, 1, catching) * 0.6, embers), lid: lid, wheel: wheel,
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
        v.lean = lean + glance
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
        v.glimmers = glimmers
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

import SwiftUI

/// 画打火机（各类）、火（火苗、喷火、电弧）和打出来的火星。「抽一根」的 ScenePainter 叫它画，选款面板里的小样也用它。
///
/// 翻盖的打火机和它的火苗照抄原型（prototype/proto.js「画」一节的 drawLighter、drawFlame、drawSparks），
/// 颜色和数字都是原型里的，改的时候两边一起改。别的几类、火的颜色、点着那一下的闪光是这边先做的。
/// 画法只看配方里的样子（LighterSpec 的 body、flame，LighterLook 的颜色），不看是哪一款。
/// 坐标是原型画面的单位，调用的地方先缩放好。只读 Lighter 的数，不改它。
struct LighterPainter {
    let lighter: Lighter
    let tuning: Tuning
    let time: Double
    /// 机身平时待的地方（火柴盒就摆在这）。
    let dock: Vec

    private var spec: LighterSpec { lighter.spec }
    private var look: LighterLook { tuning.lighterLook }

    /// 一类打火机合着的时候占多大地方（原点在机身上沿的中点；火柴是火柴盒上沿的中点，火柴插在盒子里）。
    /// 选款面板画小样的时候照这个缩放。
    static func bounds(for spec: LighterSpec) -> CGRect {
        if spec.body == .matchbox {
            return CGRect(x: -52, y: -62, width: 114, height: 124)
        }
        let extra: Double = spec.body == .torch ? 10 : 0
        return CGRect(x: -spec.width / 2 - 5, y: -spec.top - 6, width: spec.width + 10 + extra,
                      height: spec.top + 6 + spec.height + 3)
    }

    // MARK: - 机身

    func drawBody(_ context: GraphicsContext) {
        switch spec.body {
        case .flip: drawFlip(context)
        case .plastic: drawPlastic(context)
        case .torch: drawTorch(context)
        case .arc: drawArcLighter(context)
        case .matchbox: drawMatches(context)
        }
    }

    /// 机身的坐标：原点在机身上沿的中点，拖得快的时候跟着歪一点。
    private func bodyFrame(_ context: GraphicsContext) -> GraphicsContext {
        var c = context
        c.translateBy(x: lighter.x, y: lighter.y)
        c.rotate(by: .radians(Noise.clamp(lighter.sway * 0.00035, -0.1, 0.1)))
        return c
    }

    /// 内胆上的通风孔在哪（原型里的 HOLES）。
    private static let holes: [Vec] = [
        Vec(x: -21, y: -33), Vec(x: -10, y: -33), Vec(x: 1, y: -33),
        Vec(x: -21, y: -20), Vec(x: -10, y: -20), Vec(x: 1, y: -20), Vec(x: 12, y: -20),
    ]

    /// 翻盖的打火机：盖子开了才看得见的内胆、棉芯、火轮，然后是机身、盖子、铰链（原型的 drawLighter）。
    private func drawFlip(_ context: GraphicsContext) {
        let width = spec.width, height = spec.height, lid = spec.lidHeight
        let half = width / 2
        let warm = lighter.flame
        // 外壳的颜色照配方里的外观；盖子比机身暗一点点（原型里两组颜色就差这么多）
        let metal = look.metal.count == 6 ? look.metal : LighterLook().metal
        let places: [Double] = [0, 0.12, 0.3, 0.52, 0.76, 1]
        var bodyStops: [Gradient.Stop] = [], lidStops: [Gradient.Stop] = []
        for index in 0..<6 {
            bodyStops.append(stop(places[index], Color(hex: metal[index])))
            lidStops.append(stop(places[index], tone(metal[index], by: -6)))
        }

        let c = bodyFrame(context)

        if lighter.open > 0.03 {
            let insert = rounded(-30, -46, 60, 52, top: 4, bottom: 0)
            c.fill(insert, with: horizontal(-30, 30, [
                stop(0, Color(hex: 0x4A4C50)), stop(0.2, Color(hex: 0xA9ABB0)), stop(0.45, Color(hex: 0xD4D5D8)),
                stop(0.7, Color(hex: 0x8F9196)), stop(1, Color(hex: 0x45474B)),
            ]))
            var holes = Path()
            for hole in LighterPainter.holes {
                holes.addEllipse(in: box(hole.x - 3.1, hole.y - 3.1, 6.2, 6.2))
            }
            c.fill(holes, with: .color(rgba(10, 10, 12, 0.85)))
            // 棉芯，顶上烧黑了
            c.fill(rounded(-8.5, -55, 5, 10, top: 1.5, bottom: 1.5), with: .color(Color(hex: 0xD9CCB0)))
            c.fill(rounded(-8.5, -56, 5, 3.5, top: 1.2, bottom: 1.2), with: .color(Color(hex: 0x2B2118)))

            // 火轮：一圈细齿，搓的时候转一下
            var wheel = c
            wheel.translateBy(x: spec.striker.x, y: spec.striker.y)
            wheel.fill(circle(0, 0, 11), with: .color(Color(hex: 0x2E3035)))
            wheel.rotate(by: .radians(lighter.wheelRotation))
            var teeth = Path()
            for index in 0..<18 {
                let angle: Double = Double(index) / 18 * 2 * Double.pi
                let dx: Double = cos(angle), dy: Double = sin(angle)
                teeth.move(to: point(dx * 7.5, dy * 7.5))
                teeth.addLine(to: point(dx * 11, dy * 11))
            }
            wheel.stroke(teeth, with: .color(rgba(190, 195, 205, 0.55)), lineWidth: 1)
            wheel.fill(circle(0, 0, 3), with: .color(Color(hex: 0x83868D)))

            if warm > 0.01 {
                // 火光映在内胆上
                var lit = c
                lit.blendMode = .plusLighter
                lit.fill(insert, with: .radialGradient(
                    Gradient(stops: [stop(0, rgba(255, 160, 70, 0.4 * warm)), stop(1, rgba(255, 160, 70, 0))]),
                    center: point(-6, -50), startRadius: 0, endRadius: 62))
            }
        }

        // 机身：拉丝的金属，上亮下暗
        let body = rounded(-half, 0, width, height, top: 2, bottom: 8)
        c.fill(body, with: horizontal(-half, half, bodyStops))
        drawBrushed(c, in: body, left: -half, width: width, top: 0, height: height)
        drawPattern(c, in: body, isLid: false, half: half)
        c.fill(body, with: vertical(0, height, [stop(0, rgba(255, 255, 255, 0.10)), stop(1, rgba(0, 0, 0, 0.34))]))
        drawSheen(c, in: body, left: -half, width: width, top: 0, height: height)
        // 底板：离底下一小截有一道接缝
        c.fill(rect(-half + 1.5, height - 9, width - 3, 0.9), with: .color(rgba(0, 0, 0, 0.32)))
        c.fill(rect(-half + 1.5, height - 8.1, width - 3, 0.7), with: .color(rgba(255, 255, 255, 0.14)))
        c.stroke(body, with: .color(rgba(0, 0, 0, 0.35)), lineWidth: 0.8)
        var rim = Path()
        rim.move(to: point(-half + 2, 1))
        rim.addLine(to: point(half - 2, 1))
        c.stroke(rim, with: .color(rgba(255, 255, 255, 0.28)), lineWidth: 1)

        // 盖子，绕左上角的铰链往左翻开
        var top = c
        top.translateBy(x: -half, y: 0)
        top.rotate(by: .radians(-lighter.open * 1.98))
        let cover = rounded(0, -lid, width, lid, top: 8, bottom: 2)
        top.fill(cover, with: horizontal(0, width, lidStops))
        drawBrushed(top, in: cover, left: 0, width: width, top: -lid, height: lid)
        // 花纹用机身的那套坐标（原点在机身上沿的中点），合上盖子以后是连着的
        var face = top
        face.translateBy(x: half, y: 0)
        drawPattern(face, in: rounded(-half, -lid, width, lid, top: 8, bottom: 2), isLid: true, half: half)
        top.fill(cover, with: vertical(-lid, 0, [stop(0, rgba(255, 255, 255, 0.16)), stop(1, rgba(0, 0, 0, 0.12))]))
        drawSheen(top, in: cover, left: 0, width: width, top: -lid, height: lid)
        // 盖顶是圆的：上沿一道亮
        top.fill(rounded(5, -lid + 1.5, width - 10, 4, top: 2, bottom: 2), with: .color(rgba(255, 255, 255, 0.14)))
        top.stroke(cover, with: .color(rgba(0, 0, 0, 0.35)), lineWidth: 0.8)
        var seam = Path()
        seam.move(to: point(1, -0.5))
        seam.addLine(to: point(width - 1, -0.5))
        top.stroke(seam, with: .color(rgba(0, 0, 0, 0.4)), lineWidth: 1)

        // 铰链：三节圆筒，上下两节在机身上，中间一节连着盖子
        let knuckle = horizontal(-half - 2.5, -half + 2.5, [
            stop(0, tone(metal[0], by: -30)), stop(0.45, tone(metal[2], by: -50)), stop(1, tone(metal[0], by: -22)),
        ])
        for y in [-7.0, -2.3, 2.4] {
            c.fill(rounded(-half - 2.5, y, 5, 4.4, top: 1.8, bottom: 1.8), with: knuckle)
            c.fill(rect(-half - 2.5, y + 4.4, 5, 0.5), with: .color(rgba(0, 0, 0, 0.45)))
        }
    }

    /// 拉丝：一道道极细的竖纹，亮的暗的错开，长短不一。c 只画在 shape 里面。
    /// 翻盖的原型里没有，Swift 这边加的（合着的时候它是人第一眼看到的东西，平平一块灰像假的）。
    private func drawBrushed(_ c: GraphicsContext, in shape: Path, left: Double, width: Double, top: Double,
                             height: Double) {
        var face = c
        face.clip(to: shape)
        var light = Path()
        var dark = Path()
        var x: Double = left + 0.6
        var index = 0.0
        while x < left + width {
            let from: Double = top + Noise.hash(index * 1.9 + 3) * height * 0.35
            let to: Double = top + height - Noise.hash(index * 2.7 + 5) * height * 0.35
            if Noise.hash(index * 3.3 + 1) > 0.5 {
                light.move(to: point(x, from))
                light.addLine(to: point(x, to))
            } else {
                dark.move(to: point(x, from))
                dark.addLine(to: point(x, to))
            }
            x += 0.8 + Noise.hash(index * 4.1 + 2) * 1.3
            index += 1
        }
        face.stroke(light, with: .color(rgba(255, 255, 255, 0.08)), lineWidth: 0.5)
        face.stroke(dark, with: .color(rgba(0, 0, 0, 0.09)), lineWidth: 0.5)
    }

    /// 一道斜着的反光（照着周围的光），金属才像金属。c 只画在 shape 里面。
    private func drawSheen(_ c: GraphicsContext, in shape: Path, left: Double, width: Double, top: Double,
                           height: Double) {
        var face = c
        face.clip(to: shape)
        face.blendMode = .plusLighter
        let band = Gradient(stops: [
            stop(0, rgba(255, 255, 255, 0)), stop(0.38, rgba(255, 255, 255, 0)), stop(0.47, rgba(255, 255, 255, 0.1)),
            stop(0.52, rgba(255, 255, 255, 0.04)), stop(0.6, rgba(255, 255, 255, 0)), stop(1, rgba(255, 255, 255, 0)),
        ])
        face.fill(shape, with: .linearGradient(band, startPoint: point(left, top),
                                               endPoint: point(left + width, top + height * 0.8)))
    }

    /// 刻在外壳上的花纹。c 的原点在机身上沿的中点；只画在 shape 里面（机身，或者盖子）。
    private func drawPattern(_ c: GraphicsContext, in shape: Path, isLid: Bool, half: Double) {
        guard look.pattern != .plain else { return }
        var face = c
        face.clip(to: shape)
        let ink = Color(hex: look.ink)
        // 机身在原点下面，盖子在上面；线画得比外壳长一点，反正出不了 shape
        let from: Double = -spec.lidHeight - 4, to: Double = spec.height + 4
        switch look.pattern {
        case .plain:
            break
        case .stripes:
            var lines = Path()
            var lineX: Double = -half + 4.5
            while lineX < half - 2 {
                lines.move(to: point(lineX, from))
                lines.addLine(to: point(lineX, to))
                lineX += 5
            }
            // 每条线右边带一道亮边，看着像刻进去的
            var bright = face
            bright.translateBy(x: 1, y: 0)
            bright.stroke(lines, with: .color(rgba(255, 255, 255, 0.22)), lineWidth: 0.7)
            face.stroke(lines, with: .color(ink.opacity(0.6)), lineWidth: 1)
        case .diamonds:
            // 两组斜线交出菱形格
            var lines = Path()
            let slope = 1.6
            var cut: Double = from - slope * half
            while cut < to + slope * half {
                lines.move(to: point(-half, cut - slope * half))
                lines.addLine(to: point(half, cut + slope * half))
                lines.move(to: point(-half, cut + slope * half))
                lines.addLine(to: point(half, cut - slope * half))
                cut += 24
            }
            face.stroke(lines, with: .color(ink.opacity(0.85)), lineWidth: 0.8)
        case .flame:
            // 只刻在机身正中，盖子上没有
            if isLid { return }
            let flame = Self.flameEmblem(scale: 1, at: Vec(x: 0, y: 0))
            var bright = face
            bright.translateBy(x: 0.8, y: 0.8)
            bright.stroke(flame, with: .color(rgba(255, 255, 255, 0.4)), lineWidth: 0.9)
            face.stroke(flame, with: .color(ink.opacity(0.9)), lineWidth: 1.5)
        }
    }

    /// 一朵火苗的花样（外面一圈、里面一圈）：scale 1 的时候从 y 24 到 84，宽 30（翻盖机身上刻的那一朵）。
    private static func flameEmblem(scale s: Double, at o: Vec) -> Path {
        func p(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: o.x + x * s, y: o.y + y * s)
        }
        var flame = Path()
        flame.move(to: p(0, 24))
        flame.addCurve(to: p(15, 63), control1: p(4, 39), control2: p(17, 45))
        flame.addCurve(to: p(0, 84), control1: p(14, 76), control2: p(8, 84))
        flame.addCurve(to: p(-15, 63), control1: p(-8, 84), control2: p(-14, 76))
        flame.addCurve(to: p(0, 24), control1: p(-17, 47), control2: p(-2, 43))
        flame.closeSubpath()
        flame.move(to: p(1, 49))
        flame.addCurve(to: p(7, 68), control1: p(3, 57), control2: p(8, 60))
        flame.addCurve(to: p(0, 78), control1: p(6, 74), control2: p(3, 78))
        flame.addCurve(to: p(-6, 68), control1: p(-3, 78), control2: p(-6, 74))
        flame.addCurve(to: p(1, 49), control1: p(-7, 61), control2: p(0, 58))
        flame.closeSubpath()
        return flame
    }

    /// 塑料的一次性打火机：半透明的壳，里面的液体跟着晃；顶上金属罩、喷嘴、压杆、火轮。
    private func drawPlastic(_ context: GraphicsContext) {
        let c = bodyFrame(context)
        let width = spec.width, height = spec.height, half = width / 2
        let tint = look.metal.count == 6 ? look.metal : LighterSkin.plasticRed.look.metal
        let chrome = LighterLook().metal

        // 壳里面：透过半透明的塑料看进去是暗的
        let shell = rounded(-half, 0, width, height, top: 6, bottom: 14)
        c.fill(shell, with: .color(rgba(6, 6, 8, 0.62)))

        // 液体：液面跟着打火机晃，晃起来有一点波纹
        var inside = c
        inside.clip(to: rounded(-half + 3, 3, width - 6, height - 10, top: 4, bottom: 11))
        let surface: Double = height * 0.4
        let tilt: Double = tan(lighter.slosh) * half
        // 波纹看的是液面离它该停的地方还差多少：手机歪着、液面停稳了，就只剩一点点
        let stir: Double = min(1, abs(lighter.slosh - lighter.sloshRest) * 6 + 0.12)
        var level: [CGPoint] = []
        for index in 0...10 {
            let u = Double(index) / 10
            let ripple: Double = 0.9 * sin(u * 9 + time * 5) * stir
            level.append(point(-half + width * u, surface + tilt * (1 - 2 * u) + ripple))
        }
        var liquid = Path()
        liquid.move(to: level[0])
        for corner in level.dropFirst() {
            liquid.addLine(to: corner)
        }
        liquid.addLine(to: point(half, height))
        liquid.addLine(to: point(-half, height))
        liquid.closeSubpath()
        inside.fill(liquid, with: horizontal(-half, half, metalStops(tint, shift: -36, alpha: 0.8)))
        var meniscus = Path()
        meniscus.addLines(level)
        inside.stroke(meniscus, with: .color(rgba(255, 255, 255, 0.4)), lineWidth: 1)
        // 中间那根细管，从喷嘴一直通到底
        var tube = Path()
        tube.move(to: point(-4, -2))
        tube.addLine(to: point(-4, height - 16))
        inside.stroke(tube, with: .color(rgba(255, 255, 255, 0.16)), lineWidth: 2.2)

        // 塑料的颜色，高光：左边一道竖的，右边边上一道细的
        c.fill(shell, with: horizontal(-half, half, metalStops(tint, alpha: 0.52)))
        c.fill(rounded(-half + 5, 8, 5, height - 22, top: 2.5, bottom: 2.5), with: vertical(8, height - 14, [
            stop(0, rgba(255, 255, 255, 0.45)), stop(1, rgba(255, 255, 255, 0.06)),
        ]))
        c.fill(rect(half - 6, 12, 1.6, height - 30), with: .color(rgba(255, 255, 255, 0.2)))
        // 底下一圈厚一点的塑料
        c.fill(rounded(-half, height - 10, width, 10, top: 0, bottom: 14), with: .color(rgba(0, 0, 0, 0.3)))
        c.stroke(shell, with: .color(rgba(255, 255, 255, 0.14)), lineWidth: 0.8)

        // 顶上的金属罩，左边几道通风口
        let hood = rounded(-half + 1.5, -24, width - 3, 27, top: 7, bottom: 1)
        c.fill(hood, with: horizontal(-half, half, metalStops(chrome)))
        c.fill(hood, with: vertical(-24, 3, [stop(0, rgba(255, 255, 255, 0.2)), stop(1, rgba(0, 0, 0, 0.28))]))
        var slots = Path()
        for index in 0..<3 {
            slots.addRoundedRect(in: box(-18 + Double(index) * 6, -19, 3, 12), cornerSize: CGSize(width: 1.5, height: 1.5))
        }
        c.fill(slots, with: .color(rgba(12, 12, 14, 0.85)))
        // 喷嘴
        c.fill(rounded(-8, -33, 6, 10, top: 1.5, bottom: 0), with: horizontal(-8, -2, metalStops(chrome, shift: -30)))
        // 压杆：按着出气的时候往下压一点
        let press: Double = lighter.isLit ? 2 : 0
        var lever = Path()
        lever.move(to: point(-11, -15 + press))
        lever.addLine(to: point(-3, -15 + press))
        lever.addLine(to: point(1, -11 + press))
        lever.addLine(to: point(22, -11 + press))
        lever.addLine(to: point(22, -3 + press))
        lever.addLine(to: point(-11, -3 + press))
        lever.closeSubpath()
        c.fill(lever, with: .color(Color(hex: look.accent ?? 0x2A2A2E)))
        c.fill(lever, with: vertical(-15, -3, [stop(0, rgba(255, 255, 255, 0.28)), stop(1, rgba(0, 0, 0, 0.3))]))
        drawWheel(c, at: spec.striker, radius: 9)
        flameLight(c, at: Vec(x: spec.flameRoot.x, y: spec.flameRoot.y + 8), radius: 44)
    }

    /// 防风打火机：方头方脑的金属机身（四角斜切），下半截防滑纹，侧面一个大按钮，往上收成喷嘴和一截防风罩。
    private func drawTorch(_ context: GraphicsContext) {
        let c = bodyFrame(context)
        let width = spec.width, height = spec.height, half = width / 2
        let metal = look.metal.count == 6 ? look.metal : LighterLook().metal
        let ink = Color(hex: look.ink)
        let accent = look.accent ?? 0xD0352E
        let chrome = LighterLook().metal

        // 侧面的大按钮（从机身后面伸出来）；火开着的时候是按下去锁着的
        let pressed: Double = lighter.isLit ? 4 : 0
        let buttonX: Double = half - 6 - pressed
        let button = rounded(buttonX, 12, 13, 32, top: 5, bottom: 5)
        c.fill(button, with: horizontal(buttonX, buttonX + 13, [
            stop(0, tone(accent, by: -50)), stop(0.45, tone(accent, by: 30)), stop(1, tone(accent, by: -30)),
        ]))
        var ridges = Path()
        for index in 0..<4 {
            let ridgeY: Double = 18 + Double(index) * 6
            ridges.move(to: point(buttonX + 8, ridgeY))
            ridges.addLine(to: point(buttonX + 12, ridgeY))
        }
        c.stroke(ridges, with: .color(rgba(0, 0, 0, 0.35)), lineWidth: 1)

        // 脖子：往上收窄到喷嘴
        var neck = Path()
        neck.move(to: point(-17, 1))
        neck.addLine(to: point(17, 1))
        neck.addLine(to: point(9, -22))
        neck.addLine(to: point(-9, -22))
        neck.closeSubpath()
        c.fill(neck, with: horizontal(-17, 17, metalStops(metal, shift: -16)))
        c.fill(neck, with: vertical(-22, 1, [stop(0, rgba(255, 255, 255, 0.12)), stop(1, rgba(0, 0, 0, 0.3))]))
        // 防风罩：顶上一截带孔的圆筒，喷嘴口在最上面
        let cap = rounded(-10, -36, 20, 15, top: 2, bottom: 2)
        c.fill(cap, with: horizontal(-10, 10, metalStops(chrome, shift: -8)))
        var vents = Path()
        for index in 0..<3 {
            vents.addEllipse(in: box(-6.6 + Double(index) * 5, -30.5, 3.2, 3.2))
        }
        c.fill(vents, with: .color(rgba(10, 10, 12, 0.9)))
        c.fill(Path(ellipseIn: box(-5, -37.5, 10, 3)), with: .color(rgba(8, 8, 10, 0.95)))

        // 机身
        var body = Path()
        body.move(to: point(-half + 7, 0))
        body.addLine(to: point(half - 7, 0))
        body.addLine(to: point(half, 7))
        body.addLine(to: point(half, height - 9))
        body.addLine(to: point(half - 9, height))
        body.addLine(to: point(-half + 9, height))
        body.addLine(to: point(-half, height - 9))
        body.addLine(to: point(-half, 7))
        body.closeSubpath()
        c.fill(body, with: horizontal(-half, half, metalStops(metal)))
        c.fill(body, with: vertical(0, height, [
            stop(0, rgba(255, 255, 255, 0.16)), stop(0.45, rgba(255, 255, 255, 0)), stop(1, rgba(0, 0, 0, 0.36)),
        ]))
        c.stroke(body, with: .color(rgba(255, 255, 255, 0.16)), lineWidth: 1)
        // 防滑纹：下半截一道道横槽，槽下面一道亮边
        var grooves = Path()
        var grooveY = 56.0
        while grooveY < height - 13 {
            grooves.addRect(box(-half + 6, grooveY, width - 12, 1.8))
            grooveY += 5.5
        }
        c.fill(grooves, with: .color(ink.opacity(0.6)))
        var shine = c
        shine.translateBy(x: 0, y: 1.8)
        shine.fill(grooves, with: .color(rgba(255, 255, 255, 0.08)))
        // 气窗：看得见里面还剩多少气
        c.fill(rounded(-half + 7, 14, 7, 30, top: 3.5, bottom: 3.5), with: .color(rgba(8, 10, 14, 0.92)))
        c.fill(rounded(-half + 8, 25, 5, 18, top: 2, bottom: 2.5), with: vertical(25, 43, [
            stop(0, rgba(130, 200, 255, 0.85)), stop(1, rgba(40, 90, 200, 0.9)),
        ]))
        // 锁扣
        c.fill(rounded(-6, 6, 12, 5, top: 2.5, bottom: 2.5), with: .color(ink.opacity(0.75)))
        flameLight(c, at: Vec(x: 0, y: -30), radius: 40)
    }

    /// 电弧打火机：细长的机身，正面一个椭圆的按钮、四个电量灯，底下充电口；
    /// 顶盖绕左上角翻开，里面是陶瓷底座和两根带尖的电极。
    private func drawArcLighter(_ context: GraphicsContext) {
        let c = bodyFrame(context)
        let width = spec.width, height = spec.height, half = width / 2, lid = spec.lidHeight
        let metal = look.metal.count == 6 ? look.metal : LighterLook().metal
        let accent = look.accent ?? 0x37E0FF
        let on = min(1, lighter.flame)

        if lighter.open > 0.03 {
            let seat = rounded(-18, -8, 36, 9, top: 3, bottom: 0)
            c.fill(seat, with: horizontal(-18, 18, [
                stop(0, Color(hex: 0x9C978C)), stop(0.35, Color(hex: 0xF1EDE4)), stop(1, Color(hex: 0x8F8A80)),
            ]))
            var posts = Path()
            for side in [-1.0, 1.0] {
                let postX: Double = 13 * side
                posts.addRect(box(postX - 1.6, -31, 3.2, 24))
                for prongY in [-27.0, -11.0] {
                    posts.addRect(box(min(postX, postX - 5 * side), prongY - 1, 5, 2))
                }
            }
            c.fill(posts, with: horizontal(-15, 15, metalStops(LighterLook().metal)))
            if on > 0.02 {
                var tips = c
                tips.blendMode = .plusLighter
                for tip in Self.electrodes {
                    tips.fill(circle(tip.x, tip.y, 2.4), with: .color(rgba(255, 255, 255, 0.9 * on)))
                }
            }
        }

        let body = rounded(-half, 0, width, height, top: 3, bottom: 9)
        c.fill(body, with: horizontal(-half, half, metalStops(metal)))
        c.fill(body, with: vertical(0, height, [stop(0, rgba(255, 255, 255, 0.12)), stop(1, rgba(0, 0, 0, 0.3))]))
        var rim = Path()
        rim.move(to: point(-half + 2, 1))
        rim.addLine(to: point(half - 2, 1))
        c.stroke(rim, with: .color(rgba(255, 255, 255, 0.24)), lineWidth: 1)
        // 正面的按钮，电弧着着的时候一圈亮
        let center = spec.striker
        let button = Path(ellipseIn: box(center.x - 8, center.y - 12, 16, 24))
        c.fill(button, with: horizontal(center.x - 8, center.x + 8, metalStops(metal, shift: -22)))
        c.stroke(button, with: .color(Color(hex: accent).opacity(0.35 + 0.65 * on)), lineWidth: 1.2)
        if on > 0.02 {
            drawGlow(c, at: center, radius: 20, blend: .plusLighter, stops: [
                stop(0, Color(hex: accent).opacity(0.3 * on)), stop(1, Color(hex: accent).opacity(0)),
            ])
        }
        // 电量灯：三格亮
        for index in 0..<4 {
            let lampX: Double = -7.5 + Double(index) * 5
            c.fill(circle(lampX, height - 17, 1.3), with: .color(Color(hex: accent).opacity(index < 3 ? 0.9 : 0.25)))
        }
        c.fill(rounded(-6, height - 5.5, 12, 3, top: 1.5, bottom: 1.5), with: .color(rgba(5, 5, 6, 0.9)))

        // 顶盖，绕左上角往左翻开
        var top = c
        top.translateBy(x: -half, y: 0)
        top.rotate(by: .radians(-lighter.open * 1.98))
        let cover = rounded(0, -lid, width, lid, top: 7, bottom: 1)
        top.fill(cover, with: horizontal(0, width, metalStops(metal, shift: -6)))
        top.fill(cover, with: vertical(-lid, 0, [stop(0, rgba(255, 255, 255, 0.16)), stop(1, rgba(0, 0, 0, 0.12))]))
        var seam = Path()
        seam.move(to: point(1, -0.5))
        seam.addLine(to: point(width - 1, -0.5))
        top.stroke(seam, with: .color(rgba(0, 0, 0, 0.4)), lineWidth: 1)
        c.fill(rounded(-half - 2, -5, 4, 10, top: 2, bottom: 2), with: .color(tone(metal[0], by: -10)))
    }

    /// 电弧打火机的四个电极尖（机身坐标）：左上连右下、左下连右上，交叉在正中间。
    private static let electrodes: [Vec] = [
        Vec(x: -8, y: -27), Vec(x: 8, y: -11), Vec(x: -8, y: -11), Vec(x: 8, y: -27),
    ]

    /// 火柴：火柴盒摆在那（顶上露出一排火柴头，右边是擦皮），手上那一根插在盒子里的时候画在盒子后面。
    private func drawMatches(_ context: GraphicsContext) {
        var c = context
        c.translateBy(x: dock.x, y: dock.y)
        let rest = Vec(x: dock.x + spec.restOffset.x, y: dock.y + spec.restOffset.y)
        let dx: Double = lighter.x - rest.x, dy: Double = lighter.y - rest.y
        let inBox = !lighter.isLit && lighter.spent == 0 && (dx * dx + dy * dy).squareRoot() < 1.5
        drawBoxBack(c)
        if inBox {
            drawMatch(context)
        }
        drawBoxFront(c)
        if !inBox {
            drawMatch(context)
        }
    }

    /// 火柴盒顶上：抽屉推出来一截，露出一排火柴头。
    private func drawBoxBack(_ c: GraphicsContext) {
        let half = spec.width / 2
        let tray = rect(-half + 4, -10, spec.width - 8, 11)
        c.fill(tray, with: .color(Color(hex: 0xB89C6E)))
        c.fill(tray, with: vertical(-10, 1, [stop(0, rgba(0, 0, 0, 0.1)), stop(1, rgba(0, 0, 0, 0.45))]))
        let accent = look.accent ?? 0x7E1712
        for index in 0..<9 {
            let headX: Double = -half + 11 + Double(index) * 9.3
            let head = Path(ellipseIn: box(headX - 3.2, -13.5, 6.4, 7.2))
            c.fill(head, with: .radialGradient(Gradient(stops: [
                stop(0, tone(accent, by: 55)), stop(0.6, Color(hex: accent)), stop(1, tone(accent, by: -45)),
            ]), center: point(headX - 1, -11.5), startRadius: 0, endRadius: 5))
        }
    }

    /// 火柴盒的正面（印着边框和一朵火苗）和右边的擦皮。
    private func drawBoxFront(_ c: GraphicsContext) {
        let width = spec.width, height = spec.height, half = width / 2
        let paper = look.metal.count == 6 ? look.metal : LighterSkin.matchRed.look.metal
        let ink = Color(hex: look.ink)

        // 擦皮：盒子右边的侧面，一层粗粗的砂
        var side = Path()
        side.move(to: point(half, 1))
        side.addLine(to: point(half + 10, -5))
        side.addLine(to: point(half + 10, height - 6))
        side.addLine(to: point(half, height))
        side.closeSubpath()
        c.fill(side, with: .color(Color(hex: 0x3B2420)))
        var grit = Path()
        var dark = Path()
        for index in 0..<80 {
            let n = Double(index)
            let gx: Double = half + 1 + Noise.hash(n) * 8.4
            let gy: Double = -2 + Noise.hash(n + 50) * (height - 2)
            if Noise.hash(n + 9) > 0.5 {
                grit.addRect(box(gx, gy, 1, 1))
            } else {
                dark.addRect(box(gx, gy, 1.2, 1.2))
            }
        }
        var onSide = c
        onSide.clip(to: side)
        onSide.fill(grit, with: .color(rgba(150, 110, 90, 0.55)))
        onSide.fill(dark, with: .color(rgba(10, 6, 5, 0.6)))
        onSide.fill(side, with: horizontal(half, half + 10, [stop(0, rgba(0, 0, 0, 0.4)), stop(1, rgba(255, 255, 255, 0.06))]))

        // 正面
        let face = rounded(-half, 0, width, height, top: 2, bottom: 3)
        c.fill(face, with: horizontal(-half, half, metalStops(paper)))
        c.fill(face, with: vertical(0, height, [stop(0, rgba(255, 255, 255, 0.1)), stop(1, rgba(0, 0, 0, 0.25))]))
        c.stroke(rounded(-half + 5, 5, width - 10, height - 10, top: 2, bottom: 2), with: .color(ink.opacity(0.85)),
                 lineWidth: 1.2)
        c.stroke(rounded(-half + 8, 8, width - 16, height - 16, top: 1, bottom: 1), with: .color(ink.opacity(0.45)),
                 lineWidth: 0.6)
        let middle: Double = height / 2
        c.stroke(circle(0, middle, 13), with: .color(ink), lineWidth: 1.3)
        c.fill(Self.flameEmblem(scale: 0.32, at: Vec(x: 0, y: middle - 17.6)), with: .color(ink))
        c.fill(rect(-half + 13, middle - 0.6, 18, 1.2), with: .color(ink.opacity(0.8)))
        c.fill(rect(half - 31, middle - 0.6, 18, 1.2), with: .color(ink.opacity(0.8)))
    }

    /// 手上那一根火柴：火柴棍、火柴头；划着了火柴头烧黑，火往下烧，烧过的一截是黑的。用过的慢慢淡掉。
    private func drawMatch(_ context: GraphicsContext) {
        let fade: Double = lighter.spent > 0 ? Noise.clamp(1 - (lighter.spent - 0.5) / 0.8, 0, 1) : 1
        let alpha: Double = fade * lighter.appear
        guard alpha > 0.01 else { return }
        var m = context
        m.opacity = alpha
        m.translateBy(x: lighter.x, y: lighter.y)
        let direction = Lighter.matchDirection
        m.rotate(by: .radians(atan2(direction.y, direction.x)))
        let length = Lighter.matchLength

        // 火柴棍：顺着棍子的方向是 x
        m.fill(rect(3, -2.3, length - 3, 4.6), with: vertical(-2.3, 2.3, [
            stop(0, Color(hex: 0xB98E57)), stop(0.4, Color(hex: 0xF0D9AC)), stop(1, Color(hex: 0xA77D49)),
        ]))
        // 烧黑的一截，正在烧的地方一圈红
        let used: Double = spec.burnTime > 0 ? Noise.clamp(lighter.burn / spec.burnTime, 0, 1) : 0
        let charred: Double = lighter.burn > 0 ? 4 + used * (length - 22) : 0
        if charred > 0 {
            m.fill(rect(2, -2.5, charred, 5), with: vertical(-2.5, 2.5, [
                stop(0, Color(hex: 0x15100D)), stop(0.5, Color(hex: 0x3A2C22)), stop(1, Color(hex: 0x120D0A)),
            ]))
            if lighter.isLit {
                var edge = m
                edge.blendMode = .plusLighter
                edge.fill(rect(charred - 1, -2.6, 4.5, 5.2), with: horizontal(charred - 1, charred + 3.5, [
                    stop(0, rgba(255, 160, 70, 0.95)), stop(1, rgba(255, 110, 30, 0)),
                ]))
            }
        }
        // 火柴头
        let head = Path(ellipseIn: box(-6, -4.3, 12, 8.6))
        if lighter.burn > 0 {
            m.fill(head, with: .color(Color(hex: 0x1B1512)))
            if lighter.isLit {
                var ember = m
                ember.blendMode = .plusLighter
                ember.fill(head, with: .radialGradient(Gradient(stops: [
                    stop(0, rgba(255, 170, 80, 0.8)), stop(1, rgba(255, 90, 20, 0)),
                ]), center: point(0, 0), startRadius: 0, endRadius: 6.5))
            }
        } else {
            let accent = look.accent ?? 0x7E1712
            m.fill(head, with: .radialGradient(Gradient(stops: [
                stop(0, tone(accent, by: 60)), stop(0.6, Color(hex: accent)), stop(1, tone(accent, by: -40)),
            ]), center: point(-1.5, -1.5), startRadius: 0, endRadius: 7))
        }
    }

    /// 火轮：钢的，一圈细齿，搓的时候转一下。c 在机身坐标里。
    private func drawWheel(_ c: GraphicsContext, at center: Vec, radius: Double) {
        var wheel = c
        wheel.translateBy(x: center.x, y: center.y)
        wheel.fill(circle(0, 0, radius), with: .color(Color(hex: 0x2E3035)))
        wheel.rotate(by: .radians(lighter.wheelRotation))
        var teeth = Path()
        for index in 0..<16 {
            let angle: Double = Double(index) / 16 * 2 * Double.pi
            let dx: Double = cos(angle), dy: Double = sin(angle)
            teeth.move(to: point(dx * radius * 0.66, dy * radius * 0.66))
            teeth.addLine(to: point(dx * radius, dy * radius))
        }
        wheel.stroke(teeth, with: .color(rgba(190, 195, 205, 0.6)), lineWidth: 1)
        wheel.fill(circle(0, 0, radius * 0.3), with: .color(Color(hex: 0x83868D)))
    }

    /// 火光映在机身上（喷嘴、罩子附近）。c 在机身坐标里。
    private func flameLight(_ c: GraphicsContext, at spot: Vec, radius: Double) {
        let warm = min(1, lighter.flame)
        guard warm > 0.01 else { return }
        let colors = flameColors(spec.flame, time: time)
        drawGlow(c, at: spot, radius: radius, blend: .plusLighter, stops: [
            stop(0, color(colors.glow, 0.45 * warm)), stop(1, color(colors.glowEdge)),
        ])
    }

    // MARK: - 火

    /// 这种火这一刻的几层颜色：平常照选的那一种；「变了颜色的火」出来的时候换成另一种（Lighter.strange 是换过去几成）。
    private func flameColors(_ style: LighterSpec.Flame, time: Double) -> FlameColors {
        let usual = tuning.flameTint.colors(for: style, time: time)
        guard lighter.strange > 0, let stranger = tuning.flameTint.stranger else { return usual }
        return usual.mixed(with: stranger.colors(for: style, time: time), share: lighter.strange)
    }

    /// 火：点着那一下先闪一下，然后是火苗（翻盖、塑料、火柴）、喷火（防风）或者电弧。
    func drawFlame(_ context: GraphicsContext) {
        drawFlash(context)
        switch spec.flame {
        case .soft: drawSoftFlame(context)
        case .jet: drawJet(context)
        case .arc: drawPlasma(context)
        }
    }

    /// 打着的那一下：整个画面亮一下，很快退掉（原型里还没有）。
    private func drawFlash(_ context: GraphicsContext) {
        let flash = lighter.flash
        guard flash > 0.02 else { return }
        let colors = flameColors(spec.flame, time: time)
        let spread: Double = 1 - flash
        drawGlow(context, at: lighter.flameBase, radius: 140 + 180 * spread, blend: .plusLighter, stops: [
            stop(0, color(colors.glow, 0.5 * flash)), stop(0.45, color(colors.glowMid, 0.25 * flash)),
            stop(1, color(colors.glowEdge)),
        ])
    }

    /// 手机拿歪了的时候火苗朝真的上面：把画布绕着火苗的根转过去（Lighter.flameTurn），火苗照原样画，长短粗细都不变。
    /// 手机竖直拿着就是原来的画布。原型里还没有。
    private func turned(_ context: GraphicsContext, around base: Vec) -> GraphicsContext {
        let turn = lighter.flameTurn
        guard turn != 0 else { return context }
        var c = context
        c.translateBy(x: base.x, y: base.y)
        c.rotate(by: .radians(-turn))
        c.translateBy(x: -base.x, y: -base.y)
        return c
    }

    /// 火苗：一团光晕，外焰，里面一层更亮的内焰。高矮粗细一直在抖，拖动的时候往后倒（原型的 drawFlame）。
    /// 火柴刚划着的那一下火苗冲得大，还多一团亮光。
    private func drawSoftFlame(_ context: GraphicsContext) {
        let k = lighter.flame
        guard k > 0.02 else { return }
        let base = lighter.flameBase
        let x = base.x, y = base.y
        // 手机拿歪了，火苗还是朝真的上面：画布绕着火苗的根转过去，下面照原样画
        let context = turned(context, around: base)
        let now = time
        let colors = flameColors(.soft, time: now)
        // 有风的时候抖得更凶（Lighter.flutter，没风是 1）
        let flicker: Double = tuning.flameFlicker * lighter.flutter
        let tall: Double = 1 + flicker * Noise.fbm(now * 8.3)
        let h: Double = tuning.flameHeight * k * tall
        let wide: Double = 1 + flicker * 0.5 * Noise.fbm(now * 6.1 + 50)
        let w: Double = tuning.flameWidth * (0.85 + 0.15 * k) * wide
        let wobble: Double = Noise.fbm(now * 5.2 + 20) * w * 1.5 * flicker
        let lean: Double = lighter.flameLean(tuning: tuning) + wobble

        drawGlow(context, at: Vec(x: x + lean * 0.4, y: y - h * 0.45), radius: h * 2.4, blend: .plusLighter, stops: [
            stop(0, color(colors.glow, colors.glow.a * k)), stop(0.4, color(colors.glowMid, colors.glowMid.a * k)),
            stop(1, color(colors.glowEdge)),
        ])
        if spec.ignition == .strike, lighter.isLit, lighter.burn < 0.6 {
            // 火柴头的火药一下子烧起来：一团白亮的光
            let burst: Double = 1 - lighter.burn / 0.6
            drawGlow(context, at: Vec(x: x, y: y - 4), radius: 18 + 26 * burst, blend: .plusLighter, stops: [
                stop(0, rgba(255, 250, 225, 0.75 * burst)), stop(0.4, color(colors.glow, 0.4 * burst)),
                stop(1, color(colors.glowEdge)),
            ])
        }

        // 一片火苗的形状：底下圆，尖朝上，sx、sy 是比外焰小多少
        func shape(_ sx: Double, _ sy: Double) -> Path {
            let ww: Double = w * sx, hh: Double = h * sy
            let tipX: Double = x + lean * sy, tipY: Double = y - hh
            let pull: Double = lean * 0.15
            var path = Path()
            path.move(to: point(x - ww * 0.5, y - 1))
            path.addCurve(to: point(tipX, tipY),
                          control1: point(x - ww * 0.95, y - hh * 0.38),
                          control2: point(tipX - ww * 0.22 + pull, tipY + hh * 0.3))
            path.addCurve(to: point(x + ww * 0.5, y - 1),
                          control1: point(tipX + ww * 0.22 + pull, tipY + hh * 0.3),
                          control2: point(x + ww * 0.95, y - hh * 0.38))
            path.addQuadCurve(to: point(x - ww * 0.5, y - 1), control: point(x, y + ww * 0.3))
            path.closeSubpath()
            return path
        }

        var outer = context
        outer.addFilter(.shadow(color: color(colors.halo), radius: 8))
        outer.fill(shape(1, 1), with: vertical(y, y - h, [
            stop(0, color(colors.root)), stop(0.16, color(colors.low)), stop(0.5, color(colors.mid)),
            stop(0.85, color(colors.high)), stop(1, color(colors.tip)),
        ]))
        context.fill(shape(0.52, 0.62), with: vertical(y, y - h * 0.62, [
            stop(0, color(colors.coreRoot)), stop(0.3, color(colors.core)), stop(1, color(colors.coreTip)),
        ]))
    }

    /// 喷火：从喷嘴笔直冲出来的一道细火，根上最亮，焰心是一截发白的短锥，往上一道道气流纹；几乎不晃。
    private func drawJet(_ context: GraphicsContext) {
        let k = min(1, lighter.flame)
        guard k > 0.02 else { return }
        let base = lighter.flameBase
        let x = base.x, y = base.y
        // 喷火只跟着重力偏一点（见 Lighter.flameTurn）
        let context = turned(context, around: base)
        let colors = flameColors(.jet, time: time)
        let flutter: Double = 1 + tuning.flameFlicker * lighter.flutter * Noise.fbm(time * 21)
        let h: Double = tuning.flameHeight * k * flutter
        let w: Double = tuning.flameWidth * (0.75 + 0.25 * k)
        let lean: Double = lighter.flameLean(tuning: tuning) + Noise.fbm(time * 13 + 7) * w * 0.25

        drawGlow(context, at: Vec(x: x + lean * 0.4, y: y - h * 0.4), radius: h * 1.7, blend: .plusLighter, stops: [
            stop(0, color(colors.glow, colors.glow.a * k)), stop(0.4, color(colors.glowMid, colors.glowMid.a * k)),
            stop(1, color(colors.glowEdge)),
        ])

        // 一根细长的纺锤：sx、sy 是比外面那一层小多少
        func spindle(_ sx: Double, _ sy: Double) -> Path {
            let ww: Double = w * sx, hh: Double = h * sy
            let tipX: Double = x + lean * sy, tipY: Double = y - hh
            var path = Path()
            path.move(to: point(x - ww * 0.42, y))
            path.addCurve(to: point(tipX, tipY),
                          control1: point(x - ww * 0.62, y - hh * 0.3),
                          control2: point(tipX - ww * 0.12, tipY + hh * 0.25))
            path.addCurve(to: point(x + ww * 0.42, y),
                          control1: point(tipX + ww * 0.12, tipY + hh * 0.25),
                          control2: point(x + ww * 0.62, y - hh * 0.3))
            path.addQuadCurve(to: point(x - ww * 0.42, y), control: point(x, y + ww * 0.25))
            path.closeSubpath()
            return path
        }

        var outer = context
        outer.blendMode = .plusLighter
        outer.addFilter(.shadow(color: color(colors.halo, 0.7), radius: 6))
        outer.fill(spindle(1, 1), with: vertical(y, y - h, [
            stop(0, color(colors.root, 0.95)), stop(0.12, color(colors.low, 0.88)), stop(0.45, color(colors.mid, 0.55)),
            stop(0.8, color(colors.high, 0.22)), stop(1, color(colors.tip, 0)),
        ]))
        var core = context
        core.blendMode = .plusLighter
        core.fill(spindle(0.6, 0.38), with: vertical(y, y - h * 0.38, [
            stop(0, color(colors.coreRoot, 0.95)), stop(0.35, color(colors.core, 1)), stop(1, color(colors.coreTip)),
        ]))
        core.fill(spindle(0.32, 0.18), with: vertical(y, y - h * 0.18, [
            stop(0, rgba(255, 255, 255, 0.9 * k)), stop(1, rgba(255, 255, 255, 0)),
        ]))
        // 往上冲的几道气流纹
        for index in 0..<3 {
            let n = Double(index)
            let drift: Double = Noise.signed(n * 3.7 + time * 9) * w * 0.3
            var streak = Path()
            streak.move(to: point(x + drift * 0.3, y - h * 0.12))
            streak.addLine(to: point(x + lean * 0.8 + drift, y - h * (0.62 + 0.1 * n)))
            core.stroke(streak, with: .color(color(colors.high, 0.2 * k)), lineWidth: 1)
        }
    }

    /// 电弧：两根电极之间交叉的两道电弧，一秒变几十次形状，忽明忽暗，带着细细的分叉；中间一团光。
    private func drawPlasma(_ context: GraphicsContext) {
        let k = min(1, lighter.flame)
        guard k > 0.02 else { return }
        let c = bodyFrame(context)
        let colors = flameColors(.arc, time: time)
        // 选款面板里调的大小：电弧的长短是电极定的，调的是粗细和光
        let scale: Double = Noise.clamp(tuning.flameHeight / 62, 0.5, 2)
        let flicker: Double = 0.82 + 0.18 * Noise.signed(time * 47)
        let alpha: Double = k * flicker
        let center = spec.flameRoot

        drawGlow(c, at: center, radius: 50 * scale * k, blend: .plusLighter, stops: [
            stop(0, color(colors.glow, 0.55 * alpha)), stop(0.35, color(colors.glowMid, 0.3 * alpha)),
            stop(1, color(colors.glowEdge)),
        ])
        let shapeTick: Double = (time * 28).rounded(.down)
        var g = c
        g.blendMode = .plusLighter
        let electrodes = Self.electrodes
        for index in 0..<2 {
            let from = electrodes[index * 2], to = electrodes[index * 2 + 1]
            let seed: Double = Double(index) * 17.3 + shapeTick * 0.731
            let bolt = boltPath(from: from, to: to, seed: seed, amplitude: 3.4 * scale)
            // 分叉：从电弧中段斜着岔出去一小截
            let forkStart = Vec(x: from.x + (to.x - from.x) * 0.45, y: from.y + (to.y - from.y) * 0.45)
            let forkAngle: Double = Noise.signed(seed * 1.3) * Double.pi
            let forkEnd = Vec(x: forkStart.x + cos(forkAngle) * 7 * scale, y: forkStart.y + sin(forkAngle) * 7 * scale)
            let fork = boltPath(from: forkStart, to: forkEnd, seed: seed + 5, amplitude: 1.6 * scale)
            g.stroke(bolt, with: .color(color(colors.glow, 0.4 * alpha)),
                     style: StrokeStyle(lineWidth: 7 * scale, lineCap: .round, lineJoin: .round))
            g.stroke(bolt, with: .color(color(colors.low, 0.8 * alpha)),
                     style: StrokeStyle(lineWidth: 2.6 * scale, lineCap: .round, lineJoin: .round))
            g.stroke(bolt, with: .color(rgba(255, 255, 255, 0.95 * alpha)),
                     style: StrokeStyle(lineWidth: 1.1, lineCap: .round, lineJoin: .round))
            g.stroke(fork, with: .color(color(colors.mid, 0.5 * alpha)),
                     style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round))
        }
    }

    /// 一道电弧：从 from 到 to 折成十段，中间的点往两边乱跳，两头钉在电极上。
    private func boltPath(from: Vec, to: Vec, seed: Double, amplitude: Double) -> Path {
        let dx: Double = to.x - from.x, dy: Double = to.y - from.y
        let length: Double = max((dx * dx + dy * dy).squareRoot(), 0.001)
        let normalX: Double = -dy / length, normalY: Double = dx / length
        var path = Path()
        path.move(to: point(from.x, from.y))
        let segments = 10
        for index in 1...segments {
            let t = Double(index) / Double(segments)
            let swing: Double = amplitude * sin(Double.pi * t) * Noise.signed(seed + Double(index) * 1.93)
            path.addLine(to: point(from.x + dx * t + normalX * swing, from.y + dy * t + normalY * swing))
        }
        return path
    }

    /// 打出来的火星：一条条蹦出去的短线，由黄变红、越来越细（原型的 drawSparks）；按钮打出来的电火花是蓝白的。
    func drawSparks(_ context: GraphicsContext) {
        guard !lighter.sparks.isEmpty else { return }
        var c = context
        c.blendMode = .plusLighter
        let electric = spec.ignition == .button || spec.ignition == .arc
        for spark in lighter.sparks {
            let u = spark.age / spark.life
            var line = Path()
            line.move(to: point(spark.x, spark.y))
            line.addLine(to: point(spark.x - spark.vx * 0.022, spark.y - spark.vy * 0.022))
            let thickness: Double = 1.4 * (1 - u * 0.6)
            let shade = electric
                ? rgba(215 - 80 * u, 230 - 50 * u, 255, 1 - u)
                : rgba(255, 220 - 90 * u, 150 - 110 * u, 1 - u)
            c.stroke(line, with: .color(shade), style: StrokeStyle(lineWidth: thickness, lineCap: .round))
        }
    }

    // MARK: - 小工具

    /// 一团光：圆心最亮，到 radius 淡成没有。
    private func drawGlow(_ context: GraphicsContext, at center: Vec, radius: Double,
                          blend: GraphicsContext.BlendMode, stops: [Gradient.Stop]) {
        guard radius > 0.5 else { return }
        var c = context
        c.blendMode = blend
        c.fill(rect(center.x - radius, center.y - radius, radius * 2, radius * 2), with: .radialGradient(
            Gradient(stops: stops), center: point(center.x, center.y), startRadius: 0, endRadius: radius))
    }

    /// 外壳六个颜色的明暗渐变：shift 是每个分量加多少（负的是调暗），alpha 是不透明度。
    private func metalStops(_ hexes: [UInt32], shift: Double = 0, alpha: Double = 1) -> [Gradient.Stop] {
        let colors = hexes.count == 6 ? hexes : LighterLook().metal
        let places: [Double] = [0, 0.12, 0.3, 0.52, 0.76, 1]
        return (0..<6).map { index in
            stop(places[index], tone(colors[index], by: shift, alpha: alpha))
        }
    }

    /// 火的一层颜色；alpha 不给就用它自己的。
    private func color(_ shade: FlameColors.Shade, _ alpha: Double? = nil) -> Color {
        rgba(shade.r, shade.g, shade.b, alpha ?? shade.a)
    }

    /// 0...255 的颜色分量，照原型里 rgba() 的写法。
    private func rgba(_ red: Double, _ green: Double, _ blue: Double, _ alpha: Double = 1) -> Color {
        Color(.sRGB, red: Noise.clamp(red / 255, 0, 1), green: Noise.clamp(green / 255, 0, 1),
              blue: Noise.clamp(blue / 255, 0, 1), opacity: Noise.clamp(alpha, 0, 1))
    }

    /// 0xRRGGBB 的颜色，每个分量加上 amount（0...255 的刻度，负的是调暗）。
    private func tone(_ hex: UInt32, by amount: Double, alpha: Double = 1) -> Color {
        rgba(Double((hex >> 16) & 0xFF) + amount, Double((hex >> 8) & 0xFF) + amount,
             Double(hex & 0xFF) + amount, alpha)
    }

    private func point(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: x, y: y)
    }

    private func box(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }

    private func rect(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> Path {
        Path(box(x, y, width, height))
    }

    /// 圆角矩形，上面两个角和下面两个角可以不一样圆。
    private func rounded(_ x: Double, _ y: Double, _ width: Double, _ height: Double,
                         top: Double, bottom: Double) -> Path {
        let radii = RectangleCornerRadii(topLeading: top, bottomLeading: bottom, bottomTrailing: bottom,
                                         topTrailing: top)
        return Path(roundedRect: box(x, y, width, height), cornerRadii: radii, style: .circular)
    }

    private func circle(_ x: Double, _ y: Double, _ radius: Double) -> Path {
        Path(ellipseIn: box(x - radius, y - radius, radius * 2, radius * 2))
    }

    private func stop(_ location: Double, _ color: Color) -> Gradient.Stop {
        Gradient.Stop(color: color, location: location)
    }

    /// 从左到右的渐变。
    private func horizontal(_ from: Double, _ to: Double, _ stops: [Gradient.Stop]) -> GraphicsContext.Shading {
        .linearGradient(Gradient(stops: stops), startPoint: point(from, 0), endPoint: point(to, 0))
    }

    /// 从上到下（或者从下到上）的渐变。
    private func vertical(_ from: Double, _ to: Double, _ stops: [Gradient.Stop]) -> GraphicsContext.Shading {
        .linearGradient(Gradient(stops: stops), startPoint: point(0, from), endPoint: point(0, to))
    }
}

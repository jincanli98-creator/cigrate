import SwiftUI

/// 画「抽一根」的画面。照抄原型（prototype/proto.js「画」一节）的 buildBG、render、drawCig、drawLighter、
/// drawFlame、drawSparks、renderSmoke、drawDebris，颜色和数字都是原型里的，改的时候两边一起改。
/// 原型只有一款烟、一个打火机；这里照配方里的外观画（CigaretteLook、LighterLook），默认的外观就是原型那一款。
///
/// 坐标是原型画面里的（宽 390）：调用的地方先把画布缩放好（烟雾那一层自己缩放）。
/// 只读 RitualScene 的数，不改它。
struct ScenePainter: Sendable {
    let scene: RitualScene
    let tuning: Tuning
    /// 窗外现在是什么样（天色、亮窗、这一程走了多远），从记录里算出来的。在哪跟配方里的 backdrop 是同一个。
    let scenery: Scenery
    /// 窗外正碰上的那件小事（见闻）；没有是 nil。
    let sighting: SightingFrame?
    private let textures: SceneTextures

    init(scene: RitualScene, tuning: Tuning, scenery: Scenery? = nil, sighting: SightingFrame? = nil) {
        self.scene = scene
        self.tuning = tuning
        self.scenery = scenery ?? Scenery(place: tuning.backdrop)
        self.sighting = sighting
        textures = SceneTextures.shared
    }

    // MARK: - 最底下一层：背景、烟、火头的光

    /// 背景：中间偏暖的暗色，四周更暗，底部再压暗一点让按钮清楚。
    /// 选了场景（配方里的 backdrop）就画那个场景，原型里只有暗处这一种。
    func drawBackground(_ context: GraphicsContext) {
        let width = Stage.width, height = scene.stage.height
        if tuning.backdrop == .dark {
            let warm = Gradient(stops: [
                stop(0, Color(hex: 0x2A1B12)), stop(0.5, Color(hex: 0x150E0A)), stop(1, Color(hex: 0x070504)),
            ])
            context.fill(rect(0, 0, width, height), with: .radialGradient(
                warm, center: point(width * 0.42, height * 0.52), startRadius: 20, endRadius: height * 0.78))
        } else {
            BackdropPainter(scenery: scenery, height: height, time: scene.time, sighting: sighting).draw(context)
        }
        context.fill(rect(0, height * 0.72, width, height * 0.28), with: vertical(height * 0.72, height, [
            stop(0, rgba(0, 0, 0, 0)), stop(1, rgba(0, 0, 0, 0.5)),
        ]))
    }

    /// 火星照亮周围。画在烟的下面。
    func drawEmberLight(_ context: GraphicsContext) {
        let glow = scene.cigarette.glow
        guard glow > 0.01 else { return }
        drawGlow(context, at: scene.emberPosition, radius: 60 + 170 * glow, blend: .plusLighter, stops: [
            stop(0, rgba(255, 120, 40, 0.34 * glow)), stop(0.35, rgba(255, 90, 20, 0.12 * glow)),
            stop(1, rgba(255, 90, 20, 0)),
        ])
    }

    /// 火星的光晕，盖在烟身上面一点。画在烟的上面。
    func drawEmberHalo(_ context: GraphicsContext) {
        let glow = scene.cigarette.glow
        guard scene.cigarette.isLit, glow > 0.05 else { return }
        drawGlow(context, at: scene.emberPosition, radius: 12 + 20 * glow, blend: .plusLighter, stops: [
            stop(0, rgba(255, 150, 60, 0.5 * min(1, glow))), stop(1, rgba(255, 120, 40, 0)),
        ])
    }

    /// 爆珠捏破的那一下：从滤嘴上散开的一圈薄荷色的光。画在烟的上面。
    func drawCapsulePop(_ context: GraphicsContext) {
        let flash = scene.capsuleFlash
        guard flash > 0.01 else { return }
        let center = scene.capsulePosition
        let spread: Double = 1 - flash
        drawGlow(context, at: center, radius: 24 + 22 * spread, blend: .plusLighter, stops: [
            stop(0, rgba(150, 240, 225, 0.55 * flash)), stop(1, rgba(150, 240, 225, 0)),
        ])
        var c = context
        c.blendMode = .plusLighter
        let radius: Double = 8 + 30 * spread
        let thickness: Double = 1 + 2.5 * flash
        c.stroke(circle(center.x, center.y, radius), with: .color(rgba(176, 246, 234, 0.9 * flash)),
                 lineWidth: thickness)
    }

    /// 一根烟：滤嘴、烟纸、烧焦的一圈、火星、烟灰。
    func drawCigarette(_ context: GraphicsContext) {
        let cigarette = scene.cigarette
        let width = cigarette.width, half = width / 2
        let filter = cigarette.filterLength
        // 烧着的那一圈在哪（烟自己的坐标：滤嘴底是 0，-y 朝烟头）
        let burnLine = -cigarette.remainingLength
        let glow = cigarette.glow
        let origin = scene.base
        let shade = cylinderShade(half)

        var c = context
        c.translateBy(x: origin.x, y: origin.y)
        // 弹烟灰的时候抖一下
        let shake: Double = 0.05 * scene.kick * sin(scene.time * 42)
        c.rotate(by: .radians(RitualScene.angle + shake))

        let look = cigarette.look
        let paperColor = Color(hex: look.paper)

        // 滤嘴（雪茄是手拿的那一头）：底下两个角是圆的，雪茄的头圆得多
        let corner: Double = look.filter == .absent ? min(half * 0.85, 18) : 3
        var tip = Path()
        tip.move(to: point(-half, -filter))
        tip.addLine(to: point(half, -filter))
        tip.addLine(to: point(half, -corner))
        tip.addQuadCurve(to: point(half - corner, 0), control: point(half, 0))
        tip.addLine(to: point(corner - half, 0))
        tip.addQuadCurve(to: point(-half, -corner), control: point(-half, 0))
        tip.closeSubpath()
        switch look.filter {
        case .cork:
            c.fill(tip, with: .tiledImage(textures.cork))
            c.fill(rect(-half, -filter, width, 2.4), with: .color(Color(hex: 0xF3D992)))
            c.fill(rect(-half, -filter + 5.2, width, 1.1), with: .color(rgba(243, 217, 146, 0.75)))
        case .white:
            // 白滤嘴：接缝处两道细金线，纸上一排排透气的小点
            c.fill(tip, with: .color(Color(hex: 0xF1EEE6)))
            c.fill(rect(-half, -filter, width, 1.8), with: .color(Color(hex: 0xD9B866)))
            c.fill(rect(-half, -filter + 4.2, width, 0.9), with: .color(rgba(217, 184, 102, 0.65)))
            var dots = Path()
            var dotY: Double = -filter + 12
            var shifted = false
            while dotY < -8 {
                var dotX: Double = -half + (shifted ? 5.5 : 3)
                while dotX < half - 3 {
                    dots.addEllipse(in: box(dotX, dotY, 1.1, 1.1))
                    dotX += 5
                }
                dotY += 6
                shifted.toggle()
            }
            c.fill(dots, with: .color(rgba(120, 108, 92, 0.2)))
        case .absent:
            c.fill(tip, with: .color(paperColor))
            drawLeaf(c, in: tip, from: -filter, to: 0, half: half)
        }

        if cigarette.hasCapsule {
            // 滤嘴正中的爆珠（原型里还没有）：没捏破是一颗薄荷色的珠子，捏破了只剩一个淡淡的圈
            let beadY: Double = -cigarette.capsuleCenter
            if !cigarette.isCapsulePopped {
                let bead = Gradient(stops: [
                    stop(0, rgba(222, 255, 248, 0.95)), stop(0.55, rgba(120, 224, 206, 0.92)),
                    stop(1, rgba(64, 168, 158, 0.9)),
                ])
                c.fill(circle(0, beadY, 5), with: .radialGradient(
                    bead, center: point(-1.5, beadY - 1.5), startRadius: 0, endRadius: 6.5))
            }
            let ringAlpha: Double = cigarette.isCapsulePopped ? 0.4 : 0.9
            c.stroke(circle(0, beadY, 5.6), with: .color(rgba(92, 200, 186, ringAlpha)), lineWidth: 1)
        }

        // 烟纸：点着以后（或者正在被火烤）靠烟头的那条边是不整齐的
        let scorch = max(cigarette.isLit ? 1.0 : 0.0, cigarette.lightProgress)
        let lower = scorch > 0
            ? edge(burnLine, 2.4 * scorch, 5)
            : [Vec(x: -half, y: burnLine), Vec(x: half, y: burnLine)]
        var paper = Path()
        paper.move(to: point(-half, -filter))
        for corner in lower {
            paper.addLine(to: point(corner.x, corner.y))
        }
        paper.addLine(to: point(half, -filter))
        paper.closeSubpath()
        c.fill(paper, with: .color(paperColor))

        var onPaper = c
        onPaper.clip(to: paper)
        if look.isLeaf {
            drawLeaf(c, in: paper, from: burnLine - 6, to: -filter, half: half)
        } else {
            // 烟纸上细细的横纹
            var lines = Path()
            var lineY: Double = -filter - 3
            while lineY > burnLine - 4 {
                lines.move(to: point(-half, lineY))
                lines.addLine(to: point(half, lineY))
                lineY -= 3.1
            }
            onPaper.stroke(lines, with: .color(rgba(110, 100, 85, 0.08)), lineWidth: 0.6)
        }
        if let ring = look.band {
            // 标环：套在手拿的那一头上的一圈纸，上下两道金边，中间一个圆章
            let ringTop: Double = -filter + 8
            let gold = Color(hex: 0xE2C36B)
            c.fill(rect(-half, ringTop, width, 26), with: .color(Color(hex: ring)))
            c.fill(rect(-half, ringTop, width, 2.2), with: .color(gold))
            c.fill(rect(-half, ringTop + 23.8, width, 2.2), with: .color(gold))
            c.fill(circle(0, ringTop + 13, 7.5), with: .color(gold))
            c.fill(circle(0, ringTop + 13, 5), with: .color(Color(hex: ring)))
        }
        if scorch > 0 {
            // 烧焦的一圈，和火星映在纸上的光
            onPaper.fill(rect(-half, burnLine - 4, width, 24), with: vertical(burnLine - 3, burnLine + 18, [
                stop(0, rgba(22, 13, 8, 0.95 * scorch)), stop(0.3, rgba(86, 52, 26, 0.7 * scorch)),
                stop(0.6, rgba(170, 128, 80, 0.3 * scorch)), stop(1, rgba(170, 128, 80, 0)),
            ]))
            onPaper.fill(rect(-half, burnLine - 4, width, 86), with: vertical(burnLine, burnLine + 80, [
                stop(0, rgba(255, 140, 50, 0.42 * glow)), stop(1, rgba(255, 140, 50, 0)),
            ]))
        }

        if cigarette.isLit {
            drawEmberAndAsh(c, lower: lower, shade: shade)
        } else {
            // 没点着：露出烟丝
            let tobacco = rect(-half + 0.5, burnLine - 2.6, width - 1, 3.2)
            c.fill(tobacco, with: .color(Color(hex: 0x5A3D22)))
            for index in 0..<16 {
                let n = Double(index)
                let color = Noise.hash(n + 2) > 0.5 ? rgba(170, 120, 60, 0.8) : rgba(40, 25, 12, 0.8)
                let x: Double = 1 - half + Noise.hash(n) * (width - 3)
                let y: Double = burnLine - 2.6 + Noise.hash(n + 9) * 2
                c.fill(rect(x, y, 1.6, 1.1), with: .color(color))
            }
            if cigarette.lightProgress > 0 {
                c.fill(tobacco, with: .color(rgba(255, 120, 30, 0.8 * cigarette.lightProgress)))
            }
        }

        // 整根烟的圆柱明暗：照着烟的轮廓盖（底下两个角是圆的，雪茄圆得多，按方的盖会多出两块暗角）
        var outline = Path()
        outline.move(to: point(-half, burnLine + 2.5))
        outline.addLine(to: point(half, burnLine + 2.5))
        outline.addLine(to: point(half, -corner))
        outline.addQuadCurve(to: point(half - corner, 0), control: point(half, 0))
        outline.addLine(to: point(corner - half, 0))
        outline.addQuadCurve(to: point(-half, -corner), control: point(-half, 0))
        outline.closeSubpath()
        c.fill(outline, with: shade)
    }

    /// 茄衣：一层斑驳，加上一圈压一圈缠上去的斜接缝。c 在烟自己的坐标里，只画在 shape 里面；
    /// from、to 是这一段在烟上的起止（-y 朝烟头）。
    private func drawLeaf(_ c: GraphicsContext, in shape: Path, from: Double, to: Double, half: Double) {
        var leaf = c
        leaf.clip(to: shape)
        // 斑驳：借烟灰那张灰色的纹理，淡淡地压暗一层
        var mottle = leaf
        mottle.opacity = 0.22
        mottle.blendMode = .multiply
        mottle.fill(rect(-half, from, half * 2, to - from), with: .tiledImage(textures.ash))
        // 接缝的位置是定在烟上的，烧短了也不动
        var seams = Path()
        var veins = Path()
        var seamY: Double = half
        while seamY > from - half * 2 {
            seams.move(to: point(-half, seamY))
            seams.addLine(to: point(half, seamY - half * 1.1))
            veins.move(to: point(-half, seamY - 15))
            veins.addLine(to: point(half, seamY - 15 - half * 1.1))
            veins.move(to: point(-half, seamY - 31))
            veins.addLine(to: point(half, seamY - 31 - half * 1.1))
            seamY -= 46
        }
        leaf.stroke(veins, with: .color(rgba(34, 18, 8, 0.14)), lineWidth: 0.7)
        leaf.stroke(seams, with: .color(rgba(28, 14, 6, 0.5)), lineWidth: 1.1)
    }

    /// 点着以后烟头上的火星和烟灰。c 已经挪到烟自己的坐标里了。
    private func drawEmberAndAsh(_ c: GraphicsContext, lower: [Vec], shade: GraphicsContext.Shading) {
        let cigarette = scene.cigarette
        let width = cigarette.width, half = width / 2
        let ember = Cigarette.emberHeight
        let burnLine = -cigarette.remainingLength
        let glow = cigarette.glow, burn = cigarette.burn
        let ash = cigarette.ashLength
        let top = edge(burnLine - ember, 1.8, 31)
        // 烟灰刚弹掉的时候火星露在外面，鼓起来一点
        let expose = 1 - Noise.smooth(0, 6, ash)

        var shape = Path()
        shape.move(to: point(lower[0].x, lower[0].y))
        for corner in lower {
            shape.addLine(to: point(corner.x, corner.y))
        }
        for corner in top.reversed() {
            let q: Double = corner.x / half
            let squeeze: Double = 1 - 0.14 * expose * abs(q)
            let bulge: Double = expose * 5 * (1 - q * q)
            shape.addLine(to: point(corner.x * squeeze, corner.y - bulge))
        }
        shape.closeSubpath()

        var onEmber = c
        onEmber.clip(to: shape)
        let dark = rgba(Noise.lerp(46, 150, glow), Noise.lerp(12, 40, glow), Noise.lerp(6, 10, glow))
        onEmber.fill(rect(-half - 2, burnLine - ember - 10, width + 4, ember + 16), with: .color(dark))
        // 八个一明一暗的亮点
        onEmber.blendMode = .plusLighter
        let brightness = min(1, glow * 1.2)
        for index in 0..<8 {
            let n = Double(index)
            let jitterX: Double = Noise.signed(n * 3.1 + burn * 0.05) * 1.6
            let jitterY: Double = Noise.signed(n * 7.7 + burn * 0.07) * 2
            let x: Double = width * (n + 0.5) / 8 - half + jitterX
            let y: Double = burnLine - ember * 0.5 + jitterY - expose * 2
            let pace: Double = 2.2 + n * 0.6
            let wave: Double = Noise.signed(scene.time * pace + n * 13)
            let level: Double = Noise.clamp(0.55 + 0.45 * wave, 0, 1) * brightness
            let radius: Double = 5 + 3 * Noise.hash(n + 3)
            let spot = Gradient(stops: [
                stop(0, rgba(255, 190 + 40 * glow, 90 + 60 * glow, level)),
                stop(0.5, rgba(255, 90, 15, 0.6 * level)), stop(1, rgba(255, 60, 0, 0)),
            ])
            onEmber.fill(rect(x - radius, y - radius, radius * 2, radius * 2), with: .radialGradient(
                spot, center: point(x, y), startRadius: 0, endRadius: radius))
        }

        guard ash > 0.8 else { return }
        let ashTop = burnLine - ember - ash
        var ashShape = Path()
        ashShape.move(to: point(top[0].x, top[0].y))
        for corner in top {
            ashShape.addLine(to: point(corner.x, corner.y))
        }
        for index in stride(from: 6, through: 0, by: -1) {
            let n = Double(index)
            let q: Double = n / 6 * 2 - 1
            let wobble: Double = 1.6 * Noise.signed(n * 2.3 + cigarette.ashBase * 0.21)
            let dome: Double = 2.4 * (1 - q * q)
            ashShape.addLine(to: point(q * half * 0.9, ashTop + wobble - dome))
        }
        ashShape.closeSubpath()

        var onAsh = c
        onAsh.clip(to: ashShape)
        let area = rect(-half - 2, ashTop - 8, width + 4, ash + 18)
        onAsh.fill(area, with: .tiledImage(textures.ash))
        onAsh.fill(area, with: shade)
        // 靠近火星的烟灰带一点红
        let ashBottom: Double = burnLine - ember
        onAsh.fill(rect(-half, ashBottom - 20, width, 22), with: vertical(ashBottom, ashBottom - 20, [
            stop(0, rgba(255, 110, 30, 0.6 * min(1, glow))), stop(1, rgba(255, 110, 30, 0)),
        ]))
    }

    /// 横跨烟身的一条不规则的边，跟着烧到哪慢慢变。
    private func edge(_ y: Double, _ amplitude: Double, _ seed: Double) -> [Vec] {
        let width = scene.cigarette.width, burn = scene.cigarette.burn
        var corners: [Vec] = []
        for index in 0...8 {
            let n = Double(index)
            let wave: Double = Noise.signed(n * 1.73 + seed + burn * 0.09)
            corners.append(Vec(x: width * n / 8 - width / 2, y: y + amplitude * wave))
        }
        return corners
    }

    /// 圆柱体的明暗：两边暗，偏左有一道高光。
    private func cylinderShade(_ half: Double) -> GraphicsContext.Shading {
        .linearGradient(Gradient(stops: [
            stop(0, rgba(0, 0, 0, 0.5)), stop(0.14, rgba(0, 0, 0, 0.2)), stop(0.38, rgba(255, 255, 255, 0.14)),
            stop(0.62, rgba(0, 0, 0, 0.06)), stop(0.86, rgba(0, 0, 0, 0.26)), stop(1, rgba(0, 0, 0, 0.55)),
        ]), startPoint: point(-half, 0), endPoint: point(half, 0))
    }

    // MARK: - 打火机（也在最底下一层，画在烟的上面）

    /// 内胆上的通风孔在哪（原型里的 HOLES）。
    private static let holes: [Vec] = [
        Vec(x: -21, y: -33), Vec(x: -10, y: -33), Vec(x: 1, y: -33),
        Vec(x: -21, y: -20), Vec(x: -10, y: -20), Vec(x: 1, y: -20), Vec(x: 12, y: -20),
    ]

    /// 打火机：盖子开了才看得见的内胆、棉芯、火轮，然后是机身、盖子、铰链。
    func drawLighter(_ context: GraphicsContext) {
        let lighter = scene.lighter
        let width = Lighter.bodyWidth, height = Lighter.bodyHeight, lid = Lighter.lidHeight
        let half = width / 2
        let warm = lighter.flame
        // 外壳的颜色照配方里的外观；盖子比机身暗一点点（原型里两组颜色就差这么多）
        let look = tuning.lighterLook
        let metal = look.metal.count == 6 ? look.metal : LighterLook().metal
        let places: [Double] = [0, 0.12, 0.3, 0.52, 0.76, 1]
        var bodyStops: [Gradient.Stop] = [], lidStops: [Gradient.Stop] = []
        for index in 0..<6 {
            bodyStops.append(stop(places[index], Color(hex: metal[index])))
            lidStops.append(stop(places[index], tone(metal[index], by: -6)))
        }

        var c = context
        c.translateBy(x: lighter.x, y: lighter.y)
        // 拖得快的时候机身跟着歪一点
        c.rotate(by: .radians(Noise.clamp(lighter.sway * 0.00035, -0.1, 0.1)))

        if lighter.open > 0.03 {
            let insert = rounded(-30, -46, 60, 52, top: 4, bottom: 0)
            c.fill(insert, with: horizontal(-30, 30, [
                stop(0, Color(hex: 0x4A4C50)), stop(0.2, Color(hex: 0xA9ABB0)), stop(0.45, Color(hex: 0xD4D5D8)),
                stop(0.7, Color(hex: 0x8F9196)), stop(1, Color(hex: 0x45474B)),
            ]))
            var holes = Path()
            for hole in ScenePainter.holes {
                holes.addEllipse(in: box(hole.x - 3.1, hole.y - 3.1, 6.2, 6.2))
            }
            c.fill(holes, with: .color(rgba(10, 10, 12, 0.85)))
            // 棉芯，顶上烧黑了
            c.fill(rounded(-8.5, -55, 5, 10, top: 1.5, bottom: 1.5), with: .color(Color(hex: 0xD9CCB0)))
            c.fill(rounded(-8.5, -56, 5, 3.5, top: 1.2, bottom: 1.2), with: .color(Color(hex: 0x2B2118)))

            // 火轮：一圈细齿，搓的时候转一下
            var wheel = c
            wheel.translateBy(x: 17, y: -44)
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
        drawPattern(c, look: look, in: body, isLid: false, half: half)
        c.fill(body, with: vertical(0, height, [stop(0, rgba(255, 255, 255, 0.10)), stop(1, rgba(0, 0, 0, 0.34))]))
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
        // 花纹用机身的那套坐标（原点在机身上沿的中点），合上盖子以后是连着的
        var face = top
        face.translateBy(x: half, y: 0)
        drawPattern(face, look: look, in: rounded(-half, -lid, width, lid, top: 8, bottom: 2), isLid: true, half: half)
        top.fill(cover, with: vertical(-lid, 0, [stop(0, rgba(255, 255, 255, 0.16)), stop(1, rgba(0, 0, 0, 0.12))]))
        var seam = Path()
        seam.move(to: point(1, -0.5))
        seam.addLine(to: point(width - 1, -0.5))
        top.stroke(seam, with: .color(rgba(0, 0, 0, 0.4)), lineWidth: 1)

        // 铰链
        c.fill(rounded(-half - 2.5, -7, 5, 14, top: 2, bottom: 2), with: .color(tone(metal[0], by: -17)))
    }

    /// 刻在外壳上的花纹。c 的原点在机身上沿的中点；只画在 shape 里面（机身，或者盖子）。
    private func drawPattern(_ c: GraphicsContext, look: LighterLook, in shape: Path, isLid: Bool, half: Double) {
        guard look.pattern != .plain else { return }
        var face = c
        face.clip(to: shape)
        let ink = Color(hex: look.ink)
        // 机身在原点下面，盖子在上面；线画得比外壳长一点，反正出不了 shape
        let from: Double = -Lighter.lidHeight - 4, to: Double = Lighter.bodyHeight + 4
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
            var flame = Path()
            flame.move(to: point(0, 24))
            flame.addCurve(to: point(15, 63), control1: point(4, 39), control2: point(17, 45))
            flame.addCurve(to: point(0, 84), control1: point(14, 76), control2: point(8, 84))
            flame.addCurve(to: point(-15, 63), control1: point(-8, 84), control2: point(-14, 76))
            flame.addCurve(to: point(0, 24), control1: point(-17, 47), control2: point(-2, 43))
            flame.closeSubpath()
            flame.move(to: point(1, 49))
            flame.addCurve(to: point(7, 68), control1: point(3, 57), control2: point(8, 60))
            flame.addCurve(to: point(0, 78), control1: point(6, 74), control2: point(3, 78))
            flame.addCurve(to: point(-6, 68), control1: point(-3, 78), control2: point(-6, 74))
            flame.addCurve(to: point(1, 49), control1: point(-7, 61), control2: point(0, 58))
            flame.closeSubpath()
            var bright = face
            bright.translateBy(x: 0.8, y: 0.8)
            bright.stroke(flame, with: .color(rgba(255, 255, 255, 0.4)), lineWidth: 0.9)
            face.stroke(flame, with: .color(ink.opacity(0.9)), lineWidth: 1.5)
        }
    }

    /// 火苗：一团光晕，外焰，里面一层更亮的内焰。高矮粗细一直在抖，拖动的时候往后倒。
    func drawFlame(_ context: GraphicsContext) {
        let lighter = scene.lighter
        let k = lighter.flame
        guard k > 0.02 else { return }
        let base = lighter.flameBase
        let x = base.x, y = base.y
        let now = scene.time
        let flicker = tuning.flameFlicker
        let tall: Double = 1 + flicker * Noise.fbm(now * 8.3)
        let h: Double = tuning.flameHeight * k * tall
        let wide: Double = 1 + flicker * 0.5 * Noise.fbm(now * 6.1 + 50)
        let w: Double = tuning.flameWidth * (0.85 + 0.15 * k) * wide
        let wobble: Double = Noise.fbm(now * 5.2 + 20) * w * 1.5 * flicker
        let lean: Double = lighter.flameLean(tuning: tuning) + wobble

        drawGlow(context, at: Vec(x: x + lean * 0.4, y: y - h * 0.45), radius: h * 2.4, blend: .plusLighter, stops: [
            stop(0, rgba(255, 150, 60, 0.30 * k)), stop(0.4, rgba(255, 110, 30, 0.10 * k)),
            stop(1, rgba(255, 110, 30, 0)),
        ])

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
        outer.addFilter(.shadow(color: rgba(255, 160, 50, 0.9), radius: 8))
        outer.fill(shape(1, 1), with: vertical(y, y - h, [
            stop(0, rgba(70, 120, 255, 0.55)), stop(0.16, rgba(255, 150, 40, 0.92)),
            stop(0.5, rgba(255, 196, 80, 0.95)), stop(0.85, rgba(255, 225, 140, 0.75)),
            stop(1, rgba(255, 235, 170, 0)),
        ]))
        context.fill(shape(0.52, 0.62), with: vertical(y, y - h * 0.62, [
            stop(0, rgba(120, 170, 255, 0.75)), stop(0.3, rgba(255, 246, 220, 0.95)),
            stop(1, rgba(255, 255, 255, 0)),
        ]))
    }

    /// 火轮打出来的火星：一条条往左上蹦的短线，由黄变红、越来越细。
    func drawSparks(_ context: GraphicsContext) {
        guard !scene.lighter.sparks.isEmpty else { return }
        var c = context
        c.blendMode = .plusLighter
        for spark in scene.lighter.sparks {
            let u = spark.age / spark.life
            var line = Path()
            line.move(to: point(spark.x, spark.y))
            line.addLine(to: point(spark.x - spark.vx * 0.022, spark.y - spark.vy * 0.022))
            let thickness: Double = 1.4 * (1 - u * 0.6)
            c.stroke(line, with: .color(rgba(255, 220 - 90 * u, 150 - 110 * u, 1 - u)),
                     style: StrokeStyle(lineWidth: thickness, lineCap: .round))
        }
    }

    // MARK: - 中间一层：烟雾

    /// 火星和火苗把附近的烟映暖：离得越近越暖。每一帧算一次放在这里，画每个烟点的时候查。
    /// 数字是原型 renderSmoke 最后染暖光的那两段：火星周围半径 30 + 110 × 亮度，火苗周围半径 150。
    private struct Heat {
        var emberX = 0.0
        var emberY = 0.0
        var emberRadius = 0.0
        var emberStrength = 0.0
        var flameX = 0.0
        var flameY = 0.0
        var flameStrength = 0.0

        /// 这个位置的烟该掺多少暖色，0...1。
        func warmth(_ x: Double, _ y: Double) -> Double {
            var cool = 1.0
            if emberStrength > 0 {
                let dx: Double = x - emberX, dy: Double = y - emberY
                let distance = (dx * dx + dy * dy).squareRoot()
                if distance < emberRadius {
                    cool *= 1 - emberStrength * (1 - distance / emberRadius)
                }
            }
            if flameStrength > 0 {
                let dx: Double = x - flameX, dy: Double = y - flameY
                let distance = (dx * dx + dy * dy).squareRoot()
                if distance < 150 {
                    cool *= 1 - flameStrength * (1 - distance / 150)
                }
            }
            return 1 - cool
        }
    }

    private var heat: Heat {
        var heat = Heat()
        let glow = scene.cigarette.glow
        if glow > 0.02 {
            let ember = scene.emberPosition
            heat.emberX = ember.x
            heat.emberY = ember.y
            heat.emberRadius = 30 + 110 * glow
            heat.emberStrength = min(1, 0.85 * glow)
        }
        let flame = scene.lighter.flame
        if flame > 0.02 {
            let base = scene.lighter.flameBase
            heat.flameX = base.x
            heat.flameY = base.y - 30
            heat.flameStrength = 0.7 * flame
        }
        return heat
    }

    /// 烟雾。这一层单独一张画布、降了分辨率画：unit 是原型的一个单位等于这张画布上的几个点，
    /// pixelsPerUnit 是等于几个像素（原型里的 k2）。
    /// 用普通叠加：叠得再多也只是慢慢变浓，不会变成一块死白。
    func drawSmoke(_ context: GraphicsContext, unit: Double, pixelsPerUnit: Double) {
        var layer = context
        let scale = CGAffineTransform(scaleX: unit, y: unit)
        let heat = self.heat
        // 薄荷色掺多少。两头取整：平时每个烟点只画一张图，只有正在变色的那一两秒要画两张
        let level = scene.mint
        let mint: Double = level < 0.02 ? 0 : (level > 0.98 ? 1 : level)
        layer.transform = scale
        drawWisps(&layer, pixelsPerUnit: pixelsPerUnit, heat: heat, mint: mint)
        layer.transform = scale
        drawRings(&layer, heat: heat, mint: mint)
        drawPuffs(&layer, scale: scale, heat: heat, mint: mint)
    }

    /// 一张烟雾贴图的几种颜色，已经准备好可以画了。
    private struct Tints {
        let cool: GraphicsContext.ResolvedImage
        let warm: GraphicsContext.ResolvedImage
        let mint: GraphicsContext.ResolvedImage
    }

    private func tints(_ image: SceneTextures.Tinted, in layer: GraphicsContext) -> Tints {
        Tints(cool: layer.resolve(image.cool), warm: layer.resolve(image.warm), mint: layer.resolve(image.mint))
    }

    /// 画一个烟点：warmth 是被火映暖的那一份占多少，剩下的那一份是烟本来的颜色，
    /// 捏破爆珠以后换成薄荷色（mint 是换了多少）。调用的地方先把位置（transform）定好。
    private func stamp(_ layer: inout GraphicsContext, _ image: Tints, in frame: CGRect,
                       alpha: Double, warmth: Double, mint: Double) {
        let hot: Double = warmth < 0.02 ? 0 : warmth
        if hot < 0.98 {
            let rest: Double = alpha * (1 - hot)
            if mint < 1 {
                layer.opacity = rest * (1 - mint)
                layer.draw(image.cool, in: frame)
            }
            if mint > 0 {
                layer.opacity = rest * mint
                layer.draw(image.mint, in: frame)
            }
        }
        if hot > 0 {
            layer.opacity = alpha * hot
            layer.draw(image.warm, in: frame)
        }
    }

    /// 细烟：沿着一条会摆动的曲线密密地盖柔和的小圆点，连起来就是一缕烟。
    /// 每个点左右偏多少，由它冒出来那一刻的噪声决定，升得越高偏得越多，所以波纹是跟着烟一起往上走的。
    private func drawWisps(_ layer: inout GraphicsContext, pixelsPerUnit: Double, heat: Heat, mint: Double) {
        var images: [(pixels: Double, tints: Tints)] = []
        for level in textures.wisps {
            images.append((pixels: level.pixels, tints: tints(level.image, in: layer)))
        }
        guard let largest = images.last else { return }
        let smallest = 3.2 / max(pixelsPerUnit, 0.01)
        let rate = max(tuning.wispRate, 1)
        let now = scene.time
        for stream in 0..<3 {
            let points = scene.smoke.wisps[stream]
            for (index, p) in points.enumerated() {
                let u = p.age / p.life
                let size: Double = max(smallest, Noise.lerp(tuning.wispWidth0, tuning.wispWidth1, u * u) * 2)
                // 点排得越稀（升得快）每个点越浓，点越大越淡：整缕烟浓淡均匀
                let density: Double = p.w * tuning.wispAlpha * (p.v / rate) / size * 3.4
                let fadeIn: Double = min(1, p.age / 0.1)
                let fadeOut: Double = pow(1 - u, 1.2)
                let thin: Double = min(1, pow(7 / size, 0.35))
                let alpha: Double = density * fadeIn * fadeOut * thin
                if alpha < 0.003 { continue }
                // 散开以后的点又大又淡，隔几个画一个就够了，看不出差别，能省掉大部分绘制
                let skip = size > 44 ? 4 : size > 20 ? 2 : 1
                if index % skip != 0 { continue }
                let full: Double = size * 2.1
                let x: Double = Smoke.wispX(p, stream: stream, now: now, tuning: tuning)
                // 挑一份不比画出来小的贴图
                let drawn: Double = full * pixelsPerUnit
                let image = images.first { $0.pixels >= drawn } ?? largest
                stamp(&layer, image.tints, in: box(x - full / 2, p.y - full / 2, full, full),
                      alpha: min(1, alpha * Double(skip)), warmth: heat.warmth(x, p.y), mint: mint)
            }
        }
    }

    /// 烟圈：一圈小烟团，压扁成椭圆，越飘越大越散。
    private func drawRings(_ layer: inout GraphicsContext, heat: Heat, mint: Double) {
        guard !scene.smoke.rings.isEmpty else { return }
        let soft = tints(textures.soft, in: layer)
        let count = 72
        for ring in scene.smoke.rings {
            let u = ring.age / ring.life
            let fadeIn: Double = min(1, ring.age / 0.25)
            let fade: Double = fadeIn * pow(1 - u, 1.3)
            let size: Double = 11 + ring.r * 0.3 + ring.age * 6
            let ragged: Double = 0.16 * Noise.smooth(0.8, 3.6, ring.age)
            for index in 0..<count {
                let n = Double(index)
                let angle: Double = n / Double(count) * 2 * Double.pi
                let wave: Double = Noise.signed(n * 0.33 + ring.seed + ring.age * 0.35)
                let wobble: Double = 1 + ragged * wave
                let x: Double = ring.x + cos(angle) * ring.r * wobble
                let y: Double = ring.y + sin(angle) * ring.r * 0.36 * wobble
                // 靠下的那半圈（离嘴近）浓一点
                let lit: Double = 0.72 + 0.28 * sin(angle)
                stamp(&layer, soft, in: box(x - size / 2, y - size / 2, size, size),
                      alpha: 0.3 * fade * lit, warmth: heat.warmth(x, y), mint: mint)
            }
        }
    }

    /// 吐出来的烟团：一张云团贴图，慢慢转、慢慢变大变淡。
    private func drawPuffs(_ layer: inout GraphicsContext, scale: CGAffineTransform, heat: Heat, mint: Double) {
        guard !scene.smoke.puffs.isEmpty else { return }
        var images: [Tints] = []
        for cloud in textures.clouds {
            images.append(tints(cloud, in: layer))
        }
        for p in scene.smoke.puffs {
            let u = p.age / p.life
            let grown: Double = 1 - pow(1 - u, 2.2)
            let size: Double = Noise.lerp(p.s0, p.s1, grown)
            let fadeIn: Double = min(1, p.age / 0.14)
            let alpha: Double = p.a * fadeIn * pow(1 - u, 1.5)
            if alpha < 0.003 { continue }
            let image = images[p.sprite % images.count]
            layer.transform = scale.translatedBy(x: p.x, y: p.y).rotated(by: p.rot)
            stamp(&layer, image, in: box(-size / 2, -size / 2, size, size),
                  alpha: min(1, alpha), warmth: heat.warmth(p.x, p.y), mint: mint)
        }
    }

    // MARK: - 最上面一层：掉下来的烟灰、吸气进度圈

    /// 掉下来的烟灰：一整截、碎片、火星。
    func drawDebris(_ context: GraphicsContext) {
        for piece in scene.smoke.debris {
            let u = piece.age / piece.life
            var c = context
            c.translateBy(x: piece.x, y: piece.y)
            c.rotate(by: .radians(piece.rot))
            let whole = rect(-piece.w / 2, -piece.h / 2, piece.w, piece.h)
            switch piece.kind {
            case .chunk:
                let left: Double = 1 - (piece.age - 0.14) / 0.12
                c.opacity = piece.broke ? Noise.clamp(left, 0, 1) : 1
                c.fill(whole, with: .tiledImage(textures.ash))
                c.fill(rect(-piece.w / 2, -piece.h / 2, piece.w * 0.22, piece.h), with: .color(rgba(0, 0, 0, 0.28)))
            case .flake:
                c.opacity = Noise.clamp(1.4 * (1 - u), 0, 1)
                c.fill(whole, with: .color(rgba(piece.gray, piece.gray, piece.gray - 4)))
            case .spark:
                c.blendMode = .plusLighter
                c.opacity = Noise.clamp(1 - u, 0, 1)
                c.fill(Path(ellipseIn: box(-piece.w, -piece.w, piece.w * 2, piece.w * 2)),
                       with: .color(Color(hex: 0xFFB057)))
            }
        }
    }

    /// 吸气进度圈：围着火头的一圈，吸多久走多少。
    func drawInhaleRing(_ context: GraphicsContext) {
        let shown = scene.inhaleRing
        guard shown > 0.02 else { return }
        let ember = scene.emberPosition
        let radius = 44.0
        let progress: Double = Noise.clamp(scene.inhaleSeconds / max(tuning.inhaleMax, 0.001), 0, 1)
        let track = circle(ember.x, ember.y, radius)
        context.stroke(track, with: .color(rgba(255, 255, 255, 0.14 * shown)), lineWidth: 1.5)
        // 从正上方开始，顺时针走
        let start: Double = -Double.pi / 2
        let end: Double = start + 2 * Double.pi * progress
        var arc = Path()
        arc.addArc(center: point(ember.x, ember.y), radius: radius, startAngle: .radians(start),
                   endAngle: .radians(end), clockwise: false)
        context.stroke(arc, with: .color(rgba(240, 180, 96, 0.95 * shown)),
                       style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
    }

    // MARK: - 小工具

    /// 一团光：圆心最亮，到 radius 淡成没有。
    private func drawGlow(_ context: GraphicsContext, at center: Vec, radius: Double,
                          blend: GraphicsContext.BlendMode, stops: [Gradient.Stop]) {
        var c = context
        c.blendMode = blend
        c.fill(rect(center.x - radius, center.y - radius, radius * 2, radius * 2), with: .radialGradient(
            Gradient(stops: stops), center: point(center.x, center.y), startRadius: 0, endRadius: radius))
    }

    /// 0...255 的颜色分量，照原型里 rgba() 的写法。
    private func rgba(_ red: Double, _ green: Double, _ blue: Double, _ alpha: Double = 1) -> Color {
        Color(.sRGB, red: Noise.clamp(red / 255, 0, 1), green: Noise.clamp(green / 255, 0, 1),
              blue: Noise.clamp(blue / 255, 0, 1), opacity: Noise.clamp(alpha, 0, 1))
    }

    /// 0xRRGGBB 的颜色，每个分量加上 amount（0...255 的刻度，负的是调暗）。
    private func tone(_ hex: UInt32, by amount: Double) -> Color {
        rgba(Double((hex >> 16) & 0xFF) + amount, Double((hex >> 8) & 0xFF) + amount,
             Double(hex & 0xFF) + amount)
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

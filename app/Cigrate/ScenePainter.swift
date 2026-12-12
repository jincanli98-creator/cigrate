import SwiftUI

/// 画「抽一根」的画面。照抄原型（prototype/proto.js「画」一节）的 buildBG、render、drawCig、
/// renderSmoke、drawDebris，颜色和数字都是原型里的，改的时候两边一起改。
///
/// 坐标是原型画面里的（宽 390）：调用的地方先把画布缩放好（烟雾那一层自己缩放）。
/// 只读 RitualScene 的数，不改它。原型里的打火机、火苗、火轮打出的火星还没搬过来。
struct ScenePainter: Sendable {
    let scene: RitualScene
    let tuning: Tuning
    private let textures: SceneTextures

    init(scene: RitualScene, tuning: Tuning) {
        self.scene = scene
        self.tuning = tuning
        textures = SceneTextures.shared
    }

    // MARK: - 最底下一层：背景、烟、火头的光

    /// 背景：中间偏暖的暗色，四周更暗，底部再压暗一点让按钮清楚。
    func drawBackground(_ context: GraphicsContext) {
        let width = Stage.width, height = scene.stage.height
        let warm = Gradient(stops: [
            stop(0, Color(hex: 0x2A1B12)), stop(0.5, Color(hex: 0x150E0A)), stop(1, Color(hex: 0x070504)),
        ])
        context.fill(rect(0, 0, width, height), with: .radialGradient(
            warm, center: point(width * 0.42, height * 0.52), startRadius: 20, endRadius: height * 0.78))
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

        // 滤嘴：底下两个角是圆的
        var tip = Path()
        tip.move(to: point(-half, -filter))
        tip.addLine(to: point(half, -filter))
        tip.addLine(to: point(half, -3))
        tip.addQuadCurve(to: point(half - 3, 0), control: point(half, 0))
        tip.addLine(to: point(3 - half, 0))
        tip.addQuadCurve(to: point(-half, -3), control: point(-half, 0))
        tip.closeSubpath()
        c.fill(tip, with: .tiledImage(textures.cork))
        c.fill(rect(-half, -filter, width, 2.4), with: .color(Color(hex: 0xF3D992)))
        c.fill(rect(-half, -filter + 5.2, width, 1.1), with: .color(rgba(243, 217, 146, 0.75)))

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
        c.fill(paper, with: .color(Color(hex: 0xF5F2EA)))

        var onPaper = c
        onPaper.clip(to: paper)
        var lines = Path()
        var lineY: Double = -filter - 3
        while lineY > burnLine - 4 {
            lines.move(to: point(-half, lineY))
            lines.addLine(to: point(half, lineY))
            lineY -= 3.1
        }
        onPaper.stroke(lines, with: .color(rgba(110, 100, 85, 0.08)), lineWidth: 0.6)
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

        // 整根烟的圆柱明暗
        c.fill(rect(-half, burnLine + 2.5, width, cigarette.remainingLength - 2.5), with: shade)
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

    // MARK: - 中间一层：烟雾

    /// 烟雾。这一层单独一张画布、降了分辨率画：unit 是原型的一个单位等于这张画布上的几个点，
    /// pixelsPerUnit 是等于几个像素（原型里的 k2）。
    /// 用普通叠加：叠得再多也只是慢慢变浓，不会变成一块死白。
    func drawSmoke(_ context: GraphicsContext, unit: Double, pixelsPerUnit: Double) {
        context.drawLayer { layer in
            let scale = CGAffineTransform(scaleX: unit, y: unit)
            layer.opacity = 1
            layer.blendMode = .normal
            layer.transform = scale
            drawWisps(&layer, pixelsPerUnit: pixelsPerUnit)
            drawRings(&layer)
            drawPuffs(&layer, scale: scale)
            layer.opacity = 1
            layer.transform = scale
            // 靠近火星的烟带一点暖光：只染已经有烟的地方
            let glow = scene.cigarette.glow
            if glow > 0.02 {
                drawGlow(layer, at: scene.emberPosition, radius: 30 + 110 * glow, blend: .sourceAtop, stops: [
                    stop(0, rgba(255, 150, 70, min(1, 0.85 * glow))), stop(1, rgba(255, 150, 70, 0)),
                ])
            }
        }
    }

    /// 细烟：沿着一条会摆动的曲线密密地盖柔和的小圆点，连起来就是一缕烟。
    /// 每个点左右偏多少，由它冒出来那一刻的噪声决定，升得越高偏得越多，所以波纹是跟着烟一起往上走的。
    private func drawWisps(_ layer: inout GraphicsContext, pixelsPerUnit: Double) {
        let image = layer.resolve(textures.wisp)
        let frequency = tuning.wispSwayFreq
        let smallest = 3.2 / max(pixelsPerUnit, 0.01)
        let rate = max(tuning.wispRate, 1)
        let now = scene.time
        for stream in 0..<3 {
            let points = scene.smoke.wisps[stream]
            let seed = Smoke.wispSeeds[stream]
            for (index, p) in points.enumerated() {
                let u = p.age / p.life
                let height = p.y0 - p.y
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
                let amplitude: Double = tuning.wispSway * Noise.smooth(0, 190, height)
                let slow: Double = Noise.fbm(p.te * frequency * 1.15 + seed)
                let quick: Double = Noise.signed(p.te * frequency * 3.3 + seed * 2.1 + now * 0.25)
                let ripple: Double = 0.55 * Noise.smooth(90, 380, height) * quick
                let sway: Double = amplitude * (slow + ripple)
                let full: Double = size * 2.1
                let x: Double = p.x0 + p.dr + sway
                layer.opacity = min(1, alpha * Double(skip))
                layer.draw(image, in: box(x - full / 2, p.y - full / 2, full, full))
            }
        }
    }

    /// 烟圈：一圈小烟团，压扁成椭圆，越飘越大越散。
    private func drawRings(_ layer: inout GraphicsContext) {
        guard !scene.smoke.rings.isEmpty else { return }
        let image = layer.resolve(textures.soft)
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
                layer.opacity = 0.3 * fade * lit
                layer.draw(image, in: box(x - size / 2, y - size / 2, size, size))
            }
        }
    }

    /// 吐出来的烟团：一张云团贴图，慢慢转、慢慢变大变淡。
    private func drawPuffs(_ layer: inout GraphicsContext, scale: CGAffineTransform) {
        guard !scene.smoke.puffs.isEmpty else { return }
        let images = textures.clouds.map { layer.resolve($0) }
        for p in scene.smoke.puffs {
            let u = p.age / p.life
            let grown: Double = 1 - pow(1 - u, 2.2)
            let size: Double = Noise.lerp(p.s0, p.s1, grown)
            let fadeIn: Double = min(1, p.age / 0.14)
            let alpha: Double = p.a * fadeIn * pow(1 - u, 1.5)
            if alpha < 0.003 { continue }
            layer.transform = scale.translatedBy(x: p.x, y: p.y).rotated(by: p.rot)
            layer.opacity = min(1, alpha)
            layer.draw(images[p.sprite % images.count], in: box(-size / 2, -size / 2, size, size))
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
        let circle = Path(ellipseIn: box(ember.x - radius, ember.y - radius, radius * 2, radius * 2))
        context.stroke(circle, with: .color(rgba(255, 255, 255, 0.14 * shown)), lineWidth: 1.5)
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

    private func point(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: x, y: y)
    }

    private func box(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }

    private func rect(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> Path {
        Path(box(x, y, width, height))
    }

    private func stop(_ location: Double, _ color: Color) -> Gradient.Stop {
        Gradient.Stop(color: color, location: location)
    }

    /// 从上到下（或者从下到上）的渐变。
    private func vertical(_ from: Double, _ to: Double, _ stops: [Gradient.Stop]) -> GraphicsContext.Shading {
        .linearGradient(Gradient(stops: stops), startPoint: point(0, from), endPoint: point(0, to))
    }
}

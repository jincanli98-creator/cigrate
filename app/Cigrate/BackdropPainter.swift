import SwiftUI

/// 场景的背景：在哪抽（Backdrop）。画在最底下，烟、打火机、烟雾都盖在它上面。
/// 都画得很暗，主角还是烟和火；只用渐变、小色块和细线，每一帧重画也不费事。
/// 东西摆在哪都是照编号算出来的（Noise.hash），不用存：同一个编号永远在同一个地方。
/// 坐标是原型画面里的（宽 390），调用的地方先把画布缩放好。原型里还没有场景。
struct BackdropPainter {
    let place: Backdrop
    /// 画面有多高。
    let height: Double
    /// 现在的时刻：星星闪、雨往下落、浪一阵一阵地来，都看它。
    let time: Double

    private var width: Double {
        Stage.width
    }

    func draw(_ context: GraphicsContext) {
        switch place {
        case .dark:
            break
        case .rooftop:
            drawRooftop(context)
        case .rain:
            drawRain(context)
        case .sea:
            drawSea(context)
        }
    }

    // MARK: - 天台

    /// 夜里的天台：头顶是星星，远处三排楼零零星星亮着窗，脚下是一道女儿墙。
    private func drawRooftop(_ c: GraphicsContext) {
        let horizon: Double = height * 0.64
        fill(c, 0, 0, width, height, vertical(0, height, [
            stop(0, hex(0x04060E)), stop(0.45, hex(0x0A1024)), stop(0.64, hex(0x1D1830)), stop(1, hex(0x0A0A12)),
        ]))
        drawStars(c, count: 70, above: horizon * 0.9)
        // 地平线上城市映上来的光
        fill(c, 0, horizon - 150, width, 190, vertical(horizon - 150, horizon + 40, [
            stop(0, rgba(255, 150, 80, 0)), stop(0.8, rgba(255, 150, 80, 0.13)), stop(1, rgba(255, 150, 80, 0.04)),
        ]))
        drawSkyline(c, row: 0, top: horizon - 46, tall: 44, shade: hex(0x141A30), lit: 0.16)
        drawSkyline(c, row: 1, top: horizon - 18, tall: 60, shade: hex(0x0D1122), lit: 0.22)
        drawSkyline(c, row: 2, top: horizon + 34, tall: 70, shade: hex(0x07090F), lit: 0.1)
        let ledge: Double = height * 0.86
        fill(c, 0, ledge, width, height - ledge, .color(hex(0x050609)))
        fill(c, 0, ledge, width, 1.5, .color(rgba(120, 135, 170, 0.35)))
    }

    /// 一排楼：从左到右一栋挨一栋，高矮宽窄照编号定。top 是这一排最矮的楼顶在哪，tall 是最多再高出多少。
    private func drawSkyline(_ c: GraphicsContext, row: Int, top: Double, tall: Double, shade: Color,
                             lit: Double) {
        var x: Double = -10 - Noise.hash(Double(row) * 7.3) * 20
        var index = 0
        while x < width, index < 40 {
            let seed: Double = Double(row) * 100 + Double(index)
            let wide: Double = 22 + Noise.hash(seed + 0.1) * 30
            let isTower = Noise.hash(seed + 0.3) > 0.85
            let rise: Double = Noise.hash(seed + 0.2) * tall + (isTower ? tall * 0.7 : 0)
            let roof: Double = top + tall - rise
            fill(c, x, roof, wide, height - roof, .color(shade))
            drawWindows(c, seed: seed, x: x, roof: roof, wide: wide, lit: lit)
            if isTower {
                // 最高的几栋顶上有一盏红灯，一闪一闪
                let blink: Double = sin(time * 2.1 + seed) > 0.2 ? 0.9 : 0.15
                c.fill(circle(x + wide / 2, roof - 3, 1.6), with: .color(rgba(255, 70, 50, blink)))
            }
            x += wide + 1 + Noise.hash(seed + 0.4) * 5
            index += 1
        }
    }

    /// 一栋楼的窗：排成格子，lit 是亮着的占几成；大多是暖黄的，少数是冷白的。
    private func drawWindows(_ c: GraphicsContext, seed: Double, x: Double, roof: Double, wide: Double,
                             lit: Double) {
        let columns = Int((wide - 6) / 6)
        guard columns > 0 else { return }
        let bottom: Double = min(height * 0.86, roof + 130)
        var row = 0
        var y: Double = roof + 5
        while y < bottom {
            for column in 0..<columns {
                let dice: Double = Noise.hash2(seed * 3.7 + Double(column), Double(row) * 1.3 + seed)
                guard dice < lit else { continue }
                let isWarm = Noise.hash(dice * 91.7) > 0.25
                let glow: Double = 0.35 + Noise.hash(dice * 53.1) * 0.5
                let color = isWarm ? rgba(255, 200, 120, glow) : rgba(165, 210, 255, glow * 0.8)
                fill(c, x + 4 + Double(column) * 6, y, 2.6, 3.4, .color(color))
            }
            y += 8
            row += 1
        }
    }

    /// 星星：撒在 above 以上，越往上越密，各自慢慢地闪。
    private func drawStars(_ c: GraphicsContext, count: Int, above: Double) {
        for index in 0..<count {
            let n = Double(index)
            let x: Double = Noise.hash(n * 1.7 + 3) * width
            let y: Double = pow(Noise.hash(n * 2.9 + 11), 1.4) * above
            let size: Double = 0.5 + Noise.hash(n * 4.1 + 5) * 0.8
            let base: Double = 0.25 + Noise.hash(n * 5.3 + 7) * 0.55
            let pace: Double = 0.8 + Noise.hash(n) * 1.6
            let twinkle: Double = 0.78 + 0.22 * sin(time * pace + n * 2.4)
            c.fill(circle(x, y, size), with: .color(rgba(225, 232, 255, base * twinkle)))
        }
    }

    // MARK: - 下雨的窗边

    /// 下雨的窗边：窗外的灯隔着湿玻璃化成一团一团的光，雨斜着落，玻璃上挂着水珠。
    private func drawRain(_ c: GraphicsContext) {
        fill(c, 0, 0, width, height, vertical(0, height, [
            stop(0, hex(0x0B1119)), stop(0.5, hex(0x0F1822)), stop(1, hex(0x080B10)),
        ]))
        let palette: [[Double]] = [[255, 184, 92], [255, 96, 74], [94, 209, 200], [191, 217, 255], [255, 214, 150]]
        for index in 0..<18 {
            let n = Double(index)
            let x: Double = Noise.hash(n * 3.1 + 1) * width
            let y: Double = height * (0.12 + Noise.hash(n * 5.7 + 2) * 0.6)
            let radius: Double = 12 + Noise.hash(n * 7.9 + 3) * 34
            let tint = palette[index % palette.count]
            let alpha: Double = 0.05 + Noise.hash(n * 9.3 + 4) * 0.1
            let disc = circle(x, y, radius)
            c.fill(disc, with: .color(rgba(tint[0], tint[1], tint[2], alpha)))
            c.stroke(disc, with: .color(rgba(tint[0], tint[1], tint[2], alpha * 0.9)), lineWidth: 1)
        }

        // 窗外的雨：斜着往下落的细线，落到底了从顶上再来
        var streaks = Path()
        for index in 0..<70 {
            let n = Double(index)
            let speed: Double = 900 + Noise.hash(n * 2.3 + 9) * 500
            let length: Double = 16 + Noise.hash(n * 4.7 + 8) * 22
            let travel: Double = height + length + 40
            let start: Double = Noise.hash(n * 6.1 + 7) * travel
            let fall: Double = (start + time * speed).truncatingRemainder(dividingBy: travel)
            let x: Double = Noise.hash(n * 8.9 + 6) * (width + 60) - 10
            let y: Double = fall - length
            streaks.move(to: point(x, y))
            streaks.addLine(to: point(x - length * 0.14, y + length))
        }
        c.stroke(streaks, with: .color(rgba(200, 220, 255, 0.09)), lineWidth: 1)

        // 玻璃上的水珠：大多不动，隔几颗有一颗慢慢往下滑，拖着一道水痕
        for index in 0..<46 {
            let n = Double(index)
            let x: Double = Noise.hash(n * 1.9 + 21) * width
            let radius: Double = 1.4 + Noise.hash(n * 3.3 + 22) * 2.4
            var y: Double = Noise.hash(n * 5.1 + 23) * height
            if index % 6 == 0 {
                let slide: Double = 14 + radius * 9
                y = (y + time * slide).truncatingRemainder(dividingBy: height + 20) - 10
                fill(c, x - 0.5, y - 26, 1, 26, vertical(y - 26, y, [
                    stop(0, rgba(210, 225, 255, 0)), stop(1, rgba(210, 225, 255, 0.12)),
                ]))
            }
            let drop = Path(ellipseIn: CGRect(x: x - radius, y: y - radius * 1.2, width: radius * 2,
                                              height: radius * 2.4))
            c.fill(drop, with: .color(rgba(190, 210, 240, 0.1)))
            c.fill(circle(x - radius * 0.3, y - radius * 0.5, radius * 0.35), with: .color(rgba(255, 255, 255, 0.28)))
        }
    }

    // MARK: - 海边

    /// 夜里的海边：月亮、海面上一道碎碎的月光，浪六秒一道地推过来（跟海浪的声音一个节奏）。
    private func drawSea(_ c: GraphicsContext) {
        let horizon: Double = height * 0.56
        let shore: Double = height * 0.86
        fill(c, 0, 0, width, horizon, vertical(0, horizon, [stop(0, hex(0x04060D)), stop(1, hex(0x0C1730))]))
        drawStars(c, count: 46, above: horizon * 0.92)

        let moonX: Double = width * 0.66, moonY: Double = height * 0.2
        let halo = Gradient(stops: [stop(0, rgba(244, 236, 214, 0.2)), stop(1, rgba(244, 236, 214, 0))])
        c.fill(circle(moonX, moonY, 130), with: .radialGradient(halo, center: point(moonX, moonY),
                                                               startRadius: 16, endRadius: 130))
        c.fill(circle(moonX, moonY, 21), with: .color(rgba(244, 236, 214, 0.95)))

        fill(c, 0, horizon, width, height - horizon, vertical(horizon, height, [
            stop(0, hex(0x0B1424)), stop(1, hex(0x04070D)),
        ]))
        fill(c, 0, horizon - 0.5, width, 1, .color(rgba(150, 175, 220, 0.22)))

        // 月光在海面上铺成的一道：远处窄、近处宽，碎碎地闪
        for index in 0..<80 {
            let n = Double(index)
            // 0 是最远（贴着海平线），1 是最近
            let depth: Double = pow(Noise.hash(n * 2.7 + 31), 1.8)
            let y: Double = horizon + 3 + depth * (shore - horizon - 6)
            let spread: Double = 6 + depth * 70
            let x: Double = moonX + (Noise.hash(n * 4.3 + 32) - 0.5) * 2 * spread
            let wide: Double = 3 + depth * 22 * (0.4 + Noise.hash(n * 6.7 + 33))
            let pace: Double = 1 + Noise.hash(n * 8.1 + 34) * 2
            let flicker: Double = 0.5 + 0.5 * sin(time * pace + n * 1.9)
            let alpha: Double = (0.1 + 0.3 * (1 - depth * 0.5)) * flicker
            fill(c, x - wide / 2, y, wide, 1 + depth * 1.2, .color(rgba(244, 236, 214, alpha)))
        }

        // 浪：几道淡淡的亮线，从远处慢慢推过来，越近越粗
        for index in 0..<4 {
            let phase: Double = (time / 24 + Double(index) / 4).truncatingRemainder(dividingBy: 1)
            let y: Double = horizon + 8 + pow(phase, 1.7) * (shore - horizon - 12)
            var line = Path()
            for step in 0...12 {
                let x: Double = width * Double(step) / 12
                let wobble: Double = sin(Double(step) * 0.9 + time * 0.6 + Double(index) * 2.1) * (1 + phase * 3)
                if step == 0 {
                    line.move(to: point(x, y + wobble))
                } else {
                    line.addLine(to: point(x, y + wobble))
                }
            }
            let bright: Double = 0.05 + 0.24 * phase * (1 - phase)
            c.stroke(line, with: .color(rgba(170, 195, 235, bright)), lineWidth: 1 + phase * 1.5)
        }

        // 沙滩，和一道涌上来又退下去的白边
        fill(c, 0, shore - 18, width, height - shore + 18, vertical(shore - 18, shore + 30, [
            stop(0, rgba(13, 11, 10, 0)), stop(0.4, hex(0x0D0B0A)), stop(1, hex(0x090807)),
        ]))
        let cycle: Double = (time / 6).truncatingRemainder(dividingBy: 1)
        let reach: Double = exp(-pow((cycle - 0.35) / 0.18, 2))
        let edge: Double = shore - 6 + 16 * reach
        var foam = Path()
        for step in 0...16 {
            let x: Double = width * Double(step) / 16
            let ripple: Double = sin(Double(step) * 1.3 + time * 0.8) * 2.5 + sin(Double(step) * 0.5 + 1) * 3
            if step == 0 {
                foam.move(to: point(x, edge + ripple))
            } else {
                foam.addLine(to: point(x, edge + ripple))
            }
        }
        c.stroke(foam, with: .color(rgba(220, 232, 250, 0.1 + 0.28 * reach)), lineWidth: 1.5 + 1.5 * reach)
    }

    // MARK: - 小工具

    private func fill(_ c: GraphicsContext, _ x: Double, _ y: Double, _ width: Double, _ height: Double,
                      _ shading: GraphicsContext.Shading) {
        c.fill(Path(CGRect(x: x, y: y, width: width, height: height)), with: shading)
    }

    private func circle(_ x: Double, _ y: Double, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    private func point(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: x, y: y)
    }

    private func hex(_ value: UInt32) -> Color {
        Color(hex: value)
    }

    private func rgba(_ red: Double, _ green: Double, _ blue: Double, _ alpha: Double = 1) -> Color {
        Color(.sRGB, red: Noise.clamp(red / 255, 0, 1), green: Noise.clamp(green / 255, 0, 1),
              blue: Noise.clamp(blue / 255, 0, 1), opacity: Noise.clamp(alpha, 0, 1))
    }

    private func stop(_ location: Double, _ color: Color) -> Gradient.Stop {
        Gradient.Stop(color: color, location: location)
    }

    /// 从上到下的渐变。
    private func vertical(_ from: Double, _ to: Double, _ stops: [Gradient.Stop]) -> GraphicsContext.Shading {
        .linearGradient(Gradient(stops: stops), startPoint: point(0, from), endPoint: point(0, to))
    }
}

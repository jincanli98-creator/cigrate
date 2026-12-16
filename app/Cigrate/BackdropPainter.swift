import SwiftUI

/// 场景的背景：在哪抽（Backdrop），加上从记录里算出来的天色、亮窗（Scenery）。画在最底下，烟、打火机、烟雾都盖在它上面。
/// 都画得很暗，主角还是烟和火；只用渐变、小色块和细线，每一帧重画也不费事。
/// 东西摆在哪都是照编号算出来的（Noise.hash），不用存：同一个编号永远在同一个地方。
/// 坐标是原型画面里的（宽 390），调用的地方先把画布缩放好。原型里还没有场景。
struct BackdropPainter {
    /// 窗外现在是什么样：在哪、天亮到哪了、城里的窗亮了几成、这一程走了多远（Journal.scenery）。
    let scenery: Scenery
    /// 画面有多高。
    let height: Double
    /// 现在的时刻：星星闪、雨往下落、浪一阵一阵地来、窗外的景往后退，都看它。
    let time: Double

    private var width: Double {
        Stage.width
    }

    func draw(_ context: GraphicsContext) {
        switch scenery.place {
        case .dark:
            break
        case .rooftop:
            drawRooftop(context)
        case .rain:
            drawRain(context)
        case .sea:
            drawSea(context)
        case .train:
            drawTrain(context)
        case .plane:
            drawPlane(context)
        }
    }

    // MARK: - 天台

    /// 天台：头顶是星星，远处三排楼亮着窗，脚下是一道女儿墙。
    /// 这是「长的一程」的主场，天色跟着没抽真烟的日子走：头三天（和抽了真烟的那天）下雨，第 7 天月亮出来，
    /// 过了 14 天天边一点点变白，第 30 天日出。每忍住一次，楼里多亮一扇窗。
    private func drawRooftop(_ c: GraphicsContext) {
        let horizon: Double = height * 0.64
        // 0 是夜里，1 是日出
        let dawn: Double = Noise.smooth(14, 30, scenery.days)
        let wet = scenery.isRaining
        fill(c, 0, 0, width, height, vertical(0, height, [
            stop(0, sky(dawn, wet, [4, 6, 14], [12, 22, 48], [56, 92, 150])),
            stop(0.45, sky(dawn, wet, [10, 16, 36], [44, 46, 86], [150, 150, 184])),
            stop(0.64, sky(dawn, wet, [29, 24, 48], [150, 84, 80], [255, 190, 120])),
            stop(1, sky(dawn, wet, [10, 10, 18], [13, 12, 20], [22, 18, 24])),
        ]))
        drawStars(c, count: 70, left: 0, top: 0, wide: width, tall: horizon * 0.9,
                  dim: pow(1 - dawn, 1.5) * (wet ? 0.1 : 1))
        if !wet {
            let moon: Double = Noise.smooth(6, 8, scenery.days) * (1 - 0.8 * dawn)
            if moon > 0.01 {
                // 月亮放在中间偏右、往下一点：左上角是数字，右上角是按钮，别压着
                let moonX: Double = width * 0.56, moonY: Double = height * 0.215
                drawGlow(c, moonX, moonY, 90, [244, 236, 214], 0.2 * moon)
                c.fill(circle(moonX, moonY, 12), with: .color(rgba(244, 236, 214, 0.95 * moon)))
            }
        }
        // 地平线上的光：夜里是城市映上来的，越到后面越是天亮的那一片
        let band: Double = 150 + 170 * dawn
        let warmth: Double = (wet ? 0.07 : 0.13) + 0.3 * dawn
        fill(c, 0, horizon - band, width, band + 40, vertical(horizon - band, horizon + 40, [
            stop(0, rgba(255, 150, 80, 0)), stop(0.8, rgba(255, 150 + 30 * dawn, 80 + 30 * dawn, warmth)),
            stop(1, rgba(255, 150, 80, 0.04)),
        ]))
        // 太阳从楼后面升起来
        let rise: Double = Noise.smooth(0.7, 1, dawn)
        if rise > 0.01, !wet {
            let sunX: Double = width * 0.68, sunY: Double = horizon + 26 - 70 * rise
            drawGlow(c, sunX, sunY, 190, [255, 200, 130], 0.55 * rise)
            c.fill(circle(sunX, sunY, 19), with: .color(rgba(255, 226, 170, rise)))
        }
        let haze: Double = dawn * 0.55
        drawSkyline(c, row: 0, top: horizon - 46, tall: 44, shade: tint(mix([20, 26, 48], [112, 92, 104], haze)),
                    lit: scenery.lit * 0.9)
        drawSkyline(c, row: 1, top: horizon - 18, tall: 60, shade: tint(mix([13, 17, 34], [58, 48, 62], haze)),
                    lit: scenery.lit * 1.2)
        drawSkyline(c, row: 2, top: horizon + 34, tall: 70, shade: tint(mix([7, 9, 15], [24, 20, 28], haze)),
                    lit: scenery.lit * 0.6)
        if wet {
            drawStreaks(c, count: 70, alpha: 0.14)
        }
        let ledge: Double = height * 0.86
        fill(c, 0, ledge, width, height - ledge, .color(hex(0x050609)))
        fill(c, 0, ledge, width, 1.5, .color(rgba(120 + 100 * dawn, 135 + 40 * dawn, 170 - 40 * dawn, 0.35)))
    }

    /// 天空某一处的颜色：夜里、天刚亮、日出三个颜色之间照 dawn 过渡；下雨的时候蒙一层灰。
    private func sky(_ dawn: Double, _ wet: Bool, _ night: [Double], _ first: [Double], _ sun: [Double]) -> Color {
        let clear: [Double] = dawn < 0.5 ? mix(night, first, dawn * 2) : mix(first, sun, dawn * 2 - 1)
        return tint(wet ? mix(clear, [22, 26, 34], 0.55) : clear)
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
            drawWindows(c, seed: seed, x: x, roof: roof, wide: wide, lit: lit, bottom: min(height * 0.86, roof + 130))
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
    /// 哪一扇亮是照编号定的，lit 往上涨的时候亮着的不会灭，只会多出新的。
    private func drawWindows(_ c: GraphicsContext, seed: Double, x: Double, roof: Double, wide: Double,
                             lit: Double, bottom: Double) {
        let columns = Int((wide - 6) / 6)
        guard columns > 0 else { return }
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

    /// 星星：撒在一块长方形里，越往上越密，各自慢慢地闪。dim 是整体亮几成（天亮了、下雨了就看不见）。
    private func drawStars(_ c: GraphicsContext, count: Int, left: Double, top: Double, wide: Double,
                           tall: Double, dim: Double) {
        guard dim > 0.01 else { return }
        for index in 0..<count {
            let n = Double(index)
            let x: Double = left + Noise.hash(n * 1.7 + 3) * wide
            let y: Double = top + pow(Noise.hash(n * 2.9 + 11), 1.4) * tall
            let size: Double = 0.5 + Noise.hash(n * 4.1 + 5) * 0.8
            let base: Double = 0.25 + Noise.hash(n * 5.3 + 7) * 0.55
            let pace: Double = 0.8 + Noise.hash(n) * 1.6
            let twinkle: Double = 0.78 + 0.22 * sin(time * pace + n * 2.4)
            c.fill(circle(x, y, size), with: .color(rgba(225, 232, 255, base * dim * twinkle)))
        }
    }

    /// 雨：斜着往下落的细线，落到底了从顶上再来。
    private func drawStreaks(_ c: GraphicsContext, count: Int, alpha: Double) {
        var streaks = Path()
        for index in 0..<count {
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
        c.stroke(streaks, with: .color(rgba(200, 220, 255, alpha)), lineWidth: 1)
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

        drawStreaks(c, count: 70, alpha: 0.13)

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
        drawStars(c, count: 46, left: 0, top: 0, wide: width, tall: horizon * 0.92, dim: 1)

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

    // MARK: - 高铁上

    /// 夜里的车窗：远处的山慢慢往后退，村子的灯一盏一盏过去，近处的树和接触网的杆子飞快地掠过。
    /// 这一程越走到后面灯越多，快到站的时候远处出现一片城市。
    private func drawTrain(_ c: GraphicsContext) {
        let top: Double = height * 0.06, sill: Double = height * 0.8, horizon: Double = height * 0.5
        fill(c, 0, 0, width, height, .color(hex(0x090A0D)))
        let pane = Path(roundedRect: CGRect(x: 12, y: top, width: width - 24, height: sill - top), cornerRadius: 28)
        var g = c
        g.clip(to: pane)
        fill(g, 0, top, width, sill - top, vertical(top, sill, [
            stop(0, hex(0x04060E)), stop(0.55, hex(0x0B1328)), stop(0.62, hex(0x101A30)), stop(1, hex(0x05070B)),
        ]))
        drawStars(g, count: 46, left: 0, top: top, wide: width, tall: horizon - top - 30, dim: 0.8)

        // 远处的山：慢慢往后退
        var ridge = Path()
        ridge.move(to: point(0, sill))
        for step in 0...26 {
            let x: Double = width * Double(step) / 26
            let u: Double = (x + time * 5) / 90
            let cell: Double = u.rounded(.down)
            let f: Double = u - cell
            let ease: Double = f * f * (3 - 2 * f)
            let bump: Double = Noise.hash(cell * 1.3 + 40) * (1 - ease) + Noise.hash((cell + 1) * 1.3 + 40) * ease
            ridge.addLine(to: point(x, horizon - 4 - 30 * bump))
        }
        ridge.addLine(to: point(width, sill))
        ridge.closeSubpath()
        g.fill(ridge, with: .color(hex(0x070B17)))

        // 快到站了：远处出现一片城市
        let city: Double = Noise.smooth(0.6, 0.95, scenery.progress)
        if city > 0.01 {
            fill(g, 0, horizon - 60, width, 70, vertical(horizon - 60, horizon + 10, [
                stop(0, rgba(255, 150, 80, 0)), stop(1, rgba(255, 150, 80, 0.16 * city)),
            ]))
            let span: Double = 760
            for index in 0..<22 {
                let n = Double(index)
                let wide: Double = 20 + Noise.hash(n * 2.1 + 60) * 26
                let tall: Double = (16 + Noise.hash(n * 3.7 + 61) * 54) * city
                let x: Double = wrap(n * span / 22 - time * 14, span) - 60
                let roof: Double = horizon + 6 - tall
                fill(g, x, roof, wide, horizon + 30 - roof, .color(hex(0x0A0F1D)))
                drawWindows(g, seed: 300 + n, x: x, roof: roof, wide: wide, lit: 0.3 * city, bottom: horizon + 4)
            }
        }

        // 远处的灯：村子、路灯，越近到站越多
        for index in 0..<90 {
            let n = Double(index)
            guard Noise.hash(n * 9.7 + 50) <= 0.28 + 0.72 * scenery.progress else { continue }
            let depth: Double = Noise.hash(n * 3.3 + 51)
            let speed: Double = 9 + depth * 30
            let span: Double = width + 140
            let x: Double = wrap(Noise.hash(n * 5.9 + 52) * span - time * speed, span) - 70
            let y: Double = horizon + 2 + depth * depth * 70
            let isWarm = Noise.hash(n * 7.1 + 53) > 0.3
            let alpha: Double = (0.3 + 0.6 * Noise.hash(n * 1.1 + 54)) * (0.8 + 0.2 * sin(time * 3 + n))
            let color = isWarm ? rgba(255, 196, 120, alpha) : rgba(170, 210, 255, alpha)
            g.fill(circle(x, y, 0.8 + depth * 1.1), with: .color(color))
        }

        // 近处的树：一团一团黑影往后掠
        for index in 0..<16 {
            let n = Double(index)
            let x: Double = wrap(Noise.hash(n * 4.9 + 70) * 1100 - time * 260, 1100) - 150
            let big: Double = 26 + Noise.hash(n * 6.3 + 71) * 44
            g.fill(oval(x, sill - 26 - big * 0.2, big * 1.5, big), with: .color(rgba(3, 5, 9, 0.92)))
        }

        // 接触网：上面两道电线，杆子一根一根飞快地扫过去
        for wire in 0..<2 {
            var line = Path()
            for step in 0...13 {
                let x: Double = width * Double(step) / 13
                let y: Double = top + 34 + Double(wire) * 13 + sin(x / 62 + time * 23 + Double(wire)) * 2.2
                if step == 0 {
                    line.move(to: point(x, y))
                } else {
                    line.addLine(to: point(x, y))
                }
            }
            g.stroke(line, with: .color(rgba(2, 3, 6, 0.8)), lineWidth: 1.2)
        }
        let gap: Double = 1.3
        let pole: Double = width + 60 - time.truncatingRemainder(dividingBy: gap) / gap * (width + 620)
        fill(g, pole, top, 7, sill - top, .color(rgba(2, 3, 6, 0.9)))
        fill(g, pole - 26, top + 30, 44, 3, .color(rgba(2, 3, 6, 0.9)))

        // 隔一会儿掠过一盏灯：一道横着的光
        let lamp: Double = time.truncatingRemainder(dividingBy: 4.3) / 4.3
        let lampX: Double = width + 200 - lamp * 9 * (width + 400)
        if lampX > -260, lampX < width + 260 {
            let streak = Gradient(stops: [
                stop(0, rgba(255, 210, 150, 0)), stop(0.5, rgba(255, 210, 150, 0.34)), stop(1, rgba(255, 210, 150, 0)),
            ])
            fill(g, lampX - 130, horizon - 76, 260, 5,
                 .linearGradient(streak, startPoint: point(lampX - 130, 0), endPoint: point(lampX + 130, 0)))
        }
        // 玻璃上映着车厢里的一点暖光
        fill(g, 0, top, width, 90, vertical(top, top + 90, [
            stop(0, rgba(255, 190, 130, 0.07)), stop(1, rgba(255, 190, 130, 0)),
        ]))

        // 窗框和窗台
        c.stroke(pane, with: .color(rgba(120, 135, 170, 0.22)), lineWidth: 1.5)
        fill(c, 0, sill + 8, width, height - sill - 8, vertical(sill + 8, height, [
            stop(0, hex(0x101216)), stop(0.12, hex(0x0A0B0E)), stop(1, hex(0x050608)),
        ]))
        fill(c, 0, sill + 8, width, 1.2, .color(rgba(150, 160, 185, 0.26)))
    }

    // MARK: - 飞机上

    /// 夜里的舷窗：月亮、星星，底下是被月光照着的云海，机翼伸出去，翼尖一盏绿灯。
    /// 快到的时候云薄了，底下透出城市的灯。
    private func drawPlane(_ c: GraphicsContext) {
        fill(c, 0, 0, width, height, vertical(0, height, [
            stop(0, hex(0x0B0D12)), stop(0.6, hex(0x11141A)), stop(1, hex(0x07080B)),
        ]))
        let left: Double = 58, top: Double = height * 0.085
        let wide: Double = width - 116, tall: Double = height * 0.5
        let bottom: Double = top + tall, right: Double = left + wide
        let rim = Path(roundedRect: CGRect(x: left - 16, y: top - 16, width: wide + 32, height: tall + 32),
                       cornerRadius: 124)
        c.fill(rim, with: .color(hex(0x161920)))
        c.stroke(rim, with: .color(rgba(255, 255, 255, 0.06)), lineWidth: 1)
        let pane = Path(roundedRect: CGRect(x: left, y: top, width: wide, height: tall), cornerRadius: 108)
        var g = c
        g.clip(to: pane)

        let horizon: Double = top + tall * 0.6
        fill(g, left, top, wide, tall, vertical(top, bottom, [
            stop(0, hex(0x03050C)), stop(0.45, hex(0x0A1430)), stop(0.6, hex(0x22335E)), stop(0.66, hex(0x101A34)),
            stop(1, hex(0x070B16)),
        ]))
        drawStars(g, count: 60, left: left, top: top, wide: wide, tall: tall * 0.55, dim: 1)
        // 月亮在窗的右上：左边是离到站还有多久的那一条
        let moonX: Double = left + wide * 0.66, moonY: Double = top + tall * 0.24
        drawGlow(g, moonX, moonY, 70, [244, 236, 214], 0.16)
        g.fill(circle(moonX, moonY, 8), with: .color(rgba(244, 236, 214, 0.92)))

        // 快到了：云底下透出城市的灯（九盏一簇）
        let city: Double = Noise.smooth(0.6, 0.95, scenery.progress)
        if city > 0.01 {
            let span: Double = wide + 240
            for index in 0..<110 {
                let n = Double(index)
                let cluster = Double(index / 9)
                let centerX: Double = Noise.hash(cluster * 3.1 + 80), centerY: Double = Noise.hash(cluster * 5.3 + 81)
                let depth: Double = Noise.clamp(centerY * 0.8 + Noise.hash(n * 2.7 + 82) * 0.2, 0, 1)
                let offset: Double = (centerX + (Noise.hash(n * 4.1 + 83) - 0.5) * 0.22) * span
                let x: Double = left + wrap(offset - time * (10 + depth * 22), span) - 120
                let y: Double = horizon + 14 + depth * (bottom - horizon - 20)
                let flicker: Double = 0.75 + 0.25 * sin(time * 4 + n)
                let alpha: Double = city * (0.35 + 0.5 * Noise.hash(n * 6.7 + 84)) * flicker
                g.fill(circle(x, y, 0.7 + depth * 0.9), with: .color(rgba(255, 190, 110, alpha)))
            }
        }

        // 云海：一团一团被月光照着，慢慢往后退
        let cover: Double = 1 - 0.55 * city
        for index in 0..<30 {
            let n = Double(index)
            let depth: Double = Noise.hash(n * 2.3 + 90)
            let span: Double = wide + 360
            let x: Double = left + wrap(Noise.hash(n * 4.7 + 91) * span - time * (3 + depth * 13), span) - 180
            let y: Double = horizon + 6 + pow(depth, 1.5) * (bottom - horizon)
            let radiusX: Double = 34 + depth * 96, radiusY: Double = 6 + depth * 17
            g.fill(oval(x, y, radiusX, radiusY), with: .color(rgba(120, 140, 190, (0.07 + 0.09 * depth) * cover)))
            g.fill(oval(x - radiusX * 0.15, y - radiusY * 0.35, radiusX * 0.6, radiusY * 0.5),
                   with: .color(rgba(190, 205, 240, (0.04 + 0.05 * depth) * cover)))
        }

        // 机翼，翼尖一盏绿灯，隔一秒多闪一下白光
        let tipX: Double = right - 46, tipY: Double = horizon + 22
        var wing = Path()
        wing.move(to: point(left - 10, bottom - 96))
        wing.addLine(to: point(tipX - 8, tipY + 12))
        wing.addLine(to: point(tipX + 4, tipY - 14))
        wing.addLine(to: point(tipX + 10, tipY - 13))
        wing.addLine(to: point(tipX + 6, tipY + 22))
        wing.addLine(to: point(left - 10, bottom - 14))
        wing.closeSubpath()
        g.fill(wing, with: .color(hex(0x05070C)))
        var edge = Path()
        edge.move(to: point(left - 10, bottom - 96))
        edge.addLine(to: point(tipX - 8, tipY + 12))
        edge.addLine(to: point(tipX + 4, tipY - 14))
        g.stroke(edge, with: .color(rgba(150, 170, 215, 0.26)), lineWidth: 1)
        drawGlow(g, tipX + 7, tipY - 13, 12, [80, 255, 150], 0.5)
        g.fill(circle(tipX + 7, tipY - 13, 1.7), with: .color(rgba(120, 255, 170, 0.95)))
        if time.truncatingRemainder(dividingBy: 1.4) < 0.08 {
            drawGlow(g, tipX + 7, tipY - 13, 38, [255, 255, 255], 0.5)
            g.fill(circle(tipX + 7, tipY - 13, 2.6), with: .color(.white))
        }

        // 拉下来一点的遮光板
        fill(g, left, top, wide, 34, .color(hex(0x181B22)))
        fill(g, left, top + 34, wide, 1.2, .color(rgba(255, 255, 255, 0.1)))
        fill(g, left + wide / 2 - 16, top + 24, 32, 4, .color(rgba(255, 255, 255, 0.13)))
        c.stroke(pane, with: .color(rgba(170, 185, 215, 0.2)), lineWidth: 2)

        // 前面的椅背
        let seat: Double = height * 0.82
        fill(c, 0, seat, width, height - seat, vertical(seat, height, [stop(0, hex(0x0D0F13)), stop(1, hex(0x050608))]))
        fill(c, 0, seat, width, 1.2, .color(rgba(150, 160, 185, 0.2)))
    }

    // MARK: - 小工具

    private func fill(_ c: GraphicsContext, _ x: Double, _ y: Double, _ width: Double, _ height: Double,
                      _ shading: GraphicsContext.Shading) {
        c.fill(Path(CGRect(x: x, y: y, width: width, height: height)), with: shading)
    }

    private func circle(_ x: Double, _ y: Double, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    private func oval(_ x: Double, _ y: Double, _ radiusX: Double, _ radiusY: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - radiusX, y: y - radiusY, width: radiusX * 2, height: radiusY * 2))
    }

    /// 一团光：中间最亮，往外淡到没有。
    private func drawGlow(_ c: GraphicsContext, _ x: Double, _ y: Double, _ radius: Double, _ color: [Double],
                          _ alpha: Double) {
        let fade = Gradient(stops: [stop(0, tint(color, alpha)), stop(1, tint(color, 0))])
        c.fill(circle(x, y, radius), with: .radialGradient(fade, center: point(x, y), startRadius: 0,
                                                           endRadius: radius))
    }

    /// 两个颜色（红绿蓝，0...255）之间取一点。
    private func mix(_ a: [Double], _ b: [Double], _ t: Double) -> [Double] {
        [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t]
    }

    private func tint(_ color: [Double], _ alpha: Double = 1) -> Color {
        rgba(color[0], color[1], color[2], alpha)
    }

    /// 把 value 折回 0..<span：往后退的景从左边出去了，再从右边进来。
    private func wrap(_ value: Double, _ span: Double) -> Double {
        let rest: Double = value.truncatingRemainder(dividingBy: span)
        return rest < 0 ? rest + span : rest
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

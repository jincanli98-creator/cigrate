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
    /// 窗外正碰上的那件小事（见闻）；没有是 nil。画在场景的最上面，烟和打火机再盖在它上面。
    var sighting: SightingFrame?
    /// 要圈出来的那扇「你的窗」是第几扇，和圈出来以后过了几秒：刚忍住一次亮的那一扇、记录页里点开的那一扇。
    var highlight: (window: Int, seconds: Double)?
    /// 手机拿歪了多少（弧度，RitualScene.tilt）：雨还是朝真的下面落。小组件、记录页里没有，是 0。
    var tilt = 0.0
    /// 烟头的火星在哪、多亮：进了隧道，玻璃上映着它。没点着是 nil。
    var ember: (at: Vec, glow: Double)?
    /// 跟着吸气亮的那扇窗（Oddity.borrowedWindow）：是第几扇「你的窗」、现在多亮（0...1）。平常是 nil。
    var breathWindow: (window: Int, glow: Double)?

    private var width: Double {
        Stage.width
    }

    /// 脚下那一道（女儿墙、窗台、前面的椅背）被光照着的上沿在哪：从 top 往下 cap 那么厚。没有这一道的地方是 nil。
    /// 「抽一根」按钮上面那行提示照这个躲开它（RitualView.hintLift），不然字被横着切一刀。
    /// 这几个数跟 drawRooftop、drawTrain、drawPlane 里 drawLedge 用的是同一套：改一边要改另一边。
    /// isChristmas：圣诞那几天女儿墙的压顶上积着雪，亮的地方高出来一截（drawLedgeSnow），底下还挂着一串灯（drawLights）。
    static func ledge(_ place: Backdrop, height: Double, isChristmas: Bool = false) -> (top: Double, cap: Double)? {
        switch place {
        case .rooftop:
            let snow: Double = isChristmas ? 4 : 0
            return (top: height * 0.86 - snow, cap: (isChristmas ? 13.0 : 9.0) + snow)
        case .train:
            return (top: height * 0.8 + 8, cap: 12.0)
        case .plane:
            return (top: height * 0.82, cap: 14.0)
        case .dark, .rain, .sea:
            return nil
        }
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
        guard let sighting else { return }
        if let pane = Pane.of(scenery.place, height: height) {
            // 路上的见闻只画在玻璃里面（飞机上还要在遮光板底下）：窗框、窗台不能被盖住
            var glass = context
            glass.clip(to: Path(roundedRect: CGRect(x: pane.left, y: pane.top, width: pane.width, height: pane.height),
                                cornerRadius: pane.corner))
            if pane.clear > pane.top {
                glass.clip(to: Path(CGRect(x: pane.left, y: pane.clear, width: pane.width,
                                           height: pane.bottom - pane.clear)))
            }
            drawSighting(glass, sighting, pane: pane)
        } else {
            drawSighting(context, sighting, pane: nil)
        }
    }

    // MARK: - 天台

    /// 天台：头顶是星星，远处三排楼亮着窗，脚下是一道女儿墙。
    /// 这是「长的一程」的主场，天色跟着没抽真烟的日子走：头三天（和抽了真烟的那天）下雨，第 7 天月亮出来，
    /// 过了 14 天天边一点点变白，第 30 天日出。每忍住一次，楼里多亮一扇窗。
    /// 圣诞那几天（Christmas）：该下雨的日子下大雪，别的日子飘一点小雪；楼顶、女儿墙上积着雪，墙上挂着彩灯，
    /// 城里立着一棵亮着的树。天色还是那个意思，不变。
    private func drawRooftop(_ c: GraphicsContext) {
        let horizon: Double = height * Skyline.horizonShare
        // 0 是夜里，1 是日出
        let dawn: Double = Noise.smooth(14, 30, scenery.days)
        // 阴着天：平常是下雨，圣诞那几天是下大雪
        let isSnowy = scenery.isChristmas
        let grey = scenery.isRaining
        let wet = grey && !isSnowy
        // 阴天蒙的那层灰：下大雪的亮一点（雪把城里的光映回天上）
        let veil: [Double]? = grey ? (isSnowy ? [40, 42, 58] : [22, 26, 34]) : nil
        fill(c, 0, 0, width, height, vertical(0, height, [
            stop(0, sky(dawn, veil, [4, 6, 14], [12, 22, 48], [56, 92, 150])),
            stop(0.45, sky(dawn, veil, [10, 16, 36], [44, 46, 86], [150, 150, 184])),
            stop(0.64, sky(dawn, veil, [29, 24, 48], [150, 84, 80], [255, 190, 120])),
            stop(1, sky(dawn, veil, [10, 10, 18], [13, 12, 20], [22, 18, 24])),
        ]))
        drawStars(c, count: 70, left: 0, top: 0, wide: width, tall: horizon * 0.9,
                  dim: pow(1 - dawn, 1.5) * (grey ? 0.1 : 1))
        if let moon = Moon.of(.rooftop, height: height), moonShare > 0.01 {
            drawGlow(c, moon.x, moon.y, 90, [244, 236, 214], 0.2 * moonShare)
            c.fill(circle(moon.x, moon.y, moon.radius), with: .color(rgba(244, 236, 214, 0.95 * moonShare)))
        }
        // 地平线上的光：夜里是城市映上来的，越到后面越是天亮的那一片
        let band: Double = 150 + 170 * dawn
        let glow: Double = wet ? 0.07 : (grey ? 0.16 : 0.13)
        let warmth: Double = glow + 0.3 * dawn
        fill(c, 0, horizon - band, width, band + 40, vertical(horizon - band, horizon + 40, [
            stop(0, rgba(255, 150, 80, 0)), stop(0.8, rgba(255, 150 + 30 * dawn, 80 + 30 * dawn, warmth)),
            stop(1, rgba(255, 150, 80, 0.04)),
        ]))
        // 太阳从楼后面升起来
        let rise: Double = Noise.smooth(0.7, 1, dawn)
        if rise > 0.01, !grey {
            let sunX: Double = width * 0.68, sunY: Double = horizon + 26 - 70 * rise
            drawGlow(c, sunX, sunY, 190, [255, 200, 130], 0.55 * rise)
            c.fill(circle(sunX, sunY, 19), with: .color(rgba(255, 226, 170, rise)))
        }
        if isSnowy {
            // 远处的雪落在楼后面
            drawSnow(c, count: grey ? 340 : 40, near: false, alpha: grey ? 0.5 : 0.42, seed: 0)
        }
        let haze: Double = dawn * 0.55
        drawSkyline(c, row: 0, horizon: horizon, dawn: dawn, shade: tint(mix([20, 26, 48], [112, 92, 104], haze)))
        if isSnowy {
            drawTree(c, horizon: horizon, dawn: dawn)
        }
        drawSkyline(c, row: 1, horizon: horizon, dawn: dawn, shade: tint(mix([13, 17, 34], [58, 48, 62], haze)))
        if isSnowy, grey {
            drawSnow(c, count: 190, near: false, alpha: 0.42, seed: 400)
        }
        drawSkyline(c, row: 2, horizon: horizon, dawn: dawn, shade: tint(mix([7, 9, 15], [24, 20, 28], haze)))
        if let highlight {
            drawHighlight(c, window: highlight.window, seconds: highlight.seconds, horizon: horizon)
        }
        if let breathWindow, breathWindow.glow > 0.01, breathWindow.window < Skyline.mine.count {
            // 一扇还黑着的窗跟着吸气亮起来：比别的窗亮，带一圈光，松口就暗下去
            let corner = Skyline.origin(of: Skyline.mine[breathWindow.window])
            let x: Double = corner.x + Skyline.windowWidth / 2, y: Double = horizon + corner.y + Skyline.windowHeight / 2
            // 圣诞那几天它亮的就是抽完以后那种彩色（Scenery.festive）
            let festive: [Double]? = scenery.isChristmas ? BackdropPainter.festiveColor(breathWindow.window) : nil
            let pane: [Double] = festive.map { mix($0, [255, 255, 255], 0.35) } ?? [255, 232, 186]
            if y < height * 0.86 {
                drawGlow(c, x, y, 26, festive ?? [255, 196, 120], 0.55 * breathWindow.glow)
                fill(c, corner.x - 0.4, horizon + corner.y - 0.4, Skyline.windowWidth + 0.8, Skyline.windowHeight + 0.8,
                     .color(tint(pane, breathWindow.glow)))
            }
        }
        if wet {
            drawStreaks(c, count: 70, alpha: 0.14)
        }
        // 脚下的女儿墙：水泥的，顶上一道压顶被城里的光（天亮了是天光）照着，正面一节一节的缝、雨水冲出来的印子
        let ledge: Double = height * 0.86
        drawLedge(c, top: ledge, cap: 9, face: mix([24, 26, 34], [46, 40, 46], dawn),
                  light: mix([96, 106, 136], [214, 176, 146], dawn), grain: 1, joints: 104, stains: true)
        if wet {
            // 下着雨，压顶上湿的，反着一道光
            fill(c, 0, ledge + 1.5, width, 1.4, .color(rgba(170, 190, 230, 0.22)))
        }
        if isSnowy {
            drawLedgeSnow(c, top: ledge, dawn: dawn)
            drawLights(c, top: ledge)
            drawSnow(c, count: grey ? 110 : 14, near: true, alpha: grey ? 0.62 : 0.5, seed: 600)
        }
    }

    /// 月亮这会儿有多亮（0...1）。天台上第 7 天才出来，天亮了淡下去，阴着天看不见；海边、舷窗里一直有。
    private var moonShare: Double {
        guard scenery.place == .rooftop else { return 1 }
        guard !scenery.isRaining else { return 0 }
        return Noise.smooth(6, 8, scenery.days) * (1 - 0.8 * Noise.smooth(14, 30, scenery.days))
    }

    /// 脚下（手边）的一道台面：女儿墙、窗台、前面的椅背。不画成一块平平的黑：
    /// 上沿一条被光照着的压顶（top 往下 cap 那么厚），压顶底下一道阴影，正面从上往下慢慢暗下去、中间被前面的光映亮一点，
    /// 再撒一层细细的颗粒（水泥、塑料的纹理，grain 是多明显）。joints 是正面每隔多远一道竖缝（0 是没有），
    /// stains 是压顶底下往下淌的几道水印。face、light 是正面最亮处、压顶被照到的颜色（0...255）。
    private func drawLedge(_ c: GraphicsContext, top: Double, cap: Double, face: [Double], light: [Double],
                           grain: Double, joints: Double, stains: Bool) {
        let front: Double = top + cap
        let tall: Double = height - front
        guard tall > 0 else { return }
        // 正面
        fill(c, 0, front, width, tall, vertical(front, height, [
            stop(0, tint(face)), stop(0.45, tint(mix(face, [0, 0, 0], 0.45))), stop(1, tint(mix(face, [0, 0, 0], 0.75))),
        ]))
        // 前面（烟、手机这边）的光把正面中间映亮一点
        let pool = Gradient(stops: [stop(0, tint(light, 0.09)), stop(1, tint(light, 0))])
        fill(c, 0, front, width, tall, .radialGradient(pool, center: point(width * 0.5, front), startRadius: 0,
                                                      endRadius: width * 0.75))
        if stains {
            for index in 0..<11 {
                let n = Double(index)
                let x: Double = Noise.hash(n * 3.1 + 90) * width
                let long: Double = tall * (0.2 + 0.5 * Noise.hash(n * 5.7 + 91))
                let wide: Double = 3 + 9 * Noise.hash(n * 7.3 + 92)
                fill(c, x, front, wide, long, vertical(front, front + long, [
                    stop(0, rgba(0, 0, 0, 0.16)), stop(1, rgba(0, 0, 0, 0)),
                ]))
            }
        }
        if joints > 0 {
            var x: Double = joints * 0.55
            while x < width {
                fill(c, x, top, 1, cap + tall, .color(rgba(0, 0, 0, 0.32)))
                fill(c, x + 1, top, 0.8, cap + tall, .color(tint(light, 0.06)))
                x += joints
            }
        }
        // 细细的颗粒：一半亮一半暗，位置是定的，不闪
        if grain > 0 {
            var bright = Path()
            var dark = Path()
            for index in 0..<240 {
                let n = Double(index)
                let x: Double = Noise.hash(n * 1.37 + 7) * width
                let y: Double = top + Noise.hash(n * 2.71 + 8) * (cap + tall)
                let size: Double = 0.6 + Noise.hash(n * 4.13 + 9) * 1.1
                let speck = CGRect(x: x, y: y, width: size, height: size)
                if index % 2 == 0 {
                    bright.addEllipse(in: speck)
                } else {
                    dark.addEllipse(in: speck)
                }
            }
            c.fill(bright, with: .color(tint(light, 0.1 * grain)))
            c.fill(dark, with: .color(rgba(0, 0, 0, 0.3 * grain)))
        }
        // 压顶：上面被照着，往下暗一点；最上沿一道亮边，底下一道阴影
        fill(c, 0, top, width, cap, vertical(top, front, [
            stop(0, tint(mix(light, face, 0.35))), stop(1, tint(mix(light, face, 0.75))),
        ]))
        fill(c, 0, top, width, 1.2, .color(tint(light, 0.6)))
        fill(c, 0, front, width, 5, vertical(front, front + 5, [stop(0, rgba(0, 0, 0, 0.55)), stop(1, rgba(0, 0, 0, 0))]))
    }

    /// 天空某一处的颜色：夜里、天刚亮、日出三个颜色之间照 dawn 过渡；阴天蒙一层灰（veil，晴天是 nil）。
    private func sky(_ dawn: Double, _ veil: [Double]?, _ night: [Double], _ first: [Double], _ sun: [Double]) -> Color {
        let clear: [Double] = dawn < 0.5 ? mix(night, first, dawn * 2) : mix(first, sun, dawn * 2 - 1)
        guard let veil else { return tint(clear) }
        return tint(mix(clear, veil, 0.55))
    }

    /// 一排楼：从左到右一栋挨一栋，楼摆在哪、高矮宽窄照编号定（Skyline，竖着从地平线量）。
    private func drawSkyline(_ c: GraphicsContext, row: Int, horizon: Double, dawn: Double, shade: Color) {
        for building in Skyline.buildings[row] {
            let roof: Double = horizon + building.roof
            fill(c, building.x, roof, building.wide, height - roof, .color(shade))
            drawCityWindows(c, building, horizon: horizon, bottom: min(height * 0.86, roof + Skyline.windowDepth))
            if scenery.isChristmas {
                drawRoofSnow(c, building, roof: roof, dawn: dawn)
            }
            if building.isTower {
                // 最高的几栋顶上有一盏红灯，一闪一闪（积了雪就架在雪上面）
                let blink: Double = sin(time * 2.1 + building.seed) > 0.2 ? 0.9 : 0.15
                let lamp: Double = roof - (scenery.isChristmas ? (scenery.isRaining ? 4.2 : 3.6) : 3)
                c.fill(circle(building.x + building.wide / 2, lamp, 1.6), with: .color(rgba(255, 70, 50, blink)))
            }
        }
    }

    /// 天台那片城里一栋楼的窗：哪一扇亮看 Skyline.isLit（你的窗照忍住了几次，别的照亮了几成）。
    /// 大多是暖黄的，少数是冷白的，亮度各不一样。圣诞那几天忍住点亮的那几扇是彩色的（Scenery.festive）。
    private func drawCityWindows(_ c: GraphicsContext, _ building: Skyline.Building, horizon: Double, bottom: Double) {
        let columns = building.columns
        guard columns > 0 else { return }
        var floor = 0
        while horizon + building.window(column: 0, floor: floor).y < bottom {
            let y: Double = horizon + building.window(column: 0, floor: floor).y
            for column in 0..<columns {
                let window = Skyline.Window(row: building.row, building: building.index, column: column, floor: floor)
                guard Skyline.isLit(window, building: building, lit: scenery.lit, resisted: scenery.resisted)
                else { continue }
                if !scenery.festive.isEmpty, let rank = Skyline.mineRank[window], scenery.festive.contains(rank) {
                    let color = BackdropPainter.festiveColor(rank)
                    let x: Double = building.x + 4 + Double(column) * 6
                    drawGlow(c, x + Skyline.windowWidth / 2, y + Skyline.windowHeight / 2, 7, color, 0.5)
                    fill(c, x, y, Skyline.windowWidth, Skyline.windowHeight,
                         .color(tint(mix(color, [255, 255, 255], 0.25), 0.95)))
                    continue
                }
                let dice = building.dice(column: column, floor: floor)
                let isWarm = Noise.hash(dice * 91.7) > 0.25
                let glow: Double = 0.35 + Noise.hash(dice * 53.1) * 0.5
                let color = isWarm ? rgba(255, 200, 120, glow) : rgba(165, 210, 255, glow * 0.8)
                fill(c, building.x + 4 + Double(column) * 6, y, Skyline.windowWidth, Skyline.windowHeight, .color(color))
            }
            floor += 1
        }
    }

    /// 圈出一扇你的窗：它先亮起来、一圈光往外散开，之后一圈细光慢慢地一呼一吸。
    private func drawHighlight(_ c: GraphicsContext, window rank: Int, seconds: Double, horizon: Double) {
        guard rank >= 0, rank < Skyline.mine.count else { return }
        let corner = Skyline.origin(of: Skyline.mine[rank])
        let x: Double = corner.x + Skyline.windowWidth / 2, y: Double = horizon + corner.y + Skyline.windowHeight / 2
        guard y < height * 0.86 else { return }
        let appear: Double = Noise.smooth(0, 0.7, seconds)
        // 圣诞那几天忍住的那一扇是彩色的，圈出来的光也跟着它的颜色
        let isFestive = scenery.festive.contains(rank)
        let color: [Double] = isFestive ? BackdropPainter.festiveColor(rank) : [255, 200, 120]
        let pane: [Double] = isFestive ? mix(color, [255, 255, 255], 0.35) : [255, 228, 175]
        drawGlow(c, x, y, 30, color, 0.5 * appear)
        fill(c, corner.x - 0.4, horizon + corner.y - 0.4, Skyline.windowWidth + 0.8, Skyline.windowHeight + 0.8,
             .color(tint(pane, appear)))
        // 亮起来的那一下：一圈光散开
        let burst: Double = Noise.clamp(seconds / 1.3, 0, 1)
        if burst < 1 {
            c.stroke(circle(x, y, 4 + 30 * burst), with: .color(rgba(255, 214, 150, 0.7 * (1 - burst))), lineWidth: 1.2)
        }
        let breath: Double = 0.5 + 0.5 * sin(seconds * 2.2)
        c.stroke(circle(x, y, 7.5 + 1.5 * breath), with: .color(rgba(255, 214, 150, (0.35 + 0.35 * breath) * appear)),
                 lineWidth: 1)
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

    /// 雨：斜着往下落的细线，落到底了从顶上再来。手机拿歪了，雨丝还是朝真的下面（平常就带一点斜）。
    private func drawStreaks(_ c: GraphicsContext, count: Int, alpha: Double) {
        // 雨丝朝哪边斜（弧度，从屏幕的正下方量）：竖直拿着的时候往左偏一点点，是原来的 0.14
        let lean: Double = Noise.clamp(tilt, -1.2, 1.2)
        let slant: Double = lean - atan(0.14)
        let slantX: Double = sin(slant), slantY: Double = cos(slant)
        // 歪着的时候雨顺着斜的方向落：每往下落一点，横着偏这么多
        let drift: Double = tan(lean)
        var streaks = Path()
        for index in 0..<count {
            let n = Double(index)
            let speed: Double = 900 + Noise.hash(n * 2.3 + 9) * 500
            let length: Double = 16 + Noise.hash(n * 4.7 + 8) * 22
            let travel: Double = height + length + 40
            let start: Double = Noise.hash(n * 6.1 + 7) * travel
            let fall: Double = (start + time * speed).truncatingRemainder(dividingBy: travel)
            var x: Double = Noise.hash(n * 8.9 + 6) * (width + 60) - 10
            if drift != 0 {
                // 出了边从另一边回来
                x = wrap(x + 10 + fall * drift, width + 60) - 10
            }
            let y: Double = fall - length
            streaks.move(to: point(x, y))
            streaks.addLine(to: point(x + length * slantX, y + length * slantY))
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
        guard let moon = Moon.of(.sea, height: height) else { return }
        let horizon: Double = height * 0.56
        let shore: Double = height * 0.86
        fill(c, 0, 0, width, horizon, vertical(0, horizon, [stop(0, hex(0x04060D)), stop(1, hex(0x0C1730))]))
        drawStars(c, count: 46, left: 0, top: 0, wide: width, tall: horizon * 0.92, dim: 1)

        let moonX: Double = moon.x, moonY: Double = moon.y
        let halo = Gradient(stops: [stop(0, rgba(244, 236, 214, 0.2)), stop(1, rgba(244, 236, 214, 0))])
        c.fill(circle(moonX, moonY, 130), with: .radialGradient(halo, center: point(moonX, moonY),
                                                               startRadius: 16, endRadius: 130))
        c.fill(circle(moonX, moonY, moon.radius), with: .color(rgba(244, 236, 214, 0.95)))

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
        if scenery.isChristmas {
            // 圣诞那几天：海上飘着小雪
            drawSnow(c, count: 56, near: false, alpha: 0.42, seed: 0)
            drawSnow(c, count: 16, near: true, alpha: 0.5, seed: 600)
        }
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
        // 山顶的那条线：圣诞那几天积着雪，描一道亮边
        var crest = Path()
        ridge.move(to: point(0, sill))
        for step in 0...26 {
            let x: Double = width * Double(step) / 26
            let u: Double = (x + time * 5) / 90
            let cell: Double = u.rounded(.down)
            let f: Double = u - cell
            let ease: Double = f * f * (3 - 2 * f)
            let bump: Double = Noise.hash(cell * 1.3 + 40) * (1 - ease) + Noise.hash((cell + 1) * 1.3 + 40) * ease
            let peak = point(x, horizon - 4 - 30 * bump)
            ridge.addLine(to: peak)
            if step == 0 {
                crest.move(to: peak)
            } else {
                crest.addLine(to: peak)
            }
        }
        ridge.addLine(to: point(width, sill))
        ridge.closeSubpath()
        g.fill(ridge, with: .color(hex(0x070B17)))
        if scenery.isChristmas {
            g.stroke(crest, with: .color(rgba(150, 170, 215, 0.34)), lineWidth: 1.6)
        }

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
        if scenery.isChristmas {
            drawPassingSnow(g, top: top, bottom: sill)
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

        // 窗框和窗台：窗台被车厢里的暖光照着
        c.stroke(pane, with: .color(rgba(120, 135, 170, 0.22)), lineWidth: 1.5)
        drawLedge(c, top: sill + 8, cap: 12, face: [26, 27, 32], light: [150, 142, 132], grain: 0.5, joints: 0,
                  stains: false)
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
        if let moon = Moon.of(.plane, height: height) {
            drawGlow(g, moon.x, moon.y, 70, [244, 236, 214], 0.16)
            g.fill(circle(moon.x, moon.y, moon.radius), with: .color(rgba(244, 236, 214, 0.92)))
        }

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

        // 前面的椅背：上沿圆一点、亮一点，布面有细细的纹理
        let seat: Double = height * 0.82
        drawLedge(c, top: seat, cap: 14, face: [26, 28, 34], light: [118, 126, 148], grain: 0.6, joints: 0,
                  stains: false)
    }

    // MARK: - 窗外的小事

    /// 窗外碰上的那件小事。都画得小、远，像真的在窗外；点中了的有一点反应（SightingFrame.reaction）。
    /// pane 是车窗（舷窗）的玻璃：路上的那几样照它摆（c 已经裁到玻璃里了）；不在路上是 nil。
    private func drawSighting(_ c: GraphicsContext, _ s: SightingFrame, pane: Pane?) {
        let p: Double = s.progress
        // 出现、离开的时候淡入淡出
        let fade: Double = Noise.smooth(0, 0.06, p) * (1 - Noise.smooth(0.92, 1, p))
        // 点中以后的那点反应还剩几成（1 是刚点中）
        let reacting: Double = s.reaction.map { 1 - Noise.clamp($0 / s.sighting.reactionSeconds, 0, 1) } ?? 0
        switch s.sighting {
        case .shootingStar:
            drawShootingStar(c, s, reacting: reacting)
        case .cat:
            drawCat(c, s, fade: fade, reacting: reacting)
        case .nightFlight:
            let at = s.position
            c.fill(circle(at.x, at.y, 1.1), with: .color(rgba(225, 232, 255, 0.75 * fade)))
            let beacon: Double = sin(time * 5.5 + s.seed) > 0.35 ? 0.95 : 0.12
            c.fill(circle(at.x + 3.2, at.y + 0.8, 1), with: .color(rgba(255, 70, 60, beacon * fade)))
            if time.truncatingRemainder(dividingBy: 1.2) < 0.07 {
                drawGlow(c, at.x - 3, at.y + 0.6, 9, [255, 255, 255], 0.7 * fade)
            }
            if reacting > 0 {
                // 打开了着陆灯：一道白光
                drawGlow(c, at.x - 2, at.y + 1, 26, [235, 240, 255], 0.6 * reacting * fade)
                c.fill(circle(at.x - 2, at.y + 1, 2.2), with: .color(rgba(255, 255, 255, reacting * fade)))
            }
        case .lantern:
            let at = s.position
            let size: Double = 4.8 - 2.2 * p
            let flicker: Double = 0.85 + 0.15 * sin(time * 9 + s.seed)
            let bright: Double = 1 + 1.3 * reacting
            drawGlow(c, at.x, at.y, (14 + 10 * reacting) * size / 3, [255, 160, 70], 0.42 * fade * flicker * bright)
            let body = Path(roundedRect: CGRect(x: at.x - size * 0.6, y: at.y - size * 0.8, width: size * 1.2,
                                                height: size * 1.6), cornerRadius: size * 0.4)
            c.fill(body, with: .color(rgba(255, 200, 130, 0.95 * fade * min(1, flicker * bright))))
        case .fireworks:
            for index in 0..<3 {
                let burst = s.burst(index)
                drawBurst(c, at: burst.center, local: (p - burst.start) / 0.42, tone: index, scale: 1)
            }
            if let tap = s.tap, let since = s.reaction {
                drawBurst(c, at: tap, local: since / s.sighting.reactionSeconds, tone: 3, scale: 1.4)
            }
        case .birds:
            let center = s.position
            let spread: Double = 1 + 1.6 * reacting
            let offsets: [(Double, Double)] = [(0, 0), (-13, -6), (-24, 4), (-9, 9), (-21, -11)]
            for (index, offset) in offsets.enumerated() {
                let x: Double = center.x + offset.0 * spread, y: Double = center.y + offset.1 * spread
                let flap: Double = sin(time * (9 + 6 * reacting) + Double(index) * 1.3)
                var wing = Path()
                wing.move(to: point(x - 4.5, y - 2.5 * flap))
                wing.addLine(to: point(x, y))
                wing.addLine(to: point(x + 4.5, y - 2.5 * flap))
                c.stroke(wing, with: .color(rgba(10, 10, 16, 0.9 * fade)), lineWidth: 1.6)
            }
        case .boat:
            let at = s.position
            // 被点中了：船上的灯闪三下回你
            let blink: Double = reacting > 0 ? (sin((1 - reacting) * s.sighting.reactionSeconds * 11) > 0 ? 1 : 0.15) : 1
            var hull = Path()
            hull.move(to: point(at.x - 9, at.y - 1))
            hull.addLine(to: point(at.x + 9, at.y - 1))
            hull.addLine(to: point(at.x + 6, at.y + 2))
            hull.addLine(to: point(at.x - 6, at.y + 2))
            hull.closeSubpath()
            c.fill(hull, with: .color(rgba(3, 5, 10, fade)))
            fill(c, at.x - 0.5, at.y - 10, 1, 9, .color(rgba(3, 5, 10, fade)))
            drawGlow(c, at.x, at.y - 10, 12 + 8 * reacting, [255, 205, 140], 0.5 * fade * blink)
            c.fill(circle(at.x, at.y - 10, 1.2), with: .color(rgba(255, 228, 175, fade * blink)))
            fill(c, at.x - 0.6, at.y + 3, 1.2, 12, vertical(at.y + 3, at.y + 15, [
                stop(0, rgba(255, 205, 140, 0.28 * fade * blink)), stop(1, rgba(255, 205, 140, 0)),
            ]))
        case .lightning:
            drawLightning(c, s)
        case .passingTrain:
            if let pane {
                drawPassingTrain(c, s, pane: pane)
            }
        case .tunnel:
            if let pane {
                drawTunnel(c, s, pane: pane)
            }
        case .bridge:
            if let pane {
                drawBridge(c, s, pane: pane, fade: fade)
            }
        case .storm:
            if let pane {
                drawStorm(c, s, pane: pane, fade: fade, reacting: reacting)
            }
        case .aurora:
            if let pane {
                drawAurora(c, s, pane: pane, fade: fade, reacting: reacting)
            }
        case .sleigh:
            drawSleigh(c, s, fade: fade, reacting: reacting)
        }
    }

    // MARK: - 路上的见闻

    /// 对面来的车：贴着窗冲过去的一大片黑影，中间一排亮着的窗快得连成一条光带，一格一格地闪。
    /// 车头的大灯先亮一下，三秒多以后车尾的红灯一闪，窗外又回来了。
    private func drawPassingTrain(_ c: GraphicsContext, _ s: SightingFrame, pane: Pane) {
        let front: Double = s.trainFront
        let back: Double = front + SightingFrame.trainLength
        let roof: Double = pane.horizon - height * 0.15
        let band: Double = pane.horizon - height * 0.07
        let bandTall: Double = height * 0.085
        let lamp: Double = band + bandTall + 26
        // 车头的大灯：比车头先到
        if front > pane.left - 160 {
            drawGlow(c, front + 6, lamp, 150, [235, 240, 255], 0.5)
            drawGlow(c, front + 14, lamp, 36, [255, 255, 255], 0.9)
        }
        let from: Double = max(pane.left, front), to: Double = min(pane.right, back)
        guard to > from else { return }
        // 车身：车头车尾是斜下去的
        let nose: Double = 170
        let chin: Double = roof + (pane.bottom - roof) * 0.5
        var body = Path()
        body.move(to: point(front, pane.bottom))
        body.addLine(to: point(front, chin))
        body.addQuadCurve(to: point(front + nose, roof), control: point(front + 30, roof + 8))
        body.addLine(to: point(back - nose, roof))
        body.addQuadCurve(to: point(back, chin), control: point(back - 30, roof + 8))
        body.addLine(to: point(back, pane.bottom))
        body.closeSubpath()
        c.fill(body, with: vertical(roof, pane.bottom, [
            stop(0, hex(0x10141E)), stop(0.25, hex(0x090B12)), stop(1, hex(0x030406)),
        ]))
        var g = c
        g.clip(to: body)
        // 车顶被天光照着的一道边
        fill(g, from, roof, to - from, 1.4, .color(rgba(150, 170, 215, 0.28)))
        // 一排亮着的窗：快得连成一条光带
        fill(g, from, band, to - from, bandTall, vertical(band, band + bandTall, [
            stop(0, rgba(255, 210, 150, 0.62)), stop(0.45, rgba(255, 232, 190, 0.9)), stop(1, rgba(255, 196, 124, 0.55)),
        ]))
        // 窗和窗之间的柱子：糊成一道一道暗的，跟着车飞过去
        let pitch: Double = 110
        let smear = Gradient(stops: [
            stop(0, rgba(10, 12, 18, 0)), stop(0.5, rgba(10, 12, 18, 0.5)), stop(1, rgba(10, 12, 18, 0)),
        ])
        var pillar: Double = ((from - front) / pitch).rounded(.down)
        while front + pillar * pitch < to {
            // 太快了，柱子的边是糊的：两头淡、中间暗
            let x: Double = front + pillar * pitch
            fill(g, x, band, 64, bandTall, .linearGradient(smear, startPoint: point(x, 0), endPoint: point(x + 64, 0)))
            pillar += 1
        }
        // 一节车厢接着一节：门和接缝那一段是黑的
        let car: Double = 1020
        var joints = Path()
        var joint: Double = ((from - front) / car).rounded(.down)
        while front + joint * car - 90 < to {
            joints.addRect(CGRect(x: front + joint * car - 90, y: band - 2, width: 180, height: bandTall + 4))
            joint += 1
        }
        g.fill(joints, with: .color(rgba(6, 8, 12, 0.9)))
        // 窗下一道涂装的线，光带上下糊开的光
        fill(g, from, band + bandTall + 12, to - from, 3, .color(rgba(120, 160, 230, 0.3)))
        fill(g, from, band - 26, to - from, 26, vertical(band - 26, band, [
            stop(0, rgba(255, 205, 140, 0)), stop(1, rgba(255, 205, 140, 0.16)),
        ]))
        fill(g, from, band + bandTall, to - from, 44, vertical(band + bandTall, band + bandTall + 44, [
            stop(0, rgba(255, 205, 140, 0.18)), stop(1, rgba(255, 205, 140, 0)),
        ]))
        // 车尾的红灯
        if back < pane.right + 160 {
            drawGlow(c, back - 14, lamp, 44, [255, 60, 50], 0.85)
        }
        // 那一排窗的光也照进这边来：整扇玻璃暖一点，一闪一闪
        let flicker: Double = 0.7 + 0.3 * sin(time * 47)
        fill(c, pane.left, pane.top, pane.width, pane.height, .color(rgba(255, 205, 140, 0.035 * flicker)))
    }

    /// 进隧道：洞口从右往左一掠，窗外全黑了，只有洞壁上的灯一盏一盏拉成线飞过去；
    /// 玻璃成了镜子，映着车厢顶上的灯和你烟头的火星（吸一口，它跟着亮）。出洞的时候窗外从右边回来。
    private func drawTunnel(_ c: GraphicsContext, _ s: SightingFrame, pane: Pane) {
        let p: Double = s.progress
        let edge: Double = s.tunnelEdge
        let from: Double = s.tunnelIsLeaving ? pane.left : max(pane.left, edge)
        let to: Double = s.tunnelIsLeaving ? min(pane.right, edge) : pane.right
        guard to > from else { return }
        var g = c
        g.clip(to: Path(CGRect(x: from, y: pane.top, width: to - from, height: pane.height)))
        fill(g, from, pane.top, to - from, pane.height, vertical(pane.top, pane.bottom, [
            stop(0, hex(0x050506)), stop(0.5, hex(0x020203)), stop(1, hex(0x040405)),
        ]))
        // 洞口的那道水泥边
        fill(g, edge - 9, pane.top, 18, pane.height, .color(rgba(86, 88, 94, 0.85)))
        // 洞壁上的电缆：几道横线，微微地抖
        for (index, share) in [0.3, 0.335, 0.37, 0.66].enumerated() {
            let y: Double = pane.top + pane.height * share + sin(time * 29 + Double(index) * 2.1) * 0.9
            fill(g, from, y, to - from, index == 3 ? 2.4 : 1.3, .color(rgba(44, 46, 52, 0.9)))
        }
        // 洞壁上的灯：隔一小会儿一盏，拉成一道横着的光
        let gap: Double = 0.42
        let phase: Double = time.truncatingRemainder(dividingBy: gap) / gap
        let lampX: Double = width + 180 - phase * (width + 560)
        let lampY: Double = pane.top + pane.height * 0.2
        let streak = Gradient(stops: [
            stop(0, rgba(255, 226, 180, 0)), stop(0.35, rgba(255, 226, 180, 0.6)), stop(1, rgba(255, 226, 180, 0)),
        ])
        fill(g, lampX - 90, lampY, 280, 4,
             .linearGradient(streak, startPoint: point(lampX - 90, 0), endPoint: point(lampX + 190, 0)))
        drawGlow(g, lampX, lampY + 2, 60, [255, 214, 160], 0.12)

        // 玻璃成了镜子：整个进了洞才映得出来
        let mirror: Double = Noise.smooth(0.035, 0.09, p) * (1 - Noise.smooth(0.91, 0.965, p))
        guard mirror > 0.01 else { return }
        // 车厢里的灯灭着的时候，玻璃上只映着烟头那一点
        let lamps: Double = mirror * (1 - s.blackout)
        // 车厢顶上的一条灯，底下糊开一片暖光
        let lightY: Double = pane.top + pane.height * 0.085
        let bar = Path(roundedRect: CGRect(x: pane.left + 46, y: lightY, width: pane.width - 92, height: 7),
                       cornerRadius: 3.5)
        g.fill(bar, with: .color(rgba(255, 236, 205, 0.2 * lamps)))
        fill(g, pane.left, lightY - 30, pane.width, 110, vertical(lightY - 30, lightY + 80, [
            stop(0, rgba(255, 220, 175, 0)), stop(0.3, rgba(255, 220, 175, 0.075 * lamps)),
            stop(1, rgba(255, 220, 175, 0)),
        ]))
        // 行李架的一道边
        fill(g, pane.left, lightY + 40, pane.width, 1.2, .color(rgba(255, 230, 200, 0.07 * lamps)))
        // 烟头的火星：双层玻璃映出一深一浅两个，吸一口跟着亮
        if let ember {
            let bright: Double = (0.35 + 0.65 * Noise.clamp(ember.glow, 0, 1)) * mirror
            let x: Double = ember.at.x + 26, y: Double = ember.at.y - 20
            drawGlow(g, x, y, 22, [255, 120, 50], 0.5 * bright)
            g.fill(circle(x, y, 2.1), with: .color(rgba(255, 190, 120, 0.85 * bright)))
            drawGlow(g, x + 8, y - 5, 15, [255, 120, 50], 0.22 * bright)
            g.fill(circle(x + 8, y - 5, 1.5), with: .color(rgba(255, 170, 100, 0.4 * bright)))
        }
    }

    /// 过江：地平线底下换成一江水，对岸一排灯、倒影拖在水里，江上一条船亮着一盏灯；
    /// 桥上的钢梁贴着窗一格一格掠过去。
    private func drawBridge(_ c: GraphicsContext, _ s: SightingFrame, pane: Pane, fade: Double) {
        let p: Double = s.progress
        let shore: Double = pane.horizon + 3
        // 江面：盖住原来的田野和树
        fill(c, pane.left, shore, pane.width, pane.bottom - shore, vertical(shore, pane.bottom, [
            stop(0, rgba(16, 26, 52, fade)), stop(0.35, rgba(8, 13, 28, fade)), stop(1, rgba(3, 5, 10, fade)),
        ]))
        // 对岸的一排灯，倒影拖在水里
        for index in 0..<26 {
            let n = Double(index)
            let span: Double = pane.width + 160
            let x: Double = pane.left + wrap(Noise.hash(n * 5.3 + 110) * span - time * 7, span) - 80
            let color: [Double] = Noise.hash(n * 2.9 + 111) > 0.25 ? [255, 196, 120] : [170, 210, 255]
            let alpha: Double = (0.4 + 0.5 * Noise.hash(n * 1.7 + 112)) * fade
            c.fill(circle(x, shore - 0.5, 1.1), with: .color(tint(color, alpha)))
            let long: Double = 10 + Noise.hash(n * 3.1 + 113) * 22
            let shimmer: Double = 0.6 + 0.4 * sin(time * 2.3 + n * 1.9)
            fill(c, x - 0.7, shore + 1, 1.4, long, vertical(shore + 1, shore + 1 + long, [
                stop(0, tint(color, 0.3 * alpha * shimmer)), stop(1, tint(color, 0)),
            ]))
        }
        // 水面上一小道一小道的反光，近的走得快
        var glints = Path()
        for index in 0..<46 {
            let n = Double(index)
            let depth: Double = Noise.hash(n * 2.3 + 120)
            let span: Double = pane.width + 120
            let speed: Double = 10 + depth * depth * 150
            let x: Double = pane.left + wrap(Noise.hash(n * 6.1 + 121) * span - time * speed, span) - 60
            let y: Double = shore + 8 + depth * depth * (pane.bottom - shore - 20)
            guard sin(time * (1.5 + depth) + n * 2.7) > 0 else { continue }
            glints.addRect(CGRect(x: x, y: y, width: 6 + depth * 22, height: 0.8 + depth * 0.8))
        }
        c.fill(glints, with: .color(rgba(150, 175, 225, 0.2 * fade)))
        // 江上一条船：一团黑影，一盏灯
        let boatX: Double = pane.left + pane.width * (0.82 - 0.5 * p), boatY: Double = shore + 30
        var hull = Path()
        hull.move(to: point(boatX - 16, boatY - 2))
        hull.addLine(to: point(boatX + 16, boatY - 2))
        hull.addLine(to: point(boatX + 11, boatY + 2.5))
        hull.addLine(to: point(boatX - 12, boatY + 2.5))
        hull.closeSubpath()
        c.fill(hull, with: .color(rgba(2, 3, 6, fade)))
        fill(c, boatX - 3, boatY - 7, 9, 5, .color(rgba(2, 3, 6, fade)))
        drawGlow(c, boatX + 1, boatY - 9, 11, [255, 205, 140], 0.5 * fade)
        c.fill(circle(boatX + 1, boatY - 9, 1.1), with: .color(rgba(255, 228, 175, fade)))
        fill(c, boatX + 0.4, boatY + 3, 1.2, 14, vertical(boatY + 3, boatY + 17, [
            stop(0, rgba(255, 205, 140, 0.3 * fade)), stop(1, rgba(255, 205, 140, 0)),
        ]))

        // 桥上的钢梁：上桥的时候桥头从右边掠进来，下桥的时候桥尾从右边掠出去
        let begin: Double = width + 30 - Noise.clamp((p - 0.04) / 0.03, 0, 1) * (width + 60)
        let finish: Double = width + 30 - Noise.clamp((p - 0.93) / 0.03, 0, 1) * (width + 60)
        let from: Double = max(pane.left, begin), to: Double = min(pane.right, finish)
        guard to > from else { return }
        var g = c
        g.clip(to: Path(CGRect(x: from, y: pane.top, width: to - from, height: pane.height)))
        let ink = rgba(3, 4, 7, 0.94)
        let rim = rgba(120, 135, 170, 0.2)
        let chord: Double = pane.top + 31, rail: Double = pane.bottom - 34
        // 上弦和栏杆
        fill(g, from, chord - 15, to - from, 15, .color(ink))
        fill(g, from, chord, to - from, 1, .color(rim))
        fill(g, from, rail, to - from, 9, .color(ink))
        fill(g, from, rail, to - from, 1, .color(rim))
        // 竖杆和斜杆：一格一格往左飞
        let bay: Double = 190
        let travelled: Double = time * 820
        let first: Double = (travelled / bay).rounded(.down)
        let offset: Double = travelled - first * bay
        var posts = Path(), braces = Path()
        for k in -1...3 {
            let x: Double = Double(k) * bay - offset
            posts.addRect(CGRect(x: x - 7, y: chord, width: 14, height: rail - chord))
            let isRising = Int(first + Double(k)) % 2 == 0
            braces.move(to: point(x, isRising ? rail : chord))
            braces.addLine(to: point(x + bay, isRising ? chord : rail))
        }
        g.fill(posts, with: .color(ink))
        g.stroke(braces, with: .color(ink), lineWidth: 11)
        g.stroke(braces, with: .color(rim), lineWidth: 1)
    }

    /// 远处的雷暴云：云海尽头立着一座，顶上摊开像铁砧；隔一两秒从里面亮一下，有时候连着两下。
    /// 点中了它狠狠亮一下，底下劈出一道闪电。
    private func drawStorm(_ c: GraphicsContext, _ s: SightingFrame, pane: Pane, fade: Double, reacting: Double) {
        let at = s.position
        let base: Double = pane.horizon - 2
        // 这一刻从里面亮了几成：照固定的几下来（出现以后第几秒），每一下很快暗下去
        let seconds: Double = s.progress * s.sighting.duration
        let strikes: [Double] = [0.9, 1.15, 3.4, 5.6, 6.6, 6.85, 9.1, 11.2, 11.45, 13.4]
        var flash: Double = 0
        var latest = 0
        for (index, moment) in strikes.enumerated() where seconds >= moment {
            flash = max(flash, exp(-(seconds - moment) / 0.2))
            latest = index
        }
        let struck: Double = pow(reacting, 0.7)
        let lit: Double = max(flash, struck)
        // 云的几团（横、竖的位置，横、竖的半径）：底下宽，中间一根柱子，顶上摊开
        let lobes: [[Double]] = [
            [0, 0, 50, 13], [-20, -8, 26, 12], [18, -9, 30, 13], [-2, -22, 24, 16], [6, -36, 22, 13],
            [-4, -48, 46, 8], [24, -46, 26, 6],
        ]
        var cloud = Path(), moonlit = Path()
        for lobe in lobes {
            cloud.addPath(oval(at.x + lobe[0], base + lobe[1], lobe[2], lobe[3]))
            // 月亮在右上：朝右上的那一面亮一点
            moonlit.addPath(oval(at.x + lobe[0] + lobe[2] * 0.22, base + lobe[1] - lobe[3] * 0.3, lobe[2] * 0.62,
                                 lobe[3] * 0.5))
        }
        c.fill(cloud, with: .color(rgba(34, 44, 74, 0.96 * fade)))
        c.fill(moonlit, with: .color(rgba(150, 168, 215, 0.13 * fade)))
        if lit > 0.02 {
            // 亮的是云里头的一团（每一下换个地方），整朵云跟着透亮，底下的云海也被照到一点
            let spot = lobes[(latest + Int(s.dice(41) * 5)) % 5]
            var inside = c
            inside.clip(to: cloud)
            drawGlow(inside, at.x + spot[0], base + spot[1], 54, [226, 214, 255], 0.9 * lit * fade)
            fill(inside, at.x - 60, base - 64, 120, 90, .color(rgba(190, 185, 255, 0.22 * lit * fade)))
            c.fill(oval(at.x, base + 14, 86, 12), with: .color(rgba(170, 180, 255, 0.12 * lit * fade)))
            drawGlow(c, at.x + spot[0], base + spot[1], 80, [200, 200, 255], 0.14 * lit * fade)
        }
        if reacting > 0 {
            // 劈到云海里去的一道
            var bolt = Path()
            var x: Double = at.x + 8, y: Double = base - 8
            bolt.move(to: point(x, y))
            for k in 0..<5 {
                x += (s.dice(Double(50 + k)) - 0.5) * 14
                y += 7.5
                bolt.addLine(to: point(x, y))
            }
            c.stroke(bolt, with: .color(rgba(244, 246, 255, struck * fade)), lineWidth: 1.3)
            drawGlow(c, x, y, 26, [210, 215, 255], 0.4 * struck * fade)
            fill(c, pane.left, pane.top, pane.width, pane.height, .color(rgba(200, 210, 255, 0.07 * struck * fade)))
        }
    }

    /// 极光：两道绿色的光帘挂在云海上面，一根一根竖着的光慢慢地摆，顶上带一点紫。点中了整片亮起来。
    private func drawAurora(_ c: GraphicsContext, _ s: SightingFrame, pane: Pane, fade: Double, reacting: Double) {
        let bright: Double = (1 + 0.9 * reacting) * fade
        var glow = c
        glow.blendMode = .screen
        let step: Double = 5
        let lean: Double = s.dice(3) * 6
        for band in 0..<2 {
            let b = Double(band)
            let level: Double = height * (0.275 + 0.04 * b)
            var x: Double = pane.left
            while x < pane.right {
                let wave: Double = sin(x / 46 + time * 0.22 + b * 2.4 + lean) * 9 + sin(x / 19 - time * 0.31 + b) * 3
                let foot: Double = level + wave
                let tall: Double = 30 + 30 * (0.5 + 0.5 * Noise.fbm(x * 0.045 + time * 0.3 + b * 7))
                let strength: Double = 0.5 + 0.5 * Noise.fbm(x * 0.021 - time * 0.2 + b * 13 + 5)
                let alpha: Double = (0.42 - 0.12 * b) * strength * bright
                glow.fill(Path(CGRect(x: x, y: foot - tall, width: step + 0.6, height: tall)),
                          with: vertical(foot - tall, foot, [
                              stop(0, rgba(150, 110, 255, 0)), stop(0.4, rgba(120, 190, 255, alpha * 0.3)),
                              stop(0.86, rgba(96, 255, 168, alpha)), stop(1, rgba(96, 255, 168, 0)),
                          ]))
                x += step
            }
        }
        // 光落在云海上：一层淡淡的绿
        fill(glow, pane.left, pane.horizon, pane.width, 46, vertical(pane.horizon, pane.horizon + 46, [
            stop(0, rgba(96, 255, 168, 0.07 * bright)), stop(1, rgba(96, 255, 168, 0)),
        ]))
    }

    // MARK: - 天台、海边的见闻

    /// 流星：一道细细的光从高处划下去，尾巴越来越短。点中了在它的头上闪一下。
    private func drawShootingStar(_ c: GraphicsContext, _ s: SightingFrame, reacting: Double) {
        let p: Double = s.progress
        let head = s.position, direction = s.starDirection
        let alpha: Double = sin(.pi * min(1, p))
        let tail: Double = 74 * (1 - 0.5 * p)
        let from = point(head.x - direction.x * tail, head.y - direction.y * tail)
        var trail = Path()
        trail.move(to: from)
        trail.addLine(to: point(head.x, head.y))
        let streak = Gradient(stops: [stop(0, rgba(220, 230, 255, 0)), stop(1, rgba(245, 248, 255, 0.85 * alpha))])
        c.stroke(trail, with: .linearGradient(streak, startPoint: from, endPoint: point(head.x, head.y)), lineWidth: 1.4)
        drawGlow(c, head.x, head.y, 9, [235, 240, 255], 0.7 * alpha)
        c.fill(circle(head.x, head.y, 1.3), with: .color(rgba(255, 255, 255, alpha)))
        if reacting > 0 {
            drawGlow(c, head.x, head.y, 34, [255, 236, 190], 0.45 * reacting)
            var rays = Path()
            let reach: Double = 5 + 9 * (1 - reacting)
            for k in 0..<4 {
                let angle: Double = Double(k) * .pi / 2 + .pi / 4 * (1 - reacting)
                rays.move(to: point(head.x + cos(angle) * 2, head.y + sin(angle) * 2))
                rays.addLine(to: point(head.x + cos(angle) * reach, head.y + sin(angle) * reach))
            }
            c.stroke(rays, with: .color(rgba(255, 240, 205, 0.9 * reacting)), lineWidth: 1)
        }
    }

    /// 一只猫：黑影，沿着女儿墙从右边走进来，在右头蹲一会儿，尾巴一摇一摇，再走回去。
    /// 黑影衬在楼上看不清，所以描一道城里的光的边，眼睛留一点反光。点中了它回过头来，两只眼睛亮一下。
    private func drawCat(_ c: GraphicsContext, _ s: SightingFrame, fade: Double, reacting: Double) {
        let at = s.position
        let k = SightingFrame.catScale
        let facing = s.catFacing
        // 照朝向翻过来：dx 是往猫头那边量
        func x(_ dx: Double) -> Double {
            at.x + facing * dx * k
        }
        func y(_ dy: Double) -> Double {
            at.y + dy * k
        }
        let ink = rgba(2, 3, 5, fade)
        let rim = rgba(200, 190, 175, 0.55 * fade)
        let walking: Double = s.catIsWalking && reacting == 0 ? 1 : 0
        // 尾巴：走的时候翘着摇，蹲着的时候慢慢地甩
        var tail = Path()
        tail.move(to: point(x(-10), y(-1)))
        let sway: Double = walking > 0 ? 3 * sin(time * 2.2) : 4 * sin(time * 0.9)
        tail.addQuadCurve(to: point(x(-19), y(-13 + sway)), control: point(x(-20), y(1)))
        c.stroke(tail, with: .color(ink), style: StrokeStyle(lineWidth: 2.3 * k, lineCap: .round))
        c.stroke(tail, with: .color(rim), style: StrokeStyle(lineWidth: 0.8, lineCap: .round))
        // 腿：走路的时候前后摆
        var legs = Path()
        for (index, offset) in [-7.0, -3.5, 4.0, 7.5].enumerated() {
            let swing: Double = sin(time * 7 + Double(index) * .pi / 2) * 2.2 * walking
            legs.move(to: point(x(offset), y(3)))
            legs.addLine(to: point(x(offset + swing), y(7)))
        }
        c.stroke(legs, with: .color(ink), style: StrokeStyle(lineWidth: 1.6 * k, lineCap: .round))
        // 身子
        let body = Path(ellipseIn: CGRect(x: at.x - 11 * k, y: at.y - 5.2 * k, width: 22 * k, height: 10.4 * k))
        c.fill(body, with: .color(ink))
        c.stroke(body, with: .color(rim), lineWidth: 0.8)
        // 头和耳朵
        let headX: Double = x(11), headY: Double = y(-4.5)
        var head = circle(headX, headY, 4.6 * k)
        var ears = Path()
        ears.move(to: point(x(7.2), y(-6.5)))
        ears.addLine(to: point(x(8.4), y(-12.1)))
        ears.addLine(to: point(x(10.6), y(-8.1)))
        ears.closeSubpath()
        ears.move(to: point(x(11.6), y(-8.1)))
        ears.addLine(to: point(x(13.8), y(-12.1)))
        ears.addLine(to: point(x(14.9), y(-6.5)))
        ears.closeSubpath()
        head.addPath(ears)
        c.fill(head, with: .color(ink))
        c.stroke(head, with: .color(rim), lineWidth: 0.8)
        if scenery.isChristmas {
            // 圣诞那几天：戴着一顶小红帽，帽尖耷拉在脑后
            var hat = Path()
            hat.move(to: point(x(8.3), y(-9)))
            hat.addQuadCurve(to: point(x(6.2), y(-15.6)), control: point(x(9.6), y(-14.6)))
            hat.addQuadCurve(to: point(x(13.7), y(-9.2)), control: point(x(12.6), y(-17)))
            hat.closeSubpath()
            c.fill(hat, with: .color(rgba(170, 42, 42, fade)))
            var brim = Path()
            brim.move(to: point(x(7.8), y(-8.7)))
            brim.addQuadCurve(to: point(x(14.2), y(-8.9)), control: point(x(11), y(-10)))
            c.stroke(brim, with: .color(rgba(208, 214, 228, fade)), style: StrokeStyle(lineWidth: 1.9 * k, lineCap: .round))
            c.fill(circle(x(5.8), y(-15), 1.35 * k), with: .color(rgba(216, 222, 236, fade)))
        }
        if reacting > 0 {
            // 回头看你：两只眼睛亮一下
            let open: Double = min(1, reacting * 3)
            for side in [-1.6, 1.6] {
                drawGlow(c, headX + side * k, headY - 0.4 * k, 5, [255, 200, 90], 0.7 * open)
                c.fill(oval(headX + side * k, headY - 0.4 * k, 0.9 * k, 1.1 * k * open),
                       with: .color(rgba(255, 210, 110, open * fade)))
            }
        } else {
            // 侧着脸：一只眼睛有一点反光
            c.fill(circle(x(13.2), headY - 0.5 * k, 0.55 * k), with: .color(rgba(255, 205, 120, 0.75 * fade)))
        }
    }

    /// 一朵烟花：local 是这一朵开到哪了（0...1，不在这个范围里就不画），tone 挑颜色，scale 是大小。
    private func drawBurst(_ c: GraphicsContext, at center: Vec, local: Double, tone: Int, scale: Double) {
        guard local > 0, local < 1 else { return }
        let palette: [[Double]] = [[255, 200, 120], [255, 125, 145], [140, 215, 255], [255, 232, 175]]
        let color = palette[tone % palette.count]
        let open: Double = 1 - pow(1 - local, 3)
        let alpha: Double = pow(1 - local, 1.4)
        let radius: Double = 36 * scale * open
        if local < 0.18 {
            drawGlow(c, center.x, center.y, 40 * scale, color, 0.45 * (1 - local / 0.18))
        }
        var sparks = Path()
        for k in 0..<18 {
            let angle: Double = Double(k) / 18 * 2 * .pi + Double(tone) * 0.4
            let droop: Double = 8 * local * local
            let x: Double = center.x + cos(angle) * radius, y: Double = center.y + sin(angle) * radius + droop
            let inner: Double = radius * 0.62
            sparks.move(to: point(center.x + cos(angle) * inner, center.y + sin(angle) * inner + droop * 0.6))
            sparks.addLine(to: point(x, y))
        }
        c.stroke(sparks, with: .color(tint(color, 0.9 * alpha)), lineWidth: 1.3)
    }

    /// 闪电：整片亮两下，远处劈下来一道。
    private func drawLightning(_ c: GraphicsContext, _ s: SightingFrame) {
        let p: Double = s.progress
        let first: Double = Noise.smooth(0, 0.02, p) * (1 - Noise.smooth(0.03, 0.16, p))
        let second: Double = 0.6 * Noise.smooth(0.3, 0.32, p) * (1 - Noise.smooth(0.33, 0.45, p))
        let flash: Double = max(first, second)
        guard flash > 0.01 else { return }
        fill(c, 0, 0, width, height, .color(rgba(200, 215, 255, 0.2 * flash)))
        let top = s.position
        var bolt = Path()
        bolt.move(to: point(top.x, top.y))
        var x: Double = top.x, y: Double = top.y
        let bottom: Double = height * 0.6
        for k in 0..<7 {
            x += (s.dice(Double(30 + k)) - 0.5) * 26
            y += (bottom - top.y) / 7
            bolt.addLine(to: point(x, y))
        }
        drawGlow(c, top.x, (top.y + bottom) / 2, 90, [200, 215, 255], 0.25 * flash)
        c.stroke(bolt, with: .color(rgba(240, 244, 255, 0.9 * flash)), lineWidth: 1.4)
    }

    // MARK: - 圣诞那几天

    /// 彩灯、树上的小灯、彩色的窗：红、金、绿、蓝轮着来。
    private static let festival: [[Double]] = [[255, 92, 78], [255, 200, 104], [98, 220, 140], [120, 178, 255]]

    private static func festiveColor(_ index: Int) -> [Double] {
        festival[abs(index) % festival.count]
    }

    /// 正在吸气的那股劲，0...1：彩灯、树跟着更亮。没点着、小组件和记录页里是 0。
    private var pull: Double {
        guard let ember else { return 0 }
        return Noise.smooth(0.45, 1, ember.glow)
    }

    /// 雪：一片一片慢慢飘，各自左右晃，落到底了从顶上再来。near 是近处的，大一点、快一点。
    /// 手机拿歪了，还是朝真的下面落（跟 drawStreaks 的雨一样）。seed 让几层雪错开。画面矮的话片数跟着少。
    private func drawSnow(_ c: GraphicsContext, count: Int, near: Bool, alpha: Double, seed: Double) {
        let drift: Double = tan(Noise.clamp(tilt, -1.2, 1.2)) - (near ? 0.1 : 0.06)
        let span: Double = width + 60
        let travel: Double = height + 20
        let flakes: Int = Int(Double(count) * Noise.clamp(height / 844, 0.5, 1))
        var snow = Path()
        for index in 0..<flakes {
            let n: Double = seed + Double(index)
            let quick: Double = Noise.hash(n * 2.3 + 9)
            let speed: Double = near ? 46 + quick * 34 : 22 + quick * 18
            let big: Double = pow(Noise.hash(n * 4.7 + 8), 1.6)
            let size: Double = near ? 1.05 + big * 1.25 : 0.5 + big * 0.6
            let fall: Double = (Noise.hash(n * 6.1 + 7) * travel + time * speed).truncatingRemainder(dividingBy: travel)
            let pace: Double = 0.5 + Noise.hash(n * 3.9 + 4) * 0.8
            let sway: Double = sin(time * pace + n * 1.7) * (near ? 9 : 5)
            let x: Double = wrap(Noise.hash(n * 8.9 + 6) * span + fall * drift + sway, span) - 30
            let y: Double = fall - 10
            snow.addEllipse(in: CGRect(x: x - size, y: y - size, width: size * 2, height: size * 2))
        }
        c.fill(snow, with: .color(rgba(228, 236, 255, alpha)))
    }

    /// 高铁窗外的雪：车开得快，雪是横着往后掠过去的一道道细线，近的长、快。
    private func drawPassingSnow(_ c: GraphicsContext, top: Double, bottom: Double) {
        let span: Double = width + 80
        var streaks = Path()
        for index in 0..<54 {
            let n = Double(index)
            let depth: Double = Noise.hash(n * 2.9 + 120)
            let long: Double = 4 + depth * 17
            let way: Double = Noise.hash(n * 5.3 + 121) * span + time * (230 + depth * 520)
            // 每从左边出去一趟，再进来的时候换一个高矮
            let lap: Double = (way / span).rounded(.down)
            let x: Double = width + 40 - (way - lap * span)
            let y: Double = top + Noise.hash2(n + 0.5, lap) * (bottom - top)
            streaks.move(to: point(x, y))
            streaks.addLine(to: point(x + long, y - long * 0.12))
        }
        c.stroke(streaks, with: .color(rgba(220, 230, 255, 0.32)), lineWidth: 1)
    }

    /// 楼顶上积的雪：薄薄一层，两头收圆，中间高矮不一；近的一排亮一点，天亮了染上一点暖色。
    private func drawRoofSnow(_ c: GraphicsContext, _ building: Skyline.Building, roof: Double, dawn: Double) {
        let deep: Double = (scenery.isRaining ? 3 : 2.1) + Noise.hash(building.seed * 5.1 + 2) * 0.9
        let left: Double = building.x - 0.6, wide: Double = building.wide + 1.2
        let steps = max(3, Int(building.wide / 7))
        var snow = Path()
        snow.move(to: point(left, roof + 1))
        for step in 0...steps {
            let u: Double = Double(step) / Double(steps)
            let edge: Double = min(1, min(u, 1 - u) * 6)
            let bump: Double = 0.72 + 0.28 * Noise.hash(building.seed * 2.3 + Double(step))
            snow.addLine(to: point(left + wide * u, roof - deep * (0.35 + 0.65 * edge) * bump))
        }
        snow.addLine(to: point(left + wide, roof + 1))
        snow.closeSubpath()
        let near: Double = Double(building.row) / 2
        let cold = mix([96, 112, 152], [134, 150, 188], near)
        c.fill(snow, with: .color(tint(mix(cold, [255, 226, 206], dawn * 0.6), 0.62 + 0.18 * near)))
    }

    /// 女儿墙压顶上积的雪：上沿一起一伏，盖住压顶的上半截。高出压顶多少跟 ledge(_:height:isChristmas:) 对得上。
    private func drawLedgeSnow(_ c: GraphicsContext, top: Double, dawn: Double) {
        let deep: Double = scenery.isRaining ? 3.4 : 2.6
        let steps = 65
        var snow = Path()
        for step in 0...steps {
            let x: Double = width * Double(step) / Double(steps)
            let y: Double = top - deep - 1.5 * Noise.value(x / 23 + 4) - 0.8 * Noise.value(x / 7 + 40)
            if step == 0 {
                snow.move(to: point(x, y))
            } else {
                snow.addLine(to: point(x, y))
            }
        }
        for step in (0...steps).reversed() {
            let x: Double = width * Double(step) / Double(steps)
            snow.addLine(to: point(x, top + 1.4 + 1.8 * Noise.value(x / 11 + 70)))
        }
        snow.closeSubpath()
        c.fill(snow, with: vertical(top - 5, top + 4, [
            stop(0, tint(mix([176, 190, 226], [255, 232, 212], dawn), 0.95)),
            stop(1, tint(mix([92, 106, 146], [196, 164, 150], dawn), 0.95)),
        ]))
    }

    /// 女儿墙上的彩灯：一根细线贴着压顶一小段一小段地垂着，四种颜色轮着来，慢慢地亮、慢慢地暗；吸气的时候都更亮。
    /// 贴得紧是因为记录页、抽完的卡片、小组件里，压顶往下只露出来一小条。
    private func drawLights(_ c: GraphicsContext, top: Double) {
        let span = 65.0
        let gap: Double = span / 4
        // 线在 x 那儿垂到哪
        func wire(_ x: Double) -> Double {
            let u: Double = (x / span).truncatingRemainder(dividingBy: 1)
            return top + 2.2 + 20.8 * u * (1 - u)
        }
        var line = Path()
        line.move(to: point(0, wire(0)))
        for step in 1...130 {
            let x: Double = width * Double(step) / 130
            line.addLine(to: point(x, wire(x)))
        }
        c.stroke(line, with: .color(rgba(8, 14, 14, 0.9)), lineWidth: 0.9)
        let strong: Double = pull
        for index in 0..<24 {
            let x: Double = gap * (Double(index) + 0.5)
            let y: Double = wire(x) + 2
            let color = BackdropPainter.festiveColor(index)
            let beat: Double = 0.5 + 0.5 * sin(time * 1.5 - Double(index % 4) * Double.pi / 2)
            let on: Double = min(1, 0.3 + 0.62 * beat + 0.5 * strong)
            drawGlow(c, x, y, 13 + 6 * strong, color, 0.42 * on)
            let dark = mix(color, [16, 14, 20], 0.62), lit = mix(color, [255, 255, 255], 0.12)
            c.fill(oval(x, y + 0.4, 1.55, 2.1), with: .color(tint(mix(dark, lit, on))))
            c.fill(circle(x - 0.35, y - 0.2, 0.75), with: .color(rgba(255, 255, 255, 0.75 * on * on)))
        }
    }

    /// 城里的那棵树：立在最远一排的一栋楼顶上（Christmas.treeFoot），五层枝子，压着一点雪，
    /// 挂满小灯各自慢慢地闪，顶上一颗星。
    private func drawTree(_ c: GraphicsContext, horizon: Double, dawn: Double) {
        let spot = Christmas.treeFoot
        let tall = Christmas.treeTall
        let x: Double = spot.x, foot: Double = horizon + spot.y - 1.2
        let top: Double = foot - tall
        // 枝子从顶上到最底下那一层有多高；u 是从上往下走了几成，half(u) 是那儿有多宽的一半
        let crown: Double = tall - 4
        func half(_ u: Double) -> Double {
            Christmas.treeWide / 2 * u
        }
        drawGlow(c, x, foot - tall * 0.42, tall * 0.95, [255, 190, 110], 0.13 + 0.05 * pull)
        fill(c, x - 1.6, foot - 4, 3.2, 5, .color(rgba(26, 20, 20)))

        let tiers = 5
        var edge: [Vec] = []
        for tier in 1...tiers {
            let u: Double = Double(tier) / Double(tiers)
            edge.append(Vec(x: half(u) * 1.02 + 0.8, y: top + crown * u + 0.6))
            edge.append(Vec(x: half(u) * 0.62, y: top + crown * (u - 0.015)))
        }
        var body = Path()
        body.move(to: point(x, top))
        for corner in edge {
            body.addLine(to: point(x + corner.x, corner.y))
        }
        for corner in edge.reversed() {
            body.addLine(to: point(x - corner.x, corner.y))
        }
        body.closeSubpath()
        c.fill(body, with: vertical(top, foot, [
            stop(0, tint(mix([30, 66, 54], [40, 60, 52], dawn))), stop(1, tint(mix([12, 34, 32], [24, 36, 36], dawn))),
        ]))
        // 每一层枝子上压着的雪：左右各一小道
        var snow = Path()
        for tier in 1...tiers {
            let u: Double = Double(tier) / Double(tiers)
            let y: Double = top + crown * u - 1.6, wide: Double = half(u)
            snow.move(to: point(x - wide * 0.86, y + 1.1))
            snow.addQuadCurve(to: point(x - wide * 0.12, y - 0.4), control: point(x - wide * 0.5, y - 1.4))
            snow.move(to: point(x + wide * 0.3, y - 0.2))
            snow.addQuadCurve(to: point(x + wide * 0.9, y + 1.2), control: point(x + wide * 0.62, y - 1.2))
        }
        c.stroke(snow, with: .color(rgba(200, 214, 240, 0.42)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
        // 小灯：绕着树一圈一圈往下
        for index in 0..<34 {
            let n = Double(index)
            let u: Double = 0.14 + 0.82 * pow((n + 0.5) / 34, 0.72)
            let lampX: Double = x + half(u) * 0.84 * sin(n * 2.4 + u * 5), lampY: Double = top + crown * u
            let color = BackdropPainter.festiveColor(index * 7 + index / 3)
            let beat: Double = 0.5 + 0.5 * sin(time * (1.1 + Noise.hash(n * 3.3) * 1.3) + n * 2.1)
            let on: Double = min(1, 0.45 + 0.55 * pow(beat, 1.5) + 0.2 * pull)
            drawGlow(c, lampX, lampY, 4.6, color, 0.5 * on)
            c.fill(circle(lampX, lampY, 0.85), with: .color(tint(mix(color, [255, 255, 255], 0.35), 0.5 + 0.5 * on)))
        }
        // 顶上的星
        drawGlow(c, x, top - 1.5, 17, [255, 222, 150], 0.55 * (0.85 + 0.15 * sin(time * 2.3)))
        var star = Path()
        for corner in 0..<10 {
            let angle: Double = -Double.pi / 2 + Double(corner) * Double.pi / 5
            let reach: Double = corner % 2 == 0 ? 4.2 : 1.75
            let tip = point(x + cos(angle) * reach, top - 1.5 + sin(angle) * reach)
            if corner == 0 {
                star.move(to: tip)
            } else {
                star.addLine(to: tip)
            }
        }
        star.closeSubpath()
        c.fill(star, with: .color(rgba(255, 240, 200)))
    }

    /// 雪橇那一队的影子，照线的粗细分成几笔，三头鹿画在同一笔里。
    private struct Team {
        /// 填满的：鹿的身子、一袋东西、赶车的人。
        var solid = Path()
        /// 也是填满的：雪橇的座位、尖帽子。跟上面那些分开填：转的方向相反的两块叠在一条路径里，
        /// 重叠的地方会互相抵消，漏出一道缝。
        var boards = Path()
        var necks = Path()
        var heads = Path()
        var antlers = Path()
        /// 腿、尾巴、雪橇底下的滑板、拉着缰绳的手。
        var limbs = Path()
        var reins = Path()
    }

    /// 雪橇画多大（1 是照最初画的单位）。
    private static let sleighScale = 1.15

    /// 雪橇：三头鹿一前一后拉着，从左往右飞过去，一路撒下来一点碎光。远远的一小队，淡金色；
    /// 从月亮前面过的时候是黑影，天快亮了也是（亮的天上看不见金色）。点中了往上一蹿，撒出来一把彩色的光。
    private func drawSleigh(_ c: GraphicsContext, _ s: SightingFrame, fade: Double, reacting: Double) {
        let k = BackdropPainter.sleighScale
        let front: Double = s.sleighFront
        let since: Double = 1 - reacting
        let hop: Double = reacting > 0 ? 8 * sin(Double.pi * since) : 0
        let day: Double = scenery.place == .rooftop ? Noise.smooth(20, 26, scenery.days) : 0

        // 撒在后面的碎光：离得越远越往下散、越暗
        let tail: Double = front - 50 * k
        for index in 0..<46 {
            let n = Double(index)
            let back: Double = Noise.hash(n * 3.7 + 1)
            let x: Double = tail - back * 120
            let y: Double = s.sleighHeight(at: x) + 2 + back * back * 26 + (Noise.hash(n * 5.1 + 2) - 0.5) * 10
            let twinkle: Double = 0.35 + 0.65 * abs(sin(time * 5 + n * 1.9))
            let alpha: Double = 0.8 * pow(1 - back, 1.3) * twinkle * fade
            c.fill(circle(x, y, 0.55 + 0.5 * Noise.hash(n * 7.7)), with: .color(rgba(255, 226, 160, alpha)))
        }

        let centerX: Double = front - 34 * k
        let centerY: Double = s.sleighHeight(at: centerX) - 2 - hop
        drawGlow(c, centerX, centerY, 44, [255, 214, 140], 0.16 * fade * (1 - 0.6 * day))
        if reacting > 0 {
            drawGlow(c, centerX, centerY, 64, [255, 222, 150], 0.4 * reacting * fade)
            for index in 0..<30 {
                let n = Double(index)
                let angle: Double = n / 30 * 2 * Double.pi + Noise.hash(n * 2.9 + 5) * 0.4
                let reach: Double = (14 + 42 * Noise.hash(n * 4.3 + 6)) * pow(since, 0.6)
                let x: Double = centerX + cos(angle) * reach * 1.4
                let y: Double = centerY + sin(angle) * reach * 0.7 + 26 * since * since
                let alpha: Double = reacting * fade * (0.5 + 0.5 * abs(sin(time * 9 + n)))
                let color: [Double] = index % 3 == 0 ? [255, 255, 255] : BackdropPainter.festiveColor(index)
                c.fill(circle(x, y, 0.7 + 0.8 * Noise.hash(n * 6.1)), with: .color(tint(color, alpha)))
            }
        }

        let team = sleighTeam(s, hop: hop)
        draw(team, on: c, color: tint(mix([255, 228, 176], [40, 32, 46], day), 0.92 * fade))
        // 从月亮前面过：裁到月亮那个圆里，再盖一遍黑影
        if let moon = Moon.of(scenery.place, height: height), moonShare > 0.3,
           front > moon.x - moon.radius, front - 80 * k < moon.x + moon.radius {
            var disc = c
            disc.clip(to: circle(moon.x, moon.y, moon.radius))
            draw(team, on: disc, color: rgba(24, 26, 40, fade))
        }
    }

    private func draw(_ team: Team, on c: GraphicsContext, color: Color) {
        let k = BackdropPainter.sleighScale
        func pen(_ width: Double) -> StrokeStyle {
            StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
        }
        c.stroke(team.reins, with: .color(color), style: pen(0.5))
        c.fill(team.solid, with: .color(color))
        c.fill(team.boards, with: .color(color))
        c.stroke(team.necks, with: .color(color), style: pen(1.7 * k))
        c.stroke(team.heads, with: .color(color), style: pen(1.5 * k))
        c.stroke(team.antlers, with: .color(color), style: pen(0.62 * k))
        c.stroke(team.limbs, with: .color(color), style: pen(0.8 * k))
    }

    private func sleighTeam(_ s: SightingFrame, hop: Double) -> Team {
        let k = BackdropPainter.sleighScale
        let gap: Double = 15 * k
        let front: Double = s.sleighFront
        let seat: Double = front - gap * 3 - 5 * k
        // 每一头鹿、雪橇各自照那条线在那儿的高矮和斜度摆
        func spot(_ x: Double) -> CGAffineTransform {
            CGAffineTransform(translationX: x, y: s.sleighHeight(at: x) - hop)
                .rotated(by: s.sleighSlope(at: x)).scaledBy(x: k, y: k)
        }
        var team = Team()
        team.reins.move(to: point(2, -1.2).applying(spot(front)))
        for index in 0..<3 {
            let place = spot(front - gap * Double(index))
            if index > 0 {
                team.reins.addLine(to: point(2, -1.2).applying(place))
            }
            addDeer(to: &team, at: place, gait: time * 9 + Double(index) * 1.1)
        }
        team.reins.addLine(to: point(6, -3).applying(spot(seat)))
        addSled(to: &team, at: spot(seat))
        return team
    }

    /// 一头鹿，头朝右，原点是身子的中间；place 把它摆到天上。gait 是跑到哪一步了。
    private func addDeer(to team: inout Team, at place: CGAffineTransform, gait: Double) {
        func at(_ dx: Double, _ dy: Double) -> CGPoint {
            point(dx, dy).applying(place)
        }
        team.solid.addPath(oval(0, 0, 4.3, 1.75), transform: place)
        team.necks.move(to: at(3.2, -0.6))
        team.necks.addLine(to: at(5.6, -4))
        team.heads.move(to: at(5.7, -4.2))
        team.heads.addLine(to: at(8, -3.7))
        // 两只角，各带一个小杈
        team.antlers.move(to: at(5.4, -4.9))
        team.antlers.addQuadCurve(to: at(4.2, -8.6), control: at(3.7, -6.3))
        team.antlers.move(to: at(4.1, -6.6))
        team.antlers.addLine(to: at(2.7, -7.6))
        team.antlers.move(to: at(5.9, -5))
        team.antlers.addQuadCurve(to: at(7.2, -8.7), control: at(5.6, -7))
        team.antlers.move(to: at(6, -7))
        team.antlers.addLine(to: at(7.4, -7.1))
        // 腿：两前两后，跑着
        let first: Double = sin(gait), second: Double = sin(gait + 0.7)
        let legs: [(hip: Double, swing: Double)] = [(2.9, first), (2.2, second), (-3, -second), (-3.7, -first)]
        for leg in legs {
            let ankle: Double = leg.hip > 0 ? 0.5 : -0.6
            team.limbs.move(to: at(leg.hip, 1))
            team.limbs.addLine(to: at(leg.hip + 1.5 * leg.swing, 3))
            team.limbs.addLine(to: at(leg.hip + 2.9 * leg.swing + ankle, 5 - abs(leg.swing) * 0.8))
        }
        team.limbs.move(to: at(-4.1, -0.8))
        team.limbs.addLine(to: at(-5.2, -1.7))
    }

    /// 雪橇：翘着头的滑板，座上一袋东西、一个戴尖帽子赶车的人。原点是座位的中间；place 把它摆到天上。
    private func addSled(to team: inout Team, at place: CGAffineTransform) {
        func at(_ dx: Double, _ dy: Double) -> CGPoint {
            point(dx, dy).applying(place)
        }
        var seat = Path()
        seat.move(to: at(-7, -4.6))
        seat.addQuadCurve(to: at(-2.5, 1.8), control: at(-6.6, 1.6))
        seat.addLine(to: at(3.4, 1.8))
        seat.addQuadCurve(to: at(6.2, -2.6), control: at(6.6, 1.4))
        seat.addQuadCurve(to: at(2, -1.2), control: at(4.4, -0.6))
        seat.addLine(to: at(-3.4, -1.2))
        seat.addQuadCurve(to: at(-7, -4.6), control: at(-5.6, -1.8))
        seat.closeSubpath()
        team.boards.addPath(seat)
        team.solid.addPath(oval(-3.6, -3.4, 3.3, 3.1), transform: place)
        team.solid.addPath(oval(1.7, -3, 1.9, 2.6), transform: place)
        team.solid.addPath(circle(2.2, -6.2, 1.35), transform: place)
        var hat = Path()
        hat.move(to: at(0.9, -6.7))
        hat.addLine(to: at(3.4, -7.1))
        hat.addLine(to: at(0.3, -9.3))
        hat.closeSubpath()
        team.boards.addPath(hat)
        team.solid.addPath(circle(0.2, -9.2, 0.6), transform: place)
        // 底下的滑板，前头翘起来；两根撑子
        team.limbs.move(to: at(-7, 4))
        team.limbs.addLine(to: at(5.4, 4))
        team.limbs.addQuadCurve(to: at(8, 1), control: at(8.6, 3.8))
        for post in [-4.0, 2.6] {
            team.limbs.move(to: at(post, 1.8))
            team.limbs.addLine(to: at(post, 4))
        }
        // 拉着缰绳的手
        team.limbs.move(to: at(2.4, -3.8))
        team.limbs.addLine(to: at(5, -3.6))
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

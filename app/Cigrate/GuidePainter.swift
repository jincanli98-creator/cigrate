import SwiftUI

/// 第一次用的引导记到哪了：哪几步的手势已经做成过（做成过的不再演示）。存在 UserDefaults 里。
enum Guide {
    /// 做成过的那几步。云端截图时启动参数也能给（见 AppSettings.learned）。
    static func learned() -> Set<Lesson> {
        let saved = UserDefaults.standard.string(forKey: AppSettings.learned) ?? ""
        return Set(saved.split(separator: ",").compactMap { Lesson(rawValue: String($0)) })
    }

    /// 记下来。云端截图时不记：每次启动都当成第一次用。
    static func save(_ learned: Set<Lesson>) {
        guard PreviewScreen.requested == nil else { return }
        let names = Lesson.allCases.filter { learned.contains($0) }.map(\.rawValue)
        UserDefaults.standard.set(names.joined(separator: ","), forKey: AppSettings.learned)
    }

    /// 从头再来：每一步都再演示一遍（设置里的「再演示一遍怎么抽」）。
    static func reset() {
        UserDefaults.standard.removeObject(forKey: AppSettings.learned)
    }
}

/// 第一次用的时候画在画面上的示意手势：一个半透明的指印，在该碰的地方把动作演示一遍
/// （点一下、往下搓、拖过去、按住不放）；吹气那一步是从屏幕底下往上走的几道气流。
/// 打火机不一样，打火那一步也不一样：搓火轮、按按钮、捏着火柴在盒子侧面划（看配方里的 ignition）。
/// 画哪一步由 RitualScene.lesson 定，做成过一次的不再画（RitualView 记着）。
/// 坐标是原型画面的单位，跟 ScenePainter 一样。这是 Swift 这边先做的，原型里没有。
struct GuidePainter {
    let scene: RitualScene
    let tuning: Tuning
    /// 系统开着「减弱动态效果」：不动，停在最能看明白的那一下。
    var isStill = false

    /// 指印的颜色（画面上提示文字的那种米黄）、强调的琥珀色。
    private static let ink = Color(hex: 0xF2DCAE)
    private static let amber = Color(hex: 0xE8A654)

    func draw(_ context: GraphicsContext, lesson: Lesson) {
        switch lesson {
        case .lid: drawTap(context)
        case .wheel: drawStrike(context)
        case .flame: drawDrag(context)
        case .inhale: drawHold(context)
        case .blow: drawBlow(context)
        }
    }

    // MARK: - 每一步

    /// 轻点打火机：指印按一下，散开一圈。
    private func drawTap(_ context: GraphicsContext) {
        drawTap(context, at: scene.lighter.grip)
    }

    /// 在 spot 上点一下。
    private func drawTap(_ context: GraphicsContext, at spot: Vec) {
        let u = cycle(1.6, still: 0.3)
        let press: Double = smooth(0.12, 0.22, u) * (1 - smooth(0.34, 0.46, u))
        let fade: Double = smooth(0, 0.1, u) * (1 - smooth(0.85, 1, u))
        let spread = smooth(0.26, 0.9, u)
        if spread > 0, spread < 1 {
            let ripple = circle(spot.x, spot.y, 16 + 24 * spread)
            context.stroke(ripple, with: .color(Self.ink.opacity(0.7 * (1 - spread))), lineWidth: 1.5)
        }
        drawFinger(context, at: spot, press: press, alpha: fade)
    }

    /// 打火：搓火轮、按按钮，或者捏着火柴在盒子侧面的擦皮上划。
    private func drawStrike(_ context: GraphicsContext) {
        let lighter = scene.lighter
        switch lighter.spec.ignition {
        case .wheel, .wheelHold:
            drawSwipe(context)
        case .button, .arc:
            drawTap(context, at: lighter.striker)
        case .strike:
            drawScrape(context)
        }
    }

    /// 在火轮上往下搓：指印从火轮上沿滑到下沿，后面拖一道。
    private func drawSwipe(_ context: GraphicsContext) {
        // 原型的火轮在机身上沿中点的右上 (17, −44)，从它上面 14 搓到下面 22
        let wheel = scene.lighter.striker
        let from = Vec(x: wheel.x, y: wheel.y - 14)
        let to = Vec(x: wheel.x, y: wheel.y + 22)
        let u = cycle(1.4, still: 0.42)
        let travel = smooth(0.2, 0.62, u)
        let press: Double = smooth(0.06, 0.16, u) * (1 - smooth(0.7, 0.82, u))
        let fade: Double = smooth(0, 0.1, u) * (1 - smooth(0.78, 0.95, u))
        let spot = Vec(x: from.x, y: from.y + (to.y - from.y) * travel)
        if travel > 0.02 {
            var trail = Path()
            trail.move(to: point(from))
            trail.addLine(to: point(spot))
            context.stroke(trail, with: .color(Self.amber.opacity(0.7 * fade)),
                           style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
        drawFinger(context, at: spot, press: press, alpha: fade)
    }

    /// 划火柴：指印捏着火柴，先把火柴头挪到擦皮的上头，再顺着擦皮往下划；擦皮上一道虚线。
    private func drawScrape(_ context: GraphicsContext) {
        let lighter = scene.lighter
        let strip = scene.strikerStrip
        let reach = lighter.spec.strikerReach
        let head = Vec(x: lighter.x, y: lighter.y)
        let hold = Vec(x: lighter.grip.x - head.x, y: lighter.grip.y - head.y)
        let top = Vec(x: strip.x, y: strip.y - reach + 2)
        let bottom = Vec(x: strip.x, y: strip.y + reach - 2)

        var line = Path()
        line.move(to: point(top))
        line.addLine(to: point(bottom))
        context.stroke(line, with: .color(Self.ink.opacity(0.5)),
                       style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [1, 6]))
        // 手指已经按在画面上了：只留擦皮上那一道
        guard !scene.isTouched else { return }

        let u = cycle(2.4, still: 0.62)
        let reachTop = smooth(0.12, 0.45, u)
        let scrape = smooth(0.5, 0.74, u)
        let press: Double = smooth(0.04, 0.12, u) * (1 - smooth(0.82, 0.92, u))
        let fade: Double = smooth(0, 0.08, u) * (1 - smooth(0.85, 1, u))
        var spot = Vec(x: head.x + (top.x - head.x) * reachTop, y: head.y + (top.y - head.y) * reachTop)
        spot.y += (bottom.y - top.y) * scrape
        if scrape > 0.02 {
            var trail = Path()
            trail.move(to: point(top))
            trail.addLine(to: point(spot))
            context.stroke(trail, with: .color(Self.amber.opacity(0.7 * fade)),
                           style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
        drawFinger(context, at: Vec(x: spot.x + hold.x, y: spot.y + hold.y), press: press, alpha: fade)
    }

    /// 把火苗拖到烟头下面：烟头上一个圈，火苗到烟头一道虚线，指印抓着机身往那边走。
    private func drawDrag(_ context: GraphicsContext) {
        let lighter = scene.lighter
        let tip = scene.tipPosition
        // 烟头要落在这里才烤得着：火苗的半腰、喷火的上半截、两根电极中间
        let flame = lighter.heatSpot(tuning: tuning)
        let dx: Double = tip.x - flame.x, dy: Double = tip.y - flame.y
        let distance: Double = (dx * dx + dy * dy).squareRoot()

        let pulse: Double = isStill ? 0.5 : 0.5 + 0.5 * sin(scene.time * 4.4)
        let ring = circle(tip.x, tip.y, 15 + 4 * pulse)
        context.stroke(ring, with: .color(Self.amber.opacity(0.55 + 0.35 * pulse)), lineWidth: 1.5)
        // 火苗已经凑上去了：只留烟头上的圈
        guard distance > 26 else { return }

        var path = Path()
        path.move(to: point(flame))
        path.addLine(to: point(tip))
        context.stroke(path, with: .color(Self.ink.opacity(0.5)),
                       style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [1, 7]))
        // 手指已经按在画面上了：不再演示怎么拖
        guard !scene.isTouched else { return }
        let u = cycle(2.2, still: 0.5)
        let travel = smooth(0.2, 0.78, u)
        let press: Double = smooth(0.06, 0.16, u) * (1 - smooth(0.84, 0.94, u))
        let fade: Double = smooth(0, 0.1, u) * (1 - smooth(0.86, 1, u))
        let grab = lighter.grip
        drawFinger(context, at: Vec(x: grab.x + dx * travel, y: grab.y + dy * travel), press: press, alpha: fade)
    }

    /// 按住屏幕吸气：指印按住不放，外面一圈慢慢走满。
    private func drawHold(_ context: GraphicsContext) {
        let spot = Vec(x: Stage.width * 0.5, y: scene.stage.height * 0.42)
        let u = cycle(2.4, still: 0.55)
        let press: Double = smooth(0.08, 0.16, u) * (1 - smooth(0.84, 0.92, u))
        let fade: Double = smooth(0, 0.08, u) * (1 - smooth(0.9, 1, u))
        let filled: Double = Noise.clamp((u - 0.16) / 0.66, 0, 1)
        let radius = 25.0
        context.stroke(circle(spot.x, spot.y, radius), with: .color(Self.ink.opacity(0.2 * fade)), lineWidth: 1.5)
        if filled > 0 {
            // 从正上方开始，顺时针走（跟吸气的进度圈一样）
            let start: Double = -Double.pi / 2
            var arc = Path()
            arc.addArc(center: point(spot), radius: radius, startAngle: .radians(start),
                       endAngle: .radians(start + 2 * Double.pi * filled), clockwise: false)
            context.stroke(arc, with: .color(Self.amber.opacity(0.95 * fade)),
                           style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        }
        drawFinger(context, at: spot, press: press, alpha: fade)
    }

    /// 对着手机吹气：按钮上面三道往上走的气流（嘴在屏幕底下，烟是从那里往上喷的）。
    private func drawBlow(_ context: GraphicsContext) {
        let x: Double = Stage.width * 0.5
        let bottom: Double = scene.stage.floor - 104
        let u = cycle(1.2, still: 0.17)
        for index in 0..<3 {
            let v: Double = (u + Double(index) / 3).truncatingRemainder(dividingBy: 1)
            let y: Double = bottom - 50 * v
            let half: Double = 12 + 6 * v
            var chevron = Path()
            chevron.move(to: CGPoint(x: x - half, y: y + 8))
            chevron.addLine(to: CGPoint(x: x, y: y))
            chevron.addLine(to: CGPoint(x: x + half, y: y + 8))
            context.stroke(chevron, with: .color(Self.amber.opacity(0.9 * sin(Double.pi * v))),
                           style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
        }
    }

    // MARK: - 小工具

    /// 指印：半透明的一个圆。press 是按下去了多少（0...1）：按下去的时候小一圈、实一点。
    private func drawFinger(_ context: GraphicsContext, at spot: Vec, press: Double, alpha: Double) {
        guard alpha > 0.01 else { return }
        let shape = circle(spot.x, spot.y, 15 - 3 * press)
        context.fill(shape, with: .color(Self.ink.opacity((0.14 + 0.24 * press) * alpha)))
        context.stroke(shape, with: .color(Self.ink.opacity(0.9 * alpha)), lineWidth: 1.5)
    }

    /// 一遍演示走到哪了（0...1），period 秒一遍，循环着来。
    private func cycle(_ period: Double, still: Double) -> Double {
        isStill ? still : (scene.time / period).truncatingRemainder(dividingBy: 1)
    }

    /// x 从 from 走到 to，返回从 0 平滑地变到 1。
    private func smooth(_ from: Double, _ to: Double, _ x: Double) -> Double {
        let t = Noise.clamp((x - from) / (to - from), 0, 1)
        return t * t * (3 - 2 * t)
    }

    private func point(_ spot: Vec) -> CGPoint {
        CGPoint(x: spot.x, y: spot.y)
    }

    private func circle(_ x: Double, _ y: Double, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }
}

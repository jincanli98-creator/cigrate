import SwiftUI
import UIKit

// 这个文件同时编进 App 和小组件扩展（见 gen_project.py 的 SHARED_FILES）。

/// 城市的全景，停在一帧上：窗边看出去的那座城，横着看得宽一点。记录页、开头那一页上都是它
/// （那两处的会动：SkylineView）；小组件上的是 WidgetSkyline。
struct StillSkyline: View {
    /// 窗外是什么样。在哪不管它填的是什么，这里总是那座城。
    let scenery: Scenery

    var body: some View {
        Canvas(opaque: true) { context, size in
            let picture = CityPicture(scenery: scenery)
            picture.drawGround(context, size)
            picture.drawLights(context, size)
        }
        .accessibilityHidden(true)
    }
}

/// 小组件上的那一幅。底下几张先合成一张，正好是那一格那么大：系统只收跟那一格差不多大的图，
/// 大了整个小组件就是一片空白（只有真手机上会，模拟器、App 里都看不出来）；合成一张也省内存（小组件一共只给 30 MB）。
struct WidgetSkyline: View {
    let scenery: Scenery
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let picture = CityPicture(scenery: scenery)
        GeometryReader { proxy in
            ZStack {
                Color.black
                if let ground = picture.ground(proxy.size, scale: displayScale) {
                    Image(decorative: ground, scale: 1)
                        .resizable()
                }
                Canvas { context, size in
                    picture.drawLights(context, size)
                    picture.drawWeather(context, size, time: 7)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// 城市的全景怎么画：底是几张画好的图（app/City.xcassets，prototype/close/city.html 画的，跟「窗边」是同一座城、
/// 同一套画法）：下雨、阴天、有月亮、天一点点亮，两张之间的日子叠着淡过去；圣诞那几天叠上积雪和那棵树。
/// 你点亮的那些窗（MyWindows，每忍住一次一扇）画在上面。长度的单位跟窗外的画面一样：x 从正中算起，y 从上往下，画面高 844。
struct CityPicture {
    let scenery: Scenery

    /// 底图画的是哪一块。跟 city.html 里写的是同一套数，改一边要改另一边。
    private static let wide = 600.0
    private static let high = 376.0
    private static let top = 244.0
    /// 不管多扁的一格，底边都落在这儿：最靠下的几扇你的窗正好还露着。
    private static let bottom = 612.0

    /// 一格里看得见哪一块：越扁的一格横着看得越宽。
    struct Frame {
        /// 一个单位画成几个点。
        let unit: Double
        let left: Double
        let top: Double

        init(_ size: CGSize) {
            let aspect: Double = Double(size.width) / max(Double(size.height), 1)
            let most: Double = CityPicture.wide / max(aspect, 0.1)
            let high: Double = min(280 + 80 * K.clamp((2.14 - aspect) / 1.14), most)
            unit = Double(size.height) / high
            left = -high * aspect / 2
            top = CityPicture.bottom - high
        }

        func point(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: (x - left) * unit, y: (y - top) * unit)
        }
    }

    // MARK: - 天色

    /// 走到哪一天是哪一张，中间的日子叠着淡过去。
    private static let skies: [(day: Double, name: String)] = [
        (5, "CityCloud"), (7, "CityMoon"), (14, "CityMoon"), (18, "City18"), (22, "City22"), (26, "City26"), (30, "City30"),
    ]

    /// 打底的那一张、叠上去的那一张、叠上去几成。
    private var sky: (String, String, Double) {
        if scenery.isRaining {
            return ("CityGrey", "CityGrey", 0)
        }
        for (one, next) in zip(Self.skies, Self.skies.dropFirst()) where scenery.days < next.day {
            return (one.name, next.name, K.clamp((scenery.days - one.day) / (next.day - one.day)))
        }
        return ("City30", "City30", 0)
    }

    /// 底下是哪几张叠起来的：叫什么、叠上去几成、是不是加上去的光。
    private var layers: [(name: String, much: Double, isLight: Bool)] {
        let (one, next, much) = sky
        var all = [(name: one, much: 1.0, isLight: false)]
        if much > 0 {
            all.append((name: next, much: much, isLight: false))
        }
        if scenery.isChristmas {
            // 楼顶上积的雪、那棵亮着灯的树：该下雨的日子下的是大雪，积得厚
            all.append((name: "CitySnow", much: scenery.isRaining ? 1 : 0.6, isLight: true))
        }
        return all
    }

    /// 底图整张铺在哪：一格里只露出当中一块。
    private func area(_ size: CGSize) -> CGRect {
        let frame = Frame(size)
        return CGRect(origin: frame.point(-Self.wide / 2, Self.top),
                      size: CGSize(width: Self.wide * frame.unit, height: Self.high * frame.unit))
    }

    // MARK: - 画

    /// 底下那几张。
    func drawGround(_ context: GraphicsContext, _ size: CGSize) {
        let whole = area(size)
        for layer in layers {
            var over = context
            over.opacity = layer.much
            over.blendMode = layer.isLight ? .plusLighter : .normal
            over.draw(Image(layer.name), in: whole)
        }
    }

    /// 底下那几张合成一张，正好铺满这一格（见 WidgetSkyline）。底图没那么细的话不往大里放。
    func ground(_ size: CGSize, scale: CGFloat) -> CGImage? {
        let whole = area(size), pictures = layers.compactMap { layer in
            UIImage(named: layer.name)?.cgImage.map { (image: $0, much: layer.much, isLight: layer.isLight) }
        }
        guard whole.width > 1, let first = pictures.first else { return nil }
        let fine: CGFloat = min(scale, CGFloat(first.image.width) / whole.width)
        let wide = Int((size.width * fine).rounded()), high = Int((size.height * fine).rounded())
        guard wide > 0, high > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let page = CGContext(data: nil, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                   bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        page.interpolationQuality = .high
        // 它的 y 是从下往上的
        let place = CGRect(x: whole.minX * fine, y: (size.height - whole.maxY) * fine, width: whole.width * fine,
                           height: whole.height * fine)
        for picture in pictures {
            page.setAlpha(picture.much)
            page.setBlendMode(picture.isLight ? .plusLighter : .normal)
            page.draw(picture.image, in: place)
        }
        return page.makeImage()
    }

    /// 盖在底图上的：底边暗一点，再是你点亮的那些窗。
    func drawLights(_ context: GraphicsContext, _ size: CGSize) {
        // 底下暗一点：上面要写字
        context.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .linearGradient(Gradient(colors: [Color.black.opacity(0), Color.black.opacity(0.34)]),
                                           startPoint: CGPoint(x: 0, y: size.height * 0.4),
                                           endPoint: CGPoint(x: 0, y: size.height)))
        drawWindows(context, Frame(size))
    }

    /// 你点亮的窗。最近的几扇最亮，早的慢慢暗一点（还亮着）。
    private func drawWindows(_ context: GraphicsContext, _ frame: Frame) {
        let count = min(scenery.resisted, MyWindows.count)
        guard count > 0 else { return }
        var shine = context
        shine.blendMode = .plusLighter
        for i in 0..<count {
            let spot = MyWindows.all[i], at = frame.point(spot.x, spot.y)
            let k: Double = 0.42 + 0.58 * exp(-Double(count - 1 - i) / 14)
            let tone = scenery.festive.contains(i) ? Self.shown(Outside.gifts[i % Outside.gifts.count]) : V3(1, 0.77, 0.44)
            let reach: CGFloat = 6 * frame.unit
            let light = Gradient(colors: [Self.color(tone, 0.72 * k), Self.color(tone, 0.24 * k), Self.color(tone, 0)])
            shine.fill(Path(ellipseIn: CGRect(x: at.x - reach, y: at.y - reach, width: reach * 2, height: reach * 2)),
                       with: .radialGradient(light, center: at, startRadius: 0, endRadius: reach))
            // 窗本身：比真的大一点点，不然远处的几扇小得看不见
            let wide: CGFloat = max(spot.w, 1.7) * frame.unit, high: CGFloat = max(spot.h, 2) * frame.unit
            context.fill(Path(CGRect(x: at.x - wide / 2, y: at.y - high / 2, width: wide, height: high)),
                         with: .color(Self.color(K.mix(tone, V3(1, 1, 1), 0.42), 0.7 + 0.3 * k)))
        }
    }

    /// 圈出来的那一扇：先亮起来，一圈光散开；然后一直圈着。seconds 是圈了多久。
    func drawRing(_ context: GraphicsContext, _ size: CGSize, _ index: Int, seconds: Double) {
        let frame = Frame(size), spot = MyWindows.all[min(max(index, 0), MyWindows.count - 1)]
        let at = frame.point(spot.x, spot.y)
        func ring(_ radius: Double, _ opacity: Double, _ width: Double) {
            context.stroke(Path(ellipseIn: CGRect(x: at.x - radius, y: at.y - radius, width: radius * 2, height: radius * 2)),
                           with: .color(Theme.amber.opacity(opacity)), lineWidth: width)
        }
        ring(8, 0.95 * K.ss(0, 0.35, seconds), 1.2)
        let wave: Double = K.wrap(seconds, 2.6) / 1.6
        if wave < 1 {
            ring(8 + 16 * wave, 0.55 * (1 - wave) * (1 - wave), 1)
        }
    }

    // MARK: - 雨、雪

    var hasWeather: Bool {
        scenery.isRaining || scenery.isChristmas
    }

    /// 往下落的雨，圣诞那几天是雪。time 是走到第几秒。
    func drawWeather(_ context: GraphicsContext, _ size: CGSize, time: Double) {
        let wide = Double(size.width), high = Double(size.height)
        if scenery.isChristmas {
            for j in 0..<(scenery.isRaining ? 130 : 48) {
                let i = Double(j), near = K.hash(i * 2.7)
                let q: Double = time * (12 + 26 * near) / (high + 12) + K.hash(i * 7.3)
                let sway: Double = 5 * sin(time * 0.7 + i) - 14 * K.wrap(q, 1)
                let x: Double = K.wrap(K.hash(i * 13.1 + q.rounded(.down) * 3.7) * (wide + 20) + sway, wide + 20) - 10
                let y: Double = K.wrap(q, 1) * (high + 12) - 6, radius: Double = 0.5 + 1.1 * near * near
                context.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                             with: .color(Color.white.opacity(0.35 + 0.5 * K.hash(i * 9.7))))
            }
        } else if scenery.isRaining {
            for j in 0..<64 {
                let i = Double(j), speed: Double = 380 + 260 * K.hash(i * 1.1), long: Double = speed * 0.032
                let q: Double = time * speed / (high + 60) + K.hash(i * 7.3)
                let x: Double = K.hash(i * 13.1 + q.rounded(.down) * 3.7) * (wide + 30) - 10
                let y: Double = K.wrap(q, 1) * (high + 60) - 30
                var drop = Path()
                drop.move(to: CGPoint(x: x, y: y))
                drop.addLine(to: CGPoint(x: x - long * 0.1, y: y + long))
                context.stroke(drop, with: .color(Color(red: 0.78, green: 0.84, blue: 1).opacity(0.10 + 0.16 * K.hash(i * 5.9))),
                               lineWidth: 0.7)
            }
        }
    }

    // MARK: - 点中的是哪一扇

    /// 离点的地方最近的是第几扇亮着的你的窗；reach 个点以内一扇都没有是 nil。
    func nearest(to location: CGPoint, in size: CGSize, reach: Double) -> Int? {
        let frame = Frame(size)
        var best: Int?, far = reach
        for i in 0..<min(scenery.resisted, MyWindows.count) {
            let at = frame.point(MyWindows.all[i].x, MyWindows.all[i].y)
            let away: Double = hypot(Double(at.x - location.x), Double(at.y - location.y))
            if away < far {
                best = i
                far = away
            }
        }
        return best
    }

    // MARK: - 颜色

    /// 画面里算光用的颜色换成屏幕上的。
    private static func shown(_ c: V3) -> V3 {
        V3(pow(c.x, 1 / 2.2), pow(c.y, 1 / 2.2), pow(c.z, 1 / 2.2))
    }

    private static func color(_ c: V3, _ opacity: Double) -> Color {
        Color(red: c.x, green: c.y, blue: c.z).opacity(opacity)
    }
}

import CoreGraphics
import SwiftUI

/// 预先生成的贴图，照抄原型（prototype/proto.js「预先生成的贴图」）：
/// 柔边圆点、细烟用的点、四张云团、烟灰的纹理、滤嘴的软木纹。启动后第一次用到时生成一次。
///
/// 烟雾的三种贴图直接做成烟的颜色：原型是全部画完以后统一染色，这里省掉那一步，结果一样，
/// 画的时候只改透明度。每张还有一份暖色的：火星和火苗附近的烟是被映暖的，离得越近暖色的那份掺得越多
/// （原型是画完以后在火星周围整块染一遍；那种混合方式在 iOS 的画布上会让染过和没染过的地方亮度对不上，露出一条直边）。
/// 再有一份薄荷色的：捏破爆珠以后，烟本来的颜色换成这一份（原型里还没有爆珠）。
/// 烟本来的颜色能在选款的面板里换（SmokeTint），每种颜色各做一份，彩虹的是一圈色相各一份；本色就是原型的颜色。
struct SceneTextures: @unchecked Sendable {
    static let shared = SceneTextures()

    /// 同一张烟雾贴图的几种颜色。
    struct Tinted {
        /// 烟本来的颜色：每种烟雾颜色一组，跟 SmokeTint.shades 一一对应（彩虹一组八张，别的一张）。
        let smoke: [SmokeTint: [Image]]
        /// 被火映暖的颜色。
        let warm: Image
        /// 捏破爆珠以后的薄荷色。
        let mint: Image

        /// 这种烟雾颜色的那一组。
        func shades(_ tint: SmokeTint) -> [Image] {
            smoke[tint] ?? smoke[.natural] ?? [warm]
        }
    }

    /// 被火星、火苗映暖的烟（原型里染上去的 rgb(255,150,70)）。
    private static let ember = SmokeShade(255, 150, 70)
    /// 捏破爆珠以后的烟：带一点冰蓝的薄荷绿。
    private static let menthol = SmokeShade(150, 234, 224)

    /// 柔边圆点（原型里的 SOFT），烟圈用。
    let soft: Tinted
    /// 细烟上的一个点（WISP）：中间一个亮芯，外面一圈淡淡的柔边。
    /// 同一张图做了从小到大几份：刚冒出来的点画出来只有十来个像素，拿大图缩那么多倍会缩花，
    /// 一缕烟看着像一串珠子；画多大就挑差不多大的那一份。
    let wisps: [(pixels: Double, image: Tinted)]
    /// 吐出来的烟团（CLOUDS），四张不一样的。
    let clouds: [Tinted]
    /// 烟灰的纹理（ASH_TEX），平铺着用。
    let ash: Image
    /// 滤嘴的软木纹（CORK_TEX），平铺着用。
    let cork: Image

    private init() {
        soft = Self.smokeImage(size: 64) { x, y in
            Self.softDot(hypot(Double(x) + 0.5 - 32, Double(y) + 0.5 - 32) / 32)
        }
        wisps = [16, 32, 64, 128].map { size in
            let half = Double(size) / 2
            let image = Self.smokeImage(size: size) { x, y in
                let r = hypot(Double(x) + 0.5 - half, Double(y) + 0.5 - half) / half
                let halo = 0.3 * Self.softDot(r)
                let core = Self.softDot(r * 2.1)
                return core + halo * (1 - core)
            }
            return (pixels: Double(size), image: image)
        }
        clouds = (0..<Smoke.cloudSprites).map { index in
            let s = Double(index)
            return Self.smokeImage(size: 128) { x, y in
                let dx = (Double(x) - 64) / 64, dy = (Double(y) - 64) / 64
                var falloff = Noise.clamp(1 - (dx * dx + dy * dy).squareRoot(), 0, 1)
                falloff = falloff * falloff * (3 - 2 * falloff)
                let noise = Noise.fbm2(Double(x) * 0.05 + s * 37.1, Double(y) * 0.05 + s * 11.7)
                return falloff * Noise.clamp(0.25 + 1.25 * noise, 0, 1)
            }
        }
        ash = Self.ashImage()
        cork = Self.corkImage()
    }

    /// 柔边圆点的透明度：r 是离圆心多远，0 是圆心，1 是边上。
    private static func softDot(_ r: Double) -> Double {
        let stops: [(at: Double, alpha: Double)] = [(0, 1), (0.22, 0.7), (0.48, 0.28), (0.74, 0.08), (1, 0)]
        guard r < 1 else { return 0 }
        for index in 1..<stops.count where r <= stops[index].at {
            let from = stops[index - 1], to = stops[index]
            return from.alpha + (to.alpha - from.alpha) * (r - from.at) / (to.at - from.at)
        }
        return 0
    }

    /// 一张正方形的图，每个像素的透明度由 alpha 给；每种烟雾颜色、暖色、薄荷色各做一份。
    private static func smokeImage(size: Int, alpha: (Int, Int) -> Double) -> Tinted {
        var mask = [Double](repeating: 0, count: size * size)
        for y in 0..<size {
            for x in 0..<size {
                mask[y * size + x] = Noise.clamp(alpha(x, y), 0, 1)
            }
        }
        var smoke: [SmokeTint: [Image]] = [:]
        for tint in SmokeTint.allCases {
            smoke[tint] = tint.shades.map { colored(mask, size: size, color: $0) }
        }
        return Tinted(smoke: smoke, warm: colored(mask, size: size, color: ember),
                      mint: colored(mask, size: size, color: menthol))
    }

    /// 把一张透明度的图染成 color。
    private static func colored(_ mask: [Double], size: Int, color: SmokeShade) -> Image {
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        for (offset, a) in mask.enumerated() {
            let index = offset * 4
            // 颜色要先乘上透明度
            pixels[index] = byte(color.r * a)
            pixels[index + 1] = byte(color.g * a)
            pixels[index + 2] = byte(color.b * a)
            pixels[index + 3] = byte(255 * a)
        }
        return image(pixels, width: size, height: size)
    }

    private static func ashImage() -> Image {
        let width = 48, height = 96
        var pixels = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let fx = Double(x), fy = Double(y)
                let grain = Noise.hash2(fx, fy)
                var value = 118 + Noise.fbm2(fx * 0.22, fy * 0.22) * 70 + (grain - 0.5) * 46
                if Noise.value2(fx * 0.5 + 9, fy * 0.12 + 3) > 0.74 {
                    value -= 48       // 裂纹
                }
                if grain > 0.965 {
                    value += 60       // 白色碎屑
                }
                let index = (y * width + x) * 4
                pixels[index] = byte(value)
                pixels[index + 1] = byte(value - 1)
                pixels[index + 2] = byte(value - 4)
            }
        }
        return image(pixels, width: width, height: height)
    }

    private static func corkImage() -> Image {
        // 一格 40 × 40；斑点是画出来的，按 3 倍的像素画，放大了不糊
        let size = 40, scale = 3
        guard let context = CGContext(data: nil, width: size * scale, height: size * scale, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return placeholder }
        context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
        context.setFillColor(red: 212.0 / 255, green: 154.0 / 255, blue: 86.0 / 255, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: size, height: size))

        // 种子固定，每次生成的木纹一样
        var random = SeededRandom(seed: 40)
        func speck(red: Double, green: Double, blue: Double, alpha: Double, long: Double, short: Double) {
            context.saveGState()
            context.translateBy(x: random.range(0, 40), y: random.range(0, 40))
            context.rotate(by: random.range(0, 3))
            context.setFillColor(red: red / 255, green: green / 255, blue: blue / 255, alpha: alpha)
            context.fillEllipse(in: CGRect(x: -long, y: -short, width: long * 2, height: short * 2))
            context.restoreGState()
        }
        for _ in 0..<70 {
            speck(red: 240 + random.range(0, 15), green: 205 + random.range(0, 30), blue: 140 + random.range(0, 40),
                  alpha: random.range(0.25, 0.6), long: random.range(0.6, 1.9), short: random.range(0.4, 1.1))
        }
        for _ in 0..<24 {
            speck(red: 120, green: 70, blue: 25, alpha: random.range(0.15, 0.35),
                  long: random.range(0.5, 1.4), short: random.range(0.4, 0.9))
        }
        guard let image = context.makeImage() else { return placeholder }
        return Image(decorative: image, scale: CGFloat(scale))
    }

    private static func byte(_ value: Double) -> UInt8 {
        UInt8(Noise.clamp(value.rounded(), 0, 255))
    }

    /// 一行一行、从上到下排好的 RGBA 像素做成图。
    private static func image(_ pixels: [UInt8], width: Int, height: Int) -> Image {
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info,
                                  provider: provider, decode: nil, shouldInterpolate: true,
                                  intent: .defaultIntent)
        else { return placeholder }
        return Image(decorative: image, scale: 1)
    }

    /// 贴图万一生成不出来（不应该发生），用一个实心圆顶着，至少不会崩。
    private static var placeholder: Image {
        Image(systemName: "circle.fill")
    }
}

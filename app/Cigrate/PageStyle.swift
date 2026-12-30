import SwiftUI

/// 「记录」「设置」两页共用的样子（2026-12-30 第二版）。
/// 头一版（12-29）是棕底上一块块棕色的淡底、顶上一行小字来回切，用户看了说不好看：颜色发闷，城市以下全是小字和细条，像后台报表；
/// 又问底下那条 Dock 怎么没了。现在是：
/// - 那座城一直在整页的后面，虚成一片光（CityHaze）；上面一块块半透明的玻璃（pageCard）。颜色跟「窗边」一样，深蓝的夜配金色的灯。
/// - 底下就是系统的那条底栏（新系统上它本来就是浮着的一条玻璃，用户叫它 Dock）：三页用同一条，这里不另画。顶上不放东西。
/// - 一块里只说一件事，字少一点、大一点，能画成图的不写成字。
/// 版式先在 prototype/pages/index.html 里画的：改样子先改那里，再照着改这边。
enum PageLook {
    /// 左右留多宽。
    static let side: CGFloat = 16
    /// 一块和一块之间隔多少。
    static let gap: CGFloat = 12
    /// 最底下的夜色，压暗也用它。
    static let night = Color(hex: 0x05060C)
    /// 字：米白；淡一点的；最淡的。
    static let ink = Color(hex: 0xF6F0E5)
    static let dim = Color(hex: 0xF6F0E5).opacity(0.64)
    static let faint = Color(hex: 0xF6F0E5).opacity(0.36)
    /// 金色：图标、开关、走过的那一段。亮一点的那个给大数字。
    static let gold = Color(hex: 0xF3BC6B)
    static let glow = Color(hex: 0xFFDDA6)
    /// 细线。
    static let rule = Color.white.opacity(0.09)
    /// 能滚的那一块的坐标叫什么（ScrollMark 拿它量滚了多少）。
    static let space = "page"
}

/// 这一页在屏幕上的几个尺寸（PageFrame 量好了交给里面的内容）。
struct PageSpace {
    /// 状态栏那一截多高。
    let top: CGFloat
    /// 屏幕最底下系统占的那一截：底栏，加上横条。
    let bottom: CGFloat
    /// 整块屏幕。
    let size: CGSize

    /// 能滚的内容最底下要留出多少，才不会被底栏挡住。
    var bottomRoom: CGFloat {
        bottom + 18
    }

    /// 记录页顶上那座城占多高：一打开，它底下正好露出「今天」那一块，再往下是底栏。
    var heroHeight: CGFloat {
        max(350, size.height - bottom - 224)
    }
}

/// 一页的架子：最底下是虚掉的那座城，上面是这一页自己的内容（一个能滚的东西）；系统的底栏浮在最上面。
/// 内容往上滚过去了（isScrolled，ScrollMark 量的），状态栏那一截盖上一层同样的虚光：滚上去的字不跟钟点、电量叠在一起；
/// 底栏后面也压一层，滚到那里的东西淡下去。两层盖的都是后面那片光本身，所以看不出接缝。
struct PageFrame<Content: View>: View {
    /// 后面那座城是什么天色。
    let scenery: Scenery
    /// 后面那片光再压暗几成（设置页字多，暗一点）。
    var shade = 0.0
    let isScrolled: Bool
    @ViewBuilder let content: (PageSpace) -> Content

    var body: some View {
        GeometryReader { proxy in
            let top = proxy.safeAreaInsets.top, bottom = proxy.safeAreaInsets.bottom
            let space = PageSpace(top: top, bottom: bottom,
                                  size: CGSize(width: proxy.size.width, height: proxy.size.height + top + bottom))
            let haze = CityHaze(scenery: scenery, size: space.size, shade: shade)
            ZStack(alignment: .bottom) {
                haze
                content(space)
                haze
                    .mask(alignment: .top) {
                        LinearGradient(stops: [
                            .init(color: .black, location: 0),
                            .init(color: .black, location: 0.55),
                            .init(color: .clear, location: 1),
                        ], startPoint: .top, endPoint: .bottom)
                            .frame(height: top + 34)
                    }
                    .opacity(isScrolled ? 1 : 0)
                    .animation(.easeInOut(duration: 0.2), value: isScrolled)
                    .allowsHitTesting(false)
                haze
                    .mask(alignment: .bottom) {
                        LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .top, endPoint: .bottom)
                            .frame(height: bottom + 36)
                    }
                    .allowsHitTesting(false)
            }
            .frame(width: space.size.width, height: space.size.height)
            .ignoresSafeArea(.container, edges: .vertical)
        }
        // 键盘出来的时候这一页不跟着缩：后面那片光、顶上那座城的大小都不用重算（设置页自己把正在填的那一行滚到上面）
        .ignoresSafeArea(.keyboard)
        .background(PageLook.night.ignoresSafeArea())
        .modifier(PageArrival())
    }
}

/// 整页后面的那座城：虚成一片光，压暗。停着的一张图，算一次存着（HazeStock），滚的时候不用一帧一帧去虚。
struct CityHaze: View {
    let scenery: Scenery
    let size: CGSize
    var shade = 0.0

    var body: some View {
        ZStack {
            PageLook.night
            if let image = HazeStock.image(scenery, size) {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .saturation(1.35)
            }
            LinearGradient(stops: [
                .init(color: PageLook.night.opacity(0.5), location: 0),
                .init(color: PageLook.night.opacity(0.36), location: 0.4),
                .init(color: PageLook.night.opacity(0.7), location: 1),
            ], startPoint: .top, endPoint: .bottom)
            if shade > 0 {
                PageLook.night.opacity(shade)
            }
        }
        .frame(width: size.width, height: size.height)
        .accessibilityHidden(true)
    }
}

/// 虚掉的那张图。先画成四分之一大的一张小图，在小图上糊三遍（方框糊三遍，跟高斯差不多），放大回去就是一片光：
/// 小图只有两万来个点，算一次存着，比让系统一帧一帧去模糊省。
/// （头一回只是缩小了再放大，没有糊：每盏灯成了一个方块，一眼看得出格子。）
/// 留着最近的两张：记录页的天色跟着少抽了多少走，设置页总是夜里，来回切的时候不用重画。
@MainActor
private enum HazeStock {
    private static var kept: [(key: String, image: CGImage)] = []

    static func image(_ scenery: Scenery, _ size: CGSize) -> CGImage? {
        guard size.width > 40, size.height > 40 else { return nil }
        let key = "\(scenery.days) \(scenery.isRaining) \(scenery.isChristmas) \(Int(size.width))x\(Int(size.height))"
        if let old = kept.first(where: { $0.key == key }) {
            return old.image
        }
        guard let image = make(CityPicture(scenery: scenery), size) else { return nil }
        kept = Array(kept.suffix(1)) + [(key: key, image: image)]
        return image
    }

    private static func make(_ picture: CityPicture, _ size: CGSize) -> CGImage? {
        let small = CGSize(width: (size.width / 4).rounded(), height: (size.height / 4).rounded())
        let wide = Int(small.width), high = Int(small.height)
        guard let ground = picture.ground(small, scale: 1), let space = CGColorSpace(name: CGColorSpace.sRGB),
              let page = CGContext(data: nil, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                   bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        page.interpolationQuality = .high
        page.draw(ground, in: CGRect(x: 0, y: 0, width: wide, height: high))
        guard let data = page.data else { return nil }
        let row = page.bytesPerRow
        let bytes = data.bindMemory(to: UInt8.self, capacity: row * high)
        // 红绿蓝三样挨着放，一个点三个数
        var pixels = [Float](repeating: 0, count: wide * high * 3)
        for y in 0..<high {
            for x in 0..<wide {
                for c in 0..<3 {
                    pixels[(y * wide + x) * 3 + c] = Float(bytes[y * row + x * 4 + c])
                }
            }
        }
        for _ in 0..<3 {
            smear(&pixels, wide: wide, high: high, reach: 6)
        }
        for y in 0..<high {
            for x in 0..<wide {
                for c in 0..<3 {
                    bytes[y * row + x * 4 + c] = UInt8(min(max(pixels[(y * wide + x) * 3 + c].rounded(), 0), 255))
                }
            }
        }
        return page.makeImage()
    }

    /// 糊一遍：每个点换成它左右各 reach 个点的平均，再换成上下各 reach 个点的平均。边上的点往外就算它自己。
    private static func smear(_ pixels: inout [Float], wide: Int, high: Int, reach: Int) {
        var other = pixels
        let span = Float(reach * 2 + 1)
        for y in 0..<high {
            for c in 0..<3 {
                let base = y * wide * 3 + c
                var sum: Float = 0
                for k in -reach...reach {
                    sum += pixels[base + min(max(k, 0), wide - 1) * 3]
                }
                for x in 0..<wide {
                    other[base + x * 3] = sum / span
                    let gone = min(max(x - reach, 0), wide - 1), come = min(max(x + reach + 1, 0), wide - 1)
                    sum += pixels[base + come * 3] - pixels[base + gone * 3]
                }
            }
        }
        for x in 0..<wide {
            for c in 0..<3 {
                let base = x * 3 + c
                var sum: Float = 0
                for k in -reach...reach {
                    sum += other[base + min(max(k, 0), high - 1) * wide * 3]
                }
                for y in 0..<high {
                    pixels[base + y * wide * 3] = sum / span
                    let gone = min(max(y - reach, 0), high - 1), come = min(max(y + reach + 1, 0), high - 1)
                    sum += other[base + come * wide * 3] - other[base + gone * wide * 3]
                }
            }
        }
    }
}

/// 放在能滚的那一块内容的最顶上（那一块要有 .coordinateSpace(.named(PageLook.space))）：
/// 内容往上滚过去一点就说一声，状态栏那一截好盖上。
struct ScrollMark: View {
    @Binding var isScrolled: Bool

    var body: some View {
        GeometryReader { proxy in
            let gone = proxy.frame(in: .named(PageLook.space)).minY < -10
            Color.clear
                .onChange(of: gone, initial: true) { _, now in
                    isScrolled = now
                }
        }
        .frame(height: 1)
        .accessibilityHidden(true)
    }
}

/// 这一页露出来的时候淡进来、往上挪一点（从「窗边」过来是一下子切的，系统的 TabView 不给过渡）。
/// 开着「减弱动态效果」的不挪，只淡。
struct PageArrival: ViewModifier {
    @State private var isShown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(isShown ? 1 : 0)
            .offset(y: isShown || reduceMotion ? 0 : 10)
            .onAppear {
                // 云端截图的时候直接是到了的样子
                guard PreviewScreen.requested == nil else {
                    isShown = true
                    return
                }
                withAnimation(.easeOut(duration: 0.28)) {
                    isShown = true
                }
            }
            .onDisappear {
                isShown = false
            }
    }
}

/// 一块的小标题：小字，字距松一点，颜色淡。
struct PageLabel: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.footnote)
            .tracking(Ink.tracking(13, 0.1))
            .foregroundStyle(PageLook.dim)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// 一块里最底下那一段小字的说明。
struct PageNote: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(PageLook.faint)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// 一道细线。
struct PageRule: View {
    var body: some View {
        Rectangle()
            .fill(PageLook.rule)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

/// 一块玻璃的底：半透明，后面那片光透过来；边上一道很细的亮线，上亮下暗。
/// 后面的城本来就是虚的，所以这里不用再模糊一遍。
struct GlassPane: View {
    var radius: CGFloat = 28

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape
            .fill(LinearGradient(colors: [Color(hex: 0x3A3C54).opacity(0.36), Color(hex: 0x161624).opacity(0.5)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.18), Color.white.opacity(0.06)],
                                                  startPoint: .top, endPoint: .bottom), lineWidth: 1)
            }
    }
}

/// 玻璃的胶囊按钮：不抢眼的那种（「我抽了一根真烟」）。
struct GlassButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15))
            .tracking(Ink.tracking(15, 0.06))
            .foregroundStyle(PageLook.ink.opacity(0.84))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 48, maxHeight: 48)
            .background(Color(hex: 0x141420).opacity(configuration.isPressed ? 0.7 : 0.4), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

extension View {
    /// 一块玻璃：大圆角。
    func pageCard(padding: CGFloat = 20) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, padding)
            .padding(.vertical, padding - 2)
            .background(GlassPane())
    }
}

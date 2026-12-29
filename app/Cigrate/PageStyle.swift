import SwiftUI

/// 「记录」「设置」两页共用的样子（2026-12-30 第二版）。
/// 头一版（12-29）是棕底上一块块棕色的淡底、顶上一行小字来回切，用户看了说不好看：颜色发闷，城市以下全是小字和细条，像后台报表；
/// 又问底下那条 Dock 怎么没了。现在是：
/// - 那座城一直在整页的后面，虚成一片光（CityHaze）；上面一块块半透明的玻璃（pageCard）。颜色跟「窗边」一样，深蓝的夜配金色的灯。
/// - 底下浮着一条玻璃的 Dock（PageDock）：窗边、记录、设置，正在的那一页是金色的。顶上不放东西。
/// - 一块里只说一件事，字少一点、大一点，能画成图的不写成字。
/// 版式先在 prototype/pages/v2.html 里画的：改样子先改那里，再照着改这边。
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
    /// Dock 多高。
    static let dockHeight: CGFloat = 62
}

/// 这一页在屏幕上的几个尺寸（PageFrame 量好了交给里面的内容）。
struct PageSpace {
    /// 状态栏那一截多高。
    let top: CGFloat
    /// 屏幕最底下系统留的那一截（有横条的手机才有）。
    let bottom: CGFloat
    /// 整块屏幕。
    let size: CGSize

    /// Dock 离屏幕底边多远。
    var dockLift: CGFloat {
        max(bottom - 8, 12)
    }

    /// 能滚的内容最底下要留出多少，才不会被 Dock 挡住。
    var dockRoom: CGFloat {
        dockLift + PageLook.dockHeight + 24
    }

    /// 记录页顶上那座城占多高：一打开，它底下正好露出「今天」那一块，再往下是 Dock。
    var heroHeight: CGFloat {
        max(350, size.height - dockLift - PageLook.dockHeight - 216)
    }
}

/// 一页的架子：最底下是虚掉的那座城，上面是这一页自己的内容（一个能滚的东西），最上面浮着 Dock。
/// 内容往上滚过去了（isScrolled，ScrollMark 量的），状态栏那一截盖上一层同样的虚光：滚上去的字不跟钟点、电量叠在一起；
/// Dock 后面也压一层，滚到那里的东西淡下去。两层盖的都是后面那片光本身，所以看不出接缝。
struct PageFrame<Content: View>: View {
    /// 后面那座城是什么天色。
    let scenery: Scenery
    /// 这是哪一页（Dock 上亮哪一个）。
    let current: RootTab
    /// 后面那片光再压暗几成（设置页字多，暗一点）。
    var shade = 0.0
    let isScrolled: Bool
    let go: (RootTab) -> Void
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
                        LinearGradient(colors: [.clear, .black.opacity(0.86)], startPoint: .top, endPoint: .bottom)
                            .frame(height: space.dockRoom + 26)
                    }
                    .allowsHitTesting(false)
                PageDock(current: current, go: go)
                    .padding(.bottom, space.dockLift)
            }
            .frame(width: space.size.width, height: space.size.height)
            .ignoresSafeArea(.container, edges: .vertical)
        }
        // 键盘出来的时候这一页不跟着缩：Dock 不会被顶到键盘上面去（设置页自己把正在填的那一行滚到上面）
        .ignoresSafeArea(.keyboard)
        .background(PageLook.night.ignoresSafeArea())
        .modifier(PageArrival())
        .toolbar(.hidden, for: .tabBar)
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

/// 虚掉的那张图。先缩成很小的一张、再放大回来，就是虚的：比系统的模糊省，而且只算一次。
/// 只留最近的一张（记录、设置两页用的是同一张）。
@MainActor
private enum HazeStock {
    private static var kept: (key: String, image: CGImage)?

    static func image(_ scenery: Scenery, _ size: CGSize) -> CGImage? {
        guard size.width > 20, size.height > 20 else { return nil }
        let key = "\(scenery.days) \(scenery.isRaining) \(scenery.isChristmas) \(Int(size.width))x\(Int(size.height))"
        if let kept, kept.key == key {
            return kept.image
        }
        guard let image = make(CityPicture(scenery: scenery), size) else { return nil }
        kept = (key, image)
        return image
    }

    private static func make(_ picture: CityPicture, _ size: CGSize) -> CGImage? {
        // 缩到二十分之一：一个点糊成二十个点宽
        let tiny = CGSize(width: (size.width / 20).rounded(), height: (size.height / 20).rounded())
        let wide = Int(size.width / 2), high = Int(size.height / 2)
        guard let small = picture.ground(tiny, scale: 1), let space = CGColorSpace(name: CGColorSpace.sRGB),
              let page = CGContext(data: nil, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                   bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        page.interpolationQuality = .high
        page.draw(small, in: CGRect(x: 0, y: 0, width: wide, height: high))
        return page.makeImage()
    }
}

/// 底下那条 Dock：浮着的一条玻璃，三样——窗边、记录、设置。正在的那一页是金色的。
/// 「窗边」那一页上没有它（那里只有画面，角上四个小字）：从这里点「窗边」就回去了。
struct PageDock: View {
    let current: RootTab
    let go: (RootTab) -> Void

    var body: some View {
        HStack(spacing: 2) {
            item(.ritual, "window.casement", tr("窗边"))
            item(.stats, "building.2", tr("记录"))
            item(.settings, "gearshape", tr("设置"))
        }
        .padding(.horizontal, 7)
        .frame(height: PageLook.dockHeight)
        .background {
            Capsule()
                .fill(LinearGradient(colors: [Color(hex: 0x40425C).opacity(0.46), Color(hex: 0x141422).opacity(0.62)],
                                     startPoint: .top, endPoint: .bottom))
        }
        .background(.ultraThinMaterial, in: Capsule())
        .overlay {
            Capsule()
                .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.22), Color.white.opacity(0.06)],
                                             startPoint: .top, endPoint: .bottom), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.45), radius: 16, y: 12)
    }

    private func item(_ tab: RootTab, _ icon: String, _ title: String) -> some View {
        let isOn = tab == current
        return Button {
            if !isOn {
                go(tab)
            }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 19))
                    .frame(height: 22)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 11))
                    .tracking(Ink.tracking(11, 0.1))
                    .lineLimit(1)
            }
            .foregroundStyle(isOn ? PageLook.glow : PageLook.ink.opacity(0.6))
            .shadow(color: PageLook.gold.opacity(isOn ? 0.5 : 0), radius: 6)
            .frame(width: 78, height: 48)
            .background(PageLook.gold.opacity(isOn ? 0.13 : 0), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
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
/// 后面的城本来就是虚的，所以这里不用再模糊一遍（只有 Dock 用了真的毛玻璃：内容会从它底下滚过去）。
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

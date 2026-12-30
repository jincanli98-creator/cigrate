import MetalKit
import QuartzCore
import SwiftUI
import UIKit

/// 「窗边」的画布接到 SwiftUI 上。铺满整个屏幕，手指直接交给 CloseModel。
struct CloseView: UIViewRepresentable {
    let model: CloseModel

    func makeUIView(context: Context) -> CloseCanvas {
        CloseCanvas(model: model)
    }

    func updateUIView(_ view: CloseCanvas, context: Context) {}
}

/// 显卡往上画的那块玻璃。一秒六十张，每一张都叫 CloseModel 往前走一步再画（用的是 MTKView 自己的钟，不设 delegate）。
final class CloseCanvas: MTKView {
    private let model: CloseModel
    /// 画多少个点。画面本来就是虚的、暗的，比屏幕细看不出来；手机吃不消的时候再少画一点。
    private var dots = CloseRenderer.most
    /// 正在哪抽、坐在哪：雨夜画起来比窗边重一倍，所以画多少个点一处记一处的。
    private var spot = ""
    /// 再少就看得出糊了。
    private static let fewest = 8e5
    /// 少画一档是原来的几成。
    private static let notch = 0.7

    init(model: CloseModel) {
        self.model = model
        super.init(frame: .zero, device: MTLCreateSystemDefaultDevice())
        colorPixelFormat = .bgra8Unorm
        depthStencilPixelFormat = .invalid
        framebufferOnly = true
        autoResizeDrawable = false
        enableSetNeedsDisplay = false
        preferredFramesPerSecond = 60
        isPaused = false
        isOpaque = true
        backgroundColor = .black
        // 颜色照 sRGB 算的：不说明的话，广色域的屏幕上会偏艳
        (layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        isAccessibilityElement = false
        model.canvas = self
    }

    required init(coder: NSCoder) {
        fatalError("只从代码里建")  // 原样显示
    }

    override func draw(_ rect: CGRect) {
        model.frame(on: self)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        fit()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        fit()
    }

    /// 画了几成清楚：一直没少画过是 1。
    var clarity: Double {
        (dots / CloseRenderer.most).squareRoot()
    }

    /// 窗外换了地方：照那边上一回跟得上的画，不用每次都先卡一两秒。返回换了没有。
    func look(at place: Backdrop, from seat: Seat) -> Bool {
        let name = "\(place.rawValue) \(seat.rawValue)"
        guard name != spot else { return false }
        spot = name
        dots = Self.kept(name)
        fit()
        return true
    }

    /// 少画几个点。
    func thin() {
        guard dots > Self.fewest else { return }
        dots = max(Self.fewest, dots * Self.notch)
        fit()
        keep()
    }

    /// 收起来、没人看着的时候：这一趟抽着最重的那会儿，多画一档也跟得上，就多画一档
    /// （上一回少画，可能是手机正发烫，或者别的事占着）。早先要轻松得多才肯加，减下去就一直回不来。
    func settle(heaviest cost: Double) {
        guard dots < CloseRenderer.most, cost > 0, cost < 0.013 * Self.notch else { return }
        dots = min(CloseRenderer.most, dots / Self.notch)
        fit()
        keep()
    }

    private static func kept(_ spot: String) -> Double {
        guard PreviewScreen.requested == nil else { return CloseRenderer.most }
        let last = memory[spot] ?? memory[""] ?? 0
        return last > 0 ? min(max(last, fewest), CloseRenderer.most) : CloseRenderer.most
    }

    private func keep() {
        guard PreviewScreen.requested == nil else { return }
        var all = Self.memory
        all[spot] = dots
        UserDefaults.standard.set(all, forKey: AppSettings.dots)
    }

    /// 一处一个数。早先不分地方，只记一个数：那个数归在空的名字底下，没去过的地方照它来。
    private static var memory: [String: Double] {
        let defaults = UserDefaults.standard
        return defaults.dictionary(forKey: AppSettings.dots) as? [String: Double]
            ?? ["": defaults.double(forKey: AppSettings.dots)]
    }

    private func fit() {
        let wide = Double(bounds.width), tall = Double(bounds.height)
        guard wide > 1, tall > 1 else { return }
        let native = Double(window?.screen.nativeScale ?? 3)
        let scale: Double = min(native, (dots / (wide * tall)).squareRoot())
        let size = CGSize(width: (wide * scale).rounded(), height: (tall * scale).rounded())
        if drawableSize != size {
            drawableSize = size
        }
        model.shape(wide: wide, tall: tall)
    }

    // MARK: - 手指

    /// 屏幕上的一点换成画面的坐标：x 从正中算起，画面高 844。
    private func point(_ touch: UITouch) -> V2 {
        let at = touch.location(in: self), k: Double = K.height / max(Double(bounds.height), 1)
        return V2((Double(at.x) - Double(bounds.width) / 2) * k, Double(at.y) * k)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        model.touchBegan(at: point(touch))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        // 两帧之间手指走过的几处都算上：划得快的时候烟才搅得匀
        for one in event?.coalescedTouches(for: touch) ?? [touch] {
            model.touchMoved(to: point(one))
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        model.touchEnded()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        model.touchEnded(isCancelled: true)
    }
}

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
    /// 最多画多少个点。画面本来就是虚的、暗的，比屏幕细看不出来；手机吃不消的时候再少画一点。
    private var dots = CloseCanvas.kept
    /// 再少就看得出糊了。
    private static let fewest = 8e5

    /// 上一回画多少个点跟得上：下次打开就从这么多画起，不用每次都先卡一两秒。
    private static var kept: Double {
        let last = UserDefaults.standard.double(forKey: AppSettings.dots)
        guard last > 0, PreviewScreen.requested == nil else { return CloseRenderer.most }
        return min(max(last, fewest), CloseRenderer.most)
    }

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

    /// 少画几个点。
    func thin() {
        guard dots > Self.fewest else { return }
        dots = max(Self.fewest, dots * 0.7)
        fit()
        UserDefaults.standard.set(dots, forKey: AppSettings.dots)
    }

    /// 离开这一页的时候：画得很轻松的话（上一回是手机正发烫、或者别的事占着），下次打开试着多画一点。
    func settle(cost: Double) {
        guard dots < CloseRenderer.most, cost > 0, cost < 0.007 else { return }
        UserDefaults.standard.set(min(CloseRenderer.most, dots / 0.7), forKey: AppSettings.dots)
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

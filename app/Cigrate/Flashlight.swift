import AVFoundation

/// 背面的闪光灯：火打着的那一下闪一下。画面上那一下亮光是屏幕里的；黑着灯的时候，这一下是手边真的亮了。
/// 什么时候闪由 CloseScene 定（打火机的 `.ignite`、火柴的 `.matchLit`），这里只管怎么闪：暖暖的一下，晃一晃就收。
/// 开关闪光灯不用相机权限（不开相机）。系统不让开（手机太热、相机正被别的占着、没有闪光灯）就不闪，也不说。
/// 设置里可以关，没设过算开着。在路上也照样闪（早先走一程的时候不闪，用户以为坏了）。
@MainActor
enum Flashlight {
    private static var isOn: Bool {
        UserDefaults.standard.object(forKey: AppSettings.flashlight) as? Bool ?? true
    }

    static func play(_ event: CloseScene.Event) {
        guard event == .ignite || event == .matchLit, isOn, PreviewScreen.requested == nil else { return }
        Torch.shared.run(steps)
    }

    /// 不打火也闪一下：「读数」那一页试灯用。
    static func tryOut() {
        Torch.shared.run(steps)
    }

    /// 这台手机有没有灯、系统这会儿让不让开（太热了、相机正被占着就不让）。
    static var isAvailable: Bool {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else { return false }
        return device.hasTorch && device.isTorchAvailable
    }

    /// 马上灭（切到别的页、退到后台）。
    static func off() {
        Torch.shared.run([])
    }

    /// 一串「到第几秒，亮到几成」。最后一步是 0，灭。
    private static let steps: [Torch.Step] = [
        .init(at: 0, level: 0.65), .init(at: 0.07, level: 0.3), .init(at: 0.16, level: 0.12), .init(at: 0.26, level: 0),
    ]
}

/// 真正去开关闪光灯的那一个。都在自己的一条队列上做（锁住相机改设置要等一会儿，不能卡住画面）；
/// 新的一串来了，旧的那一串还没走完的几步就不做了（`generation` 对不上）。
/// 只在自己的队列上碰里面的东西，所以标成 `@unchecked Sendable`。
private final class Torch: @unchecked Sendable {
    struct Step: Sendable {
        var at: Double
        var level: Float
    }

    static let shared = Torch()

    private let queue = DispatchQueue(label: "notacig.torch", qos: .userInteractive)
    private var generation = 0
    private var device: AVCaptureDevice?
    private var lookedUp = false

    func run(_ steps: [Step]) {
        queue.async { [self] in
            generation += 1
            let mine = generation
            guard !steps.isEmpty else {
                set(0)
                return
            }
            for step in steps {
                queue.asyncAfter(deadline: .now() + step.at) { [self] in
                    guard generation == mine else { return }
                    set(step.level)
                }
            }
        }
    }

    /// 亮到几成（0 是灭）。只在 queue 上叫。
    private func set(_ level: Float) {
        if !lookedUp {
            lookedUp = true
            device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        }
        guard let device, device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            // 手机热的时候系统会把能开到的最亮压低，甚至不让开
            let most = min(1, AVCaptureDevice.maxAvailableTorchLevel)
            if level > 0, device.isTorchAvailable, most > 0 {
                try device.setTorchModeOn(level: max(0.01, min(level, most)))
            } else if device.torchMode != .off {
                device.torchMode = .off
            }
        } catch {
            // 开不了就算了：画面上那一下亮光照样有
        }
    }
}

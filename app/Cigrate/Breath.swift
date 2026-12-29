import AVFoundation

/// 听吹气：用麦克风量对着手机吹出来的那股气流有多大。只算一个响度的数，不录音、不保存、不上传。
/// 「抽一根」每一帧来问一次 strength，交给 CloseScene：含着的烟被吹出来，飘着的烟被吹开。
///
/// 怎么分辨是吹气：气流打在麦克风上是一片很低的轰轰声（两百赫兹以下最响），而且比说话响得多；
/// 手机自己放的声音主要都在这上面（小喇叭放不出这么低的声音），所以只量低频那一段有多响。
/// 多响算在吹、多响算使足了劲，是 CloseModel 的 blowFloor、blowCeiling：真机上在设置最底下「测试版」里看着读数调。
/// 读数怎么变成力度在 core 的 BlowGauge 里（周围本来就吵的话，要比周围再响一截才算）。
///
/// 开着麦克风就得用能录音的声音会话（Sounds.setRecording），它不跟手机的静音开关走：设置里写明了。
/// 只在「抽一根」开着的时候听，离开这一页、退到后台就停（屏幕顶上那个橙色的点也跟着灭）。云端截图时不听。
@MainActor
enum Breath {
    /// 麦克风的权限给没给。
    enum Access {
        /// 还没问过。
        case unknown
        case granted
        case denied
    }

    private static var engine: AVAudioEngine?
    private static let meter = BreathMeter()
    /// 读数变成力度的那一步：记着周围平常有多响、平滑过的力度。
    private static var gauge = BlowGauge()
    /// 上一次试着重新开引擎是什么时候（被电话、换耳机打断以后要重开，别每一帧都试）。
    private static var lastRetry = 0.0

    /// 设置里开着「对着手机吹气」没有。没设过算开着：给了麦克风权限才真的听。
    /// 在路上（高铁、飞机）：旁边坐着人，不对着手机吹气。CloseModel 定。
    static var isQuiet = false

    static var isWanted: Bool {
        guard PreviewScreen.requested == nil, !isQuiet else { return false }
        return UserDefaults.standard.object(forKey: AppSettings.blow) as? Bool ?? true
    }

    static var access: Access {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: .granted
        case .denied: .denied
        default: .unknown
        }
    }

    /// 正在听。
    static var isListening: Bool {
        engine != nil
    }

    /// 问用户要麦克风的权限（系统弹的那个框）。给了以后什么时候开始听，由问的地方定（start）。
    static func ask() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    /// 开始听。设置里关着、没给权限、已经在听，都不做事。
    static func start() {
        guard isWanted, access == .granted, engine == nil else { return }
        Sounds.setRecording(true)
        let made = AVAudioEngine()
        let input = made.inputNode
        // 没有能用的麦克风的话，往下装会直接崩：先看一眼
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { return }
        input.installTap(onBus: 0, bufferSize: 1024, format: nil, block: tap(into: meter))
        made.prepare()
        do {
            try made.start()
        } catch {
            input.removeTap(onBus: 0)
            return
        }
        engine = made
        gauge = BlowGauge()
    }

    /// 停下不听。forGood 是设置里关掉了：声音会话也换回平常的那一种（重新跟着静音开关走）。
    static func stop(forGood: Bool = false) {
        if let running = engine {
            running.inputNode.removeTap(onBus: 0)
            running.stop()
            engine = nil
        }
        gauge = BlowGauge()
        meter.clear()
        if forGood {
            Sounds.setRecording(false)
        }
    }

    /// 现在吹得有多使劲，0...1。floor、ceiling 是配方里的两个门槛（分贝），seconds 是这一帧有多长。
    /// deaf 是这会儿读数不能信（CloseScene.isDeafToBlow：正吸着手机在震、刚松口……）：不听，回 0。
    static func strength(floor: Double, ceiling: Double, seconds: Double, deaf: Bool) -> Double {
        guard let running = engine else { return 0 }
        if !running.isRunning {
            // 被电话、换耳机之类打断了：隔一秒试着重开一次
            let now = CFAbsoluteTimeGetCurrent()
            if now - lastRetry > 1 {
                lastRetry = now
                try? running.start()
            }
            return gauge.hear(low: -120, all: -120, fresh: false, deaf: true, floor: floor, ceiling: ceiling,
                              seconds: seconds)
        }
        let heard = meter.read()
        // 半秒没有新的读数就当没在吹（引擎卡住了）
        return gauge.hear(low: heard.low, all: heard.all, fresh: heard.age < 0.5, deaf: deaf, floor: floor,
                          ceiling: ceiling, seconds: seconds)
    }

    /// 麦克风现在的读数：低频那一段、全部，各有多响（分贝），还有记着的「周围平常有多响」。
    /// 「读数」那一页里显示，好对着调门槛。
    static var reading: (low: Double, all: Double, ambient: Double?)? {
        guard let running = engine, running.isRunning else { return nil }
        let heard = meter.read()
        return heard.age < 0.5 ? (low: heard.low, all: heard.all, ambient: gauge.ambient) : nil
    }

    /// 装在麦克风上的那一段：系统在声音线程上叫它，所以不能是主线程的东西。
    private nonisolated static func tap(into meter: BreathMeter) -> AVAudioNodeTapBlock {
        { buffer, _ in
            meter.feed(buffer)
        }
    }
}

/// 量麦克风里低频那一段有多响。feed 在声音线程上跑，read 在主线程上跑，中间用一把锁。
private final class BreathMeter: @unchecked Sendable {
    private let lock = NSLock()
    private var low = -120.0
    private var all = -120.0
    private var stamp = 0.0
    /// 两级低通滤波器记着的数。只有声音线程碰。
    private var first = 0.0
    private var second = 0.0

    func feed(_ buffer: AVAudioPCMBuffer) {
        guard let channels = buffer.floatChannelData else { return }
        let count = Int(buffer.frameLength)
        guard count > 0 else { return }
        let samples = channels[0]
        let rate: Double = max(buffer.format.sampleRate, 8000)
        // 两级一阶低通，截在 200 赫兹：剩下的就是气流打在麦克风上的那片轰轰声
        let k: Double = 1 - exp(-2 * Double.pi * 200 / rate)
        var a = first, b = second
        var lowSum = 0.0, allSum = 0.0
        for index in 0..<count {
            let x = Double(samples[index])
            a += (x - a) * k
            b += (a - b) * k
            lowSum += b * b
            allSum += x * x
        }
        if !a.isFinite || !b.isFinite {
            a = 0
            b = 0
        }
        first = a
        second = b
        let lowLevel: Double = 10 * log10(lowSum / Double(count) + 1e-12)
        let allLevel: Double = 10 * log10(allSum / Double(count) + 1e-12)
        lock.lock()
        low = lowLevel.isFinite ? lowLevel : -120
        all = allLevel.isFinite ? allLevel : -120
        stamp = CFAbsoluteTimeGetCurrent()
        lock.unlock()
    }

    /// 最近一次的读数，和它是多久以前的。
    func read() -> (low: Double, all: Double, age: Double) {
        lock.lock()
        defer { lock.unlock() }
        return (low: low, all: all, age: CFAbsoluteTimeGetCurrent() - stamp)
    }

    func clear() {
        lock.lock()
        low = -120
        all = -120
        stamp = 0
        lock.unlock()
    }
}

import CoreHaptics
import UIKit

/// 震动。什么时候震由 CloseScene 定（它的 Event），这里只管每一种怎么震。
/// 用 Core Haptics：每一种是几下「一下」和「一阵」排出来的，能分出轻重和脆闷（系统现成的那几种太弱、分不出来）；
/// 吸气的时候另有一阵越吸越重的低频震动。机器不支持（模拟器）就退回系统现成的那几种。设置里可以关。
@MainActor
enum Haptics {
    /// 一下，或者一阵（duration 大于 0）。intensity 是多重，sharpness 是多脆，都是 0...1；at 是第几秒开始。
    private struct Beat {
        var at: Double
        var intensity: Float
        var sharpness: Float
        var duration: Double = 0
    }

    private static var engine: CHHapticEngine?
    private static var isSupported = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    /// 引擎还没开，或者被系统停掉了（退到后台、来电话）：下次用之前要重新开。
    private static var needsStart = true
    /// 吸气时一直震着的那一阵。
    private static var breath: (any CHHapticAdvancedPatternPlayer)?
    private static var breathLevel: Float = -1

    /// 设置里开着震动没有。没设过算开着。
    private static var isOn: Bool {
        UserDefaults.standard.object(forKey: AppSettings.haptics) as? Bool ?? true
    }

    /// lighter 是哪一类打火机：打火、点着的手感跟着它（搓火轮、按按钮、划火柴不一样）。
    /// force 是这一口吐得多使劲（0...1，只有吐气用得上）。
    static func play(_ event: CloseScene.Event, force: Double = 0, lighter: LighterSpec.Body = .flip) {
        // 远处的雷只有声音
        guard isOn, event != .thunder else { return }
        let wanted = event == .exhale && force > 0 ? puff(force: Float(min(1, force))) : beats(for: event, lighter: lighter)
        if !run(wanted) {
            fallback(event)
        }
    }

    /// 松手的时候往上一划、使劲吐出去的那一口：开头顶一下，后面那一阵比平常吐气重，也收得快。
    private static func puff(force: Float) -> [Beat] {
        [
            Beat(at: 0, intensity: 0.35 + 0.35 * force, sharpness: 0.25),
            Beat(at: 0.01, intensity: 0.4 + 0.4 * force, sharpness: 0.1, duration: 0.16),
            Beat(at: 0.17, intensity: 0.2 + 0.2 * force, sharpness: 0.05, duration: 0.16),
        ]
    }

    /// 烟丝噼啪响的时候，手上跟着很轻很脆的一下。
    static func crackle() {
        guard isOn else { return }
        _ = run([Beat(at: 0, intensity: 0.3, sharpness: 1)])
    }

    /// 每一帧调一次。正在吸气：一阵低低的震动，吸得越久越重（level 是吸了几成，0...1）；不吸了就停。
    static func breathe(_ inhaling: Bool, level: Double) {
        guard inhaling, isOn else {
            if let playing = breath {
                try? playing.stop(atTime: CHHapticTimeImmediate)
                breath = nil
                breathLevel = -1
            }
            return
        }
        guard let running = started() else { return }
        let wanted = Float(0.2 + 0.45 * min(1, max(0, level)))
        if breath == nil {
            let event = CHHapticEvent(eventType: .hapticContinuous, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 1),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.1),
            ], relativeTime: 0, duration: 20)
            // 多重由下面这个参数乘出来，边吸边改
            let start = CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: wanted, relativeTime: 0)
            guard let pattern = try? CHHapticPattern(events: [event], parameters: [start]),
                  let player = try? running.makeAdvancedPlayer(with: pattern) else { return }
            do {
                try player.start(atTime: CHHapticTimeImmediate)
            } catch {
                needsStart = true
                return
            }
            breath = player
            breathLevel = wanted
        }
        if abs(wanted - breathLevel) > 0.03 {
            breathLevel = wanted
            let heavier = CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: wanted, relativeTime: 0)
            try? breath?.sendParameters([heavier], atTime: CHHapticTimeImmediate)
        }
    }

    /// 点中了窗外的一件小事。猫是一阵轻轻的呼噜，雪橇是一串细细脆脆的铃铛，别的是轻轻一下。
    static func sighting(_ sighting: Sighting) {
        guard isOn else { return }
        let beats: [Beat]
        switch sighting {
        case .cat:
            beats = (0..<9).map { Beat(at: Double($0) * 0.12, intensity: 0.3, sharpness: 0.05, duration: 0.07) }
        case .sleigh:
            beats = jingle(shakes: 5, intensity: 0.5)
        default:
            beats = [Beat(at: 0, intensity: 0.42, sharpness: 0.6)]
        }
        if !run(beats) {
            impact(.soft, 0.6)
        }
    }

    /// 一串铃铛：跟着铃声一下一下地摇（间隔跟 SoundSynth.bells 一样），一重一轻，很轻很脆。
    private static func jingle(shakes: Int, intensity: Float) -> [Beat] {
        (0..<shakes).map { index in
            Beat(at: Double(index) * SoundSynth.bellGap, intensity: index % 2 == 0 ? intensity : intensity * 0.6,
                 sharpness: 1)
        }
    }

    /// 路上的见闻来了，手上跟着一阵：对面来车是「砰」的一下加两三秒越来越轻的轰隆，
    /// 进隧道是闷闷的一下加一小阵低低的嗡，过桥是钢梁一格一格的咣当。圣诞的雪橇是远远的几下铃铛，很轻。
    /// 别的见闻来的时候不震。
    static func arrival(_ sighting: Sighting) {
        guard isOn else { return }
        let beats: [Beat]
        switch sighting {
        case .passingTrain:
            // 车头那一下气浪，然后车身一节一节地过去：轰隆声每隔一小段换一档，越来越轻
            var rumble = [Beat(at: 0, intensity: 1, sharpness: 0.35),
                          Beat(at: 0.02, intensity: 0.9, sharpness: 0.1, duration: 0.4)]
            for index in 0..<8 {
                let level: Float = 0.75 - 0.07 * Float(index)
                rumble.append(Beat(at: 0.42 + Double(index) * 0.3, intensity: level, sharpness: 0.12, duration: 0.3))
                // 每一节车厢的接缝：轻轻的一下
                rumble.append(Beat(at: 0.5 + Double(index) * 0.3, intensity: level * 0.7, sharpness: 0.6))
            }
            beats = rumble
        case .tunnel:
            beats = [Beat(at: 0, intensity: 0.85, sharpness: 0.1),
                     Beat(at: 0.03, intensity: 0.5, sharpness: 0, duration: 0.9),
                     Beat(at: 0.93, intensity: 0.25, sharpness: 0, duration: 0.6)]
        case .bridge:
            // 咣当、咣当：两下一组，四组
            var clacks: [Beat] = []
            for index in 0..<4 {
                let at: Double = Double(index) * 0.46
                clacks.append(Beat(at: at, intensity: 0.6, sharpness: 0.45))
                clacks.append(Beat(at: at + 0.11, intensity: 0.4, sharpness: 0.3))
            }
            beats = clacks
        case .sleigh:
            beats = jingle(shakes: 4, intensity: 0.28)
        default:
            return
        }
        if !run(beats) {
            impact(sighting == .sleigh ? .light : .medium, sighting == .sleigh ? 0.5 : 0.8)
        }
    }

    /// 选款面板里换了一样东西。
    static func select() {
        guard isOn else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    // MARK: - 每一种怎么震

    private static func beats(for event: CloseScene.Event, lighter: LighterSpec.Body) -> [Beat] {
        switch (event, lighter) {
        case (.wheel, .torch), (.wheel, .arc):
            // 按电子打火的按钮：一下很硬很脆的「咔」
            return [Beat(at: 0, intensity: 1, sharpness: 1), Beat(at: 0.025, intensity: 0.3, sharpness: 0.8)]
        case (.wheel, .matchbox):
            // 划火柴：一阵粗糙的刮擦，中间夹几下顿挫
            return [
                Beat(at: 0, intensity: 0.5, sharpness: 0.8, duration: 0.12),
                Beat(at: 0.02, intensity: 0.6, sharpness: 1), Beat(at: 0.06, intensity: 0.5, sharpness: 1),
                Beat(at: 0.1, intensity: 0.4, sharpness: 1),
            ]
        case (.ignite, .torch):
            // 喷火：「轰」的一下冲出去，后面一阵细细的抖
            return [
                Beat(at: 0, intensity: 0.9, sharpness: 0.5),
                Beat(at: 0, intensity: 0.7, sharpness: 0.6, duration: 0.25),
            ]
        case (.ignite, .arc):
            // 电弧：一串很密很脆的「滋滋」
            return (0..<8).map { Beat(at: Double($0) * 0.028, intensity: 0.75, sharpness: 1) }
        case (.ignite, .matchbox):
            // 火柴着了：「嘭」的一下，比打火机重
            return [
                Beat(at: 0, intensity: 1, sharpness: 0.35),
                Beat(at: 0.01, intensity: 0.7, sharpness: 0.15, duration: 0.16),
                Beat(at: 0.17, intensity: 0.3, sharpness: 0.1, duration: 0.15),
            ]
        default:
            return beats(for: event)
        }
    }

    private static func beats(for event: CloseScene.Event) -> [Beat] {
        switch event {
        case .lidOpen:
            // 开盖：盖子弹开，撞到头又「叮」一下
            return [Beat(at: 0, intensity: 1, sharpness: 0.9), Beat(at: 0.06, intensity: 0.55, sharpness: 1)]
        case .lidClose:
            // 合盖：盖子合到底才「咔」（声音也是晚 0.07 秒响），闷一点
            return [Beat(at: 0.06, intensity: 1, sharpness: 0.45), Beat(at: 0.095, intensity: 0.5, sharpness: 0.2)]
        case .wheel:
            // 搓火轮：连着四下很脆的，像齿轮一格一格过去
            return [
                Beat(at: 0, intensity: 0.8, sharpness: 1), Beat(at: 0.018, intensity: 0.6, sharpness: 1),
                Beat(at: 0.036, intensity: 0.7, sharpness: 0.9), Beat(at: 0.054, intensity: 0.5, sharpness: 1),
            ]
        case .ignite:
            // 打着火：「呼」的一下，闷闷地散开
            return [
                Beat(at: 0, intensity: 0.7, sharpness: 0.3),
                Beat(at: 0, intensity: 0.6, sharpness: 0.1, duration: 0.12),
                Beat(at: 0.12, intensity: 0.35, sharpness: 0.1, duration: 0.12),
            ]
        case .cigLit:
            // 烟点着：重重的两下，带一点余震
            return [
                Beat(at: 0, intensity: 1, sharpness: 0.4), Beat(at: 0.045, intensity: 0.8, sharpness: 0.4),
                Beat(at: 0.06, intensity: 0.4, sharpness: 0.1, duration: 0.18),
            ]
        case .inhale:
            // 开始吸：轻轻一下，后面那一阵由 breathe 接着
            return [Beat(at: 0, intensity: 0.45, sharpness: 0.3)]
        case .full:
            // 吸满：提醒的两下
            return [Beat(at: 0, intensity: 0.9, sharpness: 0.6), Beat(at: 0.07, intensity: 0.5, sharpness: 0.6)]
        case .exhale:
            // 吐气：很闷的一阵，慢慢散掉
            return [
                Beat(at: 0, intensity: 0.4, sharpness: 0.05, duration: 0.18),
                Beat(at: 0.18, intensity: 0.2, sharpness: 0.05, duration: 0.2),
            ]
        case .ash:
            // 弹烟灰：手指磕一下
            return [Beat(at: 0, intensity: 0.8, sharpness: 0.8), Beat(at: 0.05, intensity: 0.35, sharpness: 0.3)]
        case .ashFall:
            // 烟灰自己掉
            return [Beat(at: 0, intensity: 0.45, sharpness: 0.3)]
        case .ring:
            // 吐烟圈：「噗」的一下
            return [Beat(at: 0, intensity: 0.6, sharpness: 0.5), Beat(at: 0.09, intensity: 0.35, sharpness: 0.2)]
        case .stub:
            // 掐灭，或者烧到头了：重重按下去，碾几下
            return [
                Beat(at: 0, intensity: 1, sharpness: 0.3),
                Beat(at: 0.02, intensity: 0.7, sharpness: 0.2, duration: 0.12),
                Beat(at: 0.14, intensity: 0.45, sharpness: 0.2, duration: 0.12),
                Beat(at: 0.1, intensity: 0.45, sharpness: 0.9), Beat(at: 0.17, intensity: 0.35, sharpness: 0.9),
                Beat(at: 0.25, intensity: 0.3, sharpness: 0.9),
            ]
        case .capsule:
            // 捏破爆珠：最脆的一下
            return [Beat(at: 0, intensity: 1, sharpness: 1), Beat(at: 0.03, intensity: 0.45, sharpness: 0.6)]
        case .blow:
            // 开始往外吹：很轻的一下，告诉你「听到了」。不能是一阵：麦克风会把震动当成吹气
            return [Beat(at: 0, intensity: 0.35, sharpness: 0.15)]
        case .flameOut:
            // 火灭了：很轻的一下
            return [Beat(at: 0, intensity: 0.3, sharpness: 0.2)]
        case .oddity:
            // 有点不对劲：很闷、很轻的两下，像隔着什么敲了敲。不能是一阵：含着烟在听吹气的时候，麦克风会把震动当成吹气
            return [Beat(at: 0, intensity: 0.32, sharpness: 0.05), Beat(at: 0.16, intensity: 0.2, sharpness: 0.05)]
        case .hiss:
            // 一滴雨打在烟头上：很轻、很脆的一下
            return [Beat(at: 0, intensity: 0.3, sharpness: 0.9)]
        case .bump:
            // 飞机颠了一下：沉沉的一下，座位往下一落，再回来轻轻一下
            return [
                Beat(at: 0, intensity: 0.85, sharpness: 0.12),
                Beat(at: 0.02, intensity: 0.5, sharpness: 0, duration: 0.22),
                Beat(at: 0.3, intensity: 0.4, sharpness: 0.12),
            ]
        case .ashBlown:
            // 烟灰被吹散了：细细碎碎的几下。不能是一阵：正对着麦克风吹，它会把震动也当成吹气
            return [
                Beat(at: 0, intensity: 0.45, sharpness: 0.75), Beat(at: 0.04, intensity: 0.3, sharpness: 0.9),
                Beat(at: 0.09, intensity: 0.2, sharpness: 0.9),
            ]
        case .window:
            // 城里为这一根亮了一扇窗：轻轻的两下
            return [Beat(at: 0, intensity: 0.45, sharpness: 0.5), Beat(at: 0.14, intensity: 0.25, sharpness: 0.3)]
        case .crack:
            // 跟前的一声雷：窗框跟着闷闷地一颤，很轻。不能是一阵，道理同上
            return [Beat(at: 0, intensity: 0.5, sharpness: 0.05), Beat(at: 0.13, intensity: 0.3, sharpness: 0.05)]
        case .thunder:
            return []
        }
    }

    // MARK: - 引擎

    /// 照这几下震。震不了（机器不支持、引擎开不起来）回 false。
    private static func run(_ beats: [Beat]) -> Bool {
        guard let running = started() else { return false }
        var events: [CHHapticEvent] = []
        for beat in beats {
            let parameters = [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: beat.intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: beat.sharpness),
            ]
            if beat.duration > 0 {
                events.append(CHHapticEvent(eventType: .hapticContinuous, parameters: parameters,
                                            relativeTime: beat.at, duration: beat.duration))
            } else {
                events.append(CHHapticEvent(eventType: .hapticTransient, parameters: parameters,
                                            relativeTime: beat.at))
            }
        }
        do {
            let pattern = try CHHapticPattern(events: events, parameters: [])
            let player = try running.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
            return true
        } catch {
            needsStart = true
            return false
        }
    }

    /// 开着的引擎。第一次用的时候建；被系统停过就重新开。云端截图时不用（模拟器里没有）。
    private static func started() -> CHHapticEngine? {
        guard isSupported, PreviewScreen.requested == nil else { return nil }
        if engine == nil {
            guard let made = try? CHHapticEngine() else {
                isSupported = false
                return nil
            }
            made.playsHapticsOnly = true
            // 这两个回调是系统在别的线程上叫的：回到主线程再记「要重新开」
            made.stoppedHandler = { @Sendable _ in
                Task { @MainActor in
                    Haptics.lost()
                }
            }
            made.resetHandler = { @Sendable in
                Task { @MainActor in
                    Haptics.lost()
                }
            }
            engine = made
            needsStart = true
        }
        guard let built = engine else { return nil }
        if needsStart {
            do {
                try built.start()
                needsStart = false
            } catch {
                return nil
            }
        }
        return built
    }

    /// 引擎被系统停掉了：正在震的那一阵也没了。
    private static func lost() {
        needsStart = true
        breath = nil
        breathLevel = -1
    }

    // MARK: - 不支持 Core Haptics 的时候

    private static func fallback(_ event: CloseScene.Event) {
        switch event {
        case .lidOpen: impact(.rigid)
        case .lidClose: impact(.heavy)
        case .wheel: impact(.light, 0.7)
        case .ignite: impact(.medium)
        case .cigLit: impact(.heavy)
        case .inhale: impact(.soft, 0.6)
        case .full: impact(.medium)
        case .exhale: impact(.soft, 0.8)
        case .ash: impact(.light)
        case .ashFall: impact(.soft)
        case .ring: impact(.light)
        case .stub: impact(.rigid)
        case .capsule: impact(.rigid)
        case .blow: impact(.soft, 0.5)
        case .flameOut: impact(.soft, 0.4)
        case .oddity: impact(.soft, 0.4)
        case .hiss: impact(.light, 0.4)
        case .bump: impact(.heavy, 0.8)
        case .ashBlown: impact(.light, 0.7)
        case .window: impact(.light, 0.7)
        case .crack: impact(.soft, 0.6)
        case .thunder: break
        }
    }

    private static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle, _ intensity: CGFloat = 1) {
        UIImpactFeedbackGenerator(style: style).impactOccurred(intensity: intensity)
    }
}

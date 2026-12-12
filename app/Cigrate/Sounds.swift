import AVFoundation

/// 声音。什么时候响由 RitualScene 定（它的 Event，跟震动是同一批点位），每种声音长什么样在 core 的 SoundSynth 里
/// （照原型合成的，正式版换成录音时只用换那边）；这里只管放：一个 AVAudioEngine，几个播放器轮着放短的声音，
/// 另一个循环放吸气的气流声。
/// 设置里可以关。跟着手机的静音开关走，也不打断正在放的音乐（.ambient）。云端截图时不出声。
@MainActor
enum Sounds {
    /// 现成的短声音。吐气的那一声长短不定，每次现做；噼啪声有好几种，另外放。
    private enum Clip: Hashable {
        case lidOpen, lidClose, strike, ignite, ash, stub, ring, capsule

        /// 放的时候响度乘几倍。SoundSynth 里的响度是原型的（在电脑上调的，喇叭大得多），
        /// 照那个响度在手机上几乎听不见，尤其是吐气、烟圈这几种很轻的。倍数是照「最响的地方到满刻度的五到九成」定的。
        var boost: Float {
            switch self {
            case .lidOpen: 2
            case .lidClose: 2.6
            case .strike: 3.5
            case .ignite: 6
            case .ash: 5
            case .stub: 5
            case .ring: 12
            case .capsule: 1.4
            }
        }
    }

    /// 噼啪声、吐气声、吸气声的倍数（道理同 Clip.boost）。
    private static let crackleBoost: Float = 5
    private static let exhaleBoost: Float = 9
    private static let breathBoost = 7.0

    private static var engine: AVAudioEngine?
    private static var format: AVAudioFormat?
    /// 放短声音的几个播放器，轮着用：几个声音可以叠在一起响。
    private static var voices: [AVAudioPlayerNode] = []
    private static var nextVoice = 0
    private static var clips: [Clip: AVAudioPCMBuffer] = [:]
    private static var crackles: [AVAudioPCMBuffer] = []
    /// 循环放吸气声的那一个。
    private static var breath: AVAudioPlayerNode?
    private static var breathLoop: AVAudioPCMBuffer?
    private static var isBreathing = false
    /// 吸气声现在渐入到几成了，0...1。
    private static var breathLevel = 0.0
    /// 搭不起来（没有能出声的设备）：以后不再试。
    private static var isBroken = false

    /// 设置里开着声音没有。没设过算开着。
    private static var isOn: Bool {
        guard PreviewScreen.requested == nil else { return false }
        return UserDefaults.standard.object(forKey: AppSettings.sound) as? Bool ?? true
    }

    /// 先把引擎和声音备好，免得第一声响的时候卡一下。
    static func warmUp() {
        _ = ready()
    }

    /// 画面上出了一件事：放对应的声音。exhale 是这一口要吐多久（只有吐气用得上）。
    static func play(_ event: RitualScene.Event, exhale: Double) {
        switch event {
        case .lidOpen: start(.lidOpen)
        case .lidClose: start(.lidClose)
        case .wheel: start(.strike)
        case .ignite: start(.ignite)
        case .exhale:
            guard ready(), let made = buffer(SoundSynth.exhale(duration: exhale), boost: exhaleBoost) else { return }
            send(made)
        case .ash, .ashFall: start(.ash)
        case .ring: start(.ring)
        case .stub: start(.stub)
        case .capsule: start(.capsule)
        // 烟点着、开始吸、吸满：原型里这几下只有震动。吸气的气流声是 breathe 管的
        case .cigLit, .inhale, .full: break
        }
    }

    /// 烟丝烧着的一声噼啪（正在点、正在吸的时候零星地响）。
    static func crackle() {
        guard ready(), let made = crackles.randomElement() else { return }
        send(made)
    }

    /// 每一帧调一次：正在吸气，气流声就渐渐响起来；不吸了很快停下。seconds 是这一帧有多长。
    static func breathe(_ inhaling: Bool, seconds: Double) {
        if inhaling, !isBreathing {
            guard ready(), let player = breath, let loop = breathLoop else { return }
            player.volume = 0
            player.scheduleBuffer(loop, at: nil, options: [.interrupts, .loops], completionHandler: nil)
            player.play()
            isBreathing = true
            breathLevel = 0
        }
        guard isBreathing, let player = breath else { return }
        let change: Double = inhaling ? seconds / SoundSynth.inhaleAttack : -seconds / SoundSynth.inhaleRelease
        breathLevel = min(1, max(0, breathLevel + change))
        player.volume = Float(min(1, breathLevel * SoundSynth.inhaleGain * breathBoost))
        if !inhaling, breathLevel <= 0 {
            player.stop()
            isBreathing = false
        }
    }

    /// 离开「抽一根」、App 退到后台：一直响着的吸气声马上停。
    static func silence() {
        guard isBreathing else { return }
        breath?.stop()
        isBreathing = false
        breathLevel = 0
    }

    // MARK: - 引擎

    /// 现在能不能放。第一次用的时候把引擎搭起来；被电话之类打断过就重新开。
    private static func ready() -> Bool {
        guard !isBroken else { return false }
        guard isOn else {
            // 设置里关了声音：引擎也停下，省电
            if let running = engine, running.isRunning {
                silence()
                running.stop()
            }
            return false
        }
        if engine == nil {
            build()
        }
        guard let built = engine else { return false }
        if !built.isRunning {
            do {
                try built.start()
            } catch {
                return false
            }
        }
        return true
    }

    private static func build() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)

        let made = AVAudioEngine()
        // 没有能出声的设备的话，往下接线会直接崩：先看一眼
        let output = made.outputNode.outputFormat(forBus: 0)
        guard output.sampleRate > 0, output.channelCount > 0,
              let mono = AVAudioFormat(standardFormatWithSampleRate: SoundSynth.sampleRate, channels: 1) else {
            isBroken = true
            return
        }
        let mixer = made.mainMixerNode
        var players: [AVAudioPlayerNode] = []
        for _ in 0..<6 {
            let voice = AVAudioPlayerNode()
            made.attach(voice)
            made.connect(voice, to: mixer, format: mono)
            players.append(voice)
        }
        let loop = AVAudioPlayerNode()
        made.attach(loop)
        made.connect(loop, to: mixer, format: mono)
        loop.volume = 0

        format = mono
        voices = players
        breath = loop
        engine = made

        let sources: [(clip: Clip, samples: [Float])] = [
            (.lidOpen, SoundSynth.lidOpen()), (.lidClose, SoundSynth.lidClose()), (.strike, SoundSynth.strike()),
            (.ignite, SoundSynth.ignite()), (.ash, SoundSynth.ash()), (.stub, SoundSynth.stub()),
            (.ring, SoundSynth.ring()), (.capsule, SoundSynth.capsule()),
        ]
        for source in sources {
            clips[source.clip] = buffer(source.samples, boost: source.clip.boost)
        }
        var sparks: [AVAudioPCMBuffer] = []
        for variant in 0..<SoundSynth.crackleVariants {
            if let spark = buffer(SoundSynth.crackle(variant: variant), boost: crackleBoost) {
                sparks.append(spark)
            }
        }
        crackles = sparks
        // 吸气声的响度放的时候再乘（播放器的音量），这里照原样装
        breathLoop = buffer(SoundSynth.inhaleLoop(), boost: 1)
    }

    /// 把一段采样装进播放器认的缓冲里，响度乘上 boost（超出去的削平）。
    private static func buffer(_ samples: [Float], boost: Float) -> AVAudioPCMBuffer? {
        guard let mono = format, !samples.isEmpty,
              let made = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: AVAudioFrameCount(samples.count)),
              let channels = made.floatChannelData else { return nil }
        made.frameLength = AVAudioFrameCount(samples.count)
        let channel = channels[0]
        for index in samples.indices {
            channel[index] = min(1, max(-1, samples[index] * boost))
        }
        return made
    }

    private static func start(_ clip: Clip) {
        guard ready(), let made = clips[clip] else { return }
        send(made)
    }

    /// 挑下一个播放器放这一段；它上一段还没放完的话直接换掉（轮到它的时候，那一段已经是最早的了）。
    private static func send(_ made: AVAudioPCMBuffer) {
        guard let built = engine, built.isRunning, !voices.isEmpty else { return }
        let voice = voices[nextVoice % voices.count]
        nextVoice += 1
        voice.scheduleBuffer(made, at: nil, options: .interrupts, completionHandler: nil)
        if !voice.isPlaying {
            voice.play()
        }
    }
}

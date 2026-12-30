import AVFoundation

/// 声音。什么时候响由 CloseScene 定（它的 Event，跟震动是同一批点位），每种声音长什么样在 core 的 SoundSynth 里
/// （照原型合成的，正式版换成录音时只用换那边）；这里只管放：一个 AVAudioEngine，几个播放器轮着放短的声音，
/// 另一个循环放吸气的气流声，再一个循环放场景的环境声（雨、海浪、夜里的城市），
/// 还有一个循环放防风打火机喷火的嘶嘶声、电弧的嗡嗡声，最后一个循环放天台上一阵一阵的大风（gust）。
/// 打火机不一样，打火、点着、灭火的声音也不一样。
/// 设置里可以关。跟着手机的静音开关走，也不打断正在放的音乐（.ambient）。云端截图时不出声。
/// 开着「对着手机吹气」的时候要用麦克风，会话得换成能录音的那一种（setRecording），那一种不跟静音开关走。
@MainActor
enum Sounds {
    /// 现成的短声音。吐气的那一声长短不定，每次现做；噼啪声有好几种，另外放。
    private enum Clip: Hashable {
        case lidOpen, lidClose, strike, ignite, ash, stub, ring, capsule
        // 别的几类打火机
        case plasticStrike, gasIgnite, click, torchIgnite, zap, matchScrape, matchFlare, snuff
        // 圣诞那几天的雪橇：点中了的一串铃铛、远远飞来的那一串
        case bells, farBells
        // 雪片落在烟头上、飞机颠了一下
        case hiss, bump
        // 打雷：远处的一阵、跟前的一声
        case thunder, crack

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
            case .plasticStrike: 3.5
            case .gasIgnite: 4
            case .click: 2.5
            case .torchIgnite: 3
            case .zap: 3
            case .matchScrape: 3
            case .matchFlare: 3
            case .snuff: 4
            // 铃铛很尖，手机的小喇叭正好最响在这一段：放得比别的轻
            case .bells: 1.1
            case .farBells: 0.4
            case .hiss: 1.6
            case .bump: 2
            // 雷声做出来就是满的：垫在环境声上面，不要吓人一跳
            case .thunder: 0.4
            case .crack: 0.75
            }
        }
    }

    /// 噼啪声、吐气声、吸气声的倍数（道理同 Clip.boost）。
    private static let crackleBoost: Float = 5
    private static let exhaleBoost: Float = 9
    private static let breathBoost = 7.0
    /// 环境声放多响（SoundSynth.ambience 出来的最响处是 0.6）。垫在底下的，要比动作的声音轻。
    private static let ambienceVolume = 0.45
    /// 环境声渐入、渐出各用多久（秒）。
    private static let ambienceFade = 1.6
    /// 喷火、电弧一直响着的那一声放多响（SoundSynth 出来的响度跟环境声一样）。
    private static let humVolume = 0.55
    /// 天台上来一阵大风的时候那一声放多响（SoundSynth 出来的响度跟环境声一样，垫在它上面一点）。
    private static let gustVolume = 0.55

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
    /// 循环放环境声的那一个；现在放的是哪个场景的（没在放是 nil）、渐入到几成了。
    private static var ambient: AVAudioPlayerNode?
    private static var ambientPlaying: Backdrop?
    private static var ambientLevel = 0.0
    /// 循环放喷火、电弧声的那一个；现在放的是哪一种（没在放是 nil）。
    private static var humPlayer: AVAudioPlayerNode?
    private static var humPlaying: LighterSpec.Flame?
    private static var humLoops: [LighterSpec.Flame: AVAudioPCMBuffer] = [:]
    /// 循环放大风的那一个。
    private static var gustPlayer: AVAudioPlayerNode?
    private static var gustLoop: AVAudioPCMBuffer?
    private static var isGusting = false
    /// 风声现在放到几成了：慢半拍地跟着风走。
    private static var gustLevel = 0.0
    /// 做好的环境声；正在后台做的是哪一个。
    private static var ambientLoops: [Backdrop: AVAudioPCMBuffer] = [:]
    private static var ambientMaking: Backdrop?
    /// 麦克风开着（在听吹气）：会话要用能录音的那一种。
    private static var records = false
    /// 上一次叫引擎开起来是什么时候。
    private static var startedAt = 0.0
    /// 搭不起来（没有能出声的设备）：以后不再试。
    private static var isBroken = false

    /// 在路上（高铁、飞机）：旁边坐着人，手机的喇叭不出声，戴着耳机才有声音。CloseModel 定。
    static var isQuiet = false
    /// 上一次看是不是戴着耳机是什么时候、看到的是什么（一秒看一次就够了，不用每一声都问系统）。
    private static var privacyCheckedAt = 0.0
    private static var wasPrivate = false

    /// 声音是不是只有自己听得见：接着耳机（有线的、蓝牙的）。
    private static var isPrivate: Bool {
        let now = CFAbsoluteTimeGetCurrent()
        if abs(now - privacyCheckedAt) > 1 {
            privacyCheckedAt = now
            let ports: [AVAudioSession.Port] = [.headphones, .bluetoothA2DP, .bluetoothLE, .bluetoothHFP]
            let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
            wasPrivate = !outputs.isEmpty && outputs.allSatisfy { ports.contains($0.portType) }
        }
        return wasPrivate
    }

    /// 能不能出声：设置里开着声音（没设过算开着），而且不是在路上外放。
    private static var isOn: Bool {
        guard PreviewScreen.requested == nil else { return false }
        guard !isQuiet || isPrivate else { return false }
        return UserDefaults.standard.object(forKey: AppSettings.sound) as? Bool ?? true
    }

    /// 先把引擎和声音备好，免得第一声响的时候卡一下。
    static func warmUp() {
        _ = ready()
    }

    /// 画面上出了一件事：放对应的声音。exhale 是这一口要吐多久、force 是使了多大劲（只有吐气用得上）；
    /// lighter 是哪一类打火机（打火、点着、灭火的声音跟着它）。
    static func play(_ event: CloseScene.Event, exhale: Double, force: Double = 0,
                     lighter: LighterSpec.Body = .flip) {
        switch event {
        case .lidOpen: start(.lidOpen)
        case .lidClose: start(.lidClose)
        case .wheel:
            switch lighter {
            case .flip: start(.strike)
            case .plastic: start(.plasticStrike)
            case .torch, .arc: start(.click)
            case .matchbox: start(.matchScrape)
            }
        case .ignite:
            switch lighter {
            case .flip: start(.ignite)
            case .plastic: start(.gasIgnite)
            case .torch: start(.torchIgnite)
            case .arc: start(.zap)
            case .matchbox: start(.matchFlare)
            }
        case .flameOut: start(.snuff)
        case .exhale:
            // 使劲吐的那一口短、也响
            let boost: Float = exhaleBoost * Float(1 + 0.8 * force)
            guard ready(), let made = buffer(SoundSynth.exhale(duration: exhale), boost: boost) else { return }
            send(made)
        case .ash, .ashFall, .ashBlown: start(.ash)
        case .ring: start(.ring)
        case .stub: start(.stub)
        case .capsule: start(.capsule)
        case .hiss: start(.hiss)
        case .bump: start(.bump)
        case .thunder: start(.thunder)
        case .crack: start(.crack)
        // 烟点着、开始吸、吸满、亮了一扇窗：这几下只有震动。吸气的气流声是 breathe 管的。
        // 对着手机吹气：吹气的声音是真的，不用再放。「不对劲」不出声（打火机自己开合的那两声是盖子的）
        case .cigLit, .inhale, .full, .blow, .oddity, .window: break
        }
    }

    /// 窗外的小事里有声音的（现在只有圣诞的雪橇）：飞来的时候远远一串铃铛，点中了近一点、响一点。
    static func sighting(_ sighting: Sighting, isTapped: Bool) {
        guard sighting == .sleigh else { return }
        start(isTapped ? .bells : .farBells)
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

    /// 每一帧调一次：防风打火机喷着火、电弧开着的时候，一直有嘶嘶、嗡嗡的声音，响度跟着火的大小（level，0...1）。
    /// flame 是哪一种火；普通的火苗（soft）没有这个声音。
    static func hum(_ flame: LighterSpec.Flame, level: Double) {
        let wanted: LighterSpec.Flame? = flame != .soft && level > 0.02 ? flame : nil
        guard wanted != nil || humPlaying != nil else { return }
        guard ready(), let player = humPlayer else {
            humPlaying = nil
            return
        }
        if humPlaying != wanted {
            player.stop()
            humPlaying = nil
            if let wanted, let loop = humLoops[wanted] {
                player.scheduleBuffer(loop, at: nil, options: [.interrupts, .loops], completionHandler: nil)
                player.play()
                humPlaying = wanted
            }
        }
        player.volume = Float(min(1, max(0, level)) * humVolume)
    }

    /// 每一帧调一次：这个地方正来着一阵大风（level 是多猛，0...1，见 Draft.gust），风声跟着它起来、落下去。
    /// 含着那一口、在听吹气的时候传 0：别让麦克风把喇叭里的风当成人在吹。
    static func gust(level: Double) {
        // 不是一下子就掐断：手一松、刚好在刮大风的话会「啪」一声
        gustLevel += (min(1, max(0, level)) - gustLevel) * 0.2
        let isBlowing = gustLevel > 0.02
        guard isBlowing || isGusting else { return }
        guard ready(), let player = gustPlayer, let loop = gustLoop else {
            isGusting = false
            return
        }
        if isBlowing, !isGusting {
            player.volume = 0
            player.scheduleBuffer(loop, at: nil, options: [.interrupts, .loops], completionHandler: nil)
            player.play()
            isGusting = true
        } else if !isBlowing {
            player.stop()
            isGusting = false
        }
        player.volume = Float(gustLevel * gustVolume)
    }

    /// 离开「抽一根」、App 退到后台：一直响着的吸气声、喷火声、风声马上停。
    static func silence() {
        if humPlaying != nil {
            humPlayer?.stop()
            humPlaying = nil
        }
        if isGusting {
            gustPlayer?.stop()
            isGusting = false
        }
        gustLevel = 0
        guard isBreathing else { return }
        breath?.stop()
        isBreathing = false
        breathLevel = 0
    }

    /// 场景的环境声。隔一小会儿调一次（seconds 是离上一次多久）：place 是现在在哪抽，慢慢响起来；
    /// 换了地方、离开这一页（传 nil）先慢慢轻下去再换。暗处没有环境声。
    static func ambience(_ place: Backdrop?, seconds: Double) {
        let wanted: Backdrop? = place == .dark ? nil : place
        guard wanted != nil || ambientPlaying != nil else { return }
        guard ready(), let player = ambient else {
            // 设置里关了声音：引擎停了，环境声也就没了
            ambientPlaying = nil
            ambientLevel = 0
            return
        }
        let step: Double = seconds / ambienceFade
        if let playing = ambientPlaying, playing != wanted {
            ambientLevel = max(0, ambientLevel - step)
            if ambientLevel <= 0 {
                player.stop()
                ambientPlaying = nil
            }
        } else if let wanted, ambientPlaying == nil {
            if let loop = ambientLoops[wanted] {
                player.volume = 0
                player.scheduleBuffer(loop, at: nil, options: [.interrupts, .loops], completionHandler: nil)
                player.play()
                ambientPlaying = wanted
                ambientLevel = 0
            } else if ambientMaking != wanted {
                make(wanted)
            }
        } else if ambientPlaying != nil {
            ambientLevel = min(1, ambientLevel + step)
        }
        player.volume = Float(ambientLevel * ambienceVolume)
    }

    /// 环境声有十来秒长，做一遍要算一会儿：放到后台去做，做好了下次调 ambience 的时候就能放。
    private static func make(_ place: Backdrop) {
        ambientMaking = place
        Task.detached(priority: .utility) {
            let samples = SoundSynth.ambience(place)
            await MainActor.run {
                Sounds.install(samples, for: place)
            }
        }
    }

    private static func install(_ samples: [Float], for place: Backdrop) {
        if ambientMaking == place {
            ambientMaking = nil
        }
        // 这一会儿引擎可能重搭过（换了会话）：照现在的格式装
        if let made = buffer(samples, boost: 1) {
            ambientLoops[place] = made
        }
    }

    /// 换一种声音会话：听吹气要用能录音的（Breath 开麦克风以前先调这个），不听就用平常的。
    /// 换了以后引擎要重搭，下次出声的时候自己会搭起来。
    static func setRecording(_ on: Bool) {
        guard on != records else { return }
        records = on
        if let running = engine {
            running.stop()
        }
        engine = nil
        format = nil
        voices = []
        clips = [:]
        crackles = []
        breath = nil
        breathLoop = nil
        isBreathing = false
        breathLevel = 0
        ambient = nil
        ambientPlaying = nil
        ambientLevel = 0
        ambientLoops = [:]
        humPlayer = nil
        humPlaying = nil
        humLoops = [:]
        gustPlayer = nil
        gustLoop = nil
        isGusting = false
        isBroken = false
        // 新搭的引擎马上开，不用等那一秒
        startedAt = 0
        useSession()
    }

    /// 照现在要不要录音，把声音会话定下来。
    private static func useSession() {
        let session = AVAudioSession.sharedInstance()
        if records {
            // 能录音的会话：声音默认从听筒出，要它从喇叭出；蓝牙耳机照常用；别人正在放的音乐不打断。
            // 录音的时候系统默认把震动关掉，要说明照常震。
            try? session.setCategory(.playAndRecord, mode: .default,
                                     options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
            try? session.setAllowHapticsAndSystemSoundsDuringRecording(true)
        } else {
            try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        }
        try? session.setActive(true)
    }

    // MARK: - 引擎

    /// 现在能不能放。第一次用的时候把引擎搭起来；被电话之类打断过就重新开。
    private static func ready() -> Bool {
        guard !isBroken else { return false }
        guard isOn else {
            // 设置里关了声音：引擎也停下，省电
            if let running = engine, running.isRunning {
                silence()
                ambientPlaying = nil
                ambientLevel = 0
                running.stop()
            }
            return false
        }
        if engine == nil {
            build()
        }
        guard let built = engine else { return false }
        if !built.isRunning {
            // 声音正被别的占着（比如在打电话）：隔一秒再试，别一帧试一次
            let now = CFAbsoluteTimeGetCurrent()
            guard abs(now - startedAt) > 1 else { return false }
            startedAt = now
            do {
                try built.start()
            } catch {
                return false
            }
            // 引擎停过一回（拔了耳机、来过电话、在后台待过）：一直响着的那几样从头放，不然可能就此没声了
            ambientPlaying = nil
            ambientLevel = 0
            humPlaying = nil
            isGusting = false
            isBreathing = false
            breathLevel = 0
        }
        return true
    }

    private static func build() {
        useSession()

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
        let bed = AVAudioPlayerNode()
        made.attach(bed)
        made.connect(bed, to: mixer, format: mono)
        bed.volume = 0
        let buzz = AVAudioPlayerNode()
        made.attach(buzz)
        made.connect(buzz, to: mixer, format: mono)
        buzz.volume = 0
        let gale = AVAudioPlayerNode()
        made.attach(gale)
        made.connect(gale, to: mixer, format: mono)
        gale.volume = 0

        format = mono
        voices = players
        breath = loop
        ambient = bed
        humPlayer = buzz
        gustPlayer = gale
        engine = made

        let sources: [(clip: Clip, samples: [Float])] = [
            (.lidOpen, SoundSynth.lidOpen()), (.lidClose, SoundSynth.lidClose()), (.strike, SoundSynth.strike()),
            (.ignite, SoundSynth.ignite()), (.ash, SoundSynth.ash()), (.stub, SoundSynth.stub()),
            (.ring, SoundSynth.ring()), (.capsule, SoundSynth.capsule()),
            (.plasticStrike, SoundSynth.plasticStrike()), (.gasIgnite, SoundSynth.gasIgnite()),
            (.click, SoundSynth.click()), (.torchIgnite, SoundSynth.torchIgnite()), (.zap, SoundSynth.zap()),
            (.matchScrape, SoundSynth.matchScrape()), (.matchFlare, SoundSynth.matchFlare()),
            (.snuff, SoundSynth.snuff()),
            (.bells, SoundSynth.bells(shakes: 7)), (.farBells, SoundSynth.bells(shakes: 12)),
            (.hiss, SoundSynth.hiss()), (.bump, SoundSynth.bump()),
            (.thunder, SoundSynth.thunder(isNear: false)), (.crack, SoundSynth.thunder(isNear: true)),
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
        humLoops[.jet] = buffer(SoundSynth.jetLoop(), boost: 1)
        humLoops[.arc] = buffer(SoundSynth.arcLoop(), boost: 1)
        gustLoop = buffer(SoundSynth.gustLoop(), boost: 1)
    }

    /// 把一段采样装进播放器认的缓冲里，响度乘上 boost（超出去的那一截慢慢压下来，不直接削平：SoundSynth.limit）。
    private static func buffer(_ samples: [Float], boost: Float) -> AVAudioPCMBuffer? {
        guard let mono = format, !samples.isEmpty,
              let made = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: AVAudioFrameCount(samples.count)),
              let channels = made.floatChannelData else { return nil }
        made.frameLength = AVAudioFrameCount(samples.count)
        let channel = channels[0]
        for index in samples.indices {
            channel[index] = SoundSynth.limit(samples[index] * boost)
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

import Foundation

/// 合成的声音：照抄原型（prototype/proto.js「声音」一节）的 SFX，数字都是原型里的，改的时候两边一起改。
/// 每一种声音是一段单声道的采样（-1...1），由正弦波和滤过的白噪声叠出来（原型里的 tone 和 noise）。
/// 正式版要换成录音；换之前先用这个。怎么放（音量、循环）归 App 里的 Sounds。
/// 捏破爆珠的那一声原型里还没有，是这边先做的；场景的环境声（ambience）、别的几类打火机的声音也是。
enum SoundSynth {
    /// 一秒多少个采样。
    static let sampleRate = 44_100.0
    /// 噼啪声做几种不一样的，放的时候随便挑。
    static let crackleVariants = 6

    /// 放的时候响度要乘一个倍数（Sounds 里的 boost），乘完超出去的那一截怎么收：0.6 以下原样，
    /// 再往上越压越狠，永远到不了 1。早先是直接削平（超过 1 的都算 1），倍数大的那几声会削出方波，听着发破。
    static func limit(_ sample: Float) -> Float {
        let knee: Float = 0.6
        let size: Float = abs(sample)
        guard size > knee else { return sample }
        let shaped: Float = knee + (1 - knee) * tanh((size - knee) / (1 - knee))
        return sample < 0 ? -shaped : shaped
    }

    /// 开盖：清脆的「叮」，带一点金属的余音。
    static func lidOpen() -> [Float] {
        var track = Track(seconds: 0.52, seed: 11)
        track.tone(2350, 0.5, 0.16)
        track.tone(3530, 0.35, 0.1)
        track.tone(5270, 0.22, 0.06)
        track.noise(0.03, filter: .highpass, from: 3000, gain: 0.25)
        return track.samples
    }

    /// 合盖：闷一点的「咔」。原型里晚 0.07 秒才响（盖子合到底的时候），这里把那一小段空白做在开头。
    static func lidClose() -> [Float] {
        let wait = 0.07
        var track = Track(seconds: wait + 0.11, seed: 12)
        track.tone(820, 0.09, 0.2, wave: .triangle, at: wait)
        track.tone(1640, 0.07, 0.1, at: wait)
        track.noise(0.05, from: 1800, q: 0.8, gain: 0.4, at: wait)
        return track.samples
    }

    /// 搓火轮：连着四下很短的「嚓」。
    static func strike() -> [Float] {
        var track = Track(seconds: 0.09, seed: 13)
        for index in 0..<4 {
            let n = Double(index)
            track.noise(0.022, from: 4200 + n * 300, q: 1.2, gain: 0.32, at: n * 0.018)
        }
        return track.samples
    }

    /// 打着火：低低的「呼」。
    static func ignite() -> [Float] {
        var track = Track(seconds: 0.37, seed: 14)
        track.noise(0.35, filter: .lowpass, from: 500, to: 180, gain: 0.35, attack: 0.04)
        return track.samples
    }

    /// 烟丝烧着时零星的噼啪声。每一种长短、音高、响度都不一样。
    static func crackle(variant: Int) -> [Float] {
        var dice = SeededRandom(seed: 100 + UInt64(max(0, variant)))
        let duration: Double = 0.012 + dice.unit() * 0.02
        let pitch: Double = 2500 + dice.unit() * 3000
        let gain: Double = 0.04 + dice.unit() * 0.07
        var track = Track(seconds: duration + 0.004, seed: 200 + UInt64(max(0, variant)))
        track.noise(duration, filter: .highpass, from: pitch, gain: gain)
        return track.samples
    }

    /// 吐气：吸了多久就吐多久（duration 秒，原型里的 d）。
    static func exhale(duration: Double) -> [Float] {
        let d = max(0.1, duration)
        var track = Track(seconds: d + 0.42, seed: 15)
        track.noise(d + 0.4, filter: .lowpass, from: 900, to: 400, q: 0.5, gain: 0.12, attack: d * 0.35)
        return track.samples
    }

    /// 弹烟灰：轻轻的一下「嗒」。
    static func ash() -> [Float] {
        var track = Track(seconds: 0.07, seed: 16)
        track.noise(0.05, filter: .lowpass, from: 700, gain: 0.3)
        track.tone(180, 0.06, 0.12)
        return track.samples
    }

    /// 掐灭：按在烟灰缸里碾的「嘶——」。
    static func stub() -> [Float] {
        var track = Track(seconds: 0.52, seed: 17)
        track.noise(0.5, from: 3000, to: 900, q: 0.7, gain: 0.15, attack: 0.02)
        return track.samples
    }

    /// 吐烟圈：短短的一声「噗」。
    static func ring() -> [Float] {
        var track = Track(seconds: 0.27, seed: 18)
        track.noise(0.25, from: 600, q: 2, gain: 0.14, attack: 0.05)
        return track.samples
    }

    /// 捏破爆珠：清脆的「啪」（原型里还没有）。
    static func capsule() -> [Float] {
        var track = Track(seconds: 0.08, seed: 19)
        track.noise(0.018, filter: .highpass, from: 2500, gain: 0.35)
        track.tone(1250, 0.05, 0.22)
        track.tone(2600, 0.03, 0.1)
        track.tone(240, 0.05, 0.1)
        return track.samples
    }

    // MARK: - 别的几类打火机（原型里还没有）

    /// 塑料打火机的火轮：比翻盖的细、亮一点的三下「嚓」，末了压杆「嗒」一下。
    static func plasticStrike() -> [Float] {
        var track = Track(seconds: 0.1, seed: 41)
        for index in 0..<3 {
            let n = Double(index)
            track.noise(0.018, from: 5200 + n * 400, q: 1.4, gain: 0.3, at: n * 0.016)
        }
        track.tone(1900, 0.03, 0.08, wave: .triangle, at: 0.05)
        return track.samples
    }

    /// 塑料打火机出气点着：轻轻的「噗」，比翻盖的那一声高、短。
    static func gasIgnite() -> [Float] {
        var track = Track(seconds: 0.26, seed: 42)
        track.noise(0.24, from: 1600, to: 600, q: 0.7, gain: 0.25, attack: 0.015)
        return track.samples
    }

    /// 按电子打火的按钮：压电那一下很脆的「咔」。
    static func click() -> [Float] {
        var track = Track(seconds: 0.05, seed: 43)
        track.noise(0.012, filter: .highpass, from: 3500, gain: 0.45)
        track.tone(3200, 0.02, 0.12)
        track.tone(900, 0.035, 0.12, wave: .triangle)
        return track.samples
    }

    /// 防风打火机点着：「轰」的一下冲出去，从低往高走。
    static func torchIgnite() -> [Float] {
        var track = Track(seconds: 0.42, seed: 44)
        track.noise(0.4, from: 900, to: 3200, q: 0.6, gain: 0.32, attack: 0.025)
        track.noise(0.25, filter: .lowpass, from: 300, gain: 0.3, attack: 0.01)
        return track.samples
    }

    /// 电弧打着：「滋」的一下，一串很密的噼啪叠在嗡嗡声上。
    static func zap() -> [Float] {
        var track = Track(seconds: 0.3, seed: 45)
        for harmonic in 1...6 {
            let h = Double(harmonic)
            track.tone(120 * h, 0.26, 0.1 / h, wave: .triangle)
        }
        var dice = SeededRandom(seed: 450)
        for _ in 0..<14 {
            let at: Double = dice.range(0, 0.22)
            track.noise(0.008, filter: .highpass, from: dice.range(2500, 6000), gain: dice.range(0.15, 0.35), at: at)
        }
        return track.samples
    }

    /// 划火柴：火柴头在擦皮上「嚓——」地刮过去，粗粗的。
    static func matchScrape() -> [Float] {
        var track = Track(seconds: 0.2, seed: 46)
        track.noise(0.17, from: 2600, to: 1300, q: 0.8, gain: 0.3, attack: 0.01)
        var dice = SeededRandom(seed: 460)
        for _ in 0..<9 {
            track.noise(0.006, filter: .highpass, from: dice.range(3000, 5000), gain: dice.range(0.1, 0.25),
                        at: dice.range(0, 0.16))
        }
        return track.samples
    }

    /// 火柴着了：火药一下子烧起来的「嘭」，比打火机的「呼」亮、带一点嘶。
    static func matchFlare() -> [Float] {
        var track = Track(seconds: 0.55, seed: 47)
        track.noise(0.5, filter: .lowpass, from: 1800, to: 500, q: 0.4, gain: 0.32, attack: 0.02)
        track.noise(0.35, from: 3600, to: 2000, q: 0.9, gain: 0.12, attack: 0.03)
        return track.samples
    }

    /// 火灭了（松手、关掉、火柴甩灭）：很轻的一下「噗」。
    static func snuff() -> [Float] {
        var track = Track(seconds: 0.2, seed: 48)
        track.noise(0.18, filter: .lowpass, from: 700, to: 220, gain: 0.2, attack: 0.008)
        return track.samples
    }

    /// 雪橇的铃铛隔多久摇一下（秒）。震动照它一下一下地跟（Haptics）。
    static let bellGap = 0.19

    /// 雪橇上的一串铃铛，摇几下（圣诞那几天的见闻，原型里没有）：每一下是好几个小铃一起响，音高挤在三千到七千赫兹，
    /// 很快就收。每一下的音高、响度、间隔都差一点，听着才像手摇的。
    static func bells(shakes: Int) -> [Float] {
        let count = max(1, shakes)
        var track = Track(seconds: Double(count - 1) * bellGap + 0.6, seed: 61)
        var dice = SeededRandom(seed: 610)
        for index in 0..<count {
            let at: Double = Double(index) * bellGap + dice.range(0, 0.018)
            // 一重一轻
            let weight: Double = index % 2 == 0 ? 1 : 0.62
            for pitch in [3050.0, 3720, 4480, 5350, 6700] {
                let level: Double = weight * dice.range(0.045, 0.085) * (3050 / pitch).squareRoot()
                track.tone(pitch * dice.range(0.985, 1.015), dice.range(0.24, 0.46), level, at: at)
            }
            track.noise(0.03, filter: .highpass, from: 5200, gain: 0.12 * weight, at: at)
        }
        return track.samples
    }

    /// 一滴雨打在烟头上：很短的一声「嗞」（原型里没有）。
    static func hiss() -> [Float] {
        var track = Track(seconds: 0.34, seed: 62)
        track.noise(0.01, filter: .highpass, from: 2600, gain: 0.3)
        track.noise(0.3, filter: .highpass, from: 4300, gain: 0.17, attack: 0.008, at: 0.006)
        return track.samples
    }

    /// 飞机颠了一下：脚底下闷闷的一声，头顶的行李架跟着咔哒几下（原型里没有）。
    static func bump() -> [Float] {
        var track = Track(seconds: 0.6, seed: 63)
        track.tone(64, 0.4, 0.4)
        track.noise(0.32, filter: .lowpass, from: 320, to: 110, gain: 0.4, attack: 0.01)
        for index in 0..<4 {
            let n = Double(index)
            track.noise(0.018, from: index % 2 == 0 ? 1700 : 2200, q: 2.5, gain: 0.24 - 0.045 * n, at: 0.1 + n * 0.075)
        }
        return track.samples
    }

    /// 打雷：近的先「咔」地裂开，再滚过去；远的只有闷闷的一阵，慢慢来、慢慢走（原型里没有）。
    /// 低的那一截留得少：手机的小喇叭放不出来，麦克风听吹气听的又正是低频。
    static func thunder(isNear: Bool) -> [Float] {
        let seconds: Double = isNear ? 4.4 : 4
        var dice = SeededRandom(seed: isNear ? 640 : 650)
        /// 一下一下滚过去：什么时候、多宽、多响。越往后越轻。
        var rolls: [V3] = []
        for index in 0..<8 {
            let u: Double = Double(index) / 8, from: Double = isNear ? 0.05 : 0.7
            let at: Double = from + u * 2.6 + dice.range(0, 0.25), wide: Double = dice.range(0.10, 0.34)
            rolls.append(V3(at, wide, (1 - 0.75 * u) * dice.range(0.5, 1)))
        }
        func swell(_ t: Double) -> Double {
            var sum = 0.22
            for roll in rolls {
                let u: Double = (t - roll.x) / roll.y
                sum += roll.z * exp(-u * u)
            }
            let attack: Double = min(1, t / (isNear ? 0.02 : 0.5)), tail: Double = min(1, max(0, (seconds - t) / 1.2))
            return sum * attack * tail
        }
        let high: Double = isNear ? 1500 : 480, middle: Double = isNear ? 520 : 300
        var track = Track(seconds: seconds, seed: isNear ? 65 : 66)
        track.wash(filter: .lowpass, q: 0, pitch: { 210 + high * exp(-$0 / 1.3) }, level: { 0.9 * swell($0) })
        track.wash(q: 0.8, pitch: { middle + 120 * sin($0 * 3.1) }, level: { 0.5 * swell($0) })
        if isNear {
            track.noise(0.09, filter: .highpass, from: 1800, gain: 0.5)
            track.noise(0.16, from: 900, q: 0.7, gain: 0.6, at: 0.03)
        }
        let peak = track.samples.reduce(Float(0.001)) { max($0, abs($1)) }
        return track.samples.map { $0 * 0.8 / peak }
    }

    /// 天台上来的那一阵大风：四秒，首尾接得上，放多响跟着风走（Sounds.gust）。从楼缝里钻过去，带一点哨音。
    /// 低的那一截留得很少：麦克风听吹气听的就是低频（BlowGauge），别让它把喇叭里的风当成人在吹。
    static func gustLoop() -> [Float] {
        looped(seconds: 4, seed: 36) { track in
            let turn = 2 * Double.pi
            track.wash(q: 1.7, pitch: { 1050 + 330 * sin(turn * $0 / 4) }, level: { 0.8 + 0.15 * sin(turn * $0 / 2) })
            track.wash(q: 10, pitch: { 980 + 190 * sin(turn * $0 / 4 + 1.3) },
                       level: { 0.7 + 0.4 * sin(turn * $0 / 2 + 0.6) })
            track.wash(filter: .highpass, q: 0, pitch: { _ in 3600 }, level: { _ in 0.035 })
        }
    }

    /// 防风打火机喷火时一直有的「嘶——」：两秒，首尾接得上（响度跟环境声一样调过）。
    static func jetLoop() -> [Float] {
        looped(seconds: 2, seed: 49) { track in
            track.wash(q: 0.5, pitch: { _ in 2800 }, level: { _ in 0.8 })
            track.wash(filter: .lowpass, q: 0, pitch: { _ in 420 }, level: { _ in 0.6 })
        }
    }

    /// 电弧一直有的「嗡——」，里面夹着零星的噼啪：两秒，首尾接得上。
    static func arcLoop() -> [Float] {
        looped(seconds: 2, seed: 50) { track in
            let turn = 2 * Double.pi
            track.wash(q: 6, pitch: { _ in 240 }, level: { 0.9 + 0.1 * sin(turn * $0 / 2) })
            track.wash(q: 8, pitch: { _ in 480 }, level: { _ in 0.5 })
            track.wash(filter: .highpass, q: 0, pitch: { _ in 3000 }, level: { _ in 0.06 })
            var dice = SeededRandom(seed: 500)
            for _ in 0..<26 {
                track.noise(0.006, filter: .highpass, from: dice.range(2500, 6000), gain: dice.range(0.2, 0.6),
                            at: dice.range(0, 2.3))
            }
        }
    }

    /// 吸气时的气流声里，原型用的音量（noise 的 g）。吸气声是按住的时候一直响的，
    /// 所以这里只给一段能循环的声音（inhaleLoop，按 1 的响度做的），音量由放的地方乘上这个数再渐入渐出。
    static let inhaleGain = 0.05
    /// 吸气声渐入、渐出各用多久（原型里的 attack 和 stop 的 0.15 秒）。
    static let inhaleAttack = 0.25
    static let inhaleRelease = 0.15

    /// 吸气的气流声：两秒，首尾接得上，可以一直循环放。
    static func inhaleLoop() -> [Float] {
        let length = Int(2 * sampleRate)
        let overlap = Int(0.1 * sampleRate)
        var track = Track(seconds: Double(length + overlap) / sampleRate + 0.01, seed: 20)
        track.steadyNoise(from: 1500, q: 0.6)
        let source = track.samples
        var loop = [Float](repeating: 0, count: length)
        for index in 0..<length {
            if index < overlap {
                // 开头这一小段和接在末尾后面的那一段叠在一起：放到头再从头来，听不出接缝
                let mix = Float(index) / Float(overlap)
                loop[index] = source[index] * mix.squareRoot() + source[length + index] * (1 - mix).squareRoot()
            } else {
                loop[index] = source[index]
            }
        }
        return loop
    }

    // MARK: - 环境声（原型里还没有）

    /// 场景的环境声：一段首尾接得上、可以一直循环放的声音。暗处没有（空的）。
    /// 响度都调成一样的（平均 0.14，最响不过 0.9），放多响由 Sounds 定。
    static func ambience(_ place: Backdrop) -> [Float] {
        let turn = 2 * Double.pi
        switch place {
        case .dark:
            return []
        case .rooftop:
            // 夜里的天台：底下很远的车流是一片低低的嗡嗡声，上面是一阵一阵的风，中间远远地过一辆车
            return looped(seconds: 10, seed: 31) { track in
                track.wash(filter: .lowpass, q: 0,
                           pitch: { 520 + 140 * sin(turn * $0 / 10) },
                           level: { 0.9 + 0.25 * sin(turn * $0 / 5 + 0.7) })
                track.wash(q: 0.8,
                           pitch: { 900 + 350 * sin(turn * $0 / 10 + 2) },
                           level: { 0.1 + 0.16 * pow(0.5 + 0.5 * sin(turn * $0 / 10 - 1), 2) })
                track.noise(3.6, from: 700, to: 420, q: 0.9, gain: 0.5, attack: 1.5, at: 2.2)
            }
        case .rain:
            // 下雨：一片沙沙声，加上零星打在窗台上的雨点
            return looped(seconds: 8, seed: 32) { track in
                track.wash(q: 0.6,
                           pitch: { 2200 * (1 + 0.12 * sin(turn * $0 / 8)) },
                           level: { 0.55 * (1 + 0.15 * sin(turn * $0 / 4 + 1)) })
                track.wash(filter: .highpass, q: 0, pitch: { _ in 5000 }, level: { _ in 0.05 })
                track.wash(filter: .lowpass, q: 0, pitch: { _ in 420 }, level: { _ in 0.5 })
                var dice = SeededRandom(seed: 320)
                for _ in 0..<150 {
                    let at: Double = dice.range(0, 8.4)
                    let pitch: Double = dice.range(1500, 5200)
                    let gain: Double = dice.range(0.6, 2.2)
                    let length: Double = dice.range(0.02, 0.05)
                    track.noise(length, from: pitch, q: 4, gain: gain, attack: 0.001, at: at)
                }
            }
        case .train:
            // 高铁上：脚底下一片低低的隆隆声，每过一节铁轨「咯噔、咯噔」两下（一秒一下多一点）
            return looped(seconds: 8.8, seed: 34) { track in
                track.wash(filter: .lowpass, q: 0,
                           pitch: { 260 + 40 * sin(turn * $0 / 8.8) },
                           level: { _ in 0.9 })
                track.wash(q: 0.7, pitch: { _ in 700 }, level: { _ in 0.12 })
                for beat in 0..<9 {
                    let at: Double = Double(beat) * 1.1
                    guard at + 0.16 + 0.07 < 9.3 else { continue }
                    track.noise(0.07, filter: .lowpass, from: 900, to: 300, q: 2, gain: 1.6, attack: 0.003, at: at)
                    track.noise(0.07, filter: .lowpass, from: 800, to: 280, q: 2, gain: 1.2, attack: 0.003,
                                at: at + 0.16)
                }
            }
        case .plane:
            // 飞机上：机舱里那一片不停的轰鸣，里面有发动机嗡嗡的两个音，上面一层空调的沙沙声
            return looped(seconds: 8, seed: 35) { track in
                track.wash(filter: .lowpass, q: 0,
                           pitch: { 380 + 30 * sin(turn * $0 / 8) },
                           level: { 1 + 0.06 * sin(turn * $0 / 4) })
                track.wash(q: 12, pitch: { _ in 190 }, level: { _ in 0.9 })
                track.wash(q: 14, pitch: { _ in 285 }, level: { _ in 0.5 })
                track.wash(q: 0.5, pitch: { _ in 2400 }, level: { _ in 0.07 })
            }
        case .sea:
            // 海边：六秒一道浪，涌上来的时候声音又响又亮，退下去的时候剩一片细细的沙沙声。第二道轻一点
            return looped(seconds: 12, seed: 33) { track in
                let crash: @Sendable (Double) -> Double = { time in
                    let phase: Double = (time / 6).truncatingRemainder(dividingBy: 1)
                    let size: Double = time.truncatingRemainder(dividingBy: 12) < 6 ? 1 : 0.8
                    return size * exp(-pow((phase - 0.35) / 0.18, 2))
                }
                let tail: @Sendable (Double) -> Double = { time in
                    let phase: Double = (time / 6).truncatingRemainder(dividingBy: 1)
                    return exp(-pow((phase - 0.6) / 0.25, 2))
                }
                track.wash(filter: .lowpass, q: 0,
                           pitch: { 500 + 1900 * crash($0) },
                           level: { 0.25 + crash($0) })
                track.wash(filter: .highpass, q: 0, pitch: { _ in 3200 }, level: { 0.008 + 0.07 * tail($0) })
            }
        }
    }

    /// 做一段能循环的声音：多做半秒，把这多出来的半秒和开头的半秒叠在一起，放到头再从头来听不出接缝。
    /// fill 里铺的东西要是按整段的长度循环的（比如 sin(2π·t/整段长)），接缝两边才对得上。
    private static func looped(seconds: Double, seed: UInt64, fill: (inout Track) -> Void) -> [Float] {
        let length = Int(seconds * sampleRate)
        let overlap = Int(0.5 * sampleRate)
        var track = Track(seconds: Double(length + overlap) / sampleRate + 0.01, seed: seed)
        fill(&track)
        let source = track.samples
        var loop = [Float](repeating: 0, count: length)
        var power = 0.0
        for index in 0..<length {
            var value = source[index]
            if index < overlap {
                let mix = Float(index) / Float(overlap)
                value = value * mix.squareRoot() + source[length + index] * (1 - mix).squareRoot()
            }
            loop[index] = value
            power += Double(value) * Double(value)
        }
        // 响度调成一样的：平均 0.14，冒尖的削到 0.9
        let average: Double = (power / Double(length)).squareRoot()
        guard average > 0 else { return loop }
        let scale = Float(0.14 / average)
        for index in loop.indices {
            loop[index] = min(0.9, max(-0.9, loop[index] * scale))
        }
        return loop
    }

    // MARK: - 合成

    /// 波形（原型里 tone 的 type）。
    enum Wave: Sendable {
        case sine, triangle
    }

    /// 滤波器的种类（原型里 noise 的 type，就是 Web Audio 的 BiquadFilter）。
    enum Filter: Sendable {
        case lowpass, highpass, bandpass
    }

    /// 一段正在合成的声音：往上叠正弦波、滤过的噪声。
    struct Track: Sendable {
        private(set) var samples: [Float]
        private var random: SeededRandom

        init(seconds: Double, seed: UInt64) {
            samples = [Float](repeating: 0, count: max(1, Int(seconds * SoundSynth.sampleRate)))
            random = SeededRandom(seed: seed)
        }

        /// 原型的 tone：一个音，响度从 gain 一路按指数降到听不见。
        mutating func tone(_ frequency: Double, _ duration: Double, _ gain: Double, wave: Wave = .sine,
                           at start: Double = 0) {
            let rate = SoundSynth.sampleRate
            let first = Int(start * rate)
            let count = Int(duration * rate)
            guard count > 0, gain > 0 else { return }
            let fall: Double = log(0.0001 / gain)
            for step in 0..<count {
                let index = first + step
                guard index < samples.count else { break }
                let t = Double(step) / rate
                let phase: Double = 2 * Double.pi * frequency * t
                var value: Double = sin(phase)
                if wave == .triangle {
                    value = 2 / Double.pi * asin(value)
                }
                let level: Double = gain * exp(fall * t / duration)
                samples[index] += Float(value * level)
            }
        }

        /// 原型的 noise：白噪声过一个滤波器（频率可以从 from 滑到 to），响度先在 attack 秒里升到 gain，
        /// 再一路降到听不见。
        mutating func noise(_ duration: Double, filter: Filter = .bandpass, from: Double = 2000, to: Double = 0,
                            q: Double = 1, gain: Double = 0.3, attack: Double = 0.002, at start: Double = 0) {
            let rate = SoundSynth.sampleRate
            let first = Int(start * rate)
            let count = Int(duration * rate)
            guard count > 0, gain > 0 else { return }
            let rise: Double = min(max(attack, 0.0005), duration * 0.9)
            let climb: Double = log(gain / 0.0001)
            var biquad = Biquad()
            for step in 0..<count {
                let index = first + step
                guard index < samples.count else { break }
                let t = Double(step) / rate
                if step % 32 == 0 {
                    var frequency = from
                    if to > 0 {
                        frequency = from * pow(to / from, t / duration)
                    }
                    biquad.tune(filter, frequency: frequency, q: q)
                }
                let white: Double = random.unit() * 2 - 1
                let filtered = biquad.process(white)
                var level: Double
                if t < rise {
                    level = 0.0001 * exp(climb * t / rise)
                } else {
                    level = gain * exp(-climb * (t - rise) / (duration - rise))
                }
                if !level.isFinite {
                    level = 0
                }
                samples[index] += Float(filtered * level)
            }
        }

        /// 一片会变的噪声，铺满整段：第 t 秒的时候滤在 pitch(t) 赫兹上，响度是 level(t)。做环境声用。
        mutating func wash(filter: Filter = .bandpass, q: Double, pitch: (Double) -> Double,
                           level: (Double) -> Double) {
            let rate = SoundSynth.sampleRate
            var biquad = Biquad()
            var loudness = 0.0
            for index in samples.indices {
                if index % 64 == 0 {
                    let t = Double(index) / rate
                    biquad.tune(filter, frequency: pitch(t), q: q)
                    loudness = level(t)
                }
                let white: Double = random.unit() * 2 - 1
                samples[index] += Float(biquad.process(white) * loudness)
            }
        }

        /// 响度不变的噪声，铺满整段（做循环的吸气声用）。
        mutating func steadyNoise(filter: Filter = .bandpass, from: Double, q: Double) {
            var biquad = Biquad()
            biquad.tune(filter, frequency: from, q: q)
            for index in samples.indices {
                let white: Double = random.unit() * 2 - 1
                samples[index] += Float(biquad.process(white))
            }
        }
    }

    /// 二阶滤波器，系数照 Web Audio 的 BiquadFilterNode 算：低通、高通的 q 是分贝，带通的 q 是带宽的倒数。
    private struct Biquad: Sendable {
        private var b0 = 1.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0
        private var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

        mutating func tune(_ filter: Filter, frequency: Double, q: Double) {
            let rate = SoundSynth.sampleRate
            let bounded: Double = min(max(frequency, 20), rate * 0.45)
            let omega: Double = 2 * Double.pi * bounded / rate
            let cosine: Double = cos(omega), sine: Double = sin(omega)
            let alpha: Double
            let n0: Double, n1: Double, n2: Double
            switch filter {
            case .lowpass:
                alpha = sine / (2 * pow(10, q / 20))
                n0 = (1 - cosine) / 2
                n1 = 1 - cosine
                n2 = (1 - cosine) / 2
            case .highpass:
                alpha = sine / (2 * pow(10, q / 20))
                n0 = (1 + cosine) / 2
                n1 = -(1 + cosine)
                n2 = (1 + cosine) / 2
            case .bandpass:
                alpha = sine / (2 * max(q, 0.0001))
                n0 = alpha
                n1 = 0
                n2 = -alpha
            }
            let a0: Double = 1 + alpha
            b0 = n0 / a0
            b1 = n1 / a0
            b2 = n2 / a0
            a1 = -2 * cosine / a0
            a2 = (1 - alpha) / a0
        }

        mutating func process(_ x: Double) -> Double {
            let fed: Double = b0 * x + b1 * x1 + b2 * x2
            let y: Double = fed - a1 * y1 - a2 * y2
            x2 = x1
            x1 = x
            y2 = y1
            y1 = y
            return y
        }
    }
}

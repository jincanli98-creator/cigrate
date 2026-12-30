import Foundation
import Testing
@testable import CigrateCore

struct SoundSynthTests {
    private var everySound: [(name: String, samples: [Float])] {
        var all: [(name: String, samples: [Float])] = [
            ("lidOpen", SoundSynth.lidOpen()), ("lidClose", SoundSynth.lidClose()), ("strike", SoundSynth.strike()),
            ("ignite", SoundSynth.ignite()), ("exhale", SoundSynth.exhale(duration: 1.5)), ("ash", SoundSynth.ash()),
            ("stub", SoundSynth.stub()), ("ring", SoundSynth.ring()), ("capsule", SoundSynth.capsule()),
            ("inhaleLoop", SoundSynth.inhaleLoop()), ("bells", SoundSynth.bells(shakes: 6)),
            ("hiss", SoundSynth.hiss()), ("bump", SoundSynth.bump()), ("gustLoop", SoundSynth.gustLoop()),
            ("thunder", SoundSynth.thunder(isNear: false)), ("crack", SoundSynth.thunder(isNear: true)),
            ("snuff", SoundSynth.snuff()), ("drawer", SoundSynth.matchDrawer()),
            ("scrape", SoundSynth.matchScrape()), ("flare", SoundSynth.matchFlare()),
        ]
        for variant in 0..<SoundSynth.crackleVariants {
            all.append(("crackle \(variant)", SoundSynth.crackle(variant: variant)))
        }
        return all
    }

    /// 一秒里正负号变了多少次：越多声音越尖。
    private func crossings(_ samples: [Float]) -> Double {
        var count = 0
        for index in 1..<samples.count where (samples[index - 1] < 0) != (samples[index] < 0) {
            count += 1
        }
        return Double(count) / (Double(samples.count) / SoundSynth.sampleRate)
    }

    @Test func everySoundCanBeHeardAndStaysInRange() {
        for sound in everySound {
            var peak: Float = 0
            var isFinite = true
            for sample in sound.samples {
                peak = max(peak, abs(sample))
                isFinite = isFinite && sample.isFinite
            }
            #expect(isFinite, "\(sound.name)")
            #expect(peak > 0.01, "\(sound.name)")
            #expect(peak <= 1, "\(sound.name)")
        }
    }

    @Test func theSameSoundComesOutTheSameEveryTime() {
        #expect(SoundSynth.strike() == SoundSynth.strike())
        #expect(SoundSynth.crackle(variant: 3) == SoundSynth.crackle(variant: 3))
        #expect(SoundSynth.inhaleLoop() == SoundSynth.inhaleLoop())
    }

    @Test func theLidClosesWithALittleDelay() {
        // 盖子合到底才响：开头 0.07 秒是空的
        let samples = SoundSynth.lidClose()
        let quiet = Int(0.06 * SoundSynth.sampleRate)
        #expect(samples.prefix(quiet).allSatisfy { $0 == 0 })
        #expect(samples.dropFirst(quiet).contains { abs($0) > 0.05 })
    }

    @Test func theExhaleLastsAsLongAsTheBreath() {
        let short = SoundSynth.exhale(duration: 0.5)
        let long = SoundSynth.exhale(duration: 3.2)
        #expect(short.count == Int(0.92 * SoundSynth.sampleRate))
        #expect(long.count == Int(3.62 * SoundSynth.sampleRate))
        // 吐气是慢慢响起来的：开头比中间轻得多
        let early = short.prefix(400).map { abs($0) }.max() ?? 0
        let later = short.dropFirst(6000).prefix(12000).map { abs($0) }.max() ?? 0
        #expect(early < later * 0.2)
    }

    @Test func theBellsAreHighAndDieAway() {
        let few = SoundSynth.bells(shakes: 2), many = SoundSynth.bells(shakes: 10)
        #expect(many.count > few.count)
        #expect(many == SoundSynth.bells(shakes: 10))
        // 小铃铛很尖：手机的小喇叭放得出来
        #expect(crossings(many) > 5000)
        // 摇完了就静下来
        let tail = many.suffix(2000).map { abs($0) }.max() ?? 1
        let loudest = many.map { abs($0) }.max() ?? 0
        #expect(tail < loudest * 0.05)
    }

    @Test func theGustIsNotMuddy() {
        // 两百赫兹以下手机的小喇叭放不出来，硬放只会发闷：这一阵风，低的那一截要少得多
        let loop = SoundSynth.gustLoop()
        #expect(loop.count == Int(4 * SoundSynth.sampleRate))
        var low = 0.0, below = 0.0, whole = 0.0
        // 一阶低通，截在两百赫兹
        let share: Double = 1 - exp(-2 * Double.pi * 200 / SoundSynth.sampleRate)
        for sample in loop {
            low += (Double(sample) - low) * share
            below += low * low
            whole += Double(sample) * Double(sample)
        }
        #expect(below / whole < 0.12)
        // 雨滴是尖的「嗞」，颠的那一下是低的
        #expect(crossings(SoundSynth.hiss()) > 5000)
        #expect(crossings(SoundSynth.bump()) < 2500)
    }

    @Test func cracklesAreNotAllTheSame() {
        let first = SoundSynth.crackle(variant: 0)
        let second = SoundSynth.crackle(variant: 1)
        #expect(first != second)
        #expect(first.count != second.count)
    }

    @Test func theInhaleLoopIsTwoSecondsAndJoinsUp() {
        let loop = SoundSynth.inhaleLoop()
        #expect(loop.count == Int(2 * SoundSynth.sampleRate))
        // 首尾接得上：接缝处的跳变不比平时相邻两个采样的差大多少
        var typical: Float = 0
        for index in 1000..<2000 {
            typical += abs(loop[index + 1] - loop[index])
        }
        typical /= 1000
        #expect(abs(loop[0] - loop[loop.count - 1]) < typical * 4)
    }

    @Test func theFiltersShapeTheNoise() {
        // 搓火轮是尖的「嚓」，打着火是低的「呼」
        #expect(crossings(SoundSynth.strike()) > 5000)
        #expect(crossings(SoundSynth.ignite()) < 1500)
        // 烟圈那一声的音高在 600 赫兹上下
        let ring = crossings(SoundSynth.ring())
        #expect(ring > 600)
        #expect(ring < 6000)
    }

    // MARK: - 环境声

    @Test func everyPlaceButTheDarkHasAnAmbience() {
        #expect(SoundSynth.ambience(.dark).isEmpty)
        for place in Backdrop.allCases where place != .dark {
            let loop = SoundSynth.ambience(place)
            #expect(loop.count >= Int(8 * SoundSynth.sampleRate), "\(place)")
            var peak: Float = 0
            var power = 0.0, jumps = 0.0
            var isFinite = true
            for index in loop.indices {
                let sample = loop[index]
                peak = max(peak, abs(sample))
                isFinite = isFinite && sample.isFinite
                power += Double(sample) * Double(sample)
                if index > 0 {
                    jumps += Double(abs(sample - loop[index - 1]))
                }
            }
            #expect(isFinite, "\(place)")
            #expect(peak <= 0.9, "\(place)")
            // 几种环境声一样响
            let average = (power / Double(loop.count)).squareRoot()
            #expect(average > 0.12 && average < 0.15, "\(place)")
            // 首尾接得上：放到头再从头来，那一下的跳变不比平常相邻两个采样之间的大出多少
            let typical = jumps / Double(loop.count - 1)
            let seam = Double(abs(loop[0] - loop[loop.count - 1]))
            #expect(seam < typical * 6, "\(place)")
        }
    }

    @Test func ambienceIsTheSameEveryTime() {
        #expect(SoundSynth.ambience(.rain) == SoundSynth.ambience(.rain))
    }

    @Test func boostedSoundsAreSquashedNotClipped() {
        // 0.6 以下原样
        #expect(SoundSynth.limit(0.3) == 0.3)
        #expect(SoundSynth.limit(-0.6) == -0.6)
        // 再往上越压越狠：一直在涨，但永远到不了 1；正负对称
        var last: Float = 0.6
        for step in 1...60 {
            let loud = 0.6 + Float(step) * 0.1
            let shaped = SoundSynth.limit(loud)
            #expect(shaped >= last)
            #expect(shaped <= 1)
            #expect(SoundSynth.limit(-loud) == -shaped)
            last = shaped
        }
        // 原来正好顶到 1 的，现在留了一点余量；大了好几倍的也不超
        #expect(SoundSynth.limit(1) < 0.95)
        #expect(SoundSynth.limit(1) > 0.85)
        #expect(SoundSynth.limit(12) <= 1)
    }
}

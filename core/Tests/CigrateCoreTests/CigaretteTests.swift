import Foundation
import Testing
@testable import CigrateCore

struct CigaretteTests {
    /// 好算的参数：不吸每秒烧 1，吸着每秒烧 10；烟灰超过 60 自己掉。
    private let tuning = Tuning(burnIdleSec: Cigarette.tobaccoLength, burnInhaleMul: 10, emberIdle: 0.25,
                                emberInhale: 1, emberDecay: 2, ashMax: 60)

    @Test func unlitDoesNotBurn() {
        var cigarette = Cigarette()
        cigarette.step(seconds: 50, inhaling: true, tuning: tuning)
        #expect(cigarette.burn == 0)
        #expect(cigarette.glow == 0)
    }

    @Test func inhalingBurnsFaster() {
        var idle = Cigarette()
        idle.light(tuning: tuning)
        idle.step(seconds: 1, inhaling: false, tuning: tuning)

        var inhaling = Cigarette()
        inhaling.light(tuning: tuning)
        inhaling.step(seconds: 1, inhaling: true, tuning: tuning)

        #expect(abs(idle.burn - 1) < 1e-9)
        #expect(abs(inhaling.burn - 10) < 1e-9)
    }

    @Test func glowRisesFastAndFadesSlowly() {
        var cigarette = Cigarette()
        cigarette.light(tuning: tuning)
        #expect(cigarette.glow == 0.25)

        // 吸：0.22 秒走完剩下距离的 1 - 1/e
        cigarette.step(seconds: 0.22, inhaling: true, tuning: tuning)
        #expect(abs(cigarette.glow - (0.25 + 0.75 * (1 - exp(-1)))) < 1e-9)
        cigarette.step(seconds: 5, inhaling: true, tuning: tuning)
        #expect(abs(cigarette.glow - 1) < 1e-6)

        // 松开：emberDecay 秒以后离不吸时的亮度还剩 1/e
        cigarette.step(seconds: 2, inhaling: false, tuning: tuning)
        #expect(abs(cigarette.glow - (0.25 + 0.75 * exp(-1))) < 1e-6)
        cigarette.step(seconds: 40, inhaling: false, tuning: tuning)
        #expect(abs(cigarette.glow - 0.25) < 1e-6)
    }

    @Test func ashFallsByItself() {
        var cigarette = Cigarette()
        cigarette.light(tuning: tuning)
        // 烧了 70，烟灰缩成 59.5，还没到 60
        #expect(cigarette.step(seconds: 7, inhaling: true, tuning: tuning) == 0)
        #expect(abs(cigarette.ashLength - 59.5) < 1e-9)
        // 再烧 1 就超了
        let fallen = cigarette.step(seconds: 0.1, inhaling: true, tuning: tuning)
        #expect(abs(fallen - 60.35) < 1e-9)
        #expect(cigarette.ashLength == 0)
    }

    @Test func flickDropsTheAsh() {
        var cigarette = Cigarette()
        cigarette.light(tuning: tuning)
        cigarette.step(seconds: 1, inhaling: true, tuning: tuning)
        #expect(abs(cigarette.flickAsh() - 8.5) < 1e-9)
        #expect(cigarette.ashLength == 0)

        // 刚长出来一点点的弹不下来
        cigarette.step(seconds: 0.1, inhaling: true, tuning: tuning)
        #expect(cigarette.flickAsh() == 0)
        #expect(abs(cigarette.ashLength - 0.85) < 1e-9)
    }

    @Test func burnsOutAndGoesDark() {
        var cigarette = Cigarette()
        cigarette.light(tuning: tuning)
        for _ in 0..<300 {
            cigarette.step(seconds: 0.1, inhaling: true, tuning: tuning)
        }
        #expect(cigarette.burn == Cigarette.tobaccoLength)
        #expect(cigarette.isBurnedOut)
        #expect(!cigarette.isLit)
        #expect(cigarette.glow == 0)
        // 烧完的点不着
        cigarette.light(tuning: tuning)
        #expect(!cigarette.isLit)
    }

    @Test func stubOutStopsBurning() {
        var cigarette = Cigarette()
        cigarette.light(tuning: tuning)
        cigarette.step(seconds: 1, inhaling: true, tuning: tuning)
        cigarette.stubOut()
        let before = cigarette.burn
        cigarette.step(seconds: 5, inhaling: true, tuning: tuning)
        #expect(cigarette.burn == before)
        #expect(cigarette.glow == 0)
    }
}

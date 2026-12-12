import Foundation
import Testing
@testable import CigrateCore

struct CigaretteTests {
    /// 好算的参数：不吸每秒烧 1，吸着每秒烧 10。
    private let tuning: Tuning = {
        var tuning = Tuning()
        tuning.burnIdleSec = tuning.tobaccoLength
        tuning.burnInhaleMul = 10
        tuning.emberIdle = 0.25
        tuning.emberInhale = 1
        tuning.emberDecay = 2
        return tuning
    }()

    private func lit() -> Cigarette {
        var cigarette = Cigarette(tuning: tuning)
        cigarette.ignite()
        return cigarette
    }

    @Test func sizeComesFromTheRecipe() {
        var recipe = Tuning()
        recipe.tobaccoLength = 100
        recipe.filterLength = 30
        recipe.cigaretteWidth = 20
        let cigarette = Cigarette(tuning: recipe)
        #expect(cigarette.length == 130)
        #expect(cigarette.remainingLength == 130)
        #expect(cigarette.width == 20)
    }

    @Test func unlitDoesNotBurn() {
        var cigarette = Cigarette(tuning: tuning)
        cigarette.step(seconds: 50, inhaling: true, tuning: tuning)
        #expect(cigarette.burn == 0)
        #expect(cigarette.glow == 0)
    }

    @Test func inhalingBurnsFaster() {
        var idle = lit()
        idle.step(seconds: 1, inhaling: false, tuning: tuning)

        var inhaling = lit()
        inhaling.step(seconds: 1, inhaling: true, tuning: tuning)

        #expect(abs(idle.burn - 1) < 1e-9)
        #expect(abs(inhaling.burn - 10) < 1e-9)
    }

    @Test func glowFlashesOnIgnitionThenFollowsTheBreath() {
        var cigarette = lit()
        // 点着的一瞬间亮一下
        #expect(cigarette.isLit)
        #expect(cigarette.glow == 0.9)

        // 不吸：emberDecay 秒以后离平时的亮度还剩 1/e
        cigarette.step(seconds: 2, inhaling: false, tuning: tuning)
        #expect(abs(cigarette.glow - (0.25 + 0.65 * exp(-1))) < 1e-9)
        cigarette.step(seconds: 60, inhaling: false, tuning: tuning)
        #expect(abs(cigarette.glow - 0.25) < 1e-6)

        // 吸：0.22 秒走完剩下距离的 1 - 1/e
        let before = cigarette.glow
        cigarette.step(seconds: 0.22, inhaling: true, tuning: tuning)
        #expect(abs(cigarette.glow - (before + (1 - before) * (1 - exp(-1)))) < 1e-9)
    }

    @Test func droppingAshShowsTheEmber() {
        var cigarette = lit()
        cigarette.step(seconds: 1, inhaling: true, tuning: tuning)
        #expect(abs(cigarette.ashLength - 8.5) < 1e-9)
        cigarette.step(seconds: 60, inhaling: false, tuning: tuning)

        // 烧了 70，烟灰缩成 59.5
        #expect(abs(cigarette.dropAsh() - 59.5) < 1e-9)
        #expect(cigarette.ashLength == 0)
        // 露出来的火头亮一下
        #expect(cigarette.glow == 0.8)

        // 刚长出来一点点的弹不下来
        cigarette.step(seconds: 0.1, inhaling: true, tuning: tuning)
        #expect(cigarette.dropAsh() == 0)
        #expect(abs(cigarette.ashLength - 0.85) < 1e-9)
    }

    @Test func burnsDownToTheFilter() {
        var cigarette = lit()
        #expect(!cigarette.isBurnedOut)
        for _ in 0..<300 {
            cigarette.step(seconds: 0.1, inhaling: true, tuning: tuning)
        }
        #expect(cigarette.burn == cigarette.tobaccoLength - 1)
        #expect(cigarette.isBurnedOut)
    }

    @Test func fadesToDark() {
        var cigarette = lit()
        cigarette.fade(seconds: 2)
        #expect(cigarette.glow < 0.001)
    }
}

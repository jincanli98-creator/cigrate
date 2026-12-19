import Foundation
import Testing
@testable import CigrateCore

/// 第一次用的时候该指给人看哪一步，还有「没听到吹气」是什么时候。
struct LessonTests {
    private let tuning = Tuning()
    private let frame = 1.0 / 60

    /// 一搓就着的配方。
    private var sure: Tuning {
        var tuning = Tuning()
        tuning.igniteChance = 1
        return tuning
    }

    private func run(_ scene: inout RitualScene, seconds: Double, tuning: Tuning) {
        for _ in 0..<Int((seconds / frame).rounded()) {
            scene.update(seconds: frame, tuning: tuning)
        }
    }

    /// 点着、吸一秒、松口：开着麦克风，这一口含着等吹气。
    private func heldScene(seed: UInt64) -> RitualScene {
        var scene = RitualScene(tuning: tuning, seed: seed)
        scene.listensForBlow = true
        scene.ignite(tuning: tuning)
        run(&scene, seconds: 3, tuning: tuning)
        scene.startInhale()
        run(&scene, seconds: 1, tuning: tuning)
        scene.endInhale(tuning: tuning)
        return scene
    }

    @Test func theLessonsFollowTheRitual() {
        var scene = RitualScene(tuning: sure, seed: 41)
        // 盖子合着：先指开盖
        #expect(scene.lesson == .lid)
        scene.setLid(open: true)
        // 盖子还在翻开的路上：先不指火轮
        #expect(scene.lesson == nil)
        run(&scene, seconds: 0.6, tuning: sure)
        #expect(scene.lesson == .wheel)
        scene.strike(tuning: sure)
        run(&scene, seconds: 0.4, tuning: sure)
        #expect(scene.lighter.isLit)
        #expect(scene.lesson == .flame)

        scene.ignite(tuning: sure)
        // 按住吸气不演示
        #expect(scene.lesson == nil)
        scene.startInhale()
        #expect(scene.lesson == nil)
        run(&scene, seconds: 1, tuning: sure)
        scene.endInhale(tuning: sure)
        // 没开麦克风：松手就吐，吐着的时候不指
        #expect(scene.lesson == nil)
        run(&scene, seconds: 4, tuning: sure)
        #expect(scene.lesson == nil)

        scene.finish(.stub, tuning: sure)
        #expect(scene.lesson == nil)
    }

    @Test func aHeldBreathAsksForABlow() {
        var scene = heldScene(seed: 42)
        #expect(scene.lesson == .blow)
        #expect(!scene.justMissedBlow)
        // 一直没吹：到时间自己吐掉，记下「没听到吹气」
        run(&scene, seconds: 2.7, tuning: tuning)
        #expect(!scene.isHolding)
        #expect(scene.justMissedBlow)
        #expect(scene.lesson == nil)
        // 过几秒就不再提了
        run(&scene, seconds: 3.2, tuning: tuning)
        #expect(!scene.justMissedBlow)
        #expect(scene.lesson == nil)
    }

    @Test func blowingInTimeIsNotAMiss() {
        // 吹完了整口
        var scene = heldScene(seed: 43)
        run(&scene, seconds: 0.5, tuning: tuning)
        scene.blow = 0.8
        run(&scene, seconds: 1, tuning: tuning)
        scene.blow = 0
        run(&scene, seconds: 3, tuning: tuning)
        #expect(!scene.justMissedBlow)

        // 只吹了一下就停了：剩下的自己吐掉，但这不算「没听到」
        var half = heldScene(seed: 44)
        run(&half, seconds: 0.3, tuning: tuning)
        half.blow = 0.8
        run(&half, seconds: 0.2, tuning: tuning)
        half.blow = 0
        #expect(!half.isHolding)
        run(&half, seconds: 2.7, tuning: tuning)
        #expect(!half.justMissedBlow)
    }
}

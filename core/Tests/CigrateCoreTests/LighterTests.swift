import Foundation
import Testing
@testable import CigrateCore

/// 打火机：开盖、搓火轮、把火苗凑到烟头上。都从 RitualScene 走，跟手指在屏幕上做的一样。
struct LighterTests {
    private let frame = 1.0 / 60

    /// 一搓就着的配方。
    private var sure: Tuning {
        var tuning = Tuning()
        tuning.igniteChance = 1
        return tuning
    }

    /// 怎么搓都不着的配方。
    private var never: Tuning {
        var tuning = Tuning()
        tuning.igniteChance = 0
        return tuning
    }

    private func run(_ scene: inout RitualScene, seconds: Double, tuning: Tuning) {
        for _ in 0..<Int((seconds / frame).rounded()) {
            scene.update(seconds: frame, tuning: tuning)
        }
    }

    /// 轻点一下打火机的机身。
    private func tapLighter(_ scene: inout RitualScene, tuning: Tuning) {
        scene.touchBegan(at: Vec(x: scene.lighter.x, y: scene.lighter.y + 40))
        scene.touchEnded(tuning: tuning)
    }

    /// 在火轮上往下搓一段。
    private func swipeWheel(_ scene: inout RitualScene, tuning: Tuning) {
        let wheel = Vec(x: scene.lighter.x + 17, y: scene.lighter.y - 44)
        scene.touchBegan(at: Vec(x: wheel.x, y: wheel.y - 8))
        scene.touchMoved(to: Vec(x: wheel.x, y: wheel.y + 6), tuning: tuning)
        scene.touchEnded(tuning: tuning)
    }

    /// 打开盖子、打着火，停在火苗稳定的时候。
    private func litScene(seed: UInt64) -> RitualScene {
        var scene = RitualScene(tuning: sure, seed: seed)
        tapLighter(&scene, tuning: sure)
        run(&scene, seconds: 0.5, tuning: sure)
        swipeWheel(&scene, tuning: sure)
        run(&scene, seconds: 0.5, tuning: sure)
        _ = scene.takeEvents()
        return scene
    }

    /// 按住机身，把打火机拖到火苗正好在烟头下面的地方（不松手）。
    private func dragFlameToTip(_ scene: inout RitualScene, tuning: Tuning) {
        let tip = scene.tipPosition
        let grab = Vec(x: scene.lighter.x, y: scene.lighter.y + 40)
        scene.touchBegan(at: grab)
        // 火苗的根在打火机位置的左上 (−6, −56)，烟头放在火苗的半腰
        let x: Double = tip.x + 6
        let y: Double = tip.y + 56 + tuning.flameHeight * 0.5 + 40
        scene.touchMoved(to: Vec(x: x, y: y), tuning: tuning)
    }

    @Test func restsBesideTheCigaretteAndFollowsTheFloor() {
        var scene = RitualScene(tuning: sure, seed: 1)
        // 默认是原型的画面：打火机在 (124, 600)
        #expect(scene.lighterRest == Vec(x: 124, y: 600))
        #expect(scene.lighter.x == 124)
        #expect(scene.lighter.y == 600)
        #expect(!scene.needsAnimation)

        scene.stage = Stage(height: 700, floor: 640)
        #expect(scene.lighterRest.y == 440)
        #expect(scene.lighter.y == 440)
    }

    @Test func aTapOpensAndClosesTheLid() {
        var scene = RitualScene(tuning: sure, seed: 2)
        tapLighter(&scene, tuning: sure)
        #expect(scene.lighter.wantsOpen)
        #expect(scene.takeEvents() == [.lidOpen])
        #expect(scene.needsAnimation)
        run(&scene, seconds: 1, tuning: sure)
        #expect(abs(scene.lighter.open - 1) < 0.01)

        tapLighter(&scene, tuning: sure)
        #expect(!scene.lighter.wantsOpen)
        #expect(scene.takeEvents() == [.lidClose])
        run(&scene, seconds: 1, tuning: sure)
        #expect(scene.lighter.open < 0.01)
        #expect(!scene.needsAnimation)
    }

    @Test func theWheelNeedsAnOpenLid() {
        var scene = RitualScene(tuning: sure, seed: 3)
        scene.strike(tuning: sure)
        #expect(scene.takeEvents().isEmpty)
        #expect(!scene.lighter.isLit)
        #expect(scene.lighter.sparks.isEmpty)
    }

    @Test func aSwipeOnTheWheelLightsIt() {
        var scene = RitualScene(tuning: sure, seed: 4)
        tapLighter(&scene, tuning: sure)
        run(&scene, seconds: 0.5, tuning: sure)
        _ = scene.takeEvents()

        swipeWheel(&scene, tuning: sure)
        #expect(scene.takeEvents() == [.wheel, .ignite])
        #expect(scene.lighter.isLit)
        #expect((10...17).contains(scene.lighter.sparks.count))

        run(&scene, seconds: 0.5, tuning: sure)
        #expect(scene.lighter.flame > 0.95)
        // 火星很快就灭了
        #expect(scene.lighter.sparks.isEmpty)

        // 合上盖子火就灭
        tapLighter(&scene, tuning: sure)
        #expect(!scene.lighter.isLit)
        run(&scene, seconds: 0.5, tuning: sure)
        #expect(scene.lighter.flame < 0.02)
    }

    @Test func sometimesItDoesNotCatch() {
        var scene = RitualScene(tuning: never, seed: 5)
        tapLighter(&scene, tuning: never)
        run(&scene, seconds: 0.5, tuning: never)
        _ = scene.takeEvents()

        // 只点一下火轮也算搓一次
        scene.touchBegan(at: Vec(x: scene.lighter.x + 17, y: scene.lighter.y - 44))
        scene.touchEnded(tuning: never)
        #expect(scene.takeEvents() == [.wheel])
        #expect(!scene.lighter.isLit)
        #expect(scene.justMissed)
        run(&scene, seconds: 1.5, tuning: never)
        #expect(!scene.justMissed)
    }

    @Test func holdingTheFlameUnderTheTipLightsTheCigarette() {
        var scene = litScene(seed: 6)
        // 火苗在原来的地方够不着烟头
        run(&scene, seconds: 1, tuning: sure)
        #expect(scene.cigarette.lightProgress == 0)
        #expect(scene.phase == .ready)

        dragFlameToTip(&scene, tuning: sure)
        run(&scene, seconds: 0.4, tuning: sure)
        #expect(scene.cigarette.lightProgress > 0.3)
        #expect(scene.cigarette.glow > 0.1)
        #expect(scene.phase == .ready)

        // 一共要烤 lightTime（0.9 秒）
        run(&scene, seconds: 0.6, tuning: sure)
        #expect(scene.phase == .smoking)
        #expect(scene.cigarette.isLit)
        #expect(scene.takeEvents() == [.cigLit])
    }

    @Test func takingTheFlameAwayLetsTheTipCool() {
        var scene = litScene(seed: 7)
        dragFlameToTip(&scene, tuning: sure)
        run(&scene, seconds: 0.4, tuning: sure)
        #expect(scene.cigarette.lightProgress > 0.3)

        // 拖回原来的地方
        let rest = scene.lighterRest
        scene.touchMoved(to: Vec(x: rest.x, y: rest.y + 40), tuning: sure)
        scene.touchEnded(tuning: sure)
        run(&scene, seconds: 2, tuning: sure)
        #expect(scene.cigarette.lightProgress == 0)
        #expect(scene.cigarette.glow == 0)
        #expect(scene.phase == .ready)
    }

    @Test func theLighterStaysOnScreenWhenDragged() {
        var scene = RitualScene(tuning: sure, seed: 8)
        scene.touchBegan(at: Vec(x: scene.lighter.x, y: scene.lighter.y + 40))
        scene.touchMoved(to: Vec(x: -500, y: -500), tuning: sure)
        #expect(scene.lighter.x == 118)
        #expect(scene.lighter.y == 150)
        scene.touchMoved(to: Vec(x: 5000, y: 5000), tuning: sure)
        #expect(scene.lighter.x == Stage.width - 44)
        #expect(scene.lighter.y == scene.stage.floor - 106)
        scene.touchEnded(tuning: sure)
        // 拖过了就不算轻点，盖子不动
        #expect(!scene.lighter.wantsOpen)
    }

    @Test func theFirstDragPutsTheLighterAway() {
        var scene = litScene(seed: 9)
        dragFlameToTip(&scene, tuning: sure)
        run(&scene, seconds: 1, tuning: sure)
        scene.touchEnded(tuning: sure)
        #expect(scene.phase == .smoking)
        #expect(scene.lighter.isLit)
        _ = scene.takeEvents()

        // 按在别处是吸气：打火机自己合上，回到原来的地方
        scene.touchBegan(at: Vec(x: 300, y: 200))
        #expect(scene.isInhaling)
        #expect(!scene.lighter.wantsOpen)
        #expect(!scene.lighter.isLit)
        #expect(scene.takeEvents() == [.lidClose, .inhale])
        run(&scene, seconds: 1, tuning: sure)
        scene.touchEnded(tuning: sure)
        #expect(scene.puffs == 1)
        let rest = scene.lighterRest
        #expect(abs(scene.lighter.x - rest.x) < 1)
        #expect(abs(scene.lighter.y - rest.y) < 1)
    }

    @Test func tappingElsewhereBeforeLightingDoesNothing() {
        var scene = RitualScene(tuning: sure, seed: 10)
        scene.touchBegan(at: Vec(x: 300, y: 200))
        scene.touchEnded(tuning: sure)
        #expect(!scene.isInhaling)
        #expect(scene.takeEvents().isEmpty)
        #expect(!scene.needsAnimation)
    }
}

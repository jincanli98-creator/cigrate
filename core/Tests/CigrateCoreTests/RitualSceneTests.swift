import Foundation
import Testing
@testable import CigrateCore

struct RitualSceneTests {
    private let tuning = Tuning()
    private let frame = 1.0 / 60

    /// 20 倍快进的配方：不用等几分钟就有烟灰。
    private var fast: Tuning {
        var tuning = Tuning()
        tuning.timeScale = 20
        return tuning
    }

    private func run(_ scene: inout RitualScene, seconds: Double, tuning: Tuning) {
        for _ in 0..<Int((seconds / frame).rounded()) {
            scene.update(seconds: frame, tuning: tuning)
        }
    }

    @Test func theCigaretteFollowsTheFloor() {
        var scene = RitualScene(tuning: tuning, seed: 1)
        // 默认是原型的画面：滤嘴底在 (296, 690)
        #expect(scene.base == Vec(x: 296, y: 690))
        scene.stage = Stage(height: 700, floor: 640)
        #expect(scene.base.y == 530)
        // 烟头朝左上
        let ember = scene.emberPosition
        #expect(ember.x < scene.base.x)
        #expect(ember.y < scene.base.y)
    }

    @Test func ignitingStartsTheSmoke() {
        var scene = RitualScene(tuning: tuning, seed: 1)
        #expect(scene.phase == .ready)
        #expect(!scene.needsAnimation)

        scene.ignite(tuning: tuning)
        #expect(scene.phase == .smoking)
        #expect(scene.cigarette.isLit)
        #expect(scene.takeEvents() == [.cigLit])
        #expect(scene.takeEvents().isEmpty)
        #expect(scene.smoke.puffs.count == 6)

        // 三缕细烟，每缕每秒 wispRate 个点
        run(&scene, seconds: 2, tuning: tuning)
        for stream in scene.smoke.wisps {
            #expect((95...105).contains(stream.count))
        }
        #expect(abs(scene.smokingSeconds - 2) < 1e-6)
    }

    @Test func wispPointsComeOutEvenly() {
        // 一秒 60 帧、50 个点：六帧里有一帧一个点都没有。点冒出来的时刻还是得匀（隔 1/wispRate 秒一个），
        // 不然一缕烟上隔一段就有一道缺口，看着是一串珠子
        var scene = RitualScene(tuning: tuning, seed: 3)
        scene.ignite(tuning: tuning)
        for _ in 0..<120 {
            scene.update(seconds: 1.0 / 60, tuning: tuning)
        }
        for stream in scene.smoke.wisps {
            #expect(stream.count > 90)
            for index in 1..<stream.count {
                let gap: Double = stream[index].te - stream[index - 1].te
                #expect(abs(gap - 1 / tuning.wispRate) < 1e-9)
            }
        }
    }

    @Test func aDragIsExhaledAsPuffs() {
        var scene = RitualScene(tuning: tuning, seed: 2)
        scene.ignite(tuning: tuning)
        // 点着时冒的小烟团这时候散完了
        run(&scene, seconds: 3, tuning: tuning)
        #expect(scene.smoke.puffs.isEmpty)
        _ = scene.takeEvents()

        scene.startInhale()
        run(&scene, seconds: 1, tuning: tuning)
        #expect(scene.isInhaling)
        scene.endInhale(tuning: tuning)
        #expect(!scene.isInhaling)
        #expect(scene.puffs == 1)
        #expect(scene.isExhaling)
        #expect(scene.takeEvents() == [.inhale, .exhale])

        // 吸了 1 秒：0.9 秒里一共吐 puffCount 团
        run(&scene, seconds: 1, tuning: tuning)
        #expect((44...45).contains(scene.smoke.puffs.count))
        #expect(!scene.isExhaling)
    }

    @Test func aShortTapIsNotADrag() {
        var scene = RitualScene(tuning: tuning, seed: 3)
        scene.ignite(tuning: tuning)
        scene.startInhale()
        run(&scene, seconds: 0.1, tuning: tuning)
        scene.endInhale(tuning: tuning)
        #expect(scene.puffs == 0)
        #expect(!scene.isExhaling)
    }

    @Test func holdingLongEnoughFillsUp() {
        var short = tuning
        short.inhaleMax = 1
        var scene = RitualScene(tuning: short, seed: 4)
        scene.ignite(tuning: short)
        _ = scene.takeEvents()
        scene.startInhale()
        run(&scene, seconds: 1.5, tuning: short)
        #expect(scene.inhaleIsFull)
        #expect(scene.inhaleSeconds == 1)
        #expect(scene.takeEvents() == [.inhale, .full])
    }

    @Test func longAshFallsByItself() {
        var scene = RitualScene(tuning: fast, seed: 5)
        scene.ignite(tuning: fast)
        _ = scene.takeEvents()

        var events: [RitualScene.Event] = []
        var frames = 0
        while events.isEmpty, frames < 1200 {
            scene.update(seconds: frame, tuning: fast)
            events = scene.takeEvents()
            frames += 1
        }
        #expect(events == [.ashFall])
        #expect(scene.cigarette.ashLength == 0)
        // 掉下来的是一整截，加四颗火星
        #expect(scene.smoke.debris.count == 5)
    }

    @Test func flickingDropsTheAsh() {
        var scene = RitualScene(tuning: fast, seed: 6)
        scene.ignite(tuning: fast)
        run(&scene, seconds: 2, tuning: fast)
        _ = scene.takeEvents()

        scene.dropAsh()
        #expect(scene.takeEvents() == [.ash])
        #expect(scene.cigarette.ashLength == 0)
        #expect(scene.kick == 1)

        // 刚弹完再弹：没有烟灰可掉
        scene.dropAsh()
        #expect(scene.takeEvents().isEmpty)
    }

    @Test func stubbingOutEndsTheRitual() {
        var scene = RitualScene(tuning: tuning, seed: 7)
        scene.ignite(tuning: tuning)
        scene.startInhale()
        run(&scene, seconds: 1, tuning: tuning)
        scene.endInhale(tuning: tuning)
        run(&scene, seconds: 2, tuning: tuning)

        scene.finish(.stub, tuning: tuning)
        #expect(scene.phase == .ending)
        #expect(scene.endStats?.puffs == 1)
        #expect(abs((scene.endStats?.seconds ?? 0) - 3) < 1e-6)

        run(&scene, seconds: 1.4, tuning: tuning)
        #expect(scene.phase == .done)
        #expect(scene.sink == 1)
        #expect(scene.cigarette.glow < 0.01)
        // 结束以后用时停在结束的那一刻
        #expect(abs(scene.smokingSeconds - 3) < 1e-6)

        // 换一根新的
        scene.reset(tuning: tuning)
        #expect(scene.phase == .ready)
        #expect(!scene.cigarette.isLit)
        #expect(scene.puffs == 0)
        #expect(scene.sink == 0)
        #expect(scene.endStats == nil)
    }

    @Test func burningDownEndsByItself() {
        var quick = fast
        quick.burnInhaleMul = 25
        var scene = RitualScene(tuning: quick, seed: 8)
        scene.ignite(tuning: quick)
        scene.startInhale()
        run(&scene, seconds: 1, tuning: quick)
        #expect(scene.phase == .ending)
        #expect(!scene.isInhaling)
        #expect(scene.takeEvents().contains(.stub))

        run(&scene, seconds: 1.4, tuning: quick)
        #expect(scene.phase == .done)
        // 烧完的不往下按
        #expect(scene.sink == 0)
    }

    @Test func smokeClearsAfterAWhile() {
        var scene = RitualScene(tuning: tuning, seed: 9)
        scene.ignite(tuning: tuning)
        run(&scene, seconds: 1, tuning: tuning)
        scene.blowRing()
        scene.finish(.stub, tuning: tuning)
        run(&scene, seconds: 2, tuning: tuning)
        scene.reset(tuning: tuning)
        #expect(scene.needsAnimation)
        // 最久的是细烟，不到 7 秒就散完
        run(&scene, seconds: 7, tuning: tuning)
        #expect(scene.smoke.isEmpty)
        #expect(!scene.needsAnimation)
    }

    // MARK: - 爆珠

    @Test func tappingTheFilterPopsTheCapsule() {
        var scene = RitualScene(tuning: tuning, seed: 10)
        #expect(scene.cigarette.hasCapsule)
        // 没点着也能捏
        scene.touchBegan(at: scene.capsulePosition)
        scene.touchEnded(tuning: tuning)
        #expect(scene.cigarette.isCapsulePopped)
        #expect(scene.takeEvents() == [.capsule])
        #expect(scene.capsuleFlash == 1)
        #expect(scene.needsAnimation)

        // 一根只能捏一次
        scene.touchBegan(at: scene.capsulePosition)
        scene.touchEnded(tuning: tuning)
        #expect(scene.takeEvents().isEmpty)

        // 烟慢慢变成薄荷色，变完画面就可以停下来
        run(&scene, seconds: 4, tuning: tuning)
        #expect(scene.mint > 0.99)
        #expect(scene.capsuleFlash < 0.01)
        #expect(!scene.needsAnimation)
    }

    @Test func afterThePopTheFilterInhalesLikeAnywhereElse() {
        var scene = RitualScene(tuning: tuning, seed: 11)
        scene.ignite(tuning: tuning)
        _ = scene.takeEvents()
        // 抽着的时候按一下滤嘴上的爆珠：松手的时候捏破，这一下不吸气
        scene.touchBegan(at: scene.capsulePosition)
        #expect(!scene.isInhaling)
        #expect(!scene.cigarette.isCapsulePopped)
        scene.touchEnded(tuning: tuning)
        #expect(scene.cigarette.isCapsulePopped)
        #expect(scene.takeEvents() == [.capsule])
        // 再按就是吸气
        scene.touchBegan(at: scene.capsulePosition)
        #expect(scene.isInhaling)
        scene.touchEnded(tuning: tuning)
    }

    @Test func touchingAwayFromTheFilterDoesNotPop() {
        var scene = RitualScene(tuning: tuning, seed: 12)
        scene.ignite(tuning: tuning)
        let capsule = scene.capsulePosition
        scene.touchBegan(at: Vec(x: capsule.x, y: capsule.y - RitualScene.capsuleReach - 4))
        #expect(!scene.cigarette.isCapsulePopped)
        #expect(scene.isInhaling)
    }

    @Test func aPlainCigaretteHasNoCapsule() {
        var plain = tuning
        plain.capsule = false
        var scene = RitualScene(tuning: plain, seed: 13)
        #expect(!scene.cigarette.hasCapsule)
        scene.ignite(tuning: plain)
        _ = scene.takeEvents()
        scene.touchBegan(at: scene.capsulePosition)
        #expect(scene.isInhaling)
        scene.popCapsule()
        #expect(!scene.cigarette.isCapsulePopped)
        run(&scene, seconds: 1, tuning: plain)
        #expect(scene.mint == 0)
    }

    @Test func aNewCigaretteHasAFreshCapsule() {
        var scene = RitualScene(tuning: tuning, seed: 14)
        scene.ignite(tuning: tuning)
        scene.popCapsule()
        run(&scene, seconds: 4, tuning: tuning)
        #expect(scene.mint > 0.99)

        // 掐灭以后换一根新的：爆珠又是好的，烟的颜色慢慢变回去
        scene.finish(.stub, tuning: tuning)
        run(&scene, seconds: 2, tuning: tuning)
        scene.reset(tuning: tuning)
        #expect(!scene.cigarette.isCapsulePopped)
        run(&scene, seconds: 4, tuning: tuning)
        #expect(scene.mint < 0.01)
    }

    // MARK: - 拖着烟挪位置

    @Test func theCigaretteCanBeDraggedBeforeLighting() {
        var scene = RitualScene(tuning: tuning, seed: 20)
        let before = scene.base
        // 抓着烟纸的中段往左上拖
        let grab = scene.point(0, -150)
        scene.touchBegan(at: grab)
        scene.touchMoved(to: Vec(x: grab.x - 40, y: grab.y - 60), tuning: tuning)
        scene.touchEnded(tuning: tuning)
        #expect(abs(scene.base.x - (before.x - 40)) < 1e-9)
        #expect(abs(scene.base.y - (before.y - 60)) < 1e-9)
        #expect(abs(scene.place.x + 40) < 1e-9)
        #expect(abs(scene.place.y + 60) < 1e-9)
        #expect(scene.takeEvents().isEmpty)
        #expect(!scene.cigarette.isCapsulePopped)

        // 换一根新的还在那；也可以直接摆回去
        scene.reset(tuning: tuning)
        #expect(abs(scene.base.x - (before.x - 40)) < 1e-9)
        scene.placeCigarette(Vec(x: 0, y: 0))
        #expect(scene.base == before)
    }

    @Test func theCigaretteStaysOnScreen() {
        var scene = RitualScene(tuning: tuning, seed: 21)
        let grab = scene.point(0, -150)
        scene.touchBegan(at: grab)
        scene.touchMoved(to: Vec(x: -900, y: -900), tuning: tuning)
        // 烟头还在画面里，没顶到上面的数字
        #expect(scene.tipPosition.x >= 10)
        #expect(scene.tipPosition.y >= 90)
        scene.touchMoved(to: Vec(x: 900, y: 9000), tuning: tuning)
        // 滤嘴也没出右边、没压住按钮
        #expect(scene.base.x <= Stage.width - 20)
        #expect(scene.base.y <= scene.stage.floor - 80)
        scene.touchEnded(tuning: tuning)
    }

    @Test func draggingByTheFilterDoesNotPopTheCapsule() {
        var scene = RitualScene(tuning: tuning, seed: 22)
        let before = scene.base
        let grab = scene.capsulePosition
        scene.touchBegan(at: grab)
        scene.touchMoved(to: Vec(x: grab.x - 20, y: grab.y - 20), tuning: tuning)
        scene.touchEnded(tuning: tuning)
        #expect(!scene.cigarette.isCapsulePopped)
        #expect(abs(scene.base.x - (before.x - 20)) < 1e-9)
        #expect(scene.takeEvents().isEmpty)
    }

    @Test func aQuickDragWhileSmokingMovesTheCigaretteWithoutAPuff() {
        var scene = RitualScene(tuning: tuning, seed: 23)
        scene.ignite(tuning: tuning)
        let before = scene.base
        let grab = scene.point(0, -120)
        scene.touchBegan(at: grab)
        #expect(scene.isInhaling)
        run(&scene, seconds: 0.1, tuning: tuning)
        scene.touchMoved(to: Vec(x: grab.x - 30, y: grab.y), tuning: tuning)
        #expect(!scene.isInhaling)
        scene.touchMoved(to: Vec(x: grab.x - 50, y: grab.y - 10), tuning: tuning)
        scene.touchEnded(tuning: tuning)
        #expect(scene.puffs == 0)
        #expect(!scene.isExhaling)
        #expect(abs(scene.base.x - (before.x - 50)) < 1e-9)
        #expect(abs(scene.base.y - (before.y - 10)) < 1e-9)
    }

    @Test func holdingStillThenMovingIsStillAnInhale() {
        var scene = RitualScene(tuning: tuning, seed: 24)
        scene.ignite(tuning: tuning)
        let before = scene.base
        let grab = scene.point(0, -120)
        scene.touchBegan(at: grab)
        run(&scene, seconds: 0.6, tuning: tuning)
        scene.touchMoved(to: Vec(x: grab.x - 30, y: grab.y), tuning: tuning)
        #expect(scene.isInhaling)
        scene.touchEnded(tuning: tuning)
        #expect(scene.puffs == 1)
        #expect(scene.base == before)
    }

    @Test func draggingTheCigaretteLeavesTheLighterAlone() {
        var scene = RitualScene(tuning: tuning, seed: 25)
        let rest = scene.lighterRest
        let grab = scene.point(0, -150)
        scene.touchBegan(at: grab)
        scene.touchMoved(to: Vec(x: grab.x - 40, y: grab.y - 40), tuning: tuning)
        run(&scene, seconds: 0.5, tuning: tuning)
        scene.touchEnded(tuning: tuning)
        #expect(scene.lighter.x == rest.x)
        #expect(scene.lighter.y == rest.y)
        #expect(!scene.lighter.wantsOpen)
    }
}

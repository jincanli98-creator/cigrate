import Foundation
import Testing
@testable import CigrateCore

struct WindTests {
    private let frame = 1.0 / 60

    /// 手指 0.3 秒里从左往右划一道（从 (80, 420) 到 (300, 400)），一帧一帧地算。
    private func stroke(_ wind: inout Wind) {
        for step in 0..<18 {
            let from = Double(step) / 18, to = Double(step + 1) / 18
            wind.sweep(from: Vec(x: 80 + 220 * from, y: 420 - 20 * from),
                       to: Vec(x: 80 + 220 * to, y: 420 - 20 * to),
                       seconds: frame, radius: 48, grip: 0.8)
            wind.update(seconds: frame, settle: 1.3)
        }
    }

    @Test func stillAirStaysStill() {
        var wind = Wind()
        #expect(wind.isCalm)
        wind.update(seconds: frame, settle: 1.3)
        #expect(wind.isCalm)
        #expect(wind.velocity(at: Vec(x: 200, y: 400)) == Vec(x: 0, y: 0))
        // 手指没怎么动不算搅
        wind.sweep(from: Vec(x: 200, y: 400), to: Vec(x: 200.1, y: 400), seconds: frame, radius: 48, grip: 0.8)
        #expect(wind.isCalm)
    }

    @Test func aStrokeDragsTheAirAlong() {
        var wind = Wind()
        stroke(&wind)
        #expect(!wind.isCalm)
        // 划过的地方，空气跟着手指往右走
        #expect(wind.velocity(at: Vec(x: 200, y: 410)).x > 300)
        // 手指前面的空气也被推着走
        #expect(wind.velocity(at: Vec(x: 340, y: 400)).x > 100)
        // 离得远的地方几乎没动
        let far = wind.velocity(at: Vec(x: 200, y: 80))
        #expect(abs(far.x) < 40)
        #expect(abs(far.y) < 40)
    }

    @Test func theAirCurlsInBehindAStroke() {
        var wind = Wind()
        stroke(&wind)
        // 划过去以后两边的空气往中间补：上面的往下走，下面的往上走
        #expect(wind.velocity(at: Vec(x: 200, y: 350)).y > 10)
        #expect(wind.velocity(at: Vec(x: 200, y: 470)).y < -10)
    }

    @Test func airDoesNotPileUp() {
        var wind = Wind()
        for step in 0..<6 {
            let x = 80 + Double(step) * 12
            wind.sweep(from: Vec(x: x, y: 420), to: Vec(x: x + 12, y: 420), seconds: frame, radius: 48, grip: 0.8)
        }
        let before = wind.squeezing
        #expect(before > 0)
        wind.update(seconds: frame, settle: 1.3)
        #expect(wind.squeezing < before * 0.5)
    }

    @Test func theWindDiesDown() {
        var wind = Wind()
        stroke(&wind)
        let fresh = wind.peak
        for _ in 0..<60 {
            wind.update(seconds: frame, settle: 1.3)
        }
        #expect(wind.peak < fresh * 0.5)
        for _ in 0..<(8 * 60) {
            wind.update(seconds: frame, settle: 1.3)
        }
        #expect(wind.isCalm)
        #expect(wind.velocity(at: Vec(x: 200, y: 410)) == Vec(x: 0, y: 0))
    }

    @Test func aJetBlowsWhereItIsAimed() {
        var wind = Wind()
        // 从屏幕底下往上吹一秒
        for _ in 0..<60 {
            wind.jet(from: Vec(x: 195, y: 870), direction: Vec(x: 0, y: -1), speed: 520, reach: 630, width: 36,
                     spread: 0.22, seconds: frame)
            wind.update(seconds: frame, settle: 1.3)
        }
        let middle = wind.velocity(at: Vec(x: 195, y: 500))
        #expect(middle.y < -80)
        #expect(abs(middle.x) < 40)
        // 吹不到的地方（最顶上的角落）没什么风
        let corner = wind.velocity(at: Vec(x: 20, y: 30))
        #expect(abs(corner.y) < 40)
    }

    @Test func wildStirringStaysBounded() {
        var wind = Wind()
        var dice = SeededRandom(seed: 1)
        var at = Vec(x: 195, y: 400)
        var top = 0.0
        for _ in 0..<300 {
            let next = Vec(x: Noise.clamp(at.x + dice.range(-40, 40), 0, 390),
                           y: Noise.clamp(at.y + dice.range(-40, 40), 0, 844))
            wind.sweep(from: at, to: next, seconds: frame, radius: 48, grip: 0.8)
            wind.update(seconds: frame, settle: 1.3)
            at = next
            top = max(top, wind.peak)
        }
        #expect(top.isFinite)
        #expect(top > 100)
        #expect(top <= Wind.fastest * 1.5)
    }
}

/// 用身体来抽：手指搅烟、对着手机吹气、贴近嘴边吸、甩手机。
struct BodyControlTests {
    private let tuning = Tuning()
    private let frame = 1.0 / 60

    private func run(_ scene: inout RitualScene, seconds: Double, tuning: Tuning) {
        for _ in 0..<Int((seconds / frame).rounded()) {
            scene.update(seconds: frame, tuning: tuning)
        }
    }

    /// 手指 0.3 秒里从 from 横着划到 to。
    private func swipe(_ scene: inout RitualScene, from: Vec, to: Vec, tuning: Tuning) {
        scene.touchBegan(at: from)
        for step in 1...18 {
            let share = Double(step) / 18
            scene.touchMoved(to: Vec(x: from.x + (to.x - from.x) * share, y: from.y + (to.y - from.y) * share),
                             tuning: tuning)
            scene.update(seconds: frame, tuning: tuning)
        }
        scene.touchEnded(tuning: tuning)
    }

    @Test func aSwipeStirsTheSmokeWithoutAPuff() {
        var scene = RitualScene(tuning: tuning, seed: 21)
        scene.ignite(tuning: tuning)
        run(&scene, seconds: 3, tuning: tuning)
        #expect(scene.wind.isCalm)
        let ember = scene.emberPosition
        var drift = 0.0
        for point in scene.smoke.wisps[1] {
            drift = max(drift, abs(point.dr))
        }
        #expect(drift == 0)

        // 从细烟的左边划到右边
        swipe(&scene, from: Vec(x: ember.x - 120, y: ember.y - 70), to: Vec(x: ember.x + 120, y: ember.y - 70),
              tuning: tuning)
        #expect(!scene.wind.isCalm)
        // 划过去不算吸了一口
        #expect(!scene.isInhaling)
        #expect(scene.puffs == 0)
        #expect(!scene.takeEvents().contains(.exhale))
        // 细烟被带偏了
        run(&scene, seconds: 0.3, tuning: tuning)
        for point in scene.smoke.wisps[1] {
            drift = max(drift, abs(point.dr))
        }
        #expect(drift > 5)
        #expect(scene.needsAnimation)
    }

    @Test func swipingBeforeLightingOnlyMovesTheAir() {
        var scene = RitualScene(tuning: tuning, seed: 22)
        #expect(!scene.needsAnimation)
        swipe(&scene, from: Vec(x: 40, y: 200), to: Vec(x: 330, y: 220), tuning: tuning)
        #expect(scene.phase == .ready)
        #expect(scene.takeEvents().isEmpty)
        #expect(!scene.wind.isCalm)
        // 风停了，画面也停下来
        run(&scene, seconds: 9, tuning: tuning)
        #expect(scene.wind.isCalm)
        #expect(!scene.needsAnimation)
    }

    @Test func aDraftPutsOutTheFlame() {
        var sure = Tuning()
        sure.igniteChance = 1
        var scene = RitualScene(tuning: sure, seed: 23)
        scene.setLid(open: true)
        run(&scene, seconds: 0.6, tuning: sure)
        scene.strike(tuning: sure)
        run(&scene, seconds: 0.4, tuning: sure)
        #expect(scene.lighter.isLit)

        // 手指贴着火苗扇过去
        let lighter = scene.lighter
        swipe(&scene, from: Vec(x: lighter.x - 100, y: lighter.y - 81),
              to: Vec(x: lighter.x + 100, y: lighter.y - 81), tuning: sure)
        run(&scene, seconds: 0.3, tuning: sure)
        #expect(!scene.lighter.isLit)
        // 盖子还开着，可以再搓
        #expect(scene.lighter.wantsOpen)
    }

    @Test func heldSmokeWaitsForABlow() {
        var scene = RitualScene(tuning: tuning, seed: 24)
        scene.listensForBlow = true
        scene.ignite(tuning: tuning)
        run(&scene, seconds: 3, tuning: tuning)
        _ = scene.takeEvents()

        scene.startInhale()
        run(&scene, seconds: 1, tuning: tuning)
        scene.endInhale(tuning: tuning)
        #expect(scene.puffs == 1)
        #expect(scene.isHolding)
        #expect(!scene.isExhaling)
        #expect(scene.takeEvents() == [.inhale])
        // 没吹：烟还含着
        run(&scene, seconds: 0.5, tuning: tuning)
        #expect(scene.smoke.puffs.isEmpty)

        // 吹了：吸了 1 秒的那 puffCount 团都出来，而且有一股风
        scene.blow = 0.8
        run(&scene, seconds: 1, tuning: tuning)
        #expect(scene.takeEvents() == [.blow])
        let blown = scene.smoke.puffs.count
        #expect((44...45).contains(blown))
        #expect(!scene.isHolding)
        #expect(!scene.wind.isCalm)
        // 接着吹也不会再多出烟来
        run(&scene, seconds: 0.5, tuning: tuning)
        #expect(scene.smoke.puffs.count == blown)
    }

    @Test func heldSmokeStaysUntilItIsLetOut() {
        var scene = RitualScene(tuning: tuning, seed: 25)
        scene.listensForBlow = true
        scene.ignite(tuning: tuning)
        run(&scene, seconds: 3, tuning: tuning)
        scene.startInhale()
        run(&scene, seconds: 1, tuning: tuning)
        scene.endInhale(tuning: tuning)
        _ = scene.takeEvents()

        // 一下都不吹：过了早先自己吐的那两秒半，还含着
        run(&scene, seconds: 2.6, tuning: tuning)
        #expect(scene.isHolding)
        #expect(scene.takeEvents().isEmpty)
        // 再等也一样：不吹就不吐，只是该提醒了
        run(&scene, seconds: RitualScene.blowReminder, tuning: tuning)
        #expect(scene.isHolding)
        #expect(scene.blowIsOverdue)
        let waited = scene.takeEvents()
        #expect(!waited.contains(.exhale))
        #expect(!waited.contains(.blow))
        // 点一下屏幕：照平常那样吐出来，这一下不算吸气，口数也不多算
        scene.touchBegan(at: Vec(x: 60, y: 200))
        #expect(!scene.isHolding)
        #expect(!scene.isInhaling)
        #expect(scene.takeEvents() == [.exhale])
        scene.touchEnded(tuning: tuning)
        run(&scene, seconds: 1.2, tuning: tuning)
        #expect(scene.smoke.puffs.count >= 44)
        #expect(scene.puffs == 1)
    }

    @Test func aHalfBlownPuffFinishesByItself() {
        var scene = RitualScene(tuning: tuning, seed: 27)
        scene.listensForBlow = true
        scene.ignite(tuning: tuning)
        run(&scene, seconds: 3, tuning: tuning)
        scene.startInhale()
        run(&scene, seconds: 1, tuning: tuning)
        scene.endInhale(tuning: tuning)
        // 吹了一下就停：出来一部分。用中等的劲：使劲吹的散得快，等不到后面数的时候头几团就没了
        run(&scene, seconds: 0.3, tuning: tuning)
        scene.blow = 0.45
        run(&scene, seconds: 0.2, tuning: tuning)
        scene.blow = 0
        let partly = scene.smoke.puffs.count
        #expect(partly > 0 && partly < 30)
        #expect(!scene.isHolding)
        _ = scene.takeEvents()
        // 还没隔够 holdBreath：剩下的还含着，没有多出烟来
        run(&scene, seconds: tuning.holdBreath - 0.3, tuning: tuning)
        #expect(scene.smoke.puffs.count == partly)
        #expect(!scene.takeEvents().contains(.exhale))
        // 隔够了：剩下的自己吐完（头几团还没散，数得出来多了一大半）
        run(&scene, seconds: 0.4, tuning: tuning)
        #expect(scene.takeEvents().contains(.exhale))
        run(&scene, seconds: 0.7, tuning: tuning)
        #expect(scene.smoke.puffs.count > partly + 15)
    }

    @Test func aBlowRightAfterLettingGoCounts() {
        var scene = RitualScene(tuning: tuning, seed: 30)
        scene.listensForBlow = true
        scene.ignite(tuning: tuning)
        run(&scene, seconds: 3, tuning: tuning)
        #expect(!scene.isDeafToBlow)
        scene.startInhale()
        // 吸着的时候不听：手机在震，麦克风的读数不能信
        scene.blow = 0.6
        run(&scene, seconds: 1, tuning: tuning)
        #expect(scene.isDeafToBlow)
        scene.endInhale(tuning: tuning)
        _ = scene.takeEvents()
        // 松手就接着吹。刚松口的那一小会儿还不听（震动的余音）：烟还含着
        #expect(scene.isDeafToBlow)
        run(&scene, seconds: RitualScene.deafAfterInhale - 0.05, tuning: tuning)
        #expect(scene.isHolding)
        #expect(scene.smoke.puffs.isEmpty)
        // 过了那一小会儿，这一口照算：不用先停下来再吹一次
        run(&scene, seconds: 0.3, tuning: tuning)
        #expect(!scene.isDeafToBlow)
        #expect(!scene.isHolding)
        #expect(scene.takeEvents() == [.blow])
        #expect(!scene.smoke.puffs.isEmpty)
    }

    @Test func blowingWithNothingHeldIsJustWind() {
        var scene = RitualScene(tuning: tuning, seed: 26)
        scene.listensForBlow = true
        scene.ignite(tuning: tuning)
        run(&scene, seconds: 3, tuning: tuning)
        _ = scene.takeEvents()
        scene.blow = 1
        run(&scene, seconds: 0.5, tuning: tuning)
        #expect(scene.smoke.puffs.isEmpty)
        #expect(scene.takeEvents().isEmpty)
        #expect(!scene.wind.isCalm)
        #expect(scene.puffs == 0)
    }

    @Test func bringingThePhoneToTheLipsInhales() {
        var scene = RitualScene(tuning: tuning, seed: 27)
        // 没点着的时候贴到嘴边：什么都不做
        scene.lips(near: true, tuning: tuning)
        #expect(!scene.isInhaling)
        scene.lips(near: false, tuning: tuning)

        scene.ignite(tuning: tuning)
        run(&scene, seconds: 1, tuning: tuning)
        _ = scene.takeEvents()
        scene.lips(near: true, tuning: tuning)
        #expect(scene.isInhaling)
        #expect(scene.isAtLips)
        run(&scene, seconds: 1, tuning: tuning)
        scene.lips(near: false, tuning: tuning)
        #expect(!scene.isInhaling)
        #expect(!scene.isAtLips)
        #expect(scene.puffs == 1)
        #expect(scene.takeEvents() == [.inhale, .exhale])
    }

    @Test func aCoveredSensorLetsGoByItself() {
        var scene = RitualScene(tuning: tuning, seed: 28)
        scene.ignite(tuning: tuning)
        run(&scene, seconds: 1, tuning: tuning)
        scene.lips(near: true, tuning: tuning)
        // 手机扣在桌上：吸满（3 秒）以后再过一秒半自己松口，不会一直烧下去
        run(&scene, seconds: tuning.inhaleMax + 1.4, tuning: tuning)
        #expect(scene.isInhaling)
        run(&scene, seconds: 0.3, tuning: tuning)
        #expect(!scene.isInhaling)
        #expect(!scene.isAtLips)
        #expect(scene.puffs == 1)
        // 拿开的那一下不会再算一口
        scene.lips(near: false, tuning: tuning)
        #expect(scene.puffs == 1)
    }

    @Test func aFlickFlipsTheLidOrDropsTheAsh() {
        var fast = Tuning()
        fast.timeScale = 20
        var scene = RitualScene(tuning: fast, seed: 29)
        scene.flick()
        #expect(scene.lighter.wantsOpen)
        #expect(scene.takeEvents() == [.lidOpen])
        scene.flick()
        #expect(!scene.lighter.wantsOpen)
        _ = scene.takeEvents()

        scene.ignite(tuning: fast)
        run(&scene, seconds: 2, tuning: fast)
        _ = scene.takeEvents()
        scene.flick()
        #expect(scene.takeEvents() == [.ash])
        #expect(scene.cigarette.ashLength == 0)
    }

    @Test func everyBackdropHasAName() {
        // 选的场景跟着配方走，存下来的名字读得回来
        for backdrop in Backdrop.allCases {
            var loadout = Loadout()
            loadout.backdrop = backdrop
            #expect(loadout.recipe(from: Tuning()).backdrop == backdrop)
            #expect(Backdrop(rawValue: backdrop.rawValue) == backdrop)
        }
        #expect(Tuning().backdrop == .dark)
    }
}

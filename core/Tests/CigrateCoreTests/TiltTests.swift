import Foundation
import Testing
@testable import CigrateCore

/// 手机歪了以后，画面里的东西还照真的重力走：火苗和烟朝上，烟灰和火星朝下，塑料打火机里的液面找平。
/// 竖直拿着（tilt 是 0）的时候跟原型一模一样，那一头由别的测试管着。
struct TiltTests {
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

    /// 用这一类打火机（它的第一种外壳）、一打就着的配方。
    private func recipe(_ kind: LighterKind) -> Tuning {
        var loadout = Loadout()
        loadout.skin = kind.skins[0]
        var tuning = loadout.recipe(from: Tuning())
        tuning.igniteChance = 1
        return tuning
    }

    @Test func theTiltEasesInAndSettles() {
        let tuning = Tuning()
        var scene = RitualScene(tuning: tuning, seed: 1)
        #expect(scene.tilt == 0)
        #expect(!scene.needsAnimation)

        // 手机歪了：画面停着也得动起来
        scene.tiltTarget = 0.5
        #expect(scene.needsAnimation)
        scene.update(seconds: frame, tuning: tuning)
        #expect(scene.tilt > 0 && scene.tilt < 0.5)
        #expect(scene.lighter.tilt == scene.tilt)

        // 跟到了就停在那，画面可以再停下来
        run(&scene, seconds: 1.5, tuning: tuning)
        #expect(scene.tilt == 0.5)
        #expect(!scene.needsAnimation)

        // 回正
        scene.tiltTarget = 0
        #expect(scene.needsAnimation)
        run(&scene, seconds: 1.5, tuning: tuning)
        #expect(scene.tilt == 0)
        #expect(!scene.needsAnimation)
    }

    @Test func theTiltIsCappedAndCanBeTurnedDown() {
        let tuning = Tuning()
        var scene = RitualScene(tuning: tuning, seed: 2)
        // 倒过来拿：只算到八十多度
        scene.tiltTarget = 3
        run(&scene, seconds: 2, tuning: tuning)
        #expect(scene.tilt == RitualScene.steepest)
        scene.tiltTarget = -3
        run(&scene, seconds: 2, tuning: tuning)
        #expect(scene.tilt == -RitualScene.steepest)

        // 配方里说只跟一半
        var half = tuning
        half.tiltFollow = 0.5
        var gentle = RitualScene(tuning: half, seed: 2)
        gentle.tiltTarget = 1
        run(&gentle, seconds: 2, tuning: half)
        #expect(gentle.tilt == 0.5)

        // 不跟：就是原型
        var off = tuning
        off.tiltFollow = 0
        var still = RitualScene(tuning: off, seed: 2)
        still.tiltTarget = 1
        run(&still, seconds: 2, tuning: off)
        #expect(still.tilt == 0)
    }

    @Test func smokeRisesTowardsTheRealUp() {
        let tuning = Tuning()
        var upright = RitualScene(tuning: tuning, seed: 5), leaning = RitualScene(tuning: tuning, seed: 5)
        // 右边低：真的「上」偏向屏幕左边
        leaning.tiltTarget = 0.6
        upright.ignite(tuning: tuning)
        leaning.ignite(tuning: tuning)
        run(&upright, seconds: 3, tuning: tuning)
        run(&leaning, seconds: 3, tuning: tuning)

        // 同一刻冒出来的同一个点：歪着的那一边往左飘走了，竖着升得没那么高
        let straight = upright.smoke.wisps[1], bent = leaning.smoke.wisps[1]
        #expect(straight.count == bent.count)
        #expect(straight[0].dr == 0)
        #expect(bent[0].dr < -60)
        #expect(bent[0].y > straight[0].y + 10)

        // 往左歪就往右飘
        var other = RitualScene(tuning: tuning, seed: 5)
        other.tiltTarget = -0.6
        other.ignite(tuning: tuning)
        run(&other, seconds: 3, tuning: tuning)
        #expect(other.smoke.wisps[1][0].dr > 60)
    }

    @Test func exhaledSmokeSlidesUphill() {
        let tuning = Tuning()
        var upright = RitualScene(tuning: tuning, seed: 8), leaning = RitualScene(tuning: tuning, seed: 8)
        leaning.tiltTarget = 0.6
        for index in 0..<2 {
            var scene = index == 0 ? upright : leaning
            scene.ignite(tuning: tuning)
            run(&scene, seconds: 3, tuning: tuning)
            scene.startInhale()
            run(&scene, seconds: 1, tuning: tuning)
            scene.endInhale(tuning: tuning)
            run(&scene, seconds: 3, tuning: tuning)
            if index == 0 {
                upright = scene
            } else {
                leaning = scene
            }
        }
        // 同样的一口烟（同一个编号，喷出来的时候一模一样）：歪着的那一边整团往左滑了
        #expect(upright.smoke.puffs.count == leaning.smoke.puffs.count)
        #expect(!upright.smoke.puffs.isEmpty)
        let straight = upright.smoke.puffs.reduce(0) { $0 + $1.x } / Double(upright.smoke.puffs.count)
        let bent = leaning.smoke.puffs.reduce(0) { $0 + $1.x } / Double(leaning.smoke.puffs.count)
        #expect(bent < straight - 20)
    }

    @Test func ashFallsTheWayGravityPoints() {
        var chunks: [Debris] = []
        for tilt in [0, 0.7] {
            var scene = RitualScene(tuning: fast, seed: 6)
            scene.tiltTarget = tilt
            scene.ignite(tuning: fast)
            run(&scene, seconds: 2, tuning: fast)
            scene.dropAsh()
            run(&scene, seconds: 0.1, tuning: fast)
            if let chunk = scene.smoke.debris.first(where: { $0.kind == .chunk }) {
                chunks.append(chunk)
            }
        }
        #expect(chunks.count == 2)
        guard chunks.count == 2 else { return }
        // 右边低：烟灰往右下掉，竖着掉得没那么快
        #expect(chunks[1].vx > chunks[0].vx + 30)
        #expect(chunks[1].vy < chunks[0].vy - 10)
    }

    @Test func aHangingAshDropsEarly() {
        // 没烟灰可掉以前要多少帧
        func framesUntilTheAshFalls(tilt: Double) -> Int {
            var scene = RitualScene(tuning: fast, seed: 7)
            scene.tiltTarget = tilt
            scene.ignite(tuning: fast)
            _ = scene.takeEvents()
            var frames = 0
            while frames < 1500 {
                scene.update(seconds: frame, tuning: fast)
                frames += 1
                if scene.takeEvents().contains(.ashFall) {
                    break
                }
            }
            return frames
        }

        var scene = RitualScene(tuning: fast, seed: 7)
        #expect(scene.ashHold == 1)
        // 往左歪过八十度：烟头朝下，烟灰挂不住
        scene.tiltTarget = -1.4
        run(&scene, seconds: 1.5, tuning: fast)
        #expect(scene.ashHold < 0.5)
        // 往右歪：烟头翘得更高，照常
        scene.tiltTarget = 1.4
        run(&scene, seconds: 1.5, tuning: fast)
        #expect(scene.ashHold == 1)

        let usual = framesUntilTheAshFalls(tilt: 0)
        let hanging = framesUntilTheAshFalls(tilt: -1.4)
        #expect(usual < 1500)
        #expect(Double(hanging) < Double(usual) * 0.75)
    }

    @Test func theFlameStandsUp() {
        let tuning = Tuning()
        var lighter = Lighter(at: Vec(x: 100, y: 400))
        #expect(lighter.flameTurn == 0)
        #expect(lighter.flameLean(tuning: tuning) == 0)
        let base = lighter.flameBase
        #expect(lighter.heatSpot(tuning: tuning) == Vec(x: base.x, y: base.y - tuning.flameHeight * 0.5))

        // 右边低：整个火苗绕着根转过去，尖倒向左边；它自己被风吹歪多少不变
        lighter.tilt = 0.5
        #expect(lighter.flameTurn == 0.5)
        #expect(lighter.flameLean(tuning: tuning) == 0)
        // 最好点的地方跟着转到左上，离火苗的根还是半个火苗那么远
        let spot = lighter.heatSpot(tuning: tuning)
        #expect(spot.x < base.x - 10 && spot.y < base.y)
        let dx: Double = spot.x - base.x, dy: Double = spot.y - base.y
        #expect(abs((dx * dx + dy * dy).squareRoot() - tuning.flameHeight * 0.5) < 1e-9)

        // 喷火是气压冲出来的，只偏一点；电弧不管；火柴照实跟着（不会比手机歪的还多）
        var torch = Lighter(at: Vec(x: 100, y: 400), spec: LighterKind.torch.spec)
        torch.tilt = 0.5
        #expect(torch.flameTurn > 0 && torch.flameTurn < 0.2)
        var arc = Lighter(at: Vec(x: 100, y: 400), spec: LighterKind.arc.spec)
        arc.tilt = 0.5
        #expect(arc.flameTurn == 0)
        #expect(arc.heatSpot(tuning: tuning) == arc.flameBase)
        var match = Lighter(at: Vec(x: 100, y: 400), spec: LighterKind.match.spec)
        match.tilt = 0.5
        #expect(match.flameTurn == 0.5)
    }

    @Test func theCigaretteLightsInTheTiltedFlame() {
        var tuning = Tuning()
        tuning.igniteChance = 1
        var random = SeededRandom(seed: 3)
        var lighter = Lighter(at: Vec(x: 100, y: 400))
        let opened = lighter.setLid(open: true)
        #expect(opened)
        for _ in 0..<30 {
            lighter.update(seconds: frame, rest: Vec(x: 100, y: 400), held: true)
        }
        let struck = lighter.strike(now: 1, tuning: tuning, random: &random)
        #expect(struck == .caught)
        let base = lighter.flameBase
        let upright = Vec(x: base.x, y: base.y - tuning.flameHeight * 0.5)
        #expect(lighter.heats(upright, tuning: tuning))

        // 歪得厉害：火苗几乎横过来了，原来那个地方烤不着，偏过去的地方才烤得着
        lighter.tilt = 1.2
        #expect(!lighter.heats(upright, tuning: tuning))
        #expect(lighter.heats(lighter.heatSpot(tuning: tuning), tuning: tuning))
    }

    @Test func sparksFallTheWayGravityPoints() {
        var tuning = Tuning()
        tuning.igniteChance = 0
        var sideways: [Double] = []
        for tilt in [0, 0.8] {
            var random = SeededRandom(seed: 4)
            var lighter = Lighter(at: Vec(x: 100, y: 400))
            lighter.tilt = tilt
            _ = lighter.setLid(open: true)
            for _ in 0..<30 {
                lighter.update(seconds: frame, rest: Vec(x: 100, y: 400), held: true)
            }
            _ = lighter.strike(now: 1, tuning: tuning, random: &random)
            #expect(!lighter.sparks.isEmpty)
            for _ in 0..<5 {
                lighter.update(seconds: frame, rest: Vec(x: 100, y: 400), held: true)
            }
            sideways.append(lighter.sparks.reduce(0) { $0 + $1.vx } / Double(max(lighter.sparks.count, 1)))
        }
        // 同一把火星：右边低的时候，往右多带了一份速度
        #expect(sideways[1] > sideways[0] + 20)
    }

    @Test func theLiquidFindsItsLevel() {
        let tuning = recipe(.plastic)
        var scene = RitualScene(tuning: tuning, seed: 9)
        #expect(scene.lighter.spec.body == .plastic)
        #expect(scene.lighter.slosh == 0)

        // 手机歪了：液体往低的那边流，晃几下，液面停在跟手机歪的一样多的地方（在屏幕上看是斜的，其实是平的）
        scene.tiltTarget = 0.4
        run(&scene, seconds: 0.4, tuning: tuning)
        #expect(scene.needsAnimation)
        run(&scene, seconds: 7, tuning: tuning)
        #expect(scene.lighter.sloshRest == 0.4)
        #expect(abs(scene.lighter.slosh - 0.4) < 0.002)
        #expect(!scene.needsAnimation)

        // 别的打火机里没有液体
        var flip = RitualScene(tuning: Tuning(), seed: 9)
        flip.tiltTarget = 0.4
        run(&flip, seconds: 2, tuning: Tuning())
        #expect(flip.lighter.slosh == 0)
        #expect(flip.lighter.sloshRest == 0)
    }
}

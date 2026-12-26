import Foundation
import Testing
@testable import CigrateCore

/// 每个地方自己的风（Air、Breeze），和它在画面里的样子：烟被吹歪、火苗偏、天台上打在烟头上的雨滴、飞机颠一下。
struct BreezeTests {
    private let frame = 1.0 / 60

    private func recipe(_ place: Backdrop) -> Tuning {
        var tuning = Tuning()
        tuning.backdrop = place
        return tuning
    }

    private func run(_ scene: inout RitualScene, seconds: Double, tuning: Tuning) {
        for _ in 0..<Int((seconds / frame).rounded()) {
            scene.update(seconds: frame, tuning: tuning)
        }
    }

    // MARK: - 每个地方不一样

    @Test func everyPlaceHasItsOwnAir() {
        let places = Backdrop.allCases
        for (index, place) in places.enumerated() {
            for other in places.dropFirst(index + 1) {
                #expect(place.air != other.air, "\(place) \(other)")
            }
        }
        // 暗处就是原型那样：什么都没有
        #expect(Backdrop.dark.air == Air())
        for second in 0..<60 {
            #expect(Breeze(place: .dark, side: -1, seed: 12).draft(at: Double(second)) == Draft())
        }
    }

    /// 天台正来着大风的时候换到暗处：风停下来以前画面不能停，不然那阵风（还有风声）就卡在半路上。
    @Test func movingIndoorsLetsTheWindDieDown() {
        let roof = recipe(.rooftop), dark = recipe(.dark)
        var scene = RitualScene(tuning: roof, seed: 3)
        var waited = 0.0
        while scene.draft.gust < 0.5, waited < 60 {
            scene.update(seconds: frame, tuning: roof)
            waited += frame
        }
        #expect(scene.draft.gust >= 0.5)
        scene.reset(tuning: dark)
        #expect(scene.needsAnimation)
        run(&scene, seconds: 4, tuning: dark)
        #expect(scene.draft == Draft())
        #expect(!scene.needsAnimation)
    }

    @Test func theDarkIsStillThePrototype() {
        // 暗处：场景的风开着、关着，算出来的一模一样
        var still = recipe(.dark)
        still.breeze = 0
        let lively = recipe(.dark)
        var first = RitualScene(tuning: lively, seed: 5), second = RitualScene(tuning: still, seed: 5)
        for scene in 0..<2 {
            let tuning = scene == 0 ? lively : still
            var one = scene == 0 ? first : second
            one.ignite(tuning: tuning)
            run(&one, seconds: 3, tuning: tuning)
            // 没人动它的时候，烟一点都不歪（吐气带起来的那股气流是另一回事）
            #expect(one.smoke.wisps.allSatisfy { $0.allSatisfy { $0.dr == 0 } })
            one.startInhale()
            run(&one, seconds: 1, tuning: tuning)
            one.endInhale(tuning: tuning)
            run(&one, seconds: 2, tuning: tuning)
            if scene == 0 {
                first = one
            } else {
                second = one
            }
        }
        #expect(first.draft == Draft())
        #expect(first.cigarette == second.cigarette)
        #expect(first.smoke.puffs.count == second.smoke.puffs.count)
        for (a, b) in zip(first.smoke.puffs, second.smoke.puffs) {
            #expect(a.x == b.x && a.y == b.y)
        }
        for stream in 0..<3 {
            for (a, b) in zip(first.smoke.wisps[stream], second.smoke.wisps[stream]) {
                #expect(a.y == b.y && a.dr == b.dr)
            }
        }
    }

    // MARK: - 风本身

    @Test func gustsComeAndGo() {
        let breeze = Breeze(place: .rooftop, side: 1, seed: 77)
        let air = Backdrop.rooftop.air
        var strongest = 0.0, blowing = 0, starts = 0, was = 0.0
        let steps = Int(180 * 60)
        for step in 0..<steps {
            let now = breeze.gust(at: Double(step) / 60)
            #expect(now >= 0 && now <= 1)
            // 不是一下子就来、一下子就没的
            #expect(abs(now - was) < 0.05)
            strongest = max(strongest, now)
            if now > 0.1 {
                blowing += 1
            }
            if was == 0, now > 0 {
                starts += 1
            }
            was = now
        }
        #expect(strongest > 0.8)
        // 三分钟里二十来阵；大半的时候是平常的小风
        let expected = Int(180 / air.gustEvery)
        #expect(starts >= expected - 1 && starts <= expected + 1)
        let share = Double(blowing) / Double(steps)
        #expect(share > 0.12 && share < 0.45)
        // 问几遍都一样
        #expect(breeze.draft(at: 31.4) == breeze.draft(at: 31.4))
        // 只有天台一阵一阵的
        for second in 0..<120 {
            #expect(Breeze(place: .sea, side: 1, seed: 77).gust(at: Double(second)) == 0)
        }
    }

    @Test func theWindKeepsToItsSide() {
        for place in [Backdrop.rooftop, .sea, .plane] {
            for side in [1.0, -1] {
                let breeze = Breeze(place: place, side: side, seed: 9)
                #expect(breeze.isFromLeft == (side > 0))
                for step in 0..<600 {
                    let draft = breeze.draft(at: Double(step) / 5)
                    #expect(draft.x * side > 0, "\(place)")
                }
            }
        }
        // 暗处、车厢里、雨夜说不出风从哪边来
        #expect(Breeze(place: .dark).isFromLeft == nil)
        #expect(Breeze(place: .train).isFromLeft == nil)
        #expect(Breeze(place: .rain).isFromLeft == nil)
        // 车厢晃：一会儿往左、一会儿往右，平均下来没有往哪边吹
        let train = Breeze(place: .train, side: 1, seed: 3)
        var sum = 0.0, most = 0.0
        for step in 0..<3400 {
            let x = train.draft(at: Double(step) / 100).x
            sum += x
            most = max(most, abs(x))
        }
        #expect(most > 15)
        #expect(abs(sum / 3400) < 1)
    }

    @Test func aNewCigaretteGetsANewWind() {
        let tuning = recipe(.sea)
        var scene = RitualScene(tuning: tuning, seed: 8)
        var toTheRight = 0
        var seeds = Set<Double>()
        for _ in 0..<200 {
            scene.reset(tuning: tuning)
            #expect(scene.breeze.place == .sea)
            seeds.insert(scene.breeze.seed)
            if scene.breeze.side > 0 {
                toTheRight += 1
            }
        }
        // 两边都有，往右吹的多一点；每一根都不一样
        #expect(toTheRight > 100 && toTheRight < 160)
        #expect(seeds.count == 200)
    }

    @Test func movingSomewhereElseChangesTheAir() {
        let sea = recipe(.sea), dark = recipe(.dark)
        var scene = RitualScene(tuning: sea, seed: 4)
        run(&scene, seconds: 1, tuning: sea)
        #expect(scene.draft.strength > 0.2)
        // 换到暗处：风慢慢停，停稳了就是一点都没有
        scene.update(seconds: frame, tuning: dark)
        #expect(scene.breeze.place == .dark)
        #expect(scene.draft.strength > 0.1)
        run(&scene, seconds: 4, tuning: dark)
        #expect(scene.draft == Draft())
        #expect(scene.lighter.breeze == 0)
    }

    // MARK: - 烟

    /// 这个地方点一根放着，seconds 秒以后细烟的上半截被吹偏了多少（平均）、升到多高。
    private func plume(_ place: Backdrop, seconds: Double) -> (drift: Double, height: Double) {
        let tuning = recipe(place)
        var scene = RitualScene(tuning: tuning, seed: 31)
        scene.ignite(tuning: tuning)
        run(&scene, seconds: seconds, tuning: tuning)
        let old = scene.smoke.wisps[1].filter { $0.age > 3 }
        guard !old.isEmpty else { return (0, 0) }
        let drift: Double = old.reduce(0) { $0 + abs($1.dr) } / Double(old.count)
        let height: Double = old.map { $0.y0 - $0.y }.max() ?? 0
        return (drift, height)
    }

    @Test func theSmokeGoesWhereTheAirGoes() {
        let dark = plume(.dark, seconds: 8), sea = plume(.sea, seconds: 8), rain = plume(.rain, seconds: 8)
        let plane = plume(.plane, seconds: 8), roof = plume(.rooftop, seconds: 20)
        #expect(dark.drift == 0)
        // 海风把烟整个吹歪；雨夜几乎不动，而且升得慢
        #expect(sea.drift > 60)
        #expect(roof.drift > 30)
        #expect(plane.drift > 40)
        #expect(rain.drift < 20)
        #expect(rain.height < dark.height * 0.9)
        // 飞机上出风口往下压着
        #expect(plane.height < dark.height * 0.9)
    }

    @Test func thePhoneSettingTurnsItOff() {
        // 调参面板里「场景自己的风」调到 0：哪都没有风
        for place in Backdrop.allCases {
            var tuning = recipe(place)
            tuning.breeze = 0
            var scene = RitualScene(tuning: tuning, seed: 6)
            scene.ignite(tuning: tuning)
            run(&scene, seconds: 5, tuning: tuning)
            #expect(scene.draft.x == 0 && scene.draft.y == 0 && scene.draft.rise == 1 && scene.draft.gust == 0, "\(place)")
            #expect(scene.smoke.wisps[1].allSatisfy { $0.dr == 0 }, "\(place)")
        }
    }

    // MARK: - 火苗

    @Test func theWindLeansTheFlameButNeverBlowsItOut() {
        for place in Backdrop.allCases {
            for kind in LighterKind.allCases {
                var tuning = kind.apply(to: recipe(place))
                tuning.igniteChance = 1
                var lighter = Lighter(at: Vec(x: 150, y: 600), spec: tuning.lighter)
                var dice = SeededRandom(seed: 2)
                _ = lighter.setLid(open: true)
                for _ in 0..<40 {
                    lighter.update(seconds: frame, rest: Vec(x: 150, y: 600), held: true)
                }
                _ = lighter.strike(now: 0, tuning: tuning, random: &dice)
                #expect(lighter.isLit, "\(kind)")
                // 最大的风：火苗偏了，烟头凑在火苗半腰还是烤得着
                for speed in [-200.0, -40, 0, 40, 200] {
                    lighter.breeze = speed
                    #expect(abs(lighter.flameLean(tuning: tuning)) <= 13 * 1.31, "\(kind)")
                    #expect(lighter.heats(lighter.heatSpot(tuning: tuning), tuning: tuning), "\(kind) \(speed)")
                    #expect(lighter.flutter >= 1 && lighter.flutter <= 2.31)
                }
            }
        }
        // 在画面里：天台上来了好几阵风，打火机还着着
        var sure = recipe(.rooftop)
        sure.igniteChance = 1
        var scene = RitualScene(tuning: sure, seed: 12)
        scene.setLid(open: true)
        run(&scene, seconds: 0.6, tuning: sure)
        scene.strike(tuning: sure)
        var leaned = 0.0
        for _ in 0..<(30 * 60) {
            scene.update(seconds: frame, tuning: sure)
            leaned = max(leaned, abs(scene.lighter.flameLean(tuning: sure)))
        }
        #expect(scene.lighter.isLit)
        #expect(leaned > 8)
    }

    // MARK: - 雨滴、颠簸、车厢被推一把

    @Test func rainFindsTheEmber() {
        let tuning = recipe(.rooftop)
        var scene = RitualScene(tuning: tuning, seed: 14)
        scene.isWet = true
        scene.ignite(tuning: tuning)
        var drops = 0, darkest = 1.0
        for _ in 0..<(100 * 60) {
            scene.update(seconds: frame, tuning: tuning)
            let events = scene.takeEvents()
            if events.contains(.hiss) {
                drops += 1
                // 打上来的那一下火星暗了，但是没灭
                darkest = min(darkest, scene.cigarette.glow)
                #expect(scene.cigarette.isLit)
                #expect(scene.smoke.puffs.count >= 4)
                run(&scene, seconds: 3, tuning: tuning)
                _ = scene.takeEvents()
                #expect(scene.cigarette.glow > 0.25)
            }
        }
        #expect(drops >= 2 && drops <= 5)
        #expect(darkest < 0.25)

        // 没下雨：一滴都没有
        var dry = RitualScene(tuning: tuning, seed: 14)
        dry.ignite(tuning: tuning)
        run(&dry, seconds: 60, tuning: tuning)
        #expect(!dry.takeEvents().contains(.hiss))
    }

    @Test func thePlaneBumps() {
        let tuning = recipe(.plane)
        var scene = RitualScene(tuning: tuning, seed: 15)
        let home = scene.base
        scene.ignite(tuning: tuning)
        var bumps = 0, farthest = 0.0
        for _ in 0..<(128 * 60) {
            scene.update(seconds: frame, tuning: tuning)
            if scene.takeEvents().contains(.bump) {
                bumps += 1
            }
            farthest = max(farthest, abs(scene.base.y - home.y))
        }
        // 半分钟上下一回；手上的烟抖了，又停稳了
        #expect(bumps == 4)
        #expect(farthest > 2 && farthest < 8)
        run(&scene, seconds: 5, tuning: tuning)

        // 别的地方不颠
        let roof = recipe(.rooftop)
        var still = RitualScene(tuning: roof, seed: 15)
        still.ignite(tuning: roof)
        run(&still, seconds: 100, tuning: roof)
        #expect(!still.takeEvents().contains(.bump))
        #expect(still.base == home)
    }

    @Test func aPassingTrainRocksTheSmoke() {
        let tuning = recipe(.train)
        var scene = RitualScene(tuning: tuning, seed: 16)
        scene.ignite(tuning: tuning)
        run(&scene, seconds: 4, tuning: tuning)
        #expect(Sighting.passingTrain.shove > Sighting.tunnel.shove)
        #expect(Sighting.cat.shove == 0)
        scene.nudge(Sighting.cat.shove)
        run(&scene, seconds: 0.2, tuning: tuning)
        #expect(abs(scene.draft.x) < 40)
        // 推一把：先往一边、再往回，几秒以后又只剩车厢自己在晃
        scene.nudge(Sighting.passingTrain.shove)
        var most = 0.0, least = 0.0
        for _ in 0..<90 {
            scene.update(seconds: frame, tuning: tuning)
            most = max(most, scene.draft.x)
            least = min(least, scene.draft.x)
        }
        #expect(most > 80)
        #expect(least < -15)
        run(&scene, seconds: 3, tuning: tuning)
        #expect(abs(scene.draft.x) < 40)
    }
}

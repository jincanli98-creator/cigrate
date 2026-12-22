import Foundation
import Testing
@testable import CigrateCore

/// 「不对劲」：偶尔有一根烟出一点不合常理的小事（Oddity）。哪一根有、有哪一样（OddityPlan），
/// 和每一样在 RitualScene 里是怎么出来的。
struct OddityTests {
    private let tuning = Tuning()

    private func run(_ scene: inout RitualScene, seconds: Double, tuning: Tuning) {
        var left = seconds
        while left > 0.000_001 {
            let step = min(left, 1.0 / 60)
            scene.update(seconds: step, tuning: tuning)
            left -= step
        }
    }

    /// 点着了、安排好这一样（马上就到时候）的一根。
    private func lit(with kind: Oddity, seed: UInt64) -> RitualScene {
        var scene = RitualScene(tuning: tuning, seed: seed)
        scene.ignite(tuning: tuning)
        scene.oddityCue = OddityCue(kind: kind, after: 0)
        _ = scene.takeEvents()
        return scene
    }

    // MARK: - 排哪一根

    @Test func theFirstOnesAreOrdinary() {
        for day in [20_000, 20_001, 20_002] {
            #expect(OddityPlan.cue(count: 0, day: day, place: .rooftop, hasLid: true, seen: []) == nil)
            #expect(OddityPlan.cue(count: 1, day: day, place: .rooftop, hasLid: true, seen: []) == nil)
            // 第三根一定有一样
            #expect(OddityPlan.cue(count: OddityPlan.firstAt, day: day, place: .rooftop, hasLid: true, seen: []) != nil)
        }
    }

    @Test func mostCigarettesHaveNone() {
        // 碰上过头一样以后，一根接一根抽三百根（每一根安排了的都出来了）
        var met = 0, justHad = false, longest = 0, streak = 0
        for count in 3..<303 {
            let first = OddityPlan.cue(count: count, day: 20_100, place: .rooftop, hasLid: true,
                                       seen: [.hangingAsh], justHad: justHad)
            // 同一根每次算出来的一样
            #expect(first == OddityPlan.cue(count: count, day: 20_100, place: .rooftop, hasLid: true,
                                            seen: [.hangingAsh], justHad: justHad))
            if let cue = first {
                met += 1
                #expect(cue.after >= 18 && cue.after < 40)
            }
            justHad = first != nil
            streak = justHad ? 0 : streak + 1
            longest = max(longest, streak)
        }
        // 三成上下：有，但大多数的烟没有；也不会一连几十根都没有
        #expect(met > 60 && met < 130)
        #expect(longest < 20)
    }

    @Test func neverTwoInARow() {
        for count in 2..<200 {
            #expect(OddityPlan.cue(count: count, day: 20_150, place: .rooftop, hasLid: true, seen: [],
                                   justHad: true) == nil)
        }
    }

    @Test func theFirstOneKeepsComingUntilItIsMet() {
        // 安排了不一定出得来（比如一直没弹灰）：一样都没碰上过的时候，后面每一根都安排
        for count in 2..<60 {
            #expect(OddityPlan.cue(count: count, day: 20_160, place: .sea, hasLid: false, seen: []) != nil)
        }
    }

    @Test func theOnesNotMetYetComeFirst() {
        let all = Set(Oddity.allCases)
        for missing in Oddity.allCases {
            let cue = OddityPlan.cue(count: OddityPlan.firstAt, day: 20_200, place: .rooftop, hasLid: true,
                                     seen: all.subtracting([missing]))
            #expect(cue?.kind == missing)
        }
        // 都碰上过了：还会再来
        #expect(OddityPlan.cue(count: OddityPlan.firstAt, day: 20_200, place: .rooftop, hasLid: true, seen: all) != nil)
    }

    @Test func onlyWhatCanHappenHere() {
        for count in 2..<200 {
            // 没有盖子的打火机不会自己开盖；不在天台没有那片城的窗
            if let cue = OddityPlan.cue(count: count, day: 20_300, place: .train, hasLid: false, seen: []) {
                #expect(cue.kind != .restlessLighter)
                #expect(cue.kind != .borrowedWindow)
            }
            // 你的窗都亮完了：没有窗可借
            let late = Skyline.mine.count + count
            if let cue = OddityPlan.cue(count: late, day: 20_300, place: .rooftop, hasLid: true, seen: []) {
                #expect(cue.kind != .borrowedWindow)
            }
        }
    }

    // MARK: - 在画面里

    @Test func withoutACueNothingOddHappens() {
        var scene = RitualScene(tuning: tuning, seed: 61)
        scene.ignite(tuning: tuning)
        var seen: [RitualScene.Event] = []
        for _ in 0..<6 {
            scene.startInhale()
            run(&scene, seconds: 1.2, tuning: tuning)
            scene.endInhale(tuning: tuning)
            run(&scene, seconds: 4, tuning: tuning)
            scene.dropAsh()
            run(&scene, seconds: 3, tuning: tuning)
            seen += scene.takeEvents()
        }
        #expect(scene.oddity == nil)
        #expect(!seen.contains(.oddity))
        #expect(scene.windowGlow == 0)
        #expect(!scene.lighter.wantsOpen)
    }

    @Test func itWaitsForItsTime() {
        var scene = RitualScene(tuning: tuning, seed: 62)
        scene.ignite(tuning: tuning)
        scene.oddityCue = OddityCue(kind: .otherBreath, after: 6)
        run(&scene, seconds: 5.5, tuning: tuning)
        #expect(scene.oddity == nil)
        run(&scene, seconds: 1, tuning: tuning)
        #expect(scene.oddity == .otherBreath)
        // 换一根：又是干干净净的
        scene.finish(.stub, tuning: tuning)
        run(&scene, seconds: 2, tuning: tuning)
        scene.reset(tuning: tuning)
        #expect(scene.oddity == nil)
        #expect(scene.oddityCue == nil)
    }

    @Test func theAshHangsInTheAir() {
        var scene = lit(with: .hangingAsh, seed: 63)
        // 先攒一截烟灰
        scene.startInhale()
        run(&scene, seconds: 2, tuning: tuning)
        scene.endInhale(tuning: tuning)
        run(&scene, seconds: 2.5, tuning: tuning)
        #expect(scene.oddity == nil)
        _ = scene.takeEvents()

        scene.dropAsh()
        #expect(scene.oddity == .hangingAsh)
        #expect(scene.takeEvents().contains(.oddity))
        // 平常这时候早碎开了；这一截还整个停在半空，几乎不动
        run(&scene, seconds: 0.5, tuning: tuning)
        let hanging = scene.smoke.debris.first { $0.kind == .chunk }
        #expect(hanging != nil)
        run(&scene, seconds: 0.6, tuning: tuning)
        let later = scene.smoke.debris.first { $0.kind == .chunk }
        #expect(later != nil)
        if let hanging, let later {
            #expect(abs(later.y - hanging.y) < 6)
            #expect(abs(later.x - hanging.x) < 6)
        }
        // 停够了才碎开落下去
        run(&scene, seconds: 1.2, tuning: tuning)
        #expect(!scene.smoke.debris.contains { $0.kind == .chunk })

        // 下一截照常掉
        scene.startInhale()
        run(&scene, seconds: 2, tuning: tuning)
        scene.endInhale(tuning: tuning)
        run(&scene, seconds: 2.5, tuning: tuning)
        scene.dropAsh()
        run(&scene, seconds: 0.5, tuning: tuning)
        #expect(!scene.smoke.debris.contains { $0.kind == .chunk })
        #expect(!scene.takeEvents().contains(.oddity))
    }

    @Test func theSmokeComesBack() {
        var scene = lit(with: .returningSmoke, seed: 64)
        run(&scene, seconds: 1, tuning: tuning)
        scene.startInhale()
        run(&scene, seconds: 1.5, tuning: tuning)
        scene.endInhale(tuning: tuning)
        // 吸了一秒半：一秒三四吐完；再过半秒多，散开的烟开始往回收
        run(&scene, seconds: 1.4, tuning: tuning)
        #expect(scene.oddity == nil)
        let out = scene.smoke.puffs.count
        #expect(out > 50)
        run(&scene, seconds: 0.8, tuning: tuning)
        #expect(scene.oddity == .returningSmoke)
        #expect(scene.takeEvents().contains(.oddity))
        // 平常这些烟还要飘好几秒；这一口两秒不到就收干净了
        run(&scene, seconds: 1.9, tuning: tuning)
        #expect(scene.smoke.puffs.count < out / 5)
        #expect(scene.puffs == 1)
    }

    @Test func theLighterMovesByItself() {
        var scene = lit(with: .restlessLighter, seed: 65)
        #expect(!scene.lighter.wantsOpen)
        run(&scene, seconds: 0.2, tuning: tuning)
        #expect(scene.oddity == .restlessLighter)
        #expect(scene.lighter.wantsOpen)
        let opening = scene.takeEvents()
        #expect(opening.contains(.oddity))
        #expect(opening.contains(.lidOpen))
        // 开一下又自己合上，没有打着火
        run(&scene, seconds: 0.7, tuning: tuning)
        #expect(!scene.lighter.wantsOpen)
        #expect(!scene.lighter.isLit)
        #expect(scene.takeEvents().contains(.lidClose))
        // 只动这一回
        run(&scene, seconds: 5, tuning: tuning)
        #expect(!scene.lighter.wantsOpen)
        let after = scene.takeEvents()
        #expect(!after.contains(.lidOpen))
        #expect(!after.contains(.oddity))
    }

    @Test func someoneElseBreathesOut() {
        var scene = lit(with: .otherBreath, seed: 66)
        run(&scene, seconds: 0.1, tuning: tuning)
        #expect(scene.oddity == .otherBreath)
        run(&scene, seconds: 1.2, tuning: tuning)
        // 不是自己吐的：口数没动，烟是从顶上下来的
        #expect(scene.puffs == 0)
        #expect(scene.smoke.puffs.count >= 24)
        #expect(scene.smoke.puffs.allSatisfy { $0.y < scene.stage.height * 0.6 })
        let events = scene.takeEvents()
        #expect(events.contains(.oddity))
        #expect(!events.contains(.exhale))
    }

    @Test func aWindowBreathesWithYou() {
        var scene = lit(with: .borrowedWindow, seed: 67)
        run(&scene, seconds: 1, tuning: tuning)
        // 不吸气它不来
        #expect(scene.oddity == nil)
        #expect(scene.windowGlow == 0)
        for _ in 0..<3 {
            scene.startInhale()
            run(&scene, seconds: 0.9, tuning: tuning)
            #expect(scene.oddity == .borrowedWindow)
            #expect(scene.windowGlow > 0.8)
            scene.endInhale(tuning: tuning)
            run(&scene, seconds: 2.5, tuning: tuning)
            #expect(scene.windowGlow < 0.05)
        }
        // 跟了三口就不跟了
        scene.startInhale()
        run(&scene, seconds: 0.9, tuning: tuning)
        #expect(scene.windowGlow == 0)
        scene.endInhale(tuning: tuning)
    }

    @Test func theWindowIsOneYouCanSee() {
        // 不管这一根抽完会亮的是第几扇，借来跟着亮的那一扇都不在打火机、烟的后面（往后换一扇看得见的）
        for first in stride(from: 0, to: 300, by: 7) {
            var scene = RitualScene(tuning: tuning, seed: 68)
            scene.ignite(tuning: tuning)
            scene.oddityCue = OddityCue(kind: .borrowedWindow, after: 0, window: first)
            scene.startInhale()
            run(&scene, seconds: 0.3, tuning: tuning)
            #expect(scene.oddity == .borrowedWindow)
            guard let window = scene.breathWindow else {
                Issue.record("没借到窗")
                continue
            }
            // 是一扇还黑着的（不在已经亮了的里面），也没跑太远
            #expect(window >= first && window < first + 40)
            let corner = Skyline.origin(of: Skyline.mine[window])
            let spot = Vec(x: corner.x + Skyline.windowWidth / 2,
                           y: scene.stage.height * Skyline.horizonShare + corner.y + Skyline.windowHeight / 2)
            #expect(!scene.lighter.contains(spot))
        }
    }

    @Test func oldRecordsStillRead() throws {
        // 早先的存档里没有 oddity、oddities 这两项
        let old = """
        {"startDate":"2026-12-01T00:00:00Z","profile":{"packPrice":25,"packSize":20},
         "virtualSmokes":[{"id":"00000000-0000-0000-0000-000000000001","date":"2026-12-02T00:00:00Z"}],
         "realSmokes":[]}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var journal = try decoder.decode(Journal.self, from: Data(old.utf8))
        #expect(journal.oddKinds.isEmpty)
        #expect(journal.virtualSmokes.first?.oddity == nil)
        journal.oddities = [OddityRecord(.hangingAsh, date: .now), OddityRecord(.hangingAsh, date: .now)]
        #expect(journal.timesMet(.hangingAsh) == 2)
        #expect(journal.timesMet(.otherBreath) == 0)
        #expect(journal.oddKinds == [.hangingAsh])
    }
}

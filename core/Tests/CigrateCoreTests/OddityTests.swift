import Foundation
import Testing
@testable import CigrateCore

/// 「不对劲」：偶尔有一根烟出一点不合常理的小事（Oddity）。哪一根有、有哪一样（OddityPlan）；
/// 每一样在画面里是怎么出来的在 CloseSceneTests。
struct OddityTests {
    // MARK: - 排哪一根

    @Test func theFirstOnesAreOrdinary() {
        for day in [20_000, 20_001, 20_002] {
            #expect(OddityPlan.cue(count: 0, day: day, place: .rooftop, seen: []) == nil)
            #expect(OddityPlan.cue(count: 1, day: day, place: .rooftop, seen: []) == nil)
            // 第三根一定有一样
            #expect(OddityPlan.cue(count: OddityPlan.firstAt, day: day, place: .rooftop, seen: []) != nil)
        }
    }

    @Test func mostCigarettesHaveNone() {
        // 碰上过头一样以后，一根接一根抽三百根（每一根安排了的都出来了）
        var met = 0, justHad = false, longest = 0, streak = 0
        for count in 3..<303 {
            let first = OddityPlan.cue(count: count, day: 20_100, place: .rooftop,
                                       seen: [.hangingAsh], justHad: justHad)
            // 同一根每次算出来的一样
            #expect(first == OddityPlan.cue(count: count, day: 20_100, place: .rooftop,
                                            seen: [.hangingAsh], justHad: justHad))
            if let cue = first {
                met += 1
                #expect(cue.after >= 18 && cue.after < 40)
            }
            justHad = first != nil
            streak = justHad ? 0 : streak + 1
            longest = max(longest, streak)
        }
        // 两成上下：有，但大多数的烟没有；也不会一连几十根都没有
        #expect(met > 45 && met < 90)
        #expect(longest < 25)
    }

    @Test func neverTwoInARow() {
        for count in 2..<200 {
            #expect(OddityPlan.cue(count: count, day: 20_150, place: .rooftop, seen: [],
                                   justHad: true) == nil)
        }
    }

    @Test func theFirstOneKeepsComingUntilItIsMet() {
        // 安排了不一定出得来（比如一直没弹灰）：一样都没碰上过的时候，后面每一根都安排
        for count in 2..<60 {
            #expect(OddityPlan.cue(count: count, day: 20_160, place: .sea, lighter: LighterKind.torch.spec,
                                    seen: []) != nil)
        }
    }

    @Test func theOnesNotMetYetComeFirst() {
        let all = Set(Oddity.current)
        for missing in Oddity.current {
            let cue = OddityPlan.cue(count: OddityPlan.firstAt, day: 20_200, place: .rooftop,
                                     seen: all.subtracting([missing]))
            #expect(cue?.kind == missing)
        }
        // 都碰上过了：还会再来
        #expect(OddityPlan.cue(count: OddityPlan.firstAt, day: 20_200, place: .rooftop, seen: all) != nil)
    }

    @Test func onlyWhatCanHappenHere() {
        for count in 2..<200 {
            // 不搓火轮的没有「迟到的火」；不在窗边没有那片城的窗；
            // 彩虹的火本来就一直在变颜色，变不出来
            if let cue = OddityPlan.cue(count: count, day: 20_300, place: .train, lighter: LighterKind.torch.spec,
                                        tint: .rainbow, seen: []) {
                #expect(cue.kind != .borrowedWindow)
                #expect(cue.kind != .lateFlame)
                #expect(cue.kind != .strangeFlame)
            }
            // 电弧的有盖子，可是按按钮的
            if let cue = OddityPlan.cue(count: count, day: 20_300, place: .train, lighter: LighterKind.arc.spec,
                                        seen: []) {
                #expect(cue.kind != .lateFlame)
            }
            // 你的窗都亮完了：没有窗可借
            let late = MyWindows.count + count
            if let cue = OddityPlan.cue(count: late, day: 20_300, place: .rooftop, seen: []) {
                #expect(cue.kind != .borrowedWindow)
            }
        }
    }

    /// 「自己动的打火机」不再出了（用户当成了出毛病）：哪儿都排不上，点名要也没有；以前碰上过的，记录里还列着。
    @Test func theRestlessLighterIsRetired() {
        #expect(Oddity.current.count == Oddity.allCases.count - 1 && !Oddity.current.contains(.restlessLighter))
        for count in 2..<300 {
            let cue = OddityPlan.cue(count: count, day: 20_400, place: .rooftop, seen: Set(Oddity.current))
            #expect(cue?.kind != .restlessLighter)
        }
        #expect(OddityPlan.requested(.restlessLighter, count: 3, place: .rooftop) == nil)
        var journal = Journal(startDate: .now)
        #expect(journal.listedOddities == Oddity.current)
        journal.oddities = [OddityRecord(.restlessLighter, date: .now)]
        #expect(journal.listedOddities == Oddity.allCases)
    }

    // MARK: - 测试版里点名要的

    @Test func aRequestedOneComesRightAway() {
        for kind in Oddity.current {
            // 头一根就有，不碰运气；点着几秒就来
            let cue = OddityPlan.requested(kind, count: 0, place: .rooftop)
            #expect(cue == OddityCue(kind: kind, after: OddityPlan.requestedAfter, window: 0))
        }
        #expect(OddityPlan.requestedAfter < 10)
        // 借的那扇窗还是这一根抽完会亮的那一扇
        #expect(OddityPlan.requested(.borrowedWindow, count: 7, place: .rooftop)?.window == 7)
    }

    @Test func aRequestedOneStillNeedsTheRightThings() {
        // 手上的打火机、火的颜色、站的地方不对：这一根什么都不出
        #expect(OddityPlan.requested(.lateFlame, count: 3, place: .rooftop, lighter: LighterKind.plastic.spec) == nil)
        #expect(OddityPlan.requested(.strangeFlame, count: 3, place: .rooftop, tint: .rainbow) == nil)
        #expect(OddityPlan.requested(.borrowedWindow, count: 3, place: .sea) == nil)
        #expect(OddityPlan.requested(.borrowedWindow, count: MyWindows.count, place: .rooftop) == nil)
        // 别的不挑
        #expect(OddityPlan.requested(.phantomPuff, count: 3, place: .train, lighter: LighterKind.match.spec,
                                     tint: .rainbow) != nil)
    }

    @Test func theStrangeColourIsFarFromTheUsualOne() {
        for tint in FlameTint.allCases {
            guard let stranger = tint.stranger else {
                #expect(tint == .rainbow)
                continue
            }
            for fire in [Fire.soft, .jet, .arc] {
                let usual = tint.fire(fire, time: 0), odd = stranger.fire(fire, time: 0)
                #expect(K.length(usual.light - odd.light) > 0.35, "\(tint)")
                // 还没换是原来的，换到头就是那一种
                #expect(usual.mixed(with: odd, share: 0) == usual)
                #expect(K.length(usual.mixed(with: odd, share: 1).outer - odd.outer) < 1e-9)
            }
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

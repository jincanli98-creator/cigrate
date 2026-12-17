import Foundation
import Testing
@testable import CigrateCore

/// 抽一根的时候窗外碰上的小事。
struct SightingTests {
    private func rooftop(days: Double, raining: Bool = false) -> Scenery {
        Scenery(place: .rooftop, days: days, lit: 0.1, isRaining: raining)
    }

    @Test func eachPlaceHasItsOwn() {
        #expect(Sighting.allCases.filter { $0.canHappen(in: Scenery(place: .dark)) }.isEmpty)
        #expect(Sighting.allCases.filter { $0.canHappen(in: Scenery(place: .train)) }.isEmpty)
        #expect(Sighting.allCases.filter { $0.canHappen(in: Scenery(place: .plane)) }.isEmpty)
        #expect(Sighting.allCases.filter { $0.canHappen(in: Scenery(place: .rain)) } == [.lightning])
        #expect(Sighting.boat.canHappen(in: Scenery(place: .sea)))
        #expect(!Sighting.boat.canHappen(in: rooftop(days: 10)))
        // 天台上下雨：猫不出来，会打闪
        #expect(!Sighting.cat.canHappen(in: rooftop(days: 1, raining: true)))
        #expect(Sighting.lightning.canHappen(in: rooftop(days: 1, raining: true)))
        #expect(!Sighting.lightning.canHappen(in: rooftop(days: 10)))
        // 鸟要等天快亮了，星星要夜里
        #expect(!Sighting.birds.canHappen(in: rooftop(days: 5)))
        #expect(Sighting.birds.canHappen(in: rooftop(days: 20)))
        #expect(!Sighting.shootingStar.canHappen(in: rooftop(days: 29)))
    }

    @Test func aPlanIsTheSameEveryTime() {
        let scenery = rooftop(days: 10)
        for seed in 0..<50 {
            #expect(SightingPlan(seed: seed, scenery: scenery) == SightingPlan(seed: seed, scenery: scenery))
        }
    }

    @Test func atMostTwoAndOnlyWhatCanHappen() {
        var kinds = Set<Sighting>()
        var withTwo = 0
        for seed in 0..<400 {
            for scenery in [rooftop(days: 10), rooftop(days: 20), rooftop(days: 2, raining: true),
                            Scenery(place: .sea), Scenery(place: .rain)] {
                let plan = SightingPlan(seed: seed, scenery: scenery)
                #expect(!plan.slots.isEmpty)
                #expect(plan.slots.count <= 2)
                for slot in plan.slots {
                    #expect(slot.sighting.canHappen(in: scenery))
                    kinds.insert(slot.sighting)
                }
                let first = plan.slots[0]
                #expect(first.start >= 14 && first.start <= 34)
                if plan.slots.count == 2 {
                    withTwo += 1
                    let second = plan.slots[1]
                    #expect(second.start >= 70 && second.start <= 120)
                    // 两件不会叠在一起
                    #expect(second.start >= first.end)
                }
            }
        }
        // 每一样都碰得上
        #expect(kinds == Set(Sighting.allCases))
        #expect(withTwo > 0)
    }

    @Test func nothingHappensInTheDarkOrOnTheWay() {
        #expect(SightingPlan(seed: 3, scenery: Scenery(place: .dark)).slots.isEmpty)
        #expect(SightingPlan(seed: 3, scenery: Scenery(place: .train)).slots.isEmpty)
    }

    @Test func theFirstEverIsAShootingStar() {
        for seed in 0..<20 {
            let plan = SightingPlan(seed: seed, scenery: rooftop(days: 0.5), isFirstEver: true)
            #expect(plan.slots.first?.sighting == .shootingStar)
        }
    }

    @Test func whatIsHappeningNow() {
        let plan = SightingPlan(slots: [SightingPlan.Slot(sighting: .cat, start: 10, seed: 1)])
        #expect(plan.active(at: 9.9) == nil)
        #expect(plan.active(at: 10)?.slot.sighting == .cat)
        #expect(abs((plan.active(at: 21)?.progress ?? -1) - 0.5) < 1e-9)
        #expect(plan.active(at: 32) == nil)
        #expect(SightingPlan.none.active(at: 10) == nil)
    }

    @Test func tappingIt() {
        let height = 844.0
        let cat = SightingFrame(sighting: .cat, progress: 0.5, seed: 1, height: height)
        #expect(cat.isHit(cat.position))
        #expect(!cat.isHit(Vec(x: cat.position.x, y: cat.position.y - 200)))
        // 猫在女儿墙上：从右边走进来、蹲在右头，再走回去；不走到画面中间（那里是按钮上面的那一行字）
        #expect(abs(cat.position.y - (height * 0.86 - 7 * SightingFrame.catScale)) < 1e-9)
        let coming = SightingFrame(sighting: .cat, progress: 0.1, seed: 1, height: height)
        let leaving = SightingFrame(sighting: .cat, progress: 0.9, seed: 1, height: height)
        #expect(coming.position.x > cat.position.x)
        #expect(leaving.position.x > cat.position.x)
        #expect(cat.position.x > 300)
        #expect(coming.catFacing < 0 && cat.catFacing < 0 && leaving.catFacing > 0)
        #expect(coming.catIsWalking && !cat.catIsWalking && leaving.catIsWalking)
        // 流星往中间划，不划出屏幕
        for seed in 0..<40 {
            let star = SightingFrame(sighting: .shootingStar, progress: 0.99, seed: Double(seed), height: height)
            #expect(star.position.x > 0 && star.position.x < Stage.width)
        }
        // 闪电点不着
        let flash = SightingFrame(sighting: .lightning, progress: 0.2, seed: 1, height: height)
        #expect(!flash.isHit(flash.position))
        // 孔明灯往上飘
        let low = SightingFrame(sighting: .lantern, progress: 0.1, seed: 2, height: height)
        let high = SightingFrame(sighting: .lantern, progress: 0.9, seed: 2, height: height)
        #expect(high.position.y < low.position.y)
    }

    @Test func sightingsAreKeptInTheJournal() throws {
        var journal = Journal(startDate: Date(timeIntervalSince1970: 1_800_000_000))
        #expect(journal.timesSeen(.cat) == 0)
        journal.sightings = [SightingRecord(.cat, date: journal.startDate),
                             SightingRecord(.cat, date: journal.startDate + 60),
                             SightingRecord(.boat, date: journal.startDate + 90)]
        #expect(journal.timesSeen(.cat) == 2)
        #expect(journal.timesSeen(.boat) == 1)
        #expect(journal.timesSeen(.lantern) == 0)

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let back = try decoder.decode(Journal.self, from: encoder.encode(journal))
        #expect(back == journal)

        // 以后的版本加了这个版本不认识的一样：整份记录照样读得出来，只是认不出那一样
        var text = String(decoding: try encoder.encode(journal), as: UTF8.self)
        text = text.replacingOccurrences(of: "\"boat\"", with: "\"whale\"")
        let future = try decoder.decode(Journal.self, from: Data(text.utf8))
        #expect(future.sightings?.count == 3)
        #expect(future.sightings?.last?.sighting == nil)
        #expect(future.timesSeen(.boat) == 0)
    }

    @Test func oldJournalsHaveNoSightings() throws {
        let old = #"{"profile":{"packPrice":25,"packSize":20},"startDate":"2026-12-01T00:00:00Z","virtualSmokes":[],"realSmokes":[]}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let journal = try decoder.decode(Journal.self, from: Data(old.utf8))
        #expect(journal.sightings == nil)
        #expect(journal.timesSeen(.cat) == 0)
    }
}

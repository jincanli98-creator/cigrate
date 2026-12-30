import Foundation
import Testing
@testable import CigrateCore

/// 抽一根的时候窗外碰上的小事。
struct SightingTests {
    private func rooftop(days: Double, raining: Bool = false) -> Scenery {
        Scenery(place: .rooftop, days: days, isRaining: raining)
    }

    @Test func eachPlaceHasItsOwn() {
        #expect(Sighting.allCases.filter { $0.canHappen(in: Scenery(place: .dark)) }.isEmpty)
        // 路上有路上的：高铁是对面来车、隧道、过江，飞机是雷暴云、极光、别的飞机；天上都可能有流星
        #expect(Sighting.allCases.filter { $0.canHappen(in: Scenery(place: .train)) }
            == [.shootingStar, .passingTrain, .tunnel, .bridge])
        #expect(Sighting.allCases.filter { $0.canHappen(in: Scenery(place: .plane)) }
            == [.shootingStar, .nightFlight, .storm, .aurora])
        // 换个位子坐，碰上的还是那几样；只有往下看的看不见天
        for seat in Backdrop.train.seats {
            #expect(Sighting.allCases.filter { $0.canHappen(in: Scenery(place: .train, seat: seat)) }
                == [.shootingStar, .passingTrain, .tunnel, .bridge])
        }
        #expect(Sighting.allCases.filter { $0.canHappen(in: Scenery(place: .plane, seat: .front)) }
            == [.shootingStar, .nightFlight, .storm, .aurora])
        #expect(Sighting.allCases.filter { $0.canHappen(in: Scenery(place: .plane, seat: .below, isChristmas: true)) }
            == [.nightFlight, .storm])
        // 路上的那几样别处碰不上
        for sighting in [Sighting.passingTrain, .tunnel, .bridge, .storm, .aurora] {
            for place in [Backdrop.rooftop, .sea, .rain, .dark] {
                #expect(!sighting.canHappen(in: Scenery(place: place)))
            }
        }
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

    /// 记录页上列着的每一样，都得真的碰得上：不然那一格一直空着。碰不上了的（天快亮了才有的鸟、
    /// 圣诞以外的雪橇），碰上过才列。
    @Test func everythingListedCanBeMet() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        func date(_ month: Int, _ day: Int) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12))!
        }
        var journal = Journal(startDate: date(11, 1))
        for now in [date(12, 10), date(12, 22)] {
            var reachable = Set<Sighting>()
            for place in Backdrop.places {
                for seat in place.seats {
                    var view = journal.scenery(place: place, now: now, calendar: calendar)
                    view.seat = seat
                    reachable.formUnion(Sighting.allCases.filter { $0.canHappen(in: view) })
                }
            }
            #expect(Set(journal.listedSightings(now: now, calendar: calendar)) == reachable)
        }
        let plain = journal.listedSightings(now: date(12, 10), calendar: calendar)
        #expect(plain.count == 12 && !plain.contains(.birds) && !plain.contains(.sleigh))
        #expect(journal.listedSightings(now: date(12, 22), calendar: calendar).count == 13)
        // 以前碰上过的一直列着，先后不变
        journal.sightings = [SightingRecord(.birds, date: date(12, 1)), SightingRecord(.sleigh, date: date(12, 1))]
        #expect(journal.listedSightings(now: date(12, 10), calendar: calendar) == Sighting.allCases)
    }

    /// 坐在最前头的先远远看见，过一会儿才到跟前；再久也在这一件走完以前。
    @Test func thingsAheadTakeAWhileToArrive() {
        for sighting in Sighting.allCases {
            #expect(sighting.delay(from: .window) == 0)
            for seat in Seat.allCases {
                #expect(sighting.delay(from: seat) < sighting.duration * 0.6)
            }
        }
        for sighting in [Sighting.passingTrain, .tunnel, .bridge] {
            #expect(sighting.delay(from: .front) > 1 && sighting.delay(from: .back) < 0.5)
        }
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
                            Scenery(place: .sea), Scenery(place: .rain), Scenery(place: .train),
                            Scenery(place: .plane), Scenery(place: .plane, seat: .below), Scenery(place: .rooftop, days: 10, isChristmas: true)] {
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

    @Test func nothingHappensInTheDark() {
        #expect(SightingPlan(seed: 3, scenery: Scenery(place: .dark)).slots.isEmpty)
        // 路上不再是什么都没有
        #expect(!SightingPlan(seed: 3, scenery: Scenery(place: .train)).slots.isEmpty)
        #expect(!SightingPlan(seed: 3, scenery: Scenery(place: .plane)).slots.isEmpty)
    }

    @Test func theOldOnesKeepTheirOrder() {
        // 新的见闻加在后面：前面八样的先后不动，天台、海边、雨夜排出来的见闻跟原来一样
        #expect(Array(Sighting.allCases.prefix(8))
            == [.shootingStar, .cat, .nightFlight, .lantern, .fireworks, .birds, .boat, .lightning])
        // 路上的五样也一样；圣诞的雪橇在最后，平常的日子不进来凑数，排出来的跟原来一样
        #expect(Array(Sighting.allCases.dropFirst(8)) == [.passingTrain, .tunnel, .bridge, .storm, .aurora, .sleigh])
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

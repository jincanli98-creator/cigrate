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
        // 路上有路上的：高铁是对面来车、隧道、过江，飞机是雷暴云、极光、别的飞机；天上都可能有流星
        #expect(Sighting.allCases.filter { $0.canHappen(in: Scenery(place: .train)) }
            == [.shootingStar, .passingTrain, .tunnel, .bridge])
        #expect(Sighting.allCases.filter { $0.canHappen(in: Scenery(place: .plane)) }
            == [.shootingStar, .nightFlight, .storm, .aurora])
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
                            Scenery(place: .plane), Scenery(place: .rooftop, days: 10, isChristmas: true)] {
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

    @Test func onTheWayTheSkyIsSmaller() {
        for height in [844.0, 700.0] {
            // 流星：从头到尾都在玻璃里、遮光板下面、地平线上面
            for place in [Backdrop.train, .plane] {
                guard let pane = Pane.of(place, height: height) else {
                    Issue.record("路上应该有窗")
                    continue
                }
                #expect(pane.clear >= pane.top && pane.horizon > pane.clear && pane.bottom > pane.horizon)
                for seed in 0..<40 {
                    for step in 0...10 {
                        let star = SightingFrame(sighting: .shootingStar, progress: Double(step) / 10,
                                                 seed: Double(seed), height: height, place: place)
                        let at = star.position
                        #expect(at.x >= pane.left && at.x <= pane.right)
                        #expect(at.y >= pane.clear && at.y <= pane.horizon)
                    }
                }
            }
            // 从舷窗里看见的另一架飞机：飞在云海上面，从右到左
            guard let porthole = Pane.of(.plane, height: height) else { continue }
            for seed in 0..<20 {
                let early = SightingFrame(sighting: .nightFlight, progress: 0.1, seed: Double(seed), height: height,
                                          place: .plane)
                let late = SightingFrame(sighting: .nightFlight, progress: 0.9, seed: Double(seed), height: height,
                                         place: .plane)
                #expect(late.position.x < early.position.x)
                for frame in [early, late] {
                    #expect(frame.position.y > porthole.clear && frame.position.y < porthole.horizon)
                    #expect(frame.position.x > porthole.left && frame.position.x < porthole.right)
                }
                // 雷暴云坐在云海那一道上，极光挂在上面；都点得着
                let storm = SightingFrame(sighting: .storm, progress: 0.5, seed: Double(seed), height: height,
                                          place: .plane)
                #expect(storm.position.x > porthole.left && storm.position.x < porthole.left + porthole.width * 0.6)
                #expect(storm.position.y < porthole.horizon && storm.position.y > porthole.horizon - 40)
                #expect(storm.isHit(storm.position))
                let aurora = SightingFrame(sighting: .aurora, progress: 0.5, seed: Double(seed), height: height,
                                           place: .plane)
                #expect(aurora.position.y > porthole.clear && aurora.position.y < porthole.horizon)
                #expect(aurora.isHit(Vec(x: aurora.position.x + 70, y: aurora.position.y)))
            }
        }
        // 不在路上就没有窗
        #expect(Pane.of(.rooftop, height: 844) == nil)
        #expect(SightingFrame(sighting: .cat, progress: 0.5, seed: 1, height: 844).pane == nil)
    }

    @Test func aTrainRushesPastAndATunnelSwallowsTheWindow() {
        let height = 844.0
        // 对面来的车：车头从右边冲进来，三秒多以后车尾从左边出去；中间整扇窗都是它
        let coming = SightingFrame(sighting: .passingTrain, progress: 0, seed: 1, height: height, place: .train)
        let passing = SightingFrame(sighting: .passingTrain, progress: 0.5, seed: 1, height: height, place: .train)
        let gone = SightingFrame(sighting: .passingTrain, progress: 1, seed: 1, height: height, place: .train)
        #expect(coming.trainFront > Stage.width)
        #expect(passing.trainFront < 0 && passing.trainFront + SightingFrame.trainLength > Stage.width)
        #expect(gone.trainFront + SightingFrame.trainLength < 0)
        // 从窗外整个掠过去的，没处点；来的时候手上有一阵
        for sighting in [Sighting.passingTrain, .tunnel, .bridge] {
            let frame = SightingFrame(sighting: sighting, progress: 0.5, seed: 1, height: height, place: .train)
            #expect(!frame.isHit(frame.position))
            #expect(sighting.isFelt)
        }
        #expect(!Sighting.cat.isFelt && !Sighting.storm.isFelt)

        // 隧道：洞口从右往左掠过去，然后整扇窗都黑（进洞是它右边黑），出洞的时候窗外从右边回来（它左边黑）
        func tunnel(_ progress: Double) -> SightingFrame {
            SightingFrame(sighting: .tunnel, progress: progress, seed: 1, height: height, place: .train)
        }
        #expect(tunnel(0).tunnelEdge > Stage.width && !tunnel(0).tunnelIsLeaving)
        #expect(tunnel(0.2).tunnelEdge < 0 && !tunnel(0.2).tunnelIsLeaving)
        #expect(tunnel(0.8).tunnelEdge > Stage.width && tunnel(0.8).tunnelIsLeaving)
        #expect(tunnel(1).tunnelEdge < 0 && tunnel(1).tunnelIsLeaving)
    }

    @Test func inSomeTunnelsTheLightsGoOut() {
        func tunnel(_ seed: Double, _ progress: Double) -> SightingFrame {
            SightingFrame(sighting: .tunnel, progress: progress, seed: seed, height: 844, place: .train)
        }
        var dark = 0
        for index in 0..<400 {
            let seed = Double(index) * 3.1 + 1
            let middle = tunnel(seed, 0.5).blackout
            #expect(middle == 0 || middle == 1)
            dark += middle == 1 ? 1 : 0
            // 进洞的时候、快出洞的时候灯都亮着
            for progress in [0, 0.1, 0.25, 0.71, 0.9, 1] {
                #expect(tunnel(seed, progress).blackout == 0)
            }
            // 灭着的不超过四秒多
            let share = (0..<200).filter { tunnel(seed, Double($0) / 200).blackout > 0.95 }.count
            #expect(Double(share) / 200 * Sighting.tunnel.duration < 4.5)
        }
        // 一半的隧道有
        #expect(dark > 150 && dark < 250)
        // 关了「不对劲」就不灭；别的见闻没有这回事
        var calm = tunnel(Double(3), 0.5)
        #expect(calm.blackout == 1)
        calm.lightsCanFail = false
        #expect(calm.blackout == 0)
        #expect(SightingFrame(sighting: .bridge, progress: 0.5, seed: 3, height: 844, place: .train).blackout == 0)

        // 测试版里点名要看的那一条隧道：点着几秒就来，窗外只有这一件，灯一定灭
        let requested = SightingPlan.darkTunnel.slots
        #expect(requested.count == 1)
        #expect(requested[0].sighting == .tunnel && requested[0].start < 10)
        #expect(tunnel(requested[0].seed, 0.5).blackout == 1)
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

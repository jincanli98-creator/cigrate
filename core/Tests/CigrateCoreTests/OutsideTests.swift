import Foundation
import Testing
@testable import CigrateCore

/// 近景里窗外的各处：摆出来的灯和笔画不超量、都是正经的数；见闻都看得见；湿玻璃。
struct OutsideTests {
    private func view(_ place: Backdrop, days: Double = 9) -> Outside.View {
        var v = Outside.View()
        v.place = place
        v.days = days
        v.time = 12
        v.distance = 5600
        v.speed = 82
        v.lit = 40
        return v
    }

    private func isSane(_ s: Sprites) -> Bool {
        s.count < s.limit && s.data.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite && $0.w.isFinite }
    }

    private func isSane(_ o: Outside) -> Bool {
        isSane(o.lamps) && isSane(o.far.sprites) && isSane(o.near.sprites) && isSane(o.flakes.sprites)
    }

    @Test(arguments: Backdrop.allCases)
    func everyPlaceIsLaidOut(_ place: Backdrop) {
        var outside = Outside(town: Town.shared)
        let glass = WetGlass()
        for days in [0.0, 5, 9, 20, 30] {
            for (raining, christmas) in [(false, false), (true, false), (false, true), (true, true)] {
                for progress in [0.0, 0.5, 1] {
                    var v = view(place, days: days)
                    v.isRaining = raining
                    v.isChristmas = christmas
                    v.progress = progress
                    v.width = 475
                    v.lit = 400
                    outside.look(v, glass: glass)
                    #expect(isSane(outside), "\(place) \(days) \(raining) \(christmas) \(progress)")
                }
            }
        }
        // 暗处什么都没有，别处都有灯
        #expect((outside.lamps.count == 0) == (place == .dark))
    }

    @Test func everySightingShowsWhereItCanHappen() {
        var outside = Outside(town: Town.shared)
        let glass = WetGlass()
        for sighting in Sighting.allCases {
            var found = 0
            for place in Backdrop.allCases {
                var scenery = Scenery()
                scenery.place = place
                scenery.days = sighting == .birds ? 28 : 9
                scenery.isRaining = sighting == .lightning
                scenery.isChristmas = sighting == .sleigh
                guard sighting.canHappen(in: scenery) else { continue }
                found += 1
                var v = view(place, days: scenery.days)
                v.isRaining = scenery.isRaining
                v.isChristmas = scenery.isChristmas
                outside.look(v, glass: glass)
                let plain = (outside.lamps.data, outside.far.sprites.data, outside.near.sprites.data)
                var isSeen = false, hasSpot = false
                for step in 1..<20 {
                    let at: Double = sighting.duration * Double(step) / 20
                    v.happening = Outside.Happening(kind: sighting, time: at, seed: 3)
                    outside.look(v, glass: glass)
                    #expect(isSane(outside), "\(sighting) \(place)")
                    let now = (outside.lamps.data, outside.far.sprites.data, outside.near.sprites.data)
                    if now.0 != plain.0 || now.1 != plain.1 || now.2 != plain.2 || outside.flash > 0.05 {
                        isSeen = true
                    }
                    if case .plane(_, let aurora, _, let storm) = outside.cloth, aurora > 0.05 || storm.w > 0.01 {
                        isSeen = true
                    }
                    if outside.spot != nil {
                        hasSpot = true
                    }
                }
                #expect(isSeen, "\(sighting) 在 \(place) 看不见")
                #expect(hasSpot || !sighting.isTappable, "\(sighting) 在 \(place) 点不着")
            }
            #expect(found > 0, "\(sighting) 哪儿都碰不上")
        }
    }

    @Test func theNewestWindowIsTheBrightest() {
        var outside = Outside(town: Town.shared)
        var v = view(.rooftop)
        v.lit = 30
        v.fresh = 1
        v.shown = 0
        outside.look(v, glass: WetGlass())
        // 你的窗那几盏：大小是负的（着色器里画成方的）
        func windows(_ o: Outside) -> [Float] {
            stride(from: 0, to: o.lamps.data.count, by: 3).filter { o.lamps.data[$0].z < 0 }.map { o.lamps.data[$0 + 1].w }
        }
        var lights = windows(outside)
        #expect(lights.count == 30)
        #expect(lights.last == lights.max())
        // 三百多扇都亮过了：从头再来，还是有一扇最亮
        v.lit = MyWindows.count + 5
        outside.look(v, glass: WetGlass())
        lights = windows(outside)
        #expect(lights.count == MyWindows.count && lights[4] == lights.max())
    }

    @Test func snowOnlyFallsAtChristmas() {
        var outside = Outside(town: Town.shared)
        for place in Backdrop.allCases {
            outside.look(view(place), glass: WetGlass())
            #expect(outside.flakes.sprites.count == 0)
        }
        var v = view(.rooftop)
        v.isChristmas = true
        outside.look(v, glass: WetGlass())
        let light = outside.flakes.sprites.count
        v.isRaining = true
        outside.look(v, glass: WetGlass())
        #expect(light > 50 && outside.flakes.sprites.count > light * 2)
        #expect(!outside.isWetGlass)
    }

    @Test func dropsGatherAndTheWipersClearThem() {
        var glass = WetGlass()
        for _ in 0..<900 {
            glass.beginFrame()
            glass.step(1.0 / 60, busy: 34, width: 390)
        }
        #expect(glass.drops.count > 60 && glass.drops.count <= 330)
        #expect(glass.drops.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.r > 0 && $0.r < 8 })
        func inReach() -> Int {
            glass.drops.filter { K.hypot($0.x - WetGlass.pivots[0].x, $0.y - WetGlass.pivots[0].y) < 300 && $0.y < 660 }.count
        }
        let before = inReach()
        glass.sweep()
        // 刚动起来的那一帧说一声（声音照它响），后面的不说
        var starts = 0
        for _ in 0..<50 {
            glass.beginFrame()
            glass.step(1.0 / 60, busy: 0, width: 390)
            starts += glass.hasSetOff ? 1 : 0
        }
        #expect(starts == 1)
        #expect(glass.isSweeping && inReach() < before / 2)
        for _ in 0..<60 {
            glass.beginFrame()
            glass.step(1.0 / 60, busy: 0, width: 390)
        }
        #expect(!glass.isSweeping && glass.angle == WetGlass.rest)
        glass.clear()
        #expect(glass.drops.isEmpty)
    }
}

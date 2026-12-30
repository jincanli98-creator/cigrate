import Foundation
import Testing
@testable import CigrateCore

/// 近景里窗外的各处：摆出来的灯和笔画不超量、都是正经的数；见闻都看得见；湿玻璃。
struct OutsideTests {
    private func view(_ place: Backdrop, _ seat: Seat = .window, days: Double = 9) -> Outside.View {
        var v = Outside.View()
        v.place = place
        v.seat = seat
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

    /// 雷暴云、极光是着色器里画的：这会儿出来几成。
    private func weather(_ cloth: Outside.Cloth) -> Double {
        switch cloth {
        case let .plane(_, aurora, _, storm), let .ahead(_, aurora, _, storm): return max(aurora, storm.w)
        case let .below(_, _, storm): return storm.w
        case .town, .train, .rails, .sea, .dark: return 0
        }
    }

    /// 每个地方、每个位子、每种天气、走到哪了都摆得出来。
    @Test(arguments: Backdrop.allCases)
    func everyPlaceIsLaidOut(_ place: Backdrop) {
        var outside = Outside(town: Town.shared)
        for seat in place.seats {
            for days in [0.0, 5, 9, 20, 30] {
                for (raining, christmas) in [(false, false), (true, false), (false, true), (true, true)] {
                    for progress in [0.0, 0.5, 0.88, 1] {
                        var v = view(place, seat, days: days)
                        v.isRaining = raining
                        v.isChristmas = christmas
                        v.progress = progress
                        v.width = 475
                        v.lit = 400
                        outside.look(v)
                        #expect(isSane(outside), "\(place) \(seat) \(days) \(raining) \(christmas) \(progress)")
                    }
                }
            }
            // 暗处什么都没有，别处都有灯
            #expect((outside.lamps.count == 0) == (place == .dark), "\(place) \(seat)")
        }
    }

    @Test func everySightingShowsWhereItCanHappen() {
        var outside = Outside(town: Town.shared)
        for sighting in Sighting.allCases {
            var found = 0
            for (place, seat) in Backdrop.allCases.flatMap({ place in place.seats.map { (place, $0) } }) {
                var scenery = Scenery()
                scenery.place = place
                scenery.seat = seat
                scenery.days = sighting == .birds ? 28 : 9
                scenery.isRaining = sighting == .lightning
                scenery.isChristmas = sighting == .sleigh
                guard sighting.canHappen(in: scenery) else { continue }
                found += 1
                var v = view(place, seat, days: scenery.days)
                v.isRaining = scenery.isRaining
                v.isChristmas = scenery.isChristmas
                outside.look(v)
                let plain = (outside.lamps.data, outside.far.sprites.data, outside.near.sprites.data)
                var isSeen = false, hasSpot = false
                for step in 1..<20 {
                    let at: Double = sighting.duration * Double(step) / 20
                    v.happening = Outside.Happening(kind: sighting, time: at, seed: 3)
                    v.strike = sighting == .lightning ? Storm.Strike(seed: 3, age: at, far: 0) : nil
                    outside.look(v)
                    #expect(isSane(outside), "\(sighting) \(place) \(seat)")
                    let now = (outside.lamps.data, outside.far.sprites.data, outside.near.sprites.data)
                    if now.0 != plain.0 || now.1 != plain.1 || now.2 != plain.2 || outside.flash > 0.05 {
                        isSeen = true
                    }
                    if weather(outside.cloth) > 0.05 {
                        isSeen = true
                    }
                    if outside.spot != nil {
                        hasSpot = true
                    }
                }
                #expect(isSeen, "\(sighting) 在 \(place) \(seat) 看不见")
                #expect(hasSpot || !sighting.isTappable, "\(sighting) 在 \(place) \(seat) 点不着")
            }
            #expect(found > 0, "\(sighting) 哪儿都碰不上")
        }
    }

    /// 坐在最前头：隧道先是前面一个洞口，过两三秒才进去；进去以后外头的灯都看不见。车尾是一来就进去。
    @Test func theTunnelComesTowardsTheDriver() {
        var outside = Outside(town: Town.shared)
        var v = view(.train, .front)
        v.progress = 0.5
        outside.look(v)
        let before = outside.lamps.count
        v.happening = Outside.Happening(kind: .tunnel, time: 1.5, seed: 3)
        outside.look(v)
        #expect(outside.tunnel == 0)
        v.happening?.time = 7
        outside.look(v)
        #expect(outside.tunnel == 1 && outside.lamps.count < before)
        v.seat = .back
        v.happening?.time = 1.5
        outside.look(v)
        #expect(outside.tunnel == 1)
    }

    /// 抽完的时候，不在那座城里的，远处多亮起一盏灯；在城里的亮的是你的窗。
    @Test func aLightComesOnFarAway() {
        var outside = Outside(town: Town.shared)
        for place in Backdrop.allCases {
            for seat in place.seats {
                var v = view(place, seat)
                outside.look(v)
                let before = outside.lamps.count
                guard let at = Outside.home(place, seat) else {
                    #expect(place == .rooftop || place == .rain)
                    continue
                }
                v.fresh = 1
                outside.look(v)
                #expect(outside.lamps.count == before + 1, "\(place) \(seat)")
                // 离屏幕边上远着呢，也不压在底下的字上
                #expect(abs(at.x) < 110 && at.y > 300 && at.y < 520, "\(place) \(seat)")
            }
        }
    }

    @Test func theNewestWindowIsTheBrightest() {
        var outside = Outside(town: Town.shared)
        var v = view(.rooftop)
        v.lit = 30
        v.fresh = 1
        v.shown = 0
        outside.look(v)
        // 你的窗那几盏：大小是负的（着色器里画成方的）
        func windows(_ o: Outside) -> [Float] {
            stride(from: 0, to: o.lamps.data.count, by: 3).filter { o.lamps.data[$0].z < 0 }.map { o.lamps.data[$0 + 1].w }
        }
        var lights = windows(outside)
        #expect(lights.count == 30)
        #expect(lights.last == lights.max())
        // 三百多扇都亮过了：从头再来，还是有一扇最亮
        v.lit = MyWindows.count + 5
        outside.look(v)
        lights = windows(outside)
        #expect(lights.count == MyWindows.count && lights[4] == lights.max())
    }

    @Test func snowOnlyFallsAtChristmas() {
        var outside = Outside(town: Town.shared)
        for place in Backdrop.allCases {
            outside.look(view(place))
            #expect(outside.flakes.sprites.count == 0)
        }
        var v = view(.rooftop)
        v.isChristmas = true
        outside.look(v)
        let light = outside.flakes.sprites.count
        v.isRaining = true
        outside.look(v)
        #expect(light > 50 && outside.flakes.sprites.count > light * 2)
        #expect(!outside.isWetGlass)
    }

    @Test func dropsGatherAndRunDown() {
        var glass = WetGlass()
        // 刚打开就已经有水珠
        glass.step(1.0 / 60, busy: 26, width: 390)
        #expect(glass.drops.count > 100)
        for _ in 0..<900 {
            glass.beginFrame()
            glass.step(1.0 / 60, busy: 26, width: 390)
        }
        #expect(glass.drops.count > 60 && glass.drops.count <= 330)
        #expect(glass.drops.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.r > 0 && $0.r < 8 })
        glass.clear()
        #expect(glass.drops.isEmpty)
    }

    /// 手指擦开雾：擦过的地方都记下来，擦下来的水攒成一颗自己往下淌。
    @Test func aFingerClearsTheFog() {
        var glass = WetGlass()
        glass.beginFrame()
        for i in 0..<40 {
            glass.rub(from: V2(Double(i) * 8 - 160, 600), to: V2(Double(i) * 8 - 152, 600))
        }
        #expect(glass.wipes.count == 40)
        let beads = glass.drops.filter(\.isInside)
        #expect(!beads.isEmpty && beads.allSatisfy { $0.y > 600 })
        glass.beginFrame()
        #expect(glass.wipes.count == 0)
    }
}

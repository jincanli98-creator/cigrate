import Foundation
import Testing
@testable import CigrateCore

/// 近景里的气流、细烟、吐出来的那口烟。
struct AirTests {
    @Test func aPushMovesTheAirAndDiesDown() {
        var air = AirGrid(width: 390)
        #expect(air.wind(0, 400).x == 0)
        air.push(0, 400, 40, 100, 0)
        #expect(air.wind(0, 400).x > 60)
        // 远处没动
        #expect(abs(air.wind(0, 700).x) < 0.01)
        for _ in 0..<240 {
            air.step(1.0 / 60)
        }
        let later = air.wind(0, 400)
        #expect(later.x.isFinite && abs(later.x) < 40)
    }

    @Test func swellingPushesAirOutwards() {
        var air = AirGrid(width: 390)
        for _ in 0..<6 {
            air.swell(0, 400, 80, 6)
            air.step(1.0 / 60)
        }
        #expect(air.wind(-90, 400).x < -1)
        #expect(air.wind(90, 400).x > 1)
        #expect(air.wind(0, 300).y < -1)
        air.still()
        #expect(air.wind(90, 400).x == 0)
    }

    @Test func theGridStaysInBounds() {
        // 风再大、问的点再离谱，也不越界、不冒出不是数的数
        var air = AirGrid(width: 475)
        for i in 0..<120 {
            air.push(Double(i % 7) * 60 - 200, Double(i % 11) * 80, 60, 9000, -9000)
            air.step(1.0 / 20)
        }
        for x in stride(from: -900.0, through: 900, by: 90) {
            for y in stride(from: -900.0, through: 1800, by: 90) {
                let g = air.wind(x, y)
                #expect(g.x.isFinite && g.y.isFinite)
            }
        }
    }

    @Test func theWispRisesAndFadesAway() {
        let air = AirGrid(width: 390)
        var wisp = WispSheet()
        for _ in 0..<180 {
            wisp.step(1.0 / 60, at: V2(0, 600), on: true, strength: 1, air: air)
        }
        var vertices: [SIMD4<Float>] = [], indices: [UInt32] = []
        wisp.strips(vertices: &vertices, indices: &indices)
        #expect(!vertices.isEmpty)
        #expect(vertices.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.w >= 0 })
        // 往上走了
        #expect((vertices.map(\.y).min() ?? 600) < 400)
        // 序号都指着真有的顶点
        #expect(indices.allSatisfy { $0 == WispSheet.cut || Int($0) < vertices.count })
        // 灭了以后过一阵就散干净
        for _ in 0..<360 {
            wisp.step(1.0 / 60, at: V2(0, 600), on: false, strength: 0, air: air)
        }
        #expect(wisp.rowCount == 0)
    }

    @Test func theWispDissolvesWhereItWasCutOff() {
        let air = AirGrid(width: 390)
        var wisp = WispSheet()
        for i in 0..<216 {
            wisp.step(1.0 / 60, at: V2(0, 600), on: i < 180, strength: 1, air: air)
        }
        var vertices: [SIMD4<Float>] = [], indices: [UInt32] = []
        wisp.strips(vertices: &vertices, indices: &indices)
        // 灭了半秒多：最底下那一头比上面淡得多，不是一刀切断的平口
        let low = vertices.map(\.y).max() ?? 0
        let end = vertices.filter { $0.y > low - 8 }.map(\.w).max() ?? 1
        let above = vertices.filter { $0.y < low - 110 && $0.y > low - 140 }.map(\.w).max() ?? 0
        #expect(low < 580 && end < above * 0.3)
    }

    @Test func theWispFollowsTheTilt() {
        let air = AirGrid(width: 390)
        var wisp = WispSheet()
        // 手机往右歪：真的上面在画面的左上方
        for _ in 0..<180 {
            wisp.step(1.0 / 60, at: V2(0, 600), on: true, strength: 1, lean: V2(-0.6, -0.8), air: air)
        }
        var vertices: [SIMD4<Float>] = [], indices: [UInt32] = []
        wisp.strips(vertices: &vertices, indices: &indices)
        #expect((vertices.map(\.x).min() ?? 0) < -100)
    }

    @Test func aBreathComesOutAndSpreads() {
        let air = AirGrid(width: 390)
        var mouth = MouthSmoke()
        for _ in 0..<60 {
            mouth.step(1.0 / 60, breath: MouthSmoke.Breath(dense: 0.8), air: air)
        }
        #expect(mouth.puffCount > 40)
        var sprites = Sprites(limit: 900)
        mouth.fill(&sprites)
        #expect(sprites.count == mouth.puffCount)
        // 从屏幕底边往上走
        #expect((sprites.data.map(\.y).min() ?? 844) < 500)
        for _ in 0..<360 {
            mouth.step(1.0 / 60, breath: MouthSmoke.Breath(), air: air)
        }
        #expect(mouth.puffCount == 0)
    }

    @Test func aHardBreathGoesFurther() {
        func reach(_ hard: Double, _ wide: Double) -> Float {
            let air = AirGrid(width: 390)
            var mouth = MouthSmoke()
            for _ in 0..<40 {
                mouth.step(1.0 / 60, breath: MouthSmoke.Breath(dense: 0.8, hard: hard, wide: wide), air: air)
            }
            var sprites = Sprites(limit: 900)
            mouth.fill(&sprites)
            return stride(from: 0, to: sprites.data.count, by: 3).map { sprites.data[$0].y }.min() ?? 844
        }
        #expect(reach(1.2, 0.6) < reach(0.2, 1.6) - 60)
    }

    @Test func aBreathCanBeTakenBack() {
        let air = AirGrid(width: 390)
        var mouth = MouthSmoke()
        for _ in 0..<60 {
            mouth.step(1.0 / 60, breath: MouthSmoke.Breath(dense: 0.8), air: air)
        }
        for _ in 0..<150 {
            mouth.step(1.0 / 60, breath: MouthSmoke.Breath(), back: 1, air: air)
        }
        #expect(mouth.puffCount == 0)
    }

    @Test func smokeRingsComeAndGo() {
        let air = AirGrid(width: 390)
        var mouth = MouthSmoke()
        for _ in 0..<8 {
            mouth.ring()
        }
        // 最多留着五个
        #expect(mouth.ringCount == 5)
        for _ in 0..<330 {
            mouth.step(1.0 / 60, breath: MouthSmoke.Breath(), air: air)
        }
        #expect(mouth.ringCount == 0)
    }

    @Test func spritesStopAtTheLimit() {
        var sprites = Sprites(limit: 3)
        for i in 0..<10 {
            sprites.put(Sprites.four(Double(i), 0, 0, 0), .zero)
        }
        #expect(sprites.count == 3)
        sprites.reset()
        #expect(sprites.count == 0)
    }
}

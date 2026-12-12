import Foundation
import Testing
@testable import CigrateCore

struct TuningTests {
    @Test func missingAndExtraKeysAreFine() throws {
        // 原型导出的参数没有尺寸；以后原型多了这边还没有的参数，也不能读不出来
        let json = #"{"wispRate": 80, "flameHeight": 70, "capsule": false, "somethingNew": 1}"#
        let tuning = try JSONDecoder().decode(Tuning.self, from: Data(json.utf8))
        var expected = Tuning()
        expected.wispRate = 80
        expected.flameHeight = 70
        expected.capsule = false
        #expect(tuning == expected)
    }

    @Test func roundTrips() throws {
        var tuning = Tuning()
        tuning.puffSpeed = 500
        tuning.tobaccoLength = 180
        let data = try JSONEncoder().encode(tuning)
        let decoded = try JSONDecoder().decode(Tuning.self, from: data)
        #expect(decoded == tuning)
    }
}

struct NoiseTests {
    @Test func staysInRange() {
        var hashOK = true, fbmOK = true, fbm2OK = true
        for index in 0..<2000 {
            let x = Double(index) * 0.137 - 100
            let hash = Noise.hash(x)
            if hash < 0 || hash >= 1 { hashOK = false }
            if abs(Noise.fbm(x)) > 1 { fbmOK = false }
            let cloud = Noise.fbm2(x, x * 0.7 + 3)
            if cloud < 0 || cloud > 1 { fbm2OK = false }
        }
        #expect(hashOK)
        #expect(fbmOK)
        #expect(fbm2OK)
    }

    @Test func smoothGoesFromZeroToOne() {
        #expect(Noise.smooth(2, 4, 1) == 0)
        #expect(Noise.smooth(2, 4, 3) == 0.5)
        #expect(Noise.smooth(2, 4, 9) == 1)
    }

    @Test func seededRandomRepeats() {
        var first = SeededRandom(seed: 7), second = SeededRandom(seed: 7)
        var same = true, inRange = true
        for _ in 0..<100 {
            let value = first.range(-3, 5)
            if value != second.range(-3, 5) { same = false }
            if value < -3 || value >= 5 { inRange = false }
        }
        #expect(same)
        #expect(inRange)
    }
}

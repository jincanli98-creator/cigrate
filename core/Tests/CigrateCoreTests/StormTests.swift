import Foundation
import Testing
@testable import CigrateCore

/// 闪电什么时候打、长什么样，雷声什么时候到。
struct StormTests {
    /// 十分钟里打了几道。
    private func strikes(isWild: Bool, seconds: Double = 600) -> [Storm.Strike] {
        var found: [Storm.Strike] = [], isOn = false
        for i in 0..<Int(seconds * 30) {
            let now = Storm.strike(at: Double(i) / 30, isWild: isWild)
            if let now, !isOn {
                found.append(now)
            }
            isOn = now != nil
        }
        return found
    }

    @Test func itStrikesNowAndThen() {
        let wild = strikes(isWild: true), mild = strikes(isWild: false)
        #expect(wild.count > 35 && wild.count < 60)
        #expect(mild.count > 12 && mild.count < 25)
        // 有远有近，有的只在云里亮一下
        #expect(wild.contains { $0.isInside } && wild.contains { !$0.isInside })
        #expect(wild.contains { $0.far < 0.45 } && wild.contains { $0.far > 0.8 })
        #expect(Set(wild.map(\.seed)).count == wild.count)
    }

    /// 看见一道，过一会儿就听见一声；越远越晚。
    @Test func thunderFollowsEveryStrike() {
        var heard = 0
        for i in 0..<(600 * 60) {
            let b: Double = Double(i + 1) / 60
            if Storm.heard(from: Double(i) / 60, to: b, isWild: true) != nil {
                heard += 1
            }
        }
        #expect(abs(heard - strikes(isWild: true).count) <= 1)
        #expect(Storm.delay(far: 0) < Storm.delay(far: 1))
    }

    @Test func itFlashesThenFades() {
        #expect(Storm.glow(0).trunk < 0.5 && Storm.glow(0).reach < 0.2)
        #expect(Storm.glow(0.101).trunk > 0.9 && Storm.glow(0.101).reach == 1)
        // 岔出去的那几条只有头一下看得清
        #expect(Storm.glow(0.241).limb < Storm.glow(0.241).trunk * 0.5)
        #expect(Storm.glow(Storm.length).sky < 0.05)
        // 开着「减弱动态效果」：亮一下就慢慢暗下去，中间不再亮回来
        var last = 2.0
        for i in 11..<80 {
            let now = Storm.glow(Double(i) / 100, isOnce: true).trunk
            #expect(now < last)
            last = now
        }
    }

    @Test func theCrookKeepsItsEnds() {
        let a = V2(-20, 40), b = V2(60, 391)
        let path = Storm.crook(7, a, b, levels: 5, rough: 0.46)
        #expect(path.count == 33 && path.first == a && path.last == b)
        #expect(path.allSatisfy { $0.x.isFinite && abs($0.x) < 260 && $0.y > 0 && $0.y < 440 })
        #expect(Storm.crook(7, a, b, levels: 5, rough: 0.46) == path)
    }
}

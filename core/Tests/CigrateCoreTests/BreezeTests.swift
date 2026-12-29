import Foundation
import Testing
@testable import CigrateCore

/// 每个地方自己的风（Air、Breeze）。它在画面里的样子（烟被吹歪、火苗偏、雨滴打在烟头上、飞机颠一下）在 CloseSceneTests。
struct BreezeTests {
    // MARK: - 每个地方不一样

    @Test func everyPlaceHasItsOwnAir() {
        let places = Backdrop.allCases
        for (index, place) in places.enumerated() {
            for other in places.dropFirst(index + 1) {
                #expect(place.air != other.air, "\(place) \(other)")
            }
        }
        // 暗处什么都没有
        #expect(Backdrop.dark.air == Air())
        for second in 0..<60 {
            #expect(Breeze(place: .dark, side: -1, seed: 12).draft(at: Double(second)) == Draft())
        }
    }

    // MARK: - 风本身

    @Test func gustsComeAndGo() {
        let breeze = Breeze(place: .rooftop, side: 1, seed: 77)
        let air = Backdrop.rooftop.air
        var strongest = 0.0, blowing = 0, starts = 0, was = 0.0
        let steps = Int(180 * 60)
        for step in 0..<steps {
            let now = breeze.gust(at: Double(step) / 60)
            #expect(now >= 0 && now <= 1)
            // 不是一下子就来、一下子就没的
            #expect(abs(now - was) < 0.05)
            strongest = max(strongest, now)
            if now > 0.1 {
                blowing += 1
            }
            if was == 0, now > 0 {
                starts += 1
            }
            was = now
        }
        #expect(strongest > 0.8)
        // 三分钟里二十来阵；大半的时候是平常的小风
        let expected = Int(180 / air.gustEvery)
        #expect(starts >= expected - 1 && starts <= expected + 1)
        let share = Double(blowing) / Double(steps)
        #expect(share > 0.12 && share < 0.45)
        // 问几遍都一样
        #expect(breeze.draft(at: 31.4) == breeze.draft(at: 31.4))
        // 只有天台一阵一阵的
        for second in 0..<120 {
            #expect(Breeze(place: .sea, side: 1, seed: 77).gust(at: Double(second)) == 0)
        }
    }

    @Test func theWindKeepsToItsSide() {
        for place in [Backdrop.rooftop, .sea, .plane] {
            for side in [1.0, -1] {
                let breeze = Breeze(place: place, side: side, seed: 9)
                #expect(breeze.isFromLeft == (side > 0))
                for step in 0..<600 {
                    let draft = breeze.draft(at: Double(step) / 5)
                    #expect(draft.x * side > 0, "\(place)")
                }
            }
        }
        // 暗处、车厢里、雨夜说不出风从哪边来
        #expect(Breeze(place: .dark).isFromLeft == nil)
        #expect(Breeze(place: .train).isFromLeft == nil)
        #expect(Breeze(place: .rain).isFromLeft == nil)
        // 车厢晃：一会儿往左、一会儿往右，平均下来没有往哪边吹
        let train = Breeze(place: .train, side: 1, seed: 3)
        var sum = 0.0, most = 0.0
        for step in 0..<3400 {
            let x = train.draft(at: Double(step) / 100).x
            sum += x
            most = max(most, abs(x))
        }
        #expect(most > 15)
        #expect(abs(sum / 3400) < 1)
    }
}

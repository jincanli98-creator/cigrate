import Foundation
import Testing
@testable import CigrateCore

/// 窗外那座城：跟网页小样长出来的是同一座（数字是 node prototype/close/windows.js numbers 打印的）。
struct TownTests {
    @Test func theDiceAreTheSameAsTheWebPage() {
        var r = Mulberry(7)
        #expect(abs(r() - 0.011704753153026104) < 1e-15)
        #expect(abs(r() - 0.06195825757458806) < 1e-15)
        #expect(abs(r() - 0.97690763277933) < 1e-15)
    }

    @Test func itIsTheSameTownAsTheWebPage() {
        let town = Town.shared
        #expect(town.triangles.count == 60402 * 2)
        #expect(town.lights.count == 7880)
        #expect(abs(town.lights.reduce(0) { $0 + $1.x } - -123938.16548405713) < 0.01)
        #expect(abs(town.lights.reduce(0) { $0 + $1.bright } - 5191.949607963589) < 0.001)
        #expect(town.streaks.count == 109)
        #expect(abs(town.streaks.reduce(0) { $0 + $1.at.y } - 60508.75277757653) < 0.001)
        #expect(town.wet.count == 15)
        #expect(town.points.count == 195)
        #expect(abs(town.points.reduce(0) { $0 + $1.bright } - 10191.7701268145) < 0.001)
        #expect(abs(town.points.reduce(0) { $0 + $1.k } - 103.40619145869277) < 0.001)
        #expect(town.beacons.count == 15)
        #expect(abs(town.star.x - -89.71071428571429) < 1e-6)
        #expect(abs(town.star.y - 546.2857142857142) < 1e-6)
    }

    @Test func yourWindowsAreWhereTheTableSays() {
        let mine = Town.shared.mine
        #expect(mine.count == MyWindows.count)
        #expect(MyWindows.all.count == MyWindows.count)
        for (light, spot) in zip(mine, MyWindows.all) {
            #expect(abs(light.x - spot.x) < 0.001)
            #expect(abs(light.y - spot.y) < 0.001)
            #expect(abs(light.w - spot.w) < 0.001)
            #expect(abs(light.h - spot.h) < 0.001)
        }
    }

    @Test func thereAreEnoughWindowsAndTheyAreInView() {
        // 一天忍住八次也够亮一个多月
        #expect(MyWindows.count >= 240)
        for spot in MyWindows.all {
            // 最窄的手机上也在画面里；都在地平线底下、不落到江边最近的那一截去
            #expect(abs(spot.x) < 180)
            #expect(spot.y > 400 && spot.y < 590)
        }
    }

    @Test func nearThingsHideFarOnes() {
        let town = Town.shared
        // 天上什么都看得见，画面外的什么都看不见
        #expect(town.seen(0, 100, 5000))
        #expect(!town.seen(1000, 100, 5000))
        // 你的窗自己都露在外面
        for light in town.mine {
            #expect(town.seen(light.x, light.y, light.z))
        }
    }
}

import Foundation
import Testing
@testable import CigrateCore

/// 天台那片城：每忍住一次亮一扇「你的窗」，以后还能点开看。
struct SkylineTests {
    @Test func thereAreEnoughWindowsOfYourOwn() {
        // 一天忍住八次也够亮一个多月
        #expect(Skyline.mine.count >= 240)
        #expect(Set(Skyline.mine).count == Skyline.mine.count)
        #expect(Skyline.mineRank.count == Skyline.mine.count)
        for (rank, window) in Skyline.mine.enumerated() {
            #expect(Skyline.mineRank[window] == rank)
        }
    }

    @Test func yourWindowsCanBeSeenEverywhere() {
        for window in Skyline.mine {
            let corner = Skyline.origin(of: window)
            // 不太靠下：记录页顶上、小组件里的画面矮，底下会被截掉
            #expect(corner.y + Skyline.windowHeight <= Skyline.mineLimit)
            #expect(corner.x >= 4)
            #expect(corner.x + Skyline.windowWidth <= Stage.width - 4)
            // 不被前排的楼挡住
            for front in Skyline.buildings.dropFirst(window.row + 1) {
                for building in front where building.x < corner.x + Skyline.windowWidth
                    && building.x + building.wide > corner.x {
                    #expect(building.roof >= corner.y + Skyline.windowHeight)
                }
            }
            // 刚开始就亮着的那些不算你的
            #expect(Skyline.threshold(window) >= Skyline.baseShare)
        }
    }

    @Test func theyLightUpInTheOrderTheyUsedTo() {
        let thresholds = Skyline.mine.map(Skyline.threshold)
        #expect(thresholds == thresholds.sorted())
    }

    @Test func eachResistLightsExactlyOneMore() {
        func litMine(_ resisted: Int) -> Int {
            Skyline.mine.filter { window in
                let building = Skyline.buildings[window.row][window.building]
                return Skyline.isLit(window, building: building, lit: 0.3, resisted: resisted)
            }.count
        }
        #expect(litMine(0) == 0)
        #expect(litMine(1) == 1)
        #expect(litMine(37) == 37)
        #expect(litMine(100_000) == Skyline.mine.count)
    }

    @Test func otherWindowsStillFollowTheShare() {
        // 不是你的窗：照「亮几成」来，亮几成越多亮的越多
        let building = Skyline.buildings[2][3]
        var lowCount = 0, highCount = 0
        for column in 0..<building.columns {
            for floor in 0..<10 {
                let window = Skyline.Window(row: 2, building: building.index, column: column, floor: floor)
                guard Skyline.mineRank[window] == nil else { continue }
                if Skyline.isLit(window, building: building, lit: 0.06, resisted: 0) { lowCount += 1 }
                if Skyline.isLit(window, building: building, lit: 0.56, resisted: 0) { highCount += 1 }
            }
        }
        #expect(highCount >= lowCount)
    }

    @Test func tappingNearAWindowFindsIt() {
        let corner = Skyline.origin(of: Skyline.mine[5])
        let x = corner.x + 1, y = corner.y + 2
        #expect(Skyline.nearestMine(x: x, y: y, resisted: 10) != nil)
        // 第 5 扇还没亮：点不到它
        let found = Skyline.nearestMine(x: x, y: y, resisted: 5, reach: 2)
        #expect(found == nil)
        #expect(Skyline.nearestMine(x: x, y: y, resisted: 6, reach: 2) == 5)
        // 离得太远
        #expect(Skyline.nearestMine(x: x, y: y - 300, resisted: 300) == nil)
    }

    @Test func theNthResistLightsTheNthWindow() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var journal = Journal(startDate: start)
        // 存进去的顺序乱了也照时间先后算
        journal.virtualSmokes = [VirtualSmoke(date: start + 300), VirtualSmoke(date: start + 100),
                                 VirtualSmoke(date: start + 200)]
        #expect(journal.resist(lighting: 0)?.date == start + 100)
        #expect(journal.resist(lighting: 2)?.date == start + 300)
        #expect(journal.resist(lighting: 3) == nil)
        #expect(journal.resist(lighting: -1) == nil)
        #expect(journal.scenery(place: .rooftop, now: start + 400).resisted == 3)
    }
}

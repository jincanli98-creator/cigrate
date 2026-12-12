import Foundation
import Testing
@testable import CigrateCore

struct JournalTests {
    /// 固定用东八区的公历，测试结果不跟着编译机的时区变。
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        return calendar
    }()

    private func date(_ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    @Test func moneySavedFollowsTheOldHabit() {
        // 以前一天 10 根，一根 1.5 块；戒了整两天
        var journal = Journal(startDate: date(12, 1))
        journal.profile = Profile(packPrice: 30, packSize: 20, cigarettesPerDay: 10)
        let now = date(12, 3)
        #expect(abs(journal.cigarettesAvoided(now: now) - 20) < 1e-9)
        #expect(abs(journal.moneySaved(now: now) - 30) < 1e-9)

        // 点了多少根虚拟烟不影响
        journal.virtualSmokes = (0..<50).map { _ in VirtualSmoke(date: date(12, 2)) }
        #expect(journal.resistedCount == 50)
        #expect(abs(journal.moneySaved(now: now) - 30) < 1e-9)

        // 抽了真烟要扣掉
        journal.realSmokes = (0..<4).map { _ in RealSmoke(date: date(12, 2)) }
        #expect(abs(journal.cigarettesAvoided(now: now) - 16) < 1e-9)
        #expect(abs(journal.moneySaved(now: now) - 24) < 1e-9)
    }

    @Test func moneySavedIsNeverNegative() {
        var journal = Journal(startDate: date(12, 1))
        journal.profile = Profile(packPrice: 30, packSize: 20, cigarettesPerDay: 2)
        journal.realSmokes = (0..<9).map { _ in RealSmoke(date: date(12, 1)) }
        #expect(journal.moneySaved(now: date(12, 2)) == 0)
        // 手机的时间被调到开始戒之前
        #expect(journal.cigarettesAvoided(now: date(11, 20)) == 0)
    }

    @Test func aSaveWithoutTheDailyCountStillLoads() throws {
        // 早先的存档里没有「以前一天抽几根」
        let json = #"{"profile": {"packPrice": 30, "packSize": 20}, "startDate": 0, "virtualSmokes": [], "realSmokes": []}"#
        let journal = try JSONDecoder().decode(Journal.self, from: Data(json.utf8))
        #expect(journal.profile.cigarettesPerDay == nil)
        #expect(journal.profile.perDay == Profile.usualPerDay)
        #expect(journal.profile.packPrice == 30)
    }

    @Test func countsByHourOfDay() {
        var journal = Journal(startDate: date(12, 1))
        journal.virtualSmokes = [
            VirtualSmoke(date: date(12, 1, 23)),
            VirtualSmoke(date: date(12, 2, 0)),
            VirtualSmoke(date: date(12, 2, 18)),
            VirtualSmoke(date: date(12, 3, 18)),
        ]
        let counts = journal.resistedByHour(calendar: calendar)
        #expect(counts.count == 24)
        #expect(counts[23] == 1)
        #expect(counts[0] == 1)
        #expect(counts[18] == 2)
        #expect(counts.reduce(0, +) == 4)
    }

    @Test func thePeakHourNeedsEnoughRecords() {
        var journal = Journal(startDate: date(12, 1))
        // 下午三点 5 次，上午九点 4 次：一共 9 次，还不够
        var smokes = (0..<5).map { _ in VirtualSmoke(date: date(12, 1, 15)) }
        smokes += (0..<4).map { _ in VirtualSmoke(date: date(12, 2, 9)) }
        journal.virtualSmokes = smokes
        #expect(journal.peakHour(calendar: calendar) == nil)
        journal.virtualSmokes.append(VirtualSmoke(date: date(12, 3, 15)))
        #expect(journal.peakHour(calendar: calendar) == 15)
    }

    @Test func thePeakHourCountsItsNeighbours() {
        var journal = Journal(startDate: date(12, 1))
        // 上午 10 点 4 次；23 点 3 次、0 点 3 次是跨过半夜连着的一段，比单独的 10 点更集中
        var smokes = (0..<4).map { _ in VirtualSmoke(date: date(12, 1, 10)) }
        smokes += (0..<3).map { _ in VirtualSmoke(date: date(12, 1, 23)) }
        smokes += (0..<3).map { _ in VirtualSmoke(date: date(12, 2, 0)) }
        journal.virtualSmokes = smokes
        // 10 点：2×4 = 8；23 点：2×3 + 3 = 9；0 点：3 + 2×3 = 9，一样多取早的（0 点排在前面）
        #expect(journal.peakHour(calendar: calendar) == 0)
    }

    @Test func emptyPackDoesNotDivideByZero() {
        #expect(Profile(packPrice: 30, packSize: 0).pricePerCigarette == 0)
    }

    @Test func resistedCountOnOneDay() {
        var journal = Journal(startDate: date(12, 1))
        journal.virtualSmokes = [
            VirtualSmoke(date: date(12, 1, 23)),
            VirtualSmoke(date: date(12, 2, 0)),
            VirtualSmoke(date: date(12, 2, 18)),
        ]
        #expect(journal.resistedCount(on: date(12, 1), calendar: calendar) == 1)
        #expect(journal.resistedCount(on: date(12, 2), calendar: calendar) == 2)
        #expect(journal.resistedCount(on: date(12, 3), calendar: calendar) == 0)
    }

    @Test func smokeFreeDaysCountFromStart() {
        let journal = Journal(startDate: date(12, 1, 23))
        #expect(journal.smokeFreeDays(now: date(12, 1, 23), calendar: calendar) == 0)
        // 按日历上的天算，不按满 24 小时
        #expect(journal.smokeFreeDays(now: date(12, 2, 0), calendar: calendar) == 1)
        #expect(journal.smokeFreeDays(now: date(12, 11), calendar: calendar) == 10)
    }

    @Test func realSmokeRestartsTheStreakButKeepsTheRest() {
        var journal = Journal(startDate: date(12, 1))
        journal.virtualSmokes = [VirtualSmoke(date: date(12, 2))]
        journal.realSmokes = [RealSmoke(date: date(12, 5)), RealSmoke(date: date(12, 3))]
        #expect(journal.smokeFreeDays(now: date(12, 5, 20), calendar: calendar) == 0)
        #expect(journal.smokeFreeDays(now: date(12, 8), calendar: calendar) == 3)
        #expect(journal.resistedCount == 1)
    }

    @Test func reliefRateIgnoresSkippedAnswers() {
        var journal = Journal(startDate: date(12, 1))
        #expect(journal.reliefRate == nil)
        journal.virtualSmokes = [
            VirtualSmoke(date: date(12, 1), craving: .gone),
            VirtualSmoke(date: date(12, 1), craving: .less),
            VirtualSmoke(date: date(12, 1), craving: .same),
            VirtualSmoke(date: date(12, 1), craving: .same),
            VirtualSmoke(date: date(12, 1), craving: nil),
        ]
        #expect(journal.reliefRate == 0.5)
    }

    @Test func survivesSavingAndLoading() throws {
        var journal = Journal(startDate: date(12, 1))
        journal.profile = Profile(packPrice: 26.5, packSize: 20, cigarettesPerDay: 15)
        journal.virtualSmokes = [VirtualSmoke(date: date(12, 2), craving: .less), VirtualSmoke(date: date(12, 3))]
        journal.realSmokes = [RealSmoke(date: date(12, 4))]
        let data = try JSONEncoder().encode(journal)
        let loaded = try JSONDecoder().decode(Journal.self, from: data)
        #expect(loaded == journal)
    }
}

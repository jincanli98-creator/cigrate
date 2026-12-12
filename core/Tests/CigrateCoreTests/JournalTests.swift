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

    @Test func moneySavedCountsOneCigarettePerResist() {
        var journal = Journal(startDate: date(12, 1))
        journal.profile = Profile(packPrice: 30, packSize: 20)
        journal.virtualSmokes = [VirtualSmoke(date: date(12, 1)), VirtualSmoke(date: date(12, 2))]
        #expect(journal.resistedCount == 2)
        #expect(abs(journal.moneySaved - 3) < 1e-9)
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
        journal.profile = Profile(packPrice: 26.5, packSize: 20)
        journal.virtualSmokes = [VirtualSmoke(date: date(12, 2), craving: .less), VirtualSmoke(date: date(12, 3))]
        journal.realSmokes = [RealSmoke(date: date(12, 4))]
        let data = try JSONEncoder().encode(journal)
        let loaded = try JSONDecoder().decode(Journal.self, from: data)
        #expect(loaded == journal)
    }
}

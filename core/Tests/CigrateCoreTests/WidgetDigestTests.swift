import Foundation
import Testing
@testable import CigrateCore

/// 交给小组件的那份摘要：照它算出来的数要跟原来的记录一样，而且要小。
struct WidgetDigestTests {
    private let day = 86_400.0

    /// 固定用东八区的公历，测试结果不跟着编译机的时区变。
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        return calendar
    }()

    private func date(_ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    /// 戒了二十天：忍住了四百次（今天十来次），有三天抽过真烟，其中一天抽了两根。
    private func sample(now: Date, smokedToday: Bool) -> Journal {
        var journal = Journal(startDate: now - 20 * day)
        journal.profile = Profile(packPrice: 30, packSize: 20, cigarettesPerDay: 15)
        journal.reason = "x"
        for index in 0..<400 {
            let ago: Double = index < 5 ? Double(index) * 600 : Double(index) / 400 * 20 * day
            journal.virtualSmokes.append(VirtualSmoke(date: now - ago, craving: .less))
        }
        journal.realSmokes = [RealSmoke(date: now - 12 * day), RealSmoke(date: now - 12 * day + 3600),
                              RealSmoke(date: now - 6 * day), RealSmoke(date: now - 2 * day)]
        if smokedToday {
            journal.realSmokes.append(RealSmoke(date: now - 1800))
        }
        return journal
    }

    @Test func theWidgetSeesTheSameNumbers() {
        let now = date(12, 16, 15)
        for smokedToday in [false, true] {
            let journal = sample(now: now, smokedToday: smokedToday)
            let copy = WidgetDigest(journal, calendar: calendar).journal
            // 现在，和往后几天的零点（小组件会提前把后面几天排好）
            let moments = [now] + (1...8).map { calendar.startOfDay(for: now) + Double($0) * day }
            for moment in moments {
                #expect(copy.cleanDays(now: moment, calendar: calendar)
                        == journal.cleanDays(now: moment, calendar: calendar))
                #expect(copy.daysToDawn(now: moment, calendar: calendar)
                        == journal.daysToDawn(now: moment, calendar: calendar))
                #expect(copy.scenery(place: .rooftop, now: moment, calendar: calendar)
                        == journal.scenery(place: .rooftop, now: moment, calendar: calendar))
                #expect(copy.resistedCount(on: moment, calendar: calendar)
                        == journal.resistedCount(on: moment, calendar: calendar))
                #expect(abs(copy.moneySaved(now: moment) - journal.moneySaved(now: moment)) < 1e-9)
            }
            // 今天确实有忍住的次数，上面那几条才不是空比
            #expect(journal.resistedCount(on: now, calendar: calendar) >= 5)
        }
    }

    @Test func aFreshJournalStaysFresh() {
        let now = date(12, 16)
        let journal = Journal(startDate: now)
        let digest = WidgetDigest(journal, calendar: calendar)
        #expect(digest.smokyDays.isEmpty)
        #expect(digest.resisted.isEmpty)
        #expect(digest.journal == journal)
    }

    @Test func itOnlyKeepsWhatTheWidgetNeeds() {
        let now = date(12, 16, 15)
        let digest = WidgetDigest(sample(now: now, smokedToday: true), calendar: calendar)
        // 四个抽过真烟的日子各留一笔，笔数还是五
        #expect(digest.smokyDays.count == 4)
        #expect(digest.realCount == 5)
        #expect(digest.journal.realSmokes.count == 5)
        // 忍住的时刻只留最近的那些，更早的只留次数
        #expect(digest.resisted.count == WidgetDigest.recent)
        #expect(digest.resisted == digest.resisted.sorted())
        #expect(digest.journal.reason == nil)
    }

    @Test func itIsSmallAndSurvivesEncoding() throws {
        // 用了两年、记得很勤的人：一万多次忍住，三千根真烟
        let now = date(12, 16, 15)
        var journal = Journal(startDate: now - 730 * day)
        for index in 0..<12_000 {
            journal.virtualSmokes.append(VirtualSmoke(date: now - Double(index) * 5000))
        }
        for index in 0..<3000 {
            journal.realSmokes.append(RealSmoke(date: now - Double(index) * 7200))
        }
        let digest = WidgetDigest(journal, calendar: calendar)
        let data = try JSONEncoder().encode(digest)
        #expect(data.count < 16_000)
        #expect(try JSONDecoder().decode(WidgetDigest.self, from: data) == digest)
    }
}

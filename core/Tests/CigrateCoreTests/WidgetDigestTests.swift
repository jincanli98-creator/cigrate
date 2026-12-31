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

    /// 用了二十天：忍住了四百次（今天十来次）；十几天前抽过两根真烟，最近九天天天有几根。
    private func sample(now: Date, smokedToday: Bool) -> Journal {
        var journal = Journal(startDate: now - 20 * day)
        journal.profile = Profile(packPrice: 30, packSize: 20, cigarettesPerDay: 15)
        journal.reason = "x"
        for index in 0..<400 {
            let ago: Double = index < 5 ? Double(index) * 600 : Double(index) / 400 * 20 * day
            journal.virtualSmokes.append(VirtualSmoke(date: now - ago, craving: .less))
        }
        journal.realSmokes = [RealSmoke(date: now - 12 * day), RealSmoke(date: now - 12 * day + 3600)]
        for ago in 1...9 {
            for index in 0...(ago % 4) {
                journal.realSmokes.append(RealSmoke(date: now - Double(ago) * day - Double(index) * 1800))
            }
        }
        if smokedToday {
            journal.realSmokes.append(RealSmoke(date: now - 1800))
            journal.realSmokes.append(RealSmoke(date: now - 600))
        }
        return journal
    }

    @Test func theWidgetSeesTheSameNumbers() {
        let now = date(12, 16, 15)
        for smokedToday in [false, true] {
            let journal = sample(now: now, smokedToday: smokedToday)
            let copy = WidgetDigest(journal, now: now, calendar: calendar).journal
            // 现在，和往后几天的零点（小组件会提前把后面几天排好）
            let moments = [now] + (1...8).map { calendar.startOfDay(for: now) + Double($0) * day }
            for moment in moments {
                #expect(copy.realCount(on: moment, calendar: calendar)
                        == journal.realCount(on: moment, calendar: calendar))
                #expect(copy.reduction(now: moment, calendar: calendar)
                        == journal.reduction(now: moment, calendar: calendar))
                #expect(copy.skyline(now: moment, calendar: calendar)
                        == journal.skyline(now: moment, calendar: calendar))
                #expect(copy.resistedCount(on: moment, calendar: calendar)
                        == journal.resistedCount(on: moment, calendar: calendar))
                #expect(isSame(copy.bill(.all, now: moment, calendar: calendar),
                               journal.bill(.all, now: moment, calendar: calendar)))
            }
            // 今天确实有忍住的次数、有真烟，天色也不在两头，上面那几条才不是空比
            #expect(journal.resistedCount(on: now, calendar: calendar) >= 5)
            #expect(journal.realCount(on: now, calendar: calendar) == (smokedToday ? 2 : 0))
            let gone = journal.reduction(now: now, calendar: calendar)
            #expect(gone > 0.5 && gone < 1)
        }
    }

    /// 两笔账一样：几包几根一个不差，钱差不到一分。
    private func isSame(_ one: SavingsBill, _ other: SavingsBill) -> Bool {
        one.style == other.style && one.usual == other.usual && one.real == other.real && one.carried == other.carried
            && abs(one.savedCost - other.savedCost) < 1e-6
    }

    /// 买烟的时候记的人，用了 days 天：每隔 gap 天买 count 包，最后一次是 last 天以前；头 sticks 天挑的是一根一根记。
    private func buyer(now: Date, days: Int, gap: Double, count: Int = 1, last: Double = 0.4, sticks: Int = 0) -> Journal {
        var journal = Journal(startDate: now - Double(days) * day)
        journal.profile = Profile(packPrice: 26.5, packsPerWeek: 6)
        let change = journal.startDate + Double(sticks) * day
        if sticks > 0 {
            journal.chooseLogStyle(.sticks, now: journal.startDate)
            for index in 0..<(sticks * 8) {
                journal.realSmokes.append(RealSmoke(date: journal.startDate + Double(index) * day / 8 + 600))
            }
        }
        journal.chooseLogStyle(.packs, now: change)
        var purchases: [PackPurchase] = []
        var moment = now - last * day
        while moment >= change {
            // 价钱变过几回
            purchases.append(PackPurchase(date: moment, count: count, price: purchases.count % 3 == 0 ? 27 : 26.5))
            moment -= gap * day
        }
        journal.packs = purchases
        return journal
    }

    @Test func theWidgetSeesTheSamePacks() throws {
        let now = date(12, 16, 15)
        var back = buyer(now: now, days: 300, gap: 1.3)
        back.realSmokes = (0..<30).map { RealSmoke(date: now - Double($0) * 7200) }
        back.logging = [LogChoice(.packs, since: back.startDate), LogChoice(.sticks, since: now - 3 * day)]
        // 挑记法以前零星记过几根的：那几根不进账，两种记法都是
        var spotty = buyer(now: now, days: 25, gap: 2.3)
        spotty.startDate = now - 90 * day
        spotty.realSmokes = [80.0, 79.9, 40, 26].map { RealSmoke(date: now - $0 * day) }
        var counted = Journal(startDate: now - 300 * day)
        counted.realSmokes = [250.0, 100, 45].map { RealSmoke(date: now - $0 * day) }
        counted.chooseLogStyle(.sticks, now: now - 40 * day)
        counted.realSmokes += (0..<120).map { RealSmoke(date: now - Double($0) * day / 3) }
        #expect(counted.bill(.all, now: now, calendar: calendar).real == 120)
        // 挑记法的那天上午已经记过几根：不进账，可那天一共几根还得对得上
        let noon = calendar.startOfDay(for: now) - 29.5 * day
        var halfDay = Journal(startDate: now - 90 * day)
        halfDay.realSmokes = (1...4).map { RealSmoke(date: noon - Double($0) * 3600) }
        halfDay.chooseLogStyle(.sticks, now: noon)
        halfDay.realSmokes += (0..<60).map { RealSmoke(date: noon + Double($0) * 10_800 + 60) }
        halfDay.chooseLogStyle(.packs, now: noon + 10 * day)
        halfDay.packs = [12.0, 20].map { PackPurchase(date: noon + $0 * day, price: 25) }
        #expect(halfDay.lately(now: now, calendar: calendar).sticks == 64)
        let journals = [
            // 一直买烟的时候记；换过来不久（天色看的那三十天里两样都有）；一条一条买；很久没买了；还没买过；又换回一根一根记的
            buyer(now: now, days: 400, gap: 1.7), buyer(now: now, days: 200, gap: 2.1, sticks: 185),
            buyer(now: now, days: 500, gap: 14, count: 10), buyer(now: now, days: 400, gap: 1.2, last: 210),
            buyer(now: now, days: 60, gap: 100, last: 90, sticks: 50), back, spotty, counted, halfDay,
        ]
        for (index, journal) in journals.enumerated() {
            let digest = WidgetDigest(journal, now: now, calendar: calendar)
            let copy = digest.journal
            #expect(copy.logStyle == journal.logStyle)
            let moments = [now] + (1...8).map { calendar.startOfDay(for: now) + Double($0) * day }
            for moment in moments {
                let one = copy.lately(now: moment, calendar: calendar), other = journal.lately(now: moment, calendar: calendar)
                #expect(one.span == other.span && one.missing == other.missing && one.sticks == other.sticks)
                #expect(abs(one.packs - other.packs) < 1e-9 && abs(one.cost - other.cost) < 1e-6, "第 \(index) 份")
                #expect(copy.skyline(now: moment, calendar: calendar) == journal.skyline(now: moment, calendar: calendar))
                #expect(isSame(copy.bill(.all, now: moment, calendar: calendar),
                               journal.bill(.all, now: moment, calendar: calendar)), "第 \(index) 份")
            }
            #expect(copy.packSpan()?.since == journal.packSpan()?.since)
            #expect(copy.packSpan()?.count == journal.packSpan()?.count)
            // 用得久的，早先买的合成了一个数，没有一笔一笔全带着
            if let bought = digest.bought, journal.startDate < now - 200 * day {
                #expect(bought.dates.count < journal.packs?.count ?? 0 && digest.opening != nil)
            }
            #expect(try JSONDecoder().decode(WidgetDigest.self, from: JSONEncoder().encode(digest)) == digest)
        }
    }

    @Test func aFreshJournalStaysFresh() {
        let now = date(12, 16)
        let journal = Journal(startDate: now)
        let digest = WidgetDigest(journal, now: now, calendar: calendar)
        #expect(digest.smoked == [])
        #expect(digest.resisted.isEmpty)
        #expect(digest.journal == journal)
    }

    @Test func itOnlyKeepsWhatTheWidgetNeeds() {
        let now = date(12, 16, 15)
        let journal = sample(now: now, smokedToday: true)
        let digest = WidgetDigest(journal, now: now, calendar: calendar)
        // 真烟的时刻只留最近这些天的（今天和前八天），更早的只留笔数
        let from = calendar.startOfDay(for: now) - Double(WidgetDigest.smokedDays) * day
        let lately = journal.realSmokes.map(\.date).filter { $0 >= from }.sorted()
        #expect(digest.smoked == lately)
        #expect(lately.count < journal.realSmokes.count)
        #expect(digest.realCount == journal.realSmokes.count)
        #expect(digest.journal.realSmokes.count == journal.realSmokes.count)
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
        let digest = WidgetDigest(journal, now: now, calendar: calendar)
        let data = try JSONEncoder().encode(digest)
        #expect(data.count < 16_000)
        #expect(try JSONDecoder().decode(WidgetDigest.self, from: data) == digest)

        // 买烟的时候记的，一天两包、一包一包点，时刻都带着零头；三个月以前还是一根一根记的
        journal.packs = (0..<180).map { PackPurchase(date: now - Double($0) * 43_199.123_456, price: 27.5) }
        journal.logging = [LogChoice(.sticks, since: journal.startDate), LogChoice(.packs, since: now - 90 * day)]
        let bigger = try JSONEncoder().encode(WidgetDigest(journal, now: now, calendar: calendar))
        #expect(bigger.count < 16_000)
    }
}

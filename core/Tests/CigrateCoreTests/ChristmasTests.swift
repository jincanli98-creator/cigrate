import Foundation
import Testing
@testable import CigrateCore

/// 圣诞那几天：哪几天、天台换成什么样、哪几扇窗是彩色的、雪橇什么时候来。
struct ChristmasTests {
    /// 固定用东八区的公历，测试结果不跟着编译机的时区变。
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        return calendar
    }()

    private func date(_ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0, year: Int = 2026) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    // MARK: - 哪几天

    @Test func itIsAWeekInDecember() {
        #expect(!Christmas.isOn(date(12, 19, 23, 59), calendar: calendar))
        #expect(Christmas.isOn(date(12, 20, 0), calendar: calendar))
        #expect(Christmas.isOn(date(12, 24, 20), calendar: calendar))
        #expect(Christmas.isOn(date(12, 26, 23, 59), calendar: calendar))
        #expect(!Christmas.isOn(date(12, 27, 0), calendar: calendar))
        #expect(!Christmas.isOn(date(1, 1), calendar: calendar))
        #expect(!Christmas.isOn(date(6, 24), calendar: calendar))
        // 每年都有
        #expect(Christmas.isOn(date(12, 25, year: 2031), calendar: calendar))
    }

    @Test func theNextOneIsNeverInThePast() {
        // 还没到的：今年的。过完了的：明年的
        #expect(Christmas.season(from: date(3, 1), calendar: calendar).start == date(12, 20, 0))
        #expect(Christmas.season(from: date(12, 25), calendar: calendar).start == date(12, 20, 0))
        #expect(Christmas.season(from: date(12, 27, 0), calendar: calendar).start == date(12, 20, 0, year: 2027))
        #expect(Christmas.season(from: date(12, 31), calendar: calendar).end == date(12, 27, 0, year: 2027))
        #expect(Christmas.season(from: .distantPast, calendar: calendar).end > .distantPast)
    }

    @Test func theEveAndTheDay() {
        #expect(Christmas.feast(on: date(12, 23, 23, 59), calendar: calendar) == nil)
        #expect(Christmas.feast(on: date(12, 24, 0), calendar: calendar) == .eve)
        #expect(Christmas.feast(on: date(12, 24, 23, 59), calendar: calendar) == .eve)
        #expect(Christmas.feast(on: date(12, 25, 9), calendar: calendar) == .day)
        #expect(Christmas.feast(on: date(12, 26), calendar: calendar) == nil)
        #expect(Christmas.feast(on: date(11, 24), calendar: calendar) == nil)
    }

    @Test func phonesOnOtherCalendarsKeepTheSameDays() {
        for identifier in [Calendar.Identifier.buddhist, .chinese, .hebrew, .islamicUmmAlQura, .japanese] {
            var other = Calendar(identifier: identifier)
            other.timeZone = calendar.timeZone
            #expect(!Christmas.isOn(date(12, 19, 23, 59), calendar: other))
            #expect(Christmas.isOn(date(12, 20, 0), calendar: other))
            #expect(!Christmas.isOn(date(12, 27, 0), calendar: other))
            #expect(Christmas.feast(on: date(12, 24, 22), calendar: other) == .eve)
        }
        // 时区跟着手机：同一刻，北京已经是 20 日，伦敦还是 19 日
        var london = Calendar(identifier: .gregorian)
        london.timeZone = TimeZone(secondsFromGMT: 0)!
        #expect(Christmas.isOn(date(12, 20, 1), calendar: calendar))
        #expect(!Christmas.isOn(date(12, 20, 1), calendar: london))
    }

    // MARK: - 天台

    @Test func theRooftopKnowsWhatDayItIs() {
        let journal = Journal(startDate: date(12, 1))
        let before = journal.scenery(place: .rooftop, now: date(12, 19), calendar: calendar)
        let during = journal.scenery(place: .rooftop, now: date(12, 21), calendar: calendar)
        let after = journal.scenery(place: .rooftop, now: date(12, 27), calendar: calendar)
        #expect(!before.isChristmas && during.isChristmas && !after.isChristmas)
        // 窗边别的都不受影响，还是有月亮的夜里，飘着小雪
        #expect(during.days == Scenery.clearNight && !during.isRaining)
        // 记录页上那座城，天色还照少抽了多少走（一根没抽，早就日出了）
        let city = journal.skyline(now: date(12, 21), calendar: calendar)
        #expect(city.isChristmas && !city.isRaining)
        #expect(city.days == Scenery.dawnDays)
        // 刚开始的那两天：那座城还是「该下雨」的日子，只是下的是雪
        let fresh = Journal(startDate: date(12, 23)).skyline(now: date(12, 24), calendar: calendar)
        #expect(fresh.isRaining && fresh.isChristmas)
        // 平常的样子默认是关着的
        #expect(!Scenery().isChristmas)
        #expect(Scenery().festive.isEmpty)
    }

    @Test func windowsLitThatWeekAreColoredForGood() {
        var journal = Journal(startDate: date(12, 1))
        journal.virtualSmokes = [
            VirtualSmoke(date: date(12, 2)), VirtualSmoke(date: date(12, 19, 23, 59)),
            VirtualSmoke(date: date(12, 20, 0)), VirtualSmoke(date: date(12, 24, 21)),
            VirtualSmoke(date: date(12, 26, 23, 59)), VirtualSmoke(date: date(12, 27, 0)),
            VirtualSmoke(date: date(12, 25, 8, year: 2027)), VirtualSmoke(date: date(3, 1, year: 2028)),
        ]
        #expect(journal.christmasWindows(calendar: calendar) == [2, 3, 4, 6])
        // 过了节也留着
        let summer = date(7, 1, year: 2028)
        for view in [journal.scenery(place: .rooftop, now: summer, calendar: calendar),
                     journal.skyline(now: summer, calendar: calendar)] {
            #expect(!view.isChristmas)
            #expect(view.festive == [2, 3, 4, 6])
        }
        // 存的顺序不一定是先后：照时间先后数，跟「第几扇是哪一次」对得上
        journal.virtualSmokes.reverse()
        #expect(journal.christmasWindows(calendar: calendar) == [2, 3, 4, 6])
        for window in [2, 3, 4, 6] {
            let smoke = journal.resist(lighting: window)
            #expect(smoke.map { Christmas.isOn($0.date, calendar: calendar) } == true)
        }
        #expect(Journal(startDate: date(12, 1)).christmasWindows(calendar: calendar).isEmpty)
    }

    @Test func onlyYourOwnWindowsAreColored() {
        // 你的窗都点亮了以后再忍住的，没有自己的一扇：不会数出界
        var journal = Journal(startDate: date(12, 1))
        journal.virtualSmokes = (0..<500).map { VirtualSmoke(date: date(12, 21) + Double($0) * 60) }
        let windows = journal.christmasWindows(calendar: calendar)
        #expect(windows.count == MyWindows.count)
        #expect(windows.max() == MyWindows.count - 1)
    }

    @Test func theWidgetKeepsTheColors() throws {
        // 圣诞忍住了几次，后来又忍住了好几百次：小组件的摘要只带最近的那些，那几扇窗还得是彩色的
        var journal = Journal(startDate: date(12, 10))
        for index in 0..<30 {
            journal.virtualSmokes.append(VirtualSmoke(date: date(12, 10) + Double(index) * 12 * 3600))
        }
        for index in 0..<500 {
            journal.virtualSmokes.append(VirtualSmoke(date: date(12, 27) + Double(index) * 3600))
        }
        let expected = journal.christmasWindows(calendar: calendar)
        #expect(!expected.isEmpty)
        let digest = WidgetDigest(journal, calendar: calendar)
        let data = try JSONEncoder().encode(digest)
        let copy = try JSONDecoder().decode(WidgetDigest.self, from: data).journal
        #expect(copy.resistedCount == journal.resistedCount)
        // 手机在哪个时区都一样
        for hours in [-11, 0, 8, 13] {
            var other = Calendar(identifier: .gregorian)
            other.timeZone = TimeZone(secondsFromGMT: hours * 3600)!
            #expect(copy.christmasWindows(calendar: other) == expected)
        }
        let now = date(2, 1, year: 2027)
        #expect(copy.skyline(now: now, calendar: calendar) == journal.skyline(now: now, calendar: calendar))
        #expect(copy.resistedCount(on: now, calendar: calendar) == journal.resistedCount(on: now, calendar: calendar))
        // 早先的摘要里没有这一项：照样读得出来
        let old = #"{"startDate":0,"profile":{"packPrice":25,"packSize":20},"smokyDays":[],"realCount":0,"resisted":[10],"total":3}"#
        let early = try JSONDecoder().decode(WidgetDigest.self, from: Data(old.utf8))
        #expect(early.festive == nil)
        #expect(early.journal.resistedCount == 3)
    }

    // MARK: - 雪橇

    @Test func theSleighOnlyComesAtChristmas() {
        for place in Backdrop.allCases {
            #expect(!Sighting.sleigh.canHappen(in: Scenery(place: place, days: 10)))
            let sees = place != .dark && place != .rain
            #expect(Sighting.sleigh.canHappen(in: Scenery(place: place, days: 10, isChristmas: true)) == sees)
        }
        // 下着大雪也飞；猫也出来，不打闪，看不见星星
        let blizzard = Scenery(place: .rooftop, days: 1, isRaining: true, isChristmas: true)
        #expect(Sighting.allCases.filter { $0.canHappen(in: blizzard) } == [.cat, .nightFlight, .sleigh])
        // 平常下雨的日子跟原来一样
        let wet = Scenery(place: .rooftop, days: 1, isRaining: true)
        #expect(Sighting.allCases.filter { $0.canHappen(in: wet) } == [.nightFlight, .lightning])
    }

    @Test func theFirstOneIsPromised() {
        let snowy = Scenery(place: .rooftop, days: 10, isChristmas: true)
        for seed in 0..<30 {
            // 今年还没碰上过：头一件就是它，比头一根的流星还先
            #expect(SightingPlan(seed: seed, scenery: snowy, owed: .sleigh).slots.first?.sighting == .sleigh)
            #expect(SightingPlan(seed: seed, scenery: snowy, isFirstEver: true, owed: .sleigh)
                .slots.first?.sighting == .sleigh)
            // 碰不上的地方（暗处、雨夜，平常的日子）不会硬塞
            let plain = Scenery(place: .rooftop, days: 10)
            #expect(SightingPlan(seed: seed, scenery: plain, owed: .sleigh) == SightingPlan(seed: seed, scenery: plain))
        }

        var journal = Journal(startDate: date(12, 1))
        #expect(!journal.owesSleigh(now: date(12, 19), calendar: calendar))
        #expect(journal.owesSleigh(now: date(12, 20), calendar: calendar))
        journal.sightings = [SightingRecord(.cat, date: date(12, 21))]
        #expect(journal.owesSleigh(now: date(12, 22), calendar: calendar))
        journal.sightings?.append(SightingRecord(.sleigh, date: date(12, 22)))
        #expect(!journal.owesSleigh(now: date(12, 23), calendar: calendar))
        // 明年再给一次
        #expect(journal.owesSleigh(now: date(12, 23, year: 2027), calendar: calendar))
    }

}

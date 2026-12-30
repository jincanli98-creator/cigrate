import Foundation
import Testing
@testable import CigrateCore

/// 一程：短的是一趟高铁、一趟航班，长的是戒烟的头三十天。
struct JourneyTests {
    /// 固定用东八区的公历，测试结果不跟着编译机的时区变。
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        return calendar
    }()

    private func date(_ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    @Test func aTripCountsDownToArrival() {
        let trip = Trip(kind: .train, start: date(12, 1, 9), arrival: date(12, 1, 13))
        #expect(trip.backdrop == .train)
        #expect(trip.progress(at: date(12, 1, 9)) == 0)
        #expect(abs(trip.progress(at: date(12, 1, 10)) - 0.25) < 1e-9)
        #expect(trip.remaining(at: date(12, 1, 10)) == 3 * 3600)
        #expect(!trip.hasArrived(at: date(12, 1, 12, 59)))
        // 到站以后不再往前走
        #expect(trip.hasArrived(at: date(12, 1, 13)))
        #expect(trip.progress(at: date(12, 1, 15)) == 1)
        #expect(trip.remaining(at: date(12, 1, 15)) == 0)
        #expect(Trip(kind: .plane, start: date(12, 1), arrival: date(12, 1)).backdrop == .plane)
    }

    @Test func aTripLastsUntilItIsEnded() {
        var trip = Trip(kind: .plane, start: date(12, 1, 9), arrival: date(12, 1, 11))
        #expect(trip.duration(until: date(12, 1, 10)) == 3600)
        // 晚点了一小时才结束：算到真的结束
        trip.end = date(12, 1, 12)
        #expect(trip.duration(until: date(12, 1, 20)) == 3 * 3600)
    }

    /// 自己填多久到：数字从右边推进来，按 2、3、5 是 2:35。
    @Test func typedTimesReadLikeAClock() {
        func typed(_ digits: Int...) -> TimeEntry {
            var entry = TimeEntry(minutes: 120)
            for digit in digits { entry.press(digit) }
            return entry
        }
        // 没按以前摆着原来的时间；一按就从头填
        #expect(TimeEntry(minutes: 125).hours == 2 && TimeEntry(minutes: 125).minutes == 5)
        #expect(TimeEntry(minutes: 125).total == 125 && TimeEntry(minutes: 0).total == 0)
        #expect(typed(2, 3, 5).total == 155 && typed(2, 3, 5).hours == 2 && typed(2, 3, 5).minutes == 35)
        #expect(typed(4, 5).total == 45)
        #expect(typed(9, 0).total == 90)
        #expect(typed(1, 2, 3, 0).total == 750)
        // 前头的 0 不占地方，满四个就按不进去了
        #expect(typed(0, 0, 2, 0, 5).total == 125)
        #expect(typed(1, 2, 3, 0, 7).total == 750)
        // 0 和比一整天还长的不行
        #expect(!typed(0).isValid && !typed(9, 9, 0, 0).isValid)
        #expect(typed(1).isValid && typed(2, 4, 0, 0).isValid && !typed(2, 4, 0, 1).isValid)
        // 退格：一个一个退，退光了是 0；还没按过的整个清掉
        var entry = typed(2, 3, 5)
        entry.erase()
        #expect(entry.total == 23)
        entry.erase()
        entry.erase()
        entry.erase()
        #expect(entry.total == 0 && !entry.isValid)
        var untouched = TimeEntry(minutes: 125)
        untouched.erase()
        #expect(untouched.total == 0)
    }

    @Test func resistedDuringATripOnlyCountsThatTrip() {
        var journal = Journal(startDate: date(12, 1, 8))
        journal.virtualSmokes = [
            VirtualSmoke(date: date(12, 1, 8, 30)), VirtualSmoke(date: date(12, 1, 9, 40)),
            VirtualSmoke(date: date(12, 1, 11)), VirtualSmoke(date: date(12, 1, 14)),
        ]
        var trip = Trip(kind: .train, start: date(12, 1, 9), arrival: date(12, 1, 13))
        // 还在路上：算到现在
        #expect(journal.resistedCount(during: trip, now: date(12, 1, 10)) == 1)
        #expect(journal.resistedCount(during: trip, now: date(12, 1, 15)) == 3)
        // 结束了：只算到结束
        trip.end = date(12, 1, 13)
        #expect(journal.resistedCount(during: trip, now: date(12, 1, 15)) == 2)
    }

    @Test func realSmokesAreCountedByTheDay() {
        var journal = Journal(startDate: date(12, 1))
        #expect(journal.lastRealSmoke == nil)
        // 5 号抽了两根，11 号一根
        journal.realSmokes = [RealSmoke(date: date(12, 5, 9)), RealSmoke(date: date(12, 5, 21)),
                              RealSmoke(date: date(12, 11, 8))]
        #expect(journal.realCount(on: date(12, 5), calendar: calendar) == 2)
        #expect(journal.realCount(on: date(12, 6), calendar: calendar) == 0)
        #expect(journal.realCount(on: date(12, 11, 23), calendar: calendar) == 1)
        #expect(journal.lastRealSmoke == date(12, 11, 8))
        // 连续没抽的天数是从上一根数起的
        #expect(journal.smokeFreeDays(now: date(12, 11), calendar: calendar) == 0)
        #expect(journal.smokeFreeDays(now: date(12, 14), calendar: calendar) == 3)
    }

    @Test func everyResistedCravingLightsAWindow() {
        var journal = Journal(startDate: date(12, 1))
        #expect(journal.scenery(place: .rooftop, now: date(12, 2), calendar: calendar).resisted == 0)
        // 记的先后不要紧：第几扇窗是哪一次点亮的，照时间排
        journal.virtualSmokes = [5, 3, 4].map { VirtualSmoke(date: date(12, $0)) }
        #expect(journal.scenery(place: .rooftop, now: date(12, 6), calendar: calendar).resisted == 3)
        #expect(journal.skyline(now: date(12, 6), calendar: calendar).resisted == 3)
        #expect(journal.resist(lighting: 0)?.date == date(12, 3))
        #expect(journal.resist(lighting: 2)?.date == date(12, 5))
        #expect(journal.resist(lighting: 3) == nil)
    }

    /// 窗边不管记了什么，总是有月亮的晴天夜里：给用户看的图就是这样，别的改动不许带着它变
    /// （2026-12-30 带着变过一回，用户说「普通的夜晚明明是这样的，你现在把它改的四不像」）。
    @Test func theWindowIsAlwaysAClearNight() {
        // 一根没记过的、天天跟以前抽得一样多的、只是少抽了一半的
        for perDay in [0, 10, 20] {
            var journal = Journal(startDate: date(12, 1))
            for day in 1...20 {
                for index in 0..<perDay {
                    journal.realSmokes.append(RealSmoke(date: date(12, day, 8) + Double(index) * 600))
                }
            }
            for day in [1, 2, 4, 6, 8, 15, 21, 30] {
                for place in Backdrop.places {
                    let view = journal.scenery(place: place, now: date(12, day), calendar: calendar)
                    #expect(view.place == place)
                    #expect(view.days == Scenery.clearNight)
                    #expect(!view.isRaining)
                    // 画出来：天没亮、有月亮、没有云
                    var look = Outside.View()
                    look.place = place
                    look.days = view.days
                    look.isRaining = view.isRaining
                    let sky = Outside.sky(look)
                    #expect(sky.dawn == 0 && sky.sun == 0)
                    #expect(place == .rain || (sky.moon == 1 && sky.cloud == 0 && !sky.isWet))
                }
            }
        }
        // 在路上：窗外是那一程的车窗，走了多远跟着时间
        var journal = Journal(startDate: date(12, 1))
        #expect(journal.scenery(place: .rooftop, now: date(12, 2), calendar: calendar).progress == Scenery.onTheWay)
        journal.activeTrip = Trip(kind: .plane, start: date(12, 10, 9), arrival: date(12, 10, 11))
        let view = journal.scenery(place: .rooftop, now: date(12, 10, 10), calendar: calendar)
        #expect(view.place == .plane)
        #expect(view.days == Scenery.clearNight)
        #expect(abs(view.progress - 0.5) < 1e-9)
    }

    /// 天色跟着记录走的是记录页、小组件上那座城。
    @Test func theSkylineFollowsTheRecord() {
        var journal = Journal(startDate: date(12, 1))
        // 刚开始：前七天照以前的量算，在下雨
        var view = journal.skyline(now: date(12, 2), calendar: calendar)
        #expect(view.place == .rooftop)
        #expect(view.isRaining)
        // 一根不抽，过了两天雨停；过满七天日出
        view = journal.skyline(now: date(12, 3), calendar: calendar)
        #expect(view.days >= Scenery.rainDays)
        #expect(!view.isRaining)
        #expect(journal.skyline(now: date(12, 8), calendar: calendar).days == Scenery.dawnDays)
        // 今天抽了一根真烟：今天的天不变（早先是当天下雨），过了零点才算进去，也只退回去一点点
        journal.realSmokes = [RealSmoke(date: date(12, 9, 8))]
        #expect(journal.skyline(now: date(12, 9), calendar: calendar).days == Scenery.dawnDays)
        view = journal.skyline(now: date(12, 10), calendar: calendar)
        #expect(view.days < Scenery.dawnDays && view.days > 29)
        #expect(!view.isRaining)
        // 在路上看记录，还是那座城
        journal.activeTrip = Trip(kind: .plane, start: date(12, 10, 9), arrival: date(12, 10, 11))
        #expect(journal.skyline(now: date(12, 10), calendar: calendar) == view)
    }

    @Test func oldSavesStillLoad() throws {
        // 早先的存档没有「为什么想戒」和短途
        let old = #"{"profile":{"packPrice":25,"packSize":20},"startDate":0,"virtualSmokes":[],"realSmokes":[]}"#
        let journal = try JSONDecoder().decode(Journal.self, from: Data(old.utf8))
        #expect(journal.reason == nil)
        #expect(journal.activeTrip == nil)
        #expect(journal.trips == nil)

        // 新的存档读得回来
        var fresh = Journal(startDate: date(12, 1))
        fresh.reason = "想陪孩子长大"
        fresh.activeTrip = Trip(kind: .train, start: date(12, 1, 9), arrival: date(12, 1, 13))
        fresh.trips = [Trip(kind: .plane, start: date(12, 1), arrival: date(12, 1, 14), end: date(12, 1, 15))]
        let data = try JSONEncoder().encode(fresh)
        #expect(try JSONDecoder().decode(Journal.self, from: data) == fresh)
    }

    @Test func everyPlaceCanBePicked() {
        #expect(Backdrop.places.count == Backdrop.allCases.count)
        #expect(Set(Backdrop.places) == Set(Backdrop.allCases))
        // 只是选了车窗、舷窗，没在走一程：算走到一小半
        let journal = Journal(startDate: date(12, 1))
        for place in [Backdrop.train, .plane] {
            let view = journal.scenery(place: place, now: date(12, 10), calendar: calendar)
            #expect(view.place == place)
            #expect(view.progress == Scenery.onTheWay)
        }
    }

    @Test func aTripLeftForHoursGoesStale() {
        let trip = Trip(kind: .train, start: date(12, 1, 9), arrival: date(12, 1, 13))
        // 刚到站、到站一两个小时：还弹「到站了」
        #expect(!trip.isStale(at: date(12, 1, 12)))
        #expect(!trip.isStale(at: date(12, 1, 13)))
        #expect(!trip.isStale(at: date(12, 1, 15, 59)))
        // 过了三个小时才回来：人早就下车了
        #expect(trip.isStale(at: date(12, 1, 16, 1)))
        #expect(trip.isStale(at: date(12, 4)))
    }
}

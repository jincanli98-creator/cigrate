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
        // 以前一天 10 根，一根 1.5 块；戒了整两天（一根一根记的）
        var journal = Journal(startDate: date(12, 1))
        journal.profile = Profile(packPrice: 30, packSize: 20, cigarettesPerDay: 10)
        let now = date(12, 3)
        #expect(journal.bill(.all, now: now, calendar: calendar).saved == 20)
        #expect(abs(journal.bill(.all, now: now, calendar: calendar).savedCost - 30) < 1e-9)

        // 点了多少根虚拟烟不影响
        journal.virtualSmokes = (0..<50).map { _ in VirtualSmoke(date: date(12, 2)) }
        #expect(journal.resistedCount == 50)
        #expect(abs(journal.bill(.all, now: now, calendar: calendar).savedCost - 30) < 1e-9)

        // 抽了真烟要扣掉
        journal.realSmokes = (0..<4).map { _ in RealSmoke(date: date(12, 2)) }
        #expect(journal.bill(.all, now: now, calendar: calendar).saved == 16)
        #expect(abs(journal.bill(.all, now: now, calendar: calendar).savedCost - 24) < 1e-9)
    }

    @Test func aClockSetBackSavesNothing() {
        var journal = Journal(startDate: date(12, 1))
        journal.profile = Profile(packPrice: 30, packSize: 20, cigarettesPerDay: 2)
        // 手机的时间被调到开始用之前
        for style in LogStyle.allCases {
            journal.logging = [LogChoice(style, since: journal.startDate)]
            for span in SavingsSpan.allCases {
                let bill = journal.bill(span, now: date(11, 20), calendar: calendar)
                #expect(bill.usual == 0 && bill.real == 0 && bill.saved == 0 && bill.savedCost == 0)
            }
            #expect(journal.reduction(now: date(11, 20), calendar: calendar) == 0)
        }
    }

    @Test func aSaveWithoutTheDailyCountStillLoads() throws {
        // 早先的存档里没有「以前一天抽几根」
        let json = #"{"profile": {"packPrice": 30, "packSize": 20}, "startDate": 0, "virtualSmokes": [], "realSmokes": []}"#
        let journal = try JSONDecoder().decode(Journal.self, from: Data(json.utf8))
        #expect(journal.profile.cigarettesPerDay == nil)
        #expect(journal.profile.weekly == 7)
        #expect(journal.profile.packPrice == 30)
    }

    @Test func whatWasWrittenAboutASmokeIsKept() throws {
        var journal = Journal(startDate: date(12, 1))
        let stats = CloseScene.Stats(puffs: 7, seconds: 272, blown: 3)
        let note = SmokeNote(place: .rooftop, windFromLeft: true, stats: stats, seen: [.shootingStar, .cat], oddPuff: 4)
        journal.virtualSmokes = [VirtualSmoke(date: date(12, 2), craving: .gone, oddity: Oddity.otherBreath.rawValue,
                                              note: note)]
        let saved = try JSONEncoder().encode(journal)
        let loaded = try JSONDecoder().decode(Journal.self, from: saved)
        #expect(loaded == journal)
        let kept = try #require(loaded.virtualSmokes.first?.note)
        #expect(kept.backdrop == .rooftop)
        #expect(kept.sightings == [.shootingStar, .cat])
        #expect(kept.puffs == 7 && kept.blown == 3 && kept.oddPuff == 4)
        // 这个版本不认识的地方、见闻：跳过，别的照样读得出来
        var strange = kept
        strange.place = "moon"
        strange.seen = ["cat", "whale"]
        #expect(strange.backdrop == nil)
        #expect(strange.sightings == [.cat])
    }

    @Test func theSeatIsKeptOnlyWhenItSaysSomething() throws {
        let stats = CloseScene.Stats(puffs: 7, seconds: 272)
        let cockpit = SmokeNote(place: .plane, seat: .front, stats: stats)
        let loaded = try JSONDecoder().decode(SmokeNote.self, from: JSONEncoder().encode(cockpit))
        #expect(loaded == cockpit && loaded.viewpoint == .front)
        // 靠窗的不写；不认识的位子（以后的版本存的）算靠窗
        var note = SmokeNote(place: .train, stats: stats)
        #expect(note.seat == nil && note.viewpoint == .window)
        note.seat = "roof"
        #expect(note.viewpoint == .window)
    }

    @Test func aSaveWithoutTheNotesStillLoads() throws {
        // 早先的存档：忍住的那几次没有留下几行
        let json = #"""
            {"profile": {"packPrice": 30, "packSize": 20}, "startDate": 0, "realSmokes": [],
             "virtualSmokes": [{"id": "6F9619FF-8B86-D011-B42D-00C04FC964FF", "date": 60, "craving": "less"}]}
            """#
        let journal = try JSONDecoder().decode(Journal.self, from: Data(json.utf8))
        #expect(journal.virtualSmokes.count == 1)
        #expect(journal.virtualSmokes[0].note == nil)
        #expect(journal.virtualSmokes[0].oddity == nil)
        #expect(journal.virtualSmokes[0].craving == .less)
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

    // MARK: - 记录页的日历格、回答分布、下一个目标

    @Test func aBackupCarriesThePhotos() throws {
        var journal = Journal(startDate: date(12, 1))
        journal.virtualSmokes = [VirtualSmoke(date: date(12, 2), craving: .less)]
        var lighter = OwnLighter(date: date(12, 3))
        lighter.shape.print.photo = "a.jpg"
        journal.own = OwnThings(lighters: [lighter])
        let encoder = JSONEncoder(), decoder = JSONDecoder()
        let backup = Backup(journal: journal, photos: ["a.jpg": Data([1, 2, 3])])
        let data = try encoder.encode(backup)
        #expect(try decoder.decode(Backup.self, from: data) == backup)
        // 旧版本拿到新的备份：记录照样读得出来
        #expect(try decoder.decode(Journal.self, from: data) == journal)
        // 以前导出的备份里没有照片，也没有自己做的
        let old = Journal(startDate: date(12, 1))
        #expect(try decoder.decode(Backup.self, from: encoder.encode(old)) == Backup(journal: old))
    }

    @Test func recentDaysLineUpWithTheCalendar() {
        var journal = Journal(startDate: date(12, 8))
        journal.virtualSmokes = [
            VirtualSmoke(date: date(12, 8, 9)), VirtualSmoke(date: date(12, 10, 23)),
            VirtualSmoke(date: date(12, 10, 1)), VirtualSmoke(date: date(11, 1)),
        ]
        journal.realSmokes = [RealSmoke(date: date(12, 9, 8))]
        // 12 月 6 日到 10 日：开始戒是 8 日，前两天没有记录
        let days = journal.recentDays(5, now: date(12, 10, 23), calendar: calendar)
        #expect(days.map(\.isTracked) == [false, false, true, true, true])
        #expect(days.map(\.resisted) == [0, 0, 1, 0, 2])
        #expect(days.map(\.realSmokes) == [0, 0, 0, 1, 0])
        // 每一格知道自己是哪天（那天的零点）
        #expect(days.first?.date == calendar.startOfDay(for: date(12, 6)))
        #expect(days.last?.date == calendar.startOfDay(for: date(12, 10)))
        #expect(journal.recentDays(0, now: date(12, 10), calendar: calendar).isEmpty)
    }

    @Test func cravingCountsFollowTheOrderOfTheAnswers() {
        var journal = Journal(startDate: date(12, 1))
        let answers: [Craving?] = [.same, .gone, .same, nil, .less, .gone, .same]
        journal.virtualSmokes = answers.map { VirtualSmoke(date: date(12, 1), craving: $0) }
        // 不想了、好一点了、还是想
        #expect(journal.cravingCounts == [2, 1, 3])
        #expect(Journal(startDate: date(12, 1)).cravingCounts == [0, 0, 0])
    }

    @Test func theNextMilestoneMovesUp() {
        var journal = Journal(startDate: date(1, 1))
        // 当天：目标是 1 天，还没开始走
        var next = journal.milestone(now: date(1, 1, 20), calendar: calendar)
        #expect(next.goal == 1)
        #expect(next.progress == 0)
        // 5 天：在 3 天和 7 天中间
        next = journal.milestone(now: date(1, 6), calendar: calendar)
        #expect(next.goal == 7)
        #expect(abs(next.progress - 0.5) < 1e-9)
        // 正好 7 天：目标换成 14 天
        next = journal.milestone(now: date(1, 8), calendar: calendar)
        #expect(next.goal == 14)
        #expect(next.progress == 0)
        // 抽了真烟：重新数
        journal.realSmokes = [RealSmoke(date: date(1, 7))]
        next = journal.milestone(now: date(1, 8), calendar: calendar)
        #expect(next.goal == 3)
        #expect(next.progress == 0)
        // 过了一年：一年一年往上加
        journal.realSmokes = []
        let later = calendar.date(byAdding: .day, value: 400, to: date(1, 1))!
        next = journal.milestone(now: later, calendar: calendar)
        #expect(next.goal == 730)
        #expect(abs(next.progress - 35.0 / 365) < 1e-9)
    }

    @Test func aRealSmokeCanBeTakenBackForAWhile() {
        var journal = Journal(startDate: date(12, 1))
        #expect(journal.undoableRealSmoke(now: date(12, 5)) == nil)
        journal.realSmokes = [RealSmoke(date: date(12, 3, 9)), RealSmoke(date: date(12, 5, 20))]
        let logged = date(12, 5, 20)
        // 刚记下的十分钟里能撤，撤的是最后记的那一根
        #expect(journal.undoableRealSmoke(now: logged)?.date == logged)
        #expect(journal.undoableRealSmoke(now: logged + Journal.undoWindow - 1)?.date == logged)
        // 过了就不给撤了；早先的那几根更不行
        #expect(journal.undoableRealSmoke(now: logged + Journal.undoWindow + 1) == nil)
        #expect(journal.undoableRealSmoke(now: date(12, 6)) == nil)
    }

    @Test func theSkyFollowsHowMuchLessYouSmoke() {
        // 以前一天 20 根，12 月 1 日开始用
        var journal = Journal(startDate: date(12, 1, 8))
        journal.profile.cigarettesPerDay = 20
        // 头一天：前七天都还没开始用，照以前的量算
        #expect(journal.reduction(now: date(12, 1, 23), calendar: calendar) == 0)
        // 一根不抽：过一天多七分之一，过满七天到头，再往后一直是
        #expect(abs(journal.reduction(now: date(12, 2), calendar: calendar) - 1.0 / 7) < 1e-9)
        #expect(abs(journal.reduction(now: date(12, 5), calendar: calendar) - 4.0 / 7) < 1e-9)
        #expect(journal.reduction(now: date(12, 8), calendar: calendar) == 1)
        #expect(journal.reduction(now: date(12, 20), calendar: calendar) == 1)

        // 每天 10 根：少了一半
        for day in 1...14 {
            for index in 0..<10 {
                journal.realSmokes.append(RealSmoke(date: date(12, day, 9) + Double(index) * 3600))
            }
        }
        #expect(abs(journal.reduction(now: date(12, 15), calendar: calendar) - 0.5) < 1e-9)

        // 今天抽的不算进今天的天色：记一根真烟，天不会当场暗下去；到了明天才算
        var more = journal
        more.realSmokes.append(RealSmoke(date: date(12, 15, 21)))
        #expect(more.reduction(now: date(12, 15, 22), calendar: calendar)
                == journal.reduction(now: date(12, 15, 22), calendar: calendar))
        #expect(more.reduction(now: date(12, 16), calendar: calendar)
                < journal.reduction(now: date(12, 16), calendar: calendar))

        // 抽得比以前还多：算 0，不会是负的
        var worse = Journal(startDate: date(12, 1, 8))
        worse.profile.cigarettesPerDay = 5
        for day in 1...7 {
            for index in 0..<8 {
                worse.realSmokes.append(RealSmoke(date: date(12, day, 9) + Double(index) * 3600))
            }
        }
        #expect(worse.reduction(now: date(12, 8), calendar: calendar) == 0)
    }

    @Test func lessSmokingBringsTheSkyAlong() {
        // 跟以前一样多、少一半、少八成、一根不抽：下雨、月亮出来、天边变白、日出
        #expect(Scenery.skyDay(reduction: 0) == 0)
        #expect(abs(Scenery.skyDay(reduction: Scenery.moonAt) - 7) < 1e-9)
        #expect(abs(Scenery.skyDay(reduction: Scenery.glowAt) - 14) < 1e-9)
        #expect(Scenery.skyDay(reduction: 1) == Scenery.dawnDays)
        #expect(abs(Scenery.skyDay(reduction: 0.25) - 3.5) < 1e-9)
        // 越少越往前，不倒着走；出了界的按两头算
        var last = -1.0
        for step in 0...100 {
            let day = Scenery.skyDay(reduction: Double(step) / 100)
            #expect(day > last)
            last = day
        }
        #expect(Scenery.skyDay(reduction: -1) == 0)
        #expect(Scenery.skyDay(reduction: 2) == Scenery.dawnDays)
    }

    @Test func thisWeekAgainstTheWeekBefore() {
        var journal = Journal(startDate: date(12, 1, 8))
        // 12 月 1 到 7 日每天 5 根，8 到 14 日每天 3 根
        for day in 1...14 {
            for index in 0..<(day <= 7 ? 5 : 3) {
                journal.realSmokes.append(RealSmoke(date: date(12, day, 9) + Double(index) * 3600))
            }
        }
        // 开始用还不到十四天：没得比
        #expect(journal.weekChange(now: date(12, 13), calendar: calendar) == nil)
        // 14 日：这七天 21 根，前七天 35 根
        #expect(journal.weekChange(now: date(12, 14, 23), calendar: calendar) == 14)
        // 多了是负的
        for index in 0..<30 {
            journal.realSmokes.append(RealSmoke(date: date(12, 20, 0) + Double(index) * 1800))
        }
        #expect(journal.weekChange(now: date(12, 21), calendar: calendar) == 21 - 30)
    }

    @Test func theWeekBeforeStopsAtTheSameHour() {
        // 每天 9 点、15 点、21 点各一根，一直没变。14 日下午四点看：今天才抽了两根，
        // 上星期的今天也只算到下午四点，所以是「一样多」，不是「少了一根」
        var journal = Journal(startDate: date(12, 1, 8))
        for day in 1...14 {
            for hour in [9, 15, 21] where day < 14 || hour <= 15 {
                journal.realSmokes.append(RealSmoke(date: date(12, day, hour)))
            }
        }
        #expect(journal.weekChange(now: date(12, 14, 16), calendar: calendar) == 0)
        // 夜里十点看，两边都是整天
        journal.realSmokes.append(RealSmoke(date: date(12, 14, 21)))
        #expect(journal.weekChange(now: date(12, 14, 22), calendar: calendar) == 0)
    }

    @Test func aMonthLaysOutDayByDay() {
        var journal = Journal(startDate: date(12, 13, 8))
        journal.realSmokes = [RealSmoke(date: date(12, 13, 9)), RealSmoke(date: date(12, 13, 23)),
                              RealSmoke(date: date(12, 30, 0))]
        journal.virtualSmokes = [VirtualSmoke(date: date(12, 30, 1)), VirtualSmoke(date: date(11, 30, 23))]
        let month = journal.month(containing: date(12, 20), now: date(12, 30, 15), calendar: calendar)
        #expect(month.count == 31)
        #expect(month[0].date == date(12, 1, 0))
        // 13 号以前还没开始用，明天还没到
        #expect(!month[11].isTracked && month[12].isTracked)
        #expect(month[29].isTracked && !month[30].isTracked)
        #expect(month[12].realSmokes == 2)
        #expect(month[29].realSmokes == 1 && month[29].resisted == 1)
        // 上个月最后一天的那一次不在这个月里
        #expect(month.reduce(0) { $0 + $1.resisted } == 1)
        #expect(month.reduce(0) { $0 + $1.realSmokes } == 3)
        // 二月只有 28 天
        #expect(journal.month(containing: date(2, 10), now: date(12, 30), calendar: calendar).count == 28)
    }

    /// 点开标题看的那一年：十二个月，每个月跟单独翻到它看见的一样。
    @Test func theYearIsTwelveMonths() {
        var journal = Journal(startDate: date(9, 14))
        journal.realSmokes = [RealSmoke(date: date(9, 14, 0)), RealSmoke(date: date(9, 30, 23)), RealSmoke(date: date(10, 1, 0)),
                              RealSmoke(date: date(12, 30, 9))]
        journal.virtualSmokes = [VirtualSmoke(date: date(11, 11)), VirtualSmoke(date: date(12, 30, 1))]
        let now = date(12, 30, 15)
        let year = journal.year(containing: now, now: now, calendar: calendar)
        #expect(year.count == 12)
        #expect(year.map(\.count) == [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31])
        for (index, month) in year.enumerated() {
            #expect(month == journal.month(containing: date(index + 1, 10), now: now, calendar: calendar))
        }
        #expect(year.joined().reduce(0) { $0 + $1.realSmokes } == 4)
        #expect(year[8].filter(\.isTracked).count == 17 && year[7].allSatisfy { !$0.isTracked })
    }

    /// 月历能翻到哪：刚装上的人也翻得动，往前到这一年的一月，往后至少到下个月。
    @Test func theCalendarAlwaysTurns() {
        func january(_ year: Int) -> Date {
            calendar.date(from: DateComponents(year: year, month: 1, day: 1))!
        }
        let fresh = Journal(startDate: date(12, 13))
        let span = fresh.monthSpan(now: date(12, 30), calendar: calendar)
        #expect(span.lowerBound == date(1, 1, 0))
        #expect(span.upperBound == january(2027))
        // 过了年，开始用的那一年还翻得到；这一年的最后一个月也翻得到
        let later = fresh.monthSpan(now: january(2028), calendar: calendar)
        #expect(later.lowerBound == date(1, 1, 0))
        #expect(later.upperBound == calendar.date(from: DateComponents(year: 2028, month: 12, day: 1))!)
        // 手机的钟往回拨过：今天在开始用以前，也有得翻
        let odd = fresh.monthSpan(now: date(3, 3), calendar: calendar)
        #expect(odd.contains(date(3, 1, 0)))
    }

    @Test func realSmokesHaveTheirOwnPeakHour() {
        var journal = Journal(startDate: date(12, 1, 8))
        #expect(journal.realPeakHour(calendar: calendar) == nil)
        for day in 1...6 {
            journal.realSmokes.append(RealSmoke(date: date(12, day, 14)))
            journal.realSmokes.append(RealSmoke(date: date(12, day, 21)))
        }
        journal.realSmokes.append(RealSmoke(date: date(12, 7, 14)))
        let counts = journal.realByHour(calendar: calendar)
        #expect(counts[14] == 7 && counts[21] == 6 && counts.reduce(0, +) == 13)
        #expect(journal.realPeakHour(calendar: calendar) == 14)
        // 空烟的钟点各算各的
        #expect(journal.peakHour(calendar: calendar) == nil)
    }
}

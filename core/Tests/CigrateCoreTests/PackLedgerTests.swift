import Foundation
import Testing
@testable import CigrateCore

/// 买烟的时候记、抽一根记一根，和「省了多少」的那本账。
struct PackLedgerTests {
    private let day = 86_400.0

    /// 固定用东八区的公历，测试结果不跟着编译机的时区变。
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    /// 以前一天一包、一包 25 的人，6 月 1 日开始记。
    private func buyer(_ purchases: [PackPurchase] = [], weekly: Double = 7, start: Date? = nil) -> Journal {
        var journal = Journal(startDate: start ?? date(2026, 6, 1))
        journal.profile.packPrice = 25
        journal.profile.packsPerWeek = weekly
        journal.logging = [LogChoice(.packs, since: journal.startDate)]
        journal.packs = purchases
        return journal
    }

    /// 效果图（prototype/pages/packs.html）上的那本账：七个月，一个月比一个月买得少，一共 146 包。
    private func mock() -> Journal {
        let bought = [29, 27, 25, 21, 18, 14]
        var purchases: [PackPurchase] = []
        for (index, count) in bought.enumerated() {
            let from = date(2026, 6 + index, 1), to = date(2026, 7 + index, 1)
            for each in 0..<count {
                let share = Double(each) / Double(count)
                purchases.append(PackPurchase(date: from + to.timeIntervalSince(from) * share, price: 25))
            }
        }
        for each in [2, 4, 6, 9, 11, 13, 16, 18, 21, 23, 26, 28] {
            purchases.append(PackPurchase(date: date(2026, 12, each, 10), price: 25))
        }
        return buyer(purchases)
    }

    /// 写在界面上的那几行一行一行加得起来。
    private func adds(_ bill: SavingsBill) -> Bool {
        abs(bill.saved - (bill.usual - bill.real + bill.carried)) < 1e-9
            && abs(bill.savedCost - (bill.usualCost - bill.realCost + bill.carriedCost)) < 1e-9
    }

    // MARK: - 效果图上的数

    @Test func theLedgerFromTheMockup() throws {
        let journal = mock()
        // 过完 12 月 31 日，正好 214 天
        let now = date(2027, 1, 1)
        let bill = journal.bill(.all, now: now, calendar: calendar)
        #expect(bill.style == .packs)
        #expect(bill.usual == 214 && bill.real == 146 && bill.carried == 0 && bill.saved == 68)
        #expect(abs(bill.usualCost - 5350) < 1e-6 && abs(bill.realCost - 3650) < 1e-6)
        #expect(abs(bill.savedCost - 1700) < 1e-6)
        // 还没满一年，「一年」跟「一共」是一回事
        #expect(journal.bill(.year, now: now, calendar: calendar) == bill)

        // 最近 30 天买了 12 包，以前要 30 包：少了六成
        let lately = journal.lately(now: now, calendar: calendar)
        #expect(lately.span == 30 && lately.missing == 0)
        #expect(abs(lately.packs - 12) < 1e-9 && abs(lately.usual - 30) < 1e-9)
        #expect(abs(lately.gone - 0.6) < 1e-9)
        #expect(abs(journal.reduction(now: now, calendar: calendar) - 0.6) < 1e-9)
        // 照这样买，一年能省 5475
        let ahead = try #require(journal.yearAhead(now: now, calendar: calendar))
        #expect(ahead.days == 30 && abs(ahead.money - 5475) < 1e-6)
        #expect(abs(journal.profile.yearly - 9125) < 1e-6)
    }

    @Test func thisMonthIsItsOwnBill() {
        let journal = mock()
        let now = date(2026, 12, 31, 12)
        let bill = journal.bill(.month, now: now, calendar: calendar)
        #expect(bill.from == date(2026, 12, 1) && bill.to == now)
        // 12 月过了 30 天半，买了 12 包；11 月最后那一包是 28 日买的，进 12 月的时候手上没有剩的
        #expect(bill.usual == 30 && bill.real == 12 && bill.saved == 18 && bill.carried == 0)
        #expect(abs(bill.savedCost - 450) < 1e-6)
    }

    @Test func monthsAddUpToTheLedger() {
        let journal = mock()
        let now = date(2026, 12, 31, 12)
        let months = journal.monthSavings(from: date(2026, 6, 20), count: 12, now: now, calendar: calendar)
        #expect(months.count == 12)
        #expect(months[0].date == date(2026, 6, 1) && months[11].date == date(2027, 5, 1))
        #expect(months.map { Int($0.real.rounded()) } == [29, 27, 25, 21, 18, 14, 12, 0, 0, 0, 0, 0])
        #expect(abs(months[0].usual - 30) < 1e-6 && abs(months[0].ahead) < 1e-9)
        // 这个月过了 30 天半，还有半天
        #expect(abs(months[6].usual - 30.5) < 1e-6 && abs(months[6].ahead - 0.5) < 1e-6)
        // 还没到的月份只有「照以前该买几包」
        #expect(months[7].usual == 0 && abs(months[7].ahead - 31) < 1e-6)
        let usual = months.reduce(0) { $0 + $1.usual }
        #expect(abs(usual - 213.5) < 1e-6)
        #expect(journal.monthSavings(from: now, count: 0, now: now, calendar: calendar).isEmpty)
    }

    // MARK: - 刚买的先不扣

    @Test func buyingAPackDoesNotTakeAnythingAway() throws {
        var journal = mock()
        let now = date(2026, 12, 31, 12)
        let before = journal.bill(.all, now: now, calendar: calendar)
        journal.packs?.append(PackPurchase(date: now, price: 25))
        for wait: TimeInterval in [0, 600, 18_000] {
            let after = journal.bill(.all, now: now + wait, calendar: calendar)
            #expect(after.saved == before.saved)
            #expect(abs(after.savedCost - before.savedCost) < 1e-6)
            #expect(after.real == before.real + 1 && after.carried == 1)
            #expect(adds(after))
        }
        // 过了一天，照以前的快慢这一包该抽完了：账上不再写「手上还没抽完的」，省下的还是没变
        let next = journal.bill(.all, now: now + 1.4 * day, calendar: calendar)
        #expect(next.carried == 0 && next.saved == before.saved)
        // 还没去买：又省下一包
        #expect(journal.bill(.all, now: now + 2.1 * day, calendar: calendar).saved == before.saved + 1)
    }

    @Test func aCartonIsTheSame() {
        var journal = mock()
        let now = date(2026, 12, 31, 12)
        let before = journal.bill(.all, now: now, calendar: calendar)
        journal.packs?.append(PackPurchase(date: now, count: PackPurchase.carton, price: 25))
        let after = journal.bill(.all, now: now + 60, calendar: calendar)
        #expect(after.saved == before.saved && after.real == before.real + 10 && after.carried == 10)
        #expect(abs(after.savedCost - before.savedCost) < 1e-6)
        // 十天里一包一包抽掉，省下的一直没动；过了十天还没去买才往上走
        for passed in [1.0, 4.5, 9.9] {
            #expect(journal.bill(.all, now: now + passed * day, calendar: calendar).saved == before.saved)
        }
        #expect(journal.bill(.all, now: now + 13 * day, calendar: calendar).saved == before.saved + 3)
    }

    @Test func pocketMoneyFollowsWhatWasPaid() {
        // 换了便宜的：手上没抽完的照买的那时候的价算，省下的不会因为刚买就跳一下
        var journal = mock()
        let now = date(2026, 12, 31, 12)
        let before = journal.bill(.all, now: now, calendar: calendar)
        journal.packs?.append(PackPurchase(date: now, count: 3, price: 15))
        let after = journal.bill(.all, now: now + 60, calendar: calendar)
        #expect(abs(after.savedCost - before.savedCost) < 1e-6)
        #expect(abs(after.carriedCost - 45) < 1e-6)
        // 抽完了：三包花了 45，照以前该花 75
        let later = journal.bill(.all, now: now + 3.01 * day, calendar: calendar)
        #expect(later.saved == before.saved)
        #expect(abs(later.savedCost - before.savedCost - 30) < 1e-6)
    }

    @Test func nothingChangedMeansNothingSaved() {
        // 照以前那样一天一包，什么时候看都没省
        let steady = buyer((0..<60).map { PackPurchase(date: date(2026, 6, 1, 9) + Double($0) * day, price: 25) })
        #expect(steady.ledgerStart == date(2026, 6, 1, 9))
        for hours in stride(from: 0.0, through: 24 * 59, by: 7) {
            let bill = steady.bill(.all, now: date(2026, 6, 1, 9) + hours * 3600, calendar: calendar)
            #expect(bill.saved == 0 && abs(bill.savedCost) < 1e-6)
        }
        #expect(steady.reduction(now: date(2026, 7, 20), calendar: calendar) == 0)
        #expect(steady.yearAhead(now: date(2026, 7, 20), calendar: calendar) == nil)
    }

    @Test func buyingMoreThanBeforeShows() {
        // 比以前勤了一倍：不能都当成「手上还没抽完」藏起来
        let more = buyer((0..<60).map { PackPurchase(date: date(2026, 6, 1) + Double($0) * day / 2, price: 25) })
        let bill = more.bill(.all, now: date(2026, 7, 1) - 1, calendar: calendar)
        #expect(bill.real == 60 && bill.carried <= 4)
        #expect(bill.saved <= -25 && bill.savedCost < 0)
        #expect(adds(bill))
        #expect(more.reduction(now: date(2026, 7, 1), calendar: calendar) == 0)
    }

    @Test func theFirstPackIsNotFree() {
        // 装上的那会儿口袋里多半还有一包：没去买的头一天不算省
        let journal = buyer(start: date(2026, 6, 1, 20))
        #expect(journal.ledgerStart == date(2026, 6, 2, 20))
        #expect(journal.bill(.all, now: date(2026, 6, 2, 19), calendar: calendar).saved == 0)
        #expect(journal.bill(.all, now: date(2026, 6, 2, 19), calendar: calendar).days == 0)
        // 往后一直没买，一天省一包
        #expect(journal.bill(.all, now: date(2026, 6, 5, 21), calendar: calendar).saved == 3)
        // 头一天就去买了：从买的那一刻算起
        let bought = buyer([PackPurchase(date: date(2026, 6, 2, 8), price: 25)], start: date(2026, 6, 1, 20))
        #expect(bought.ledgerStart == date(2026, 6, 2, 8))
        #expect(bought.bill(.all, now: date(2026, 6, 3, 7), calendar: calendar).saved == 0)
        // 补记的那一笔比开始用还早一点（那天中午）：当开始用的时候手上就有
        let early = buyer([PackPurchase(date: date(2026, 6, 1, 12), price: 25)], start: date(2026, 6, 1, 20))
        #expect(early.ledgerStart == date(2026, 6, 1, 20))
        #expect(early.bill(.all, now: date(2026, 6, 1, 21), calendar: calendar).carried == 1)
    }

    @Test func theRowsAlwaysAddUp() {
        // 乱买一气（几包、多久买一回、多少钱都不一样），哪一刻看，一行一行都加得起来，
        // 「手上还没抽完的」也只在手上真有的时候才写
        var random = SeededRandom(seed: 11)
        func roll() -> Double {
            Double.random(in: 0..<1, using: &random)
        }
        for weekly in [0.5, 3.5, 7, 14, 21] {
            var purchases: [PackPurchase] = []
            var moment = date(2026, 6, 1, 7)
            while moment < date(2027, 3, 1) {
                let count = roll() < 0.1 ? 10 : (roll() < 0.3 ? 2 : 1)
                purchases.append(PackPurchase(date: moment, count: count, price: 20 + 10 * roll()))
                moment += (0.3 + 2 * roll()) * Double(count) * 7 / weekly * day
            }
            let journal = buyer(purchases, weekly: weekly)
            for step in 0..<90 {
                let now = date(2026, 6, 2) + Double(step) * 3.01 * day
                for span in SavingsSpan.allCases {
                    let bill = journal.bill(span, now: now, calendar: calendar)
                    #expect(adds(bill))
                    #expect(bill.real >= 0 && bill.usual >= 0)
                }
                let whole = journal.bill(.all, now: now, calendar: calendar)
                let stock = journal.balances(at: [now])[0].stock
                #expect(whole.carried >= 0 && whole.carried < stock + 1)
                if stock <= 0 {
                    #expect(whole.carried == 0)
                }
            }
        }
    }

    // MARK: - 天色看多久

    @Test func theSkyMovesSlowlyInTheFirstWeek() {
        // 头一天买了一包，往后再也没买：过一天亮一点，过满七天到头
        let quit = buyer([PackPurchase(date: date(2026, 6, 1, 8), price: 25)])
        #expect(quit.reduction(now: date(2026, 6, 1, 9), calendar: calendar) == 0)
        #expect(quit.reduction(now: date(2026, 6, 2, 9), calendar: calendar) == 0)
        #expect(abs(quit.reduction(now: date(2026, 6, 3, 9), calendar: calendar) - 1.0 / 7) < 1e-9)
        var last = 0.0
        for each in 3...12 {
            let gone = quit.reduction(now: date(2026, 6, each, 9), calendar: calendar)
            #expect(gone >= last)
            last = gone
        }
        // 没记满七天，不猜一年能省多少
        #expect(quit.yearAhead(now: date(2026, 6, 6), calendar: calendar) == nil)
        #expect(quit.yearAhead(now: date(2026, 6, 9), calendar: calendar) != nil)
        // 今天买的不算进今天的天色
        var more = mock()
        let now = date(2026, 12, 31, 12)
        let before = more.reduction(now: now, calendar: calendar)
        more.packs?.append(PackPurchase(date: date(2026, 12, 31, 9), price: 25))
        #expect(more.reduction(now: now, calendar: calendar) == before)
        #expect(more.reduction(now: date(2027, 1, 1), calendar: calendar) < before)
    }

    @Test func cartonsNeedALongerLook() {
        // 以前一天一包，现在二十天买一条：一条一条买的，只看 30 天的话有时候一条有时候两条，天色来回跳
        let cartons = buyer((0..<12).map { PackPurchase(date: date(2026, 6, 1, 9) + Double($0) * 20 * day, count: 10, price: 25) })
        var seen: [Double] = []
        for each in 130..<200 {
            let now = date(2026, 6, 1, 12) + Double(each) * day
            let lately = cartons.lately(now: now, calendar: calendar)
            #expect(lately.span == 60)
            seen.append(lately.gone)
        }
        #expect(seen.allSatisfy { $0 >= 0.33 && $0 <= 0.67 })
        // 一个星期才一包的，看得更久一点
        let slow = buyer((0..<20).map { PackPurchase(date: date(2026, 6, 1, 9) + Double($0) * 10 * day, price: 25) }, weekly: 1)
        #expect(slow.lately(now: date(2026, 11, 1), calendar: calendar).span == 60)
        // 再稀也不超过 120 天
        let rare = buyer((0..<4).map { PackPurchase(date: date(2026, 6, 1, 9) + Double($0) * 40 * day, count: 10, price: 25) }, weekly: 1)
        #expect(rare.lately(now: date(2026, 12, 1), calendar: calendar).span == Journal.longestWindow)
    }

    @Test func aFullYearNeedsNoGuessing() {
        let quit = buyer()
        #expect(quit.yearAhead(now: date(2027, 5, 30), calendar: calendar) != nil)
        #expect(quit.yearAhead(now: date(2027, 6, 10), calendar: calendar) == nil)
        // 满了一年，「一年」只看最近的十二个月，「一共」从头算
        let now = date(2027, 9, 1)
        #expect(quit.bill(.year, now: now, calendar: calendar).usual == 365)
        #expect(quit.bill(.all, now: now, calendar: calendar).usual == 30 + 31 + 31 + 365 - 1)
    }

    // MARK: - 手上这一包

    @Test func theCurrentPackKnowsHowLongItLasted() throws {
        #expect(buyer().packSpan() == nil)
        var journal = buyer([PackPurchase(date: date(2026, 6, 1, 8), price: 25)])
        var span = try #require(journal.packSpan())
        #expect(span.since == date(2026, 6, 1, 8) && span.count == 1)
        #expect(span.best == nil && span.last == nil && abs(span.usual - day) < 1e-6)
        // 两天一包、三天一包、一天半一包：最久的是三天，上一包是一天半
        for each in [date(2026, 6, 3, 8), date(2026, 6, 6, 8), date(2026, 6, 7, 20)] {
            journal.packs?.append(PackPurchase(date: each, price: 25))
        }
        span = try #require(journal.packSpan())
        #expect(span.since == date(2026, 6, 7, 20))
        #expect(abs((span.best ?? 0) - 3 * day) < 1e-6 && abs((span.last ?? 0) - 1.5 * day) < 1e-6)
        // 连着点了两下（买了两包）：算一趟；撑了四天，平均一包两天
        journal.packs?.append(PackPurchase(date: date(2026, 6, 10, 8), price: 25))
        journal.packs?.append(PackPurchase(date: date(2026, 6, 10, 8) + 60, price: 25))
        span = try #require(journal.packSpan())
        #expect(span.count == 2 && span.since == date(2026, 6, 10, 8) && abs(span.usual - 2 * day) < 1e-6)
        journal.packs?.append(PackPurchase(date: date(2026, 6, 14, 8), price: 25))
        span = try #require(journal.packSpan())
        #expect(span.count == 1 && abs((span.last ?? 0) - 2 * day) < 1e-6)
    }

    @Test func aBreakIsNotALongLastingPack() throws {
        // 当中一根一根记了一个月，再换回来：那一个月不是「一包撑了一个月」
        var journal = buyer([PackPurchase(date: date(2026, 6, 1, 8), price: 25), PackPurchase(date: date(2026, 6, 3, 8), price: 25)])
        journal.chooseLogStyle(.sticks, now: date(2026, 6, 4))
        #expect(journal.packSpan() == nil)
        journal.realSmokes = [RealSmoke(date: date(2026, 6, 20))]
        journal.chooseLogStyle(.packs, now: date(2026, 7, 4))
        // 换回来还没买过：上次那一包早不是手上的了
        #expect(journal.packSpan() == nil)
        journal.packs?.append(PackPurchase(date: date(2026, 7, 5, 8), price: 25))
        let span = try #require(journal.packSpan())
        #expect(abs((span.best ?? 0) - 2 * day) < 1e-6)
    }

    // MARK: - 两种记法换来换去

    @Test func aFreshChoiceCountsFromThatMoment() {
        var journal = Journal(startDate: date(2026, 6, 1))
        #expect(journal.logStyle == .sticks && !journal.hasChosenLogStyle)
        journal.chooseLogStyle(.packs, now: date(2026, 6, 1, 1))
        #expect(journal.hasChosenLogStyle && journal.logStyle == .packs)
        #expect(journal.logging == [LogChoice(.packs, since: date(2026, 6, 1, 1))])
        // 什么都没记过，来回换着看看：不留下一串，也不从头再算
        journal.chooseLogStyle(.sticks, now: date(2026, 6, 1, 2))
        journal.chooseLogStyle(.packs, now: date(2026, 6, 1, 3))
        journal.chooseLogStyle(.sticks, now: date(2026, 6, 1, 4))
        #expect(journal.logging == [LogChoice(.sticks, since: date(2026, 6, 1, 1))])
    }

    @Test func daysNobodyLoggedAreNotSavings() {
        // 从旧版更新上来的：用了二十天，一根真烟都没记过，这时候才挑记法。那二十天是没抽还是没记，不知道，不能当成省下的
        let chosen = date(2026, 6, 21, 8), now = date(2026, 6, 21, 9)
        for style in LogStyle.allCases {
            var journal = Journal(startDate: date(2026, 6, 1))
            journal.profile.packPrice = 25
            journal.chooseLogStyle(style, now: chosen)
            #expect(journal.loggedSince == chosen)
            let bill = journal.bill(.all, now: now, calendar: calendar)
            #expect(bill.saved == 0 && abs(bill.savedCost) < 1e-9 && bill.days < 1)
            #expect(journal.reduction(now: now, calendar: calendar) == 0)
            #expect(journal.yearAhead(now: now, calendar: calendar) == nil)
            #expect(journal.weekChange(now: now, calendar: calendar) == nil)
            #expect(journal.sinceLastSmoke(now: now) == 3600)
            // 月历上那些天还点得开（空烟是记着的），只是微微亮
            let month = journal.month(containing: now, now: now, calendar: calendar)
            #expect(month[10].isTracked && !month[10].isLogged && month[10].light == PackBalance.dim)
            #expect(month[20].isLogged)
        }
        // 后来想起前几天买过一包，补上：从那一包算起
        var journal = Journal(startDate: date(2026, 6, 1))
        journal.chooseLogStyle(.packs, now: chosen)
        journal.packs = [PackPurchase(date: date(2026, 6, 18, 12), price: 25)]
        #expect(journal.loggedSince == date(2026, 6, 18, 12) && journal.ledgerStart == date(2026, 6, 18, 12))
        #expect(journal.month(containing: now, now: now, calendar: calendar)[17].isLogged)
        // 再换成一根一根记：补记的那一包留在前头那一段里
        journal.chooseLogStyle(.sticks, now: now)
        #expect(journal.logging == [LogChoice(.packs, since: chosen), LogChoice(.sticks, since: now)])
    }

    @Test func aFewOldCigarettesDoNotStartTheLedger() {
        // 从旧版更新上来，挑记法以前零星记过三根：别的日子抽了没有，不知道，省下的还是从挑好的那一刻算起
        let chosen = date(2026, 6, 21, 8), now = date(2026, 6, 24, 8)
        for style in LogStyle.allCases {
            var journal = Journal(startDate: date(2026, 6, 1))
            journal.profile.packPrice = 25
            journal.realSmokes = [date(2026, 6, 4, 9), date(2026, 6, 4, 15), date(2026, 6, 19, 9)].map { RealSmoke(date: $0) }
            journal.chooseLogStyle(style, now: chosen)
            #expect(journal.logging == [LogChoice(style, since: chosen)] && journal.loggedSince == chosen)
            // 点到另一种看看、又点回来，还是那一刻
            journal.chooseLogStyle(style == .packs ? .sticks : .packs, now: chosen + 60)
            journal.chooseLogStyle(style, now: chosen + 120)
            #expect(journal.logging == [LogChoice(style, since: chosen)])
            // 过了三天，什么都没再记（买烟的时候记的，头一天当口袋里还有一包）
            let bill = journal.bill(.all, now: now, calendar: calendar)
            #expect(bill.real == 0 && abs(bill.realCost) < 1e-9)
            #expect(bill.saved == (style == .packs ? 2 : 60))
            #expect(journal.monthSavings(from: chosen, count: 1, now: now, calendar: calendar)[0].real == 0)
            // 记过的那两天，月历上、「这七天」里照样写着几根；别的日子只是微微亮
            let month = journal.month(containing: now, now: now, calendar: calendar)
            #expect(month[3].realSmokes == 2 && month[3].isLogged && month[3].light == nil)
            #expect(!month[9].isLogged && month[9].light == PackBalance.dim)
            let week = journal.recentDays(7, now: now, calendar: calendar)
            #expect(week[1].realSmokes == 1 && week[1].isLogged && !week[0].isLogged)
            #expect(journal.weekChange(now: now, calendar: calendar) == nil)
        }
    }

    @Test func mixedLogsKeepTheSmallChange() {
        // 一根一根记了五根，换成买烟的时候记：真的只有四分之一包。凑成整包的话「照以前」「真的」都成了 0 包，
        // 可那五根花了钱，写出来就是「多花了」
        var journal = Journal(startDate: date(2026, 6, 1))
        journal.profile.packPrice = 25
        journal.chooseLogStyle(.sticks, now: date(2026, 6, 1, 8))
        journal.realSmokes = (9...13).map { RealSmoke(date: date(2026, 6, 1, $0)) }
        journal.chooseLogStyle(.packs, now: date(2026, 6, 1, 18))
        #expect(journal.logging?.count == 2 && journal.ledgerStart == date(2026, 6, 1, 8))
        let bill = journal.bill(.all, now: date(2026, 6, 2, 8), calendar: calendar)
        #expect(bill.usual == 1 && abs(bill.real - 0.3) < 1e-9 && abs(bill.saved - 0.7) < 1e-9 && bill.carried == 0)
        #expect(adds(bill) && abs(bill.savedCost - 18.75) < 1e-6)
        // 再去买一包：省下的不会当场掉下去，一行一行还加得起来
        let buying = date(2026, 6, 3, 8)
        let before = journal.bill(.all, now: buying, calendar: calendar)
        journal.packs = [PackPurchase(date: buying, price: 25)]
        let after = journal.bill(.all, now: buying + 3600, calendar: calendar)
        #expect(adds(before) && adds(after))
        #expect(after.saved == before.saved && abs(after.savedCost - before.savedCost) < 1e-6)
        #expect(after.carried > 0.8 && after.carried < 1)
    }

    @Test func oldCigarettesStayWhenSwitching() {
        // 先挑了一根一根记，二十天以后换成买烟的时候记：前面那些照样算
        var journal = Journal(startDate: date(2026, 6, 1))
        journal.profile.packPrice = 25
        journal.chooseLogStyle(.sticks, now: date(2026, 6, 1, 8))
        journal.realSmokes = (0..<200).map { RealSmoke(date: date(2026, 6, 1, 8) + Double($0) * day / 10) }
        let change = date(2026, 6, 21, 8)
        journal.chooseLogStyle(.packs, now: change)
        #expect(journal.logging == [LogChoice(.sticks, since: date(2026, 6, 1, 8)), LogChoice(.packs, since: change)])
        #expect(journal.logStyle(at: date(2026, 6, 10)) == .sticks && journal.logStyle(at: date(2026, 6, 22)) == .packs)
        journal.packs = [PackPurchase(date: date(2026, 6, 23), price: 25), PackPurchase(date: date(2026, 6, 26), price: 25)]
        // 200 根算 10 包，再加两包
        let bill = journal.bill(.all, now: date(2026, 6, 29, 8), calendar: calendar)
        #expect(bill.usual == 28 && bill.real == 12 && bill.saved == 16)
        #expect(abs(bill.savedCost - 400) < 1e-6)
        // 点过去看了一眼、什么都没记又点回来：前面的记法、记下的都没动
        let before = journal
        journal.chooseLogStyle(.sticks, now: date(2026, 6, 29))
        #expect(journal.logging?.count == 3)
        journal.chooseLogStyle(.packs, now: date(2026, 6, 29, 1))
        #expect(journal == before)
    }

    @Test func theSamePackIsNotCountedTwice() {
        // 刚买了一包就换成一根一根记，一天里把它抽完：一共就是一包（换以前照以前的快慢已经算抽掉了一丁点，零头不算省下的）
        var journal = buyer([PackPurchase(date: date(2026, 6, 1), price: 25)])
        journal.chooseLogStyle(.sticks, now: date(2026, 6, 1) + 60)
        journal.realSmokes = (1...20).map { RealSmoke(date: date(2026, 6, 1) + Double($0) * 3600) }
        let bill = journal.bill(.all, now: date(2026, 6, 11), calendar: calendar)
        #expect(bill.style == .sticks)
        #expect(bill.real == 20 && bill.carried == 0 && (179...180).contains(bill.saved))
        #expect(abs(bill.realCost - 25) < 0.1)
        #expect(adds(bill))
    }

    @Test func cigarettesAreCountedInCigarettes() {
        // 一根一根记的：账上写的是根
        var journal = Journal(startDate: date(2026, 6, 1))
        journal.profile.packPrice = 30
        journal.realSmokes = (0..<36).map { RealSmoke(date: date(2026, 6, 1, 8) + Double($0) * day / 10) }
        let bill = journal.bill(.all, now: date(2026, 6, 5), calendar: calendar)
        #expect(bill.usual == 80 && bill.real == 36 && bill.saved == 44 && bill.carried == 0)
        #expect(abs(bill.savedCost - 66) < 1e-6)
        // 七天的天色、三十天的「一年能省」
        #expect(journal.lately(now: date(2026, 6, 5), calendar: calendar).span == Journal.skySpan)
        let ahead = journal.yearAhead(now: date(2026, 6, 25), calendar: calendar)
        #expect(ahead?.days == 24)
    }

    // MARK: - 月历

    @Test func daysWithoutAPurchaseGetBrighter() {
        let journal = buyer([PackPurchase(date: date(2026, 12, 1, 9), price: 25), PackPurchase(date: date(2026, 12, 5, 9), count: 10, price: 25)],
                            start: date(2026, 12, 1))
        let month = journal.month(containing: date(2026, 12, 1), now: date(2026, 12, 20, 12), calendar: calendar)
        #expect(month[0].bought == 1 && month[4].bought == 10)
        #expect(month[1].bought == 0)
        // 一天比一天亮：2 日是抽完的头一天，3 日第二天，4 日第三天
        let light = month.map { $0.light ?? -1 }
        #expect(light[1] == 0.42 && light[2] == 0.74 && light[3] == 1)
        // 买了一条：十天里手上都有，只是微微亮；抽完了再一天一天亮起来
        #expect(light[8] == 0.2 && light[13] == 0.2)
        #expect(light[14] == 0.42 && light[15] == 0.74 && light[17] == 1)
        // 还没到的日子、一根一根记的日子没有这一样
        #expect(month[25].light == nil)
        var sticks = Journal(startDate: date(2026, 12, 1))
        sticks.realSmokes = [RealSmoke(date: date(2026, 12, 2))]
        #expect(sticks.month(containing: date(2026, 12, 1), now: date(2026, 12, 20), calendar: calendar).allSatisfy { $0.light == nil })
    }

    @Test func switchingMidMonthKeepsBothKinds() {
        var journal = Journal(startDate: date(2026, 12, 1))
        journal.chooseLogStyle(.sticks, now: date(2026, 12, 1))
        journal.realSmokes = [RealSmoke(date: date(2026, 12, 3, 9))]
        journal.chooseLogStyle(.packs, now: date(2026, 12, 10, 9))
        let month = journal.month(containing: date(2026, 12, 1), now: date(2026, 12, 20, 12), calendar: calendar)
        #expect(month[2].realSmokes == 1 && month[2].light == nil && month[8].light == nil)
        // 换过来的头一天从那时候数起
        #expect(month[9].light == 0.42 && month[10].light == 0.74 && month[19].light == 1 && month[20].light == nil)
    }

    @Test func theCalendarCountsLikeTheReceipt() {
        // 头十天一根一根记了 141 根，换成买烟的时候记，又买了三包：月历底下跟「省下的钱」那张单子一样是 10.1 包
        var journal = Journal(startDate: date(2026, 6, 1))
        journal.profile.packPrice = 25
        journal.chooseLogStyle(.sticks, now: date(2026, 6, 1, 8))
        journal.realSmokes = (0..<141).map { RealSmoke(date: date(2026, 6, 1, 8) + Double($0) * day / 14.1) }
        journal.chooseLogStyle(.packs, now: date(2026, 6, 11, 9))
        journal.packs = [13, 17, 20].map { PackPurchase(date: date(2026, 6, $0, 12), price: 25) }
        let june = date(2026, 6, 1), july = date(2026, 7, 1), now = date(2026, 6, 22, 12)
        let bill = journal.bill(.month, now: now, calendar: calendar)
        let mixed = journal.outlay(from: june, to: july, now: now)
        #expect(mixed.style == .packs && mixed.count == bill.real && abs(mixed.count - 10.1) < 1e-9)
        #expect(abs(mixed.cost - bill.realCost) < 1e-9 && abs(mixed.cost - 251.25) < 1e-6)
        // 只有一种的那几天：根是根，包是包
        let early = journal.outlay(from: june, to: date(2026, 6, 5), now: now)
        let smoked = journal.realSmokes.filter { $0.date < date(2026, 6, 5) }.count
        #expect(early.style == .sticks && early.count == Double(smoked) && abs(early.cost - Double(smoked) * 1.25) < 1e-6)
        let late = journal.outlay(from: date(2026, 6, 12), to: july, now: now)
        #expect(late.style == .packs && late.count == 3 && abs(late.cost - 75) < 1e-9)

        // 挑记法以前零星记过三根：没买过烟的时候照样写着，买了一包以后就是一包，跟单子一样
        var old = Journal(startDate: june)
        old.profile.packPrice = 25
        old.realSmokes = [date(2026, 6, 4, 9), date(2026, 6, 4, 15), date(2026, 6, 19, 9)].map { RealSmoke(date: $0) }
        old.chooseLogStyle(.packs, now: date(2026, 6, 21, 8))
        let few = old.outlay(from: june, to: july, now: now)
        #expect(few.style == .sticks && few.count == 3 && abs(few.cost - 3.75) < 1e-9)
        old.packs = [PackPurchase(date: date(2026, 6, 22, 9), price: 25)]
        let one = old.outlay(from: june, to: july, now: now)
        #expect(one.style == .packs && one.count == 1 && abs(one.cost - 25) < 1e-9)
        #expect(one.count == old.bill(.month, now: now, calendar: calendar).real)
        // 什么都没记的月份，照现在的记法写个 0
        let none = old.outlay(from: date(2026, 5, 1), to: june, now: now)
        #expect(none.style == .packs && none.count == 0 && none.cost == 0)
    }

    @Test func daysOfBuyingPacksAreNotZeroCigarettes() {
        // 买烟的时候记了二十天，换成一根一根记：「这七天」里换以前的那几天不知道抽了几根，不是 0 根，也不拿去跟别的星期比
        var journal = buyer((0..<10).map { PackPurchase(date: date(2026, 6, 1 + $0 * 2, 12), price: 25) })
        journal.chooseLogStyle(.sticks, now: date(2026, 6, 21, 9))
        journal.realSmokes = (0..<30).map { RealSmoke(date: date(2026, 6, 21, 10) + Double($0) * day / 5) }
        let now = date(2026, 6, 24, 20)
        let week = journal.recentDays(7, now: now, calendar: calendar)
        #expect(week.map { $0.light == nil } == [false, false, false, true, true, true, true])
        #expect(week.map(\.realSmokes) == [0, 0, 0, 3, 5, 5, 5])
        #expect(week[1].bought == 1 && week[2].bought == 0)
        #expect(journal.weekChange(now: now, calendar: calendar) == nil)
        // 换过来满了十四天才比
        #expect(journal.weekChange(now: date(2026, 7, 3, 20), calendar: calendar) == nil)
        #expect(journal.weekChange(now: date(2026, 7, 4, 20), calendar: calendar) == 30)
    }

    // MARK: - 记、撤销、存档

    @Test func aPurchaseCanBeTakenBackForAWhile() {
        let last = PackPurchase(date: date(2026, 6, 5, 20), count: 10, price: 25)
        let journal = buyer([last, PackPurchase(date: date(2026, 6, 3), price: 25)])
        #expect(journal.undoablePurchase(now: last.date)?.id == last.id)
        #expect(journal.undoablePurchase(now: last.date + Journal.undoWindow - 1)?.id == last.id)
        #expect(journal.undoablePurchase(now: last.date + Journal.undoWindow + 1) == nil)
        #expect(buyer().undoablePurchase(now: last.date) == nil)
        #expect(journal.purchases(on: date(2026, 6, 5), calendar: calendar).map(\.count) == [10])
        #expect(journal.purchases(on: date(2026, 6, 4), calendar: calendar).isEmpty)
    }

    @Test func oldSavesStillLoad() throws {
        // 早先的存档：没有买烟的记录，也没有以前一个星期几包
        let json = #"""
            {"profile": {"packPrice": 30, "packSize": 20, "cigarettesPerDay": 10}, "startDate": 0, "virtualSmokes": [],
             "realSmokes": [{"id": "6F9619FF-8B86-D011-B42D-00C04FC964FF", "date": 60}]}
            """#
        let journal = try JSONDecoder().decode(Journal.self, from: Data(json.utf8))
        #expect(journal.packs == nil && journal.logging == nil && journal.opening == nil)
        #expect(journal.logStyle == .sticks && !journal.hasChosenLogStyle)
        #expect(journal.profile.weekly == 3.5)
        #expect(journal.profile.buyPrice == nil)
    }

    @Test func whatWasBoughtIsKept() throws {
        var journal = buyer([PackPurchase(date: date(2026, 6, 2), count: 2, price: 27.5)], weekly: 10)
        journal.chooseLogStyle(.sticks, now: date(2026, 6, 9))
        journal.profile.buyPrice = 27.5
        let data = try JSONEncoder().encode(journal)
        #expect(try JSONDecoder().decode(Journal.self, from: data) == journal)
        // App 自己的存档里不带那笔合起来的账
        #expect(!(String(data: data, encoding: .utf8) ?? "").contains("opening"))
        // 这个版本不认识的记法：当抽一根记一根
        var odd = journal
        odd.logging?[1].style = "cartons"
        #expect(odd.logStyle == .sticks)
    }

    // MARK: - 以前一个星期几包

    @Test func theStepsForPacksAWeek() {
        #expect(Profile().weekly == 7)
        #expect(Profile(cigarettesPerDay: 0).weekly == 0.5)
        #expect(Profile(packSize: 0, cigarettesPerDay: 10).weekly > 0)
        #expect(Profile.weeklyStep(from: 7, up: true) == 8 && Profile.weeklyStep(from: 7, up: false) == 6)
        #expect(Profile.weeklyStep(from: 1, up: true) == 1.5 && Profile.weeklyStep(from: 1, up: false) == 0.5)
        // 从一天几根推出来的不在格子上：按一下就到最近的那一格
        #expect(Profile.weeklyStep(from: 5.25, up: true) == 6 && Profile.weeklyStep(from: 5.25, up: false) == 5)
        // 到头了停住
        #expect(Profile.weeklyStep(from: 0.5, up: false) == 0.5 && Profile.weeklyStep(from: 42, up: true) == 42)
        #expect(Profile.weeklySteps == Profile.weeklySteps.sorted())
    }
}

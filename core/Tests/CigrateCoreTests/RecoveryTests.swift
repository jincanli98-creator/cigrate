import Foundation
import Testing
@testable import CigrateCore

/// 身体恢复的时间线：离上一根真烟过了多久，走到哪一步了。
struct RecoveryTests {
    private let hour = 3600.0
    private let day = 86_400.0

    @Test func theStagesComeInOrder() {
        let times = Recovery.allCases.map(\.after)
        #expect(times == times.sorted())
        #expect(Set(times).count == times.count)
        #expect(Recovery.pulse.after == 20 * 60)
        #expect(Recovery.monoxide.after == 12 * hour)
        #expect(Recovery.heartFull.after == 15 * 365 * day)
    }

    @Test func theNextStageIsTheFirstOneNotReached() {
        #expect(Recovery.next(elapsed: 0) == .pulse)
        // 正好到点就算到了
        #expect(Recovery.next(elapsed: 20 * 60) == .monoxide)
        #expect(Recovery.next(elapsed: 13 * day) == .circulation)
        #expect(Recovery.next(elapsed: 14 * day) == .breathing)
        #expect(Recovery.next(elapsed: 400 * day) == .stroke)
        #expect(Recovery.next(elapsed: 16 * 365 * day) == nil)
    }

    @Test func aStageFillsUpFromThePreviousOne() {
        #expect(Recovery.pulse.progress(elapsed: 0) == 0)
        #expect(abs(Recovery.pulse.progress(elapsed: 10 * 60) - 0.5) < 1e-9)
        #expect(Recovery.pulse.progress(elapsed: hour) == 1)
        // 12 小时那一步从 20 分钟算起
        #expect(Recovery.monoxide.progress(elapsed: 20 * 60) == 0)
        let half: Double = (20 * 60 + 12 * hour) / 2
        #expect(abs(Recovery.monoxide.progress(elapsed: half) - 0.5) < 1e-9)
        // 还没轮到的是 0，过了的是 1
        #expect(Recovery.circulation.progress(elapsed: hour) == 0)
        #expect(Recovery.circulation.progress(elapsed: 30 * day) == 1)
    }

    @Test func theBodyCountsFromTheLastRealSmoke() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var journal = Journal(startDate: start)
        // 没记过真烟：从开始戒的时候算
        #expect(journal.sinceLastSmoke(now: start + 3 * day) == 3 * day)
        // 记过：从最后一根算，先后顺序没关系
        journal.realSmokes = [RealSmoke(date: start + 2 * day), RealSmoke(date: start + day)]
        #expect(journal.sinceLastSmoke(now: start + 3 * day) == day)
        #expect(Recovery.next(elapsed: journal.sinceLastSmoke(now: start + 3 * day)) == .circulation)
        // 手机的钟被往回调了：不会是负的
        #expect(journal.sinceLastSmoke(now: start) == 0)
    }

    @Test func buyingPacksIsNotBeingSmokeFree() {
        // 买烟的时候记了三个月，再换成一根一根记：那三个月什么时候抽的不知道，从换过来的那一刻数起
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var journal = Journal(startDate: start)
        journal.chooseLogStyle(.packs, now: start)
        journal.packs = (0..<40).map { PackPurchase(date: start + Double($0) * 2 * day, price: 25) }
        journal.chooseLogStyle(.sticks, now: start + 90 * day)
        #expect(journal.sinceLastSmoke(now: start + 91 * day) == day && !journal.lastSmoke.isReal)
        // 换过来以后记下的，照常从那一根数起
        journal.realSmokes = [RealSmoke(date: start + 90.5 * day)]
        #expect(journal.sinceLastSmoke(now: start + 91 * day) == day / 2 && journal.lastSmoke.isReal)
        // 换过去买了一个月、又换回来：当中那一个月也不算没抽
        journal.chooseLogStyle(.packs, now: start + 100 * day)
        journal.packs?.append(PackPurchase(date: start + 101 * day, price: 25))
        journal.chooseLogStyle(.sticks, now: start + 130 * day)
        #expect(journal.sinceLastSmoke(now: start + 131 * day) == day && !journal.lastSmoke.isReal)
    }
}

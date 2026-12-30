import Foundation
import Testing
@testable import CigrateCore

/// 「全套」：哪些不花钱，没买的人手上是什么。
struct FullSetTests {
    /// 上线以后免费的收不回去：这几样写死在这里，谁把它们从名单里拿掉，这条就红。
    @Test func whatIsFreeStaysFree() {
        for kind in [CigaretteKind.regular, .slim, .wide] {
            #expect(kind.isFree)
        }
        #expect(LighterSkin.chrome.isFree)
        #expect(FlameTint.natural.isFree)
        #expect(SmokeTint.natural.isFree)
        #expect(Backdrop.rooftop.isFree(seat: .window))
        #expect(Backdrop.dark.isFree(seat: .window))
        #expect(Backdrop.train.isFree(seat: .window))
        #expect(Backdrop.plane.isFree(seat: .window))
    }

    @Test func theRestIsInTheFullSet() {
        for kind in [CigaretteKind.superslim, .black, .rolled, .cigarillo, .cigar] {
            #expect(!kind.isFree)
        }
        #expect(LighterSkin.allCases.filter(\.isFree) == [.chrome])
        #expect(FlameTint.allCases.filter(\.isFree) == [.natural])
        #expect(SmokeTint.allCases.filter(\.isFree) == [.natural])
        #expect(!Backdrop.rain.isFree(seat: .window))
        #expect(!Backdrop.sea.isFree(seat: .window))
        #expect(!Backdrop.train.isFree(seat: .front))
        #expect(!Backdrop.train.isFree(seat: .back))
        #expect(!Backdrop.plane.isFree(seat: .front))
        #expect(!Backdrop.plane.isFree(seat: .below))
    }

    /// 没选过的那一套、第一次打开的人手上的，一定不花钱。
    @Test func whatYouStartWithIsFree() {
        #expect(!Loadout().needsFullSet)
        var first = Loadout()
        first.backdrop = .rooftop
        #expect(!first.needsFullSet)
    }

    @Test func withoutTheFullSetPaidThingsFallBack() {
        var loadout = Loadout()
        loadout.kind = .cigar
        loadout.skin = .dragon
        loadout.flameTint = .rainbow
        loadout.smokeTint = .rose
        loadout.backdrop = .rain
        loadout.trainSeat = .front
        loadout.planeSeat = .below
        loadout.ownCigarette = UUID()
        loadout.ownLighter = UUID()
        loadout.flameSize = 1.4
        loadout.capsule = false
        #expect(loadout.needsFullSet)

        let free = loadout.withoutFullSet
        #expect(free.kind == .regular)
        #expect(free.skin == .chrome)
        #expect(free.flameTint == .natural)
        #expect(free.smokeTint == .natural)
        #expect(free.backdrop == .rooftop)
        #expect(free.trainSeat == .window)
        #expect(free.planeSeat == .window)
        #expect(free.ownCigarette == nil)
        #expect(free.ownLighter == nil)
        // 火的大小、要不要爆珠不是款式，不动
        #expect(free.flameSize == 1.4)
        #expect(free.capsule == false)
        #expect(!free.needsFullSet)
    }

    /// 不花钱的那几样，换回来的时候原样留着：选着细支、高铁靠窗的人不会被换成普通、窗边。
    @Test func freeChoicesAreLeftAlone() {
        var loadout = Loadout()
        loadout.kind = .slim
        loadout.backdrop = .train
        loadout.flameSize = 0.7
        #expect(!loadout.needsFullSet)
        #expect(loadout.withoutFullSet == loadout)

        loadout.skin = .lava
        let free = loadout.withoutFullSet
        #expect(free.kind == .slim)
        #expect(free.backdrop == .train)
        #expect(free.skin == .chrome)
    }

    /// 手上是自己做的，也算要全套。
    @Test func ownThingsNeedTheFullSet() {
        var loadout = Loadout()
        loadout.ownLighter = UUID()
        #expect(loadout.needsFullSet)
        loadout.ownLighter = nil
        loadout.ownCigarette = UUID()
        #expect(loadout.needsFullSet)
    }
}

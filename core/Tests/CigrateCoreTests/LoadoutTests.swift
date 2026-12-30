import Foundation
import Testing
@testable import CigrateCore

/// 选的这一套（Loadout）：哪种烟、哪个打火机、火和烟雾的颜色、在哪抽。每一款长什么样在 KitTests。
struct LoadoutTests {
    /// 打火机都是翻盖的，十二种，再加一盒火柴。早先选了塑料的、防风的，名字读不出来：换成头一种，不会空着。
    @Test func everyLighterIsAFlipOne() {
        #expect(LighterSkin.allCases.count == 13 && LighterSkin.allCases.first == Loadout().skin)
        for old in ["plasticRed", "torchGunmetal", "arcBlack", "midnight", ""] {
            #expect(LighterSkin(saved: old) == nil)
        }
        // 早先就有、现在还在的：选过的人不用重选
        #expect(LighterSkin(saved: "chrome") == .chrome && LighterSkin(saved: "brass") == .brass)
        // 早先有三种火柴，现在都是这一盒
        for old in ["match", "matchRed", "matchBlack", "matchKraft"] {
            #expect(LighterSkin(saved: old) == .match)
        }
        // 面板上排的先后另有一份：一种都没漏，也没重
        #expect(LighterSkin.rack.count == LighterSkin.allCases.count && Set(LighterSkin.rack) == Set(LighterSkin.allCases))
    }

    /// 选了火柴，手上就是火柴；换成自己做的打火机就不是了，那一个删掉以后又是。
    @Test func matchesAreNotALighter() {
        var loadout = Loadout()
        #expect(!loadout.kit(own: OwnThings()).isMatch)
        loadout.skin = .match
        #expect(loadout.kit(own: OwnThings()).isMatch)
        var own = OwnThings()
        own.lighters = [OwnLighter(date: Date(timeIntervalSince1970: 0))]
        loadout.ownLighter = own.lighters[0].id
        #expect(!loadout.kit(own: own).isMatch)
        #expect(loadout.kit(own: OwnThings()).isMatch)
    }

    @Test func onlyPaperCigarettesTakeACapsule() {
        let none = OwnThings()
        for kind in CigaretteKind.allCases {
            #expect(Loadout(kind: kind, capsule: true).kit(own: none).cigarette.hasCapsule == kind.allowsCapsule)
            #expect(!Loadout(kind: kind, capsule: false).kit(own: none).cigarette.hasCapsule)
        }
        // 茄衣卷的、手卷的没有
        for kind in [CigaretteKind.rolled, .cigarillo, .cigar] {
            #expect(!kind.allowsCapsule)
        }
    }

    /// 高铁、飞机各记着自己坐在哪；那儿没有的位子坐不上，别处只有一个角度。
    @Test func eachRideRemembersItsSeat() {
        var loadout = Loadout()
        #expect(loadout.seat(at: .train) == .window && loadout.seat(at: .plane) == .window)
        loadout.sit(.back, at: .train)
        loadout.sit(.below, at: .plane)
        #expect(loadout.seat(at: .train) == .back && loadout.seat(at: .plane) == .below)
        loadout.sit(.below, at: .train)
        loadout.sit(.front, at: .rooftop)
        #expect(loadout.seat(at: .train) == .back && loadout.seat(at: .rooftop) == .window)
        // 一个一个挪过去，转一圈回到原来那个
        for place in Backdrop.allCases {
            var one = Loadout(), seen: [Seat] = []
            for _ in place.seats {
                seen.append(one.seat(at: place))
                one.moveOver(at: place)
            }
            #expect(seen == place.seats && one.seat(at: place) == .window)
        }
    }

    @Test func theFlameStaysInItsRange() {
        var loadout = Loadout()
        loadout.flameSize = 9
        #expect(loadout.kit(own: OwnThings()).flameSize == Loadout.flameSizes.upperBound)
        loadout.flameSize = 0
        #expect(loadout.kit(own: OwnThings()).flameSize == Loadout.flameSizes.lowerBound)
    }

    /// 火的三种大小都在能调的范围里，本来的大小是当中那种；早先拖出来的数归到最近的一种。
    @Test func oldFlameSizesFallOnTheNearestStep() {
        let steps = Loadout.flameSteps
        #expect(steps.count == 3 && steps == steps.sorted() && steps[1] == Loadout().flameSize)
        #expect(steps.allSatisfy { Loadout.flameSizes.contains($0) })
        for (size, step) in [(0.6, 0), (0.7, 0), (0.8, 0), (0.9, 1), (1, 1), (1.15, 1), (1.25, 2), (1.6, 2)] {
            var loadout = Loadout()
            loadout.flameSize = size
            #expect(loadout.flameStep == step)
        }
    }
}

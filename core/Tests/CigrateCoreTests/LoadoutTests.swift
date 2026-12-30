import Foundation
import Testing
@testable import CigrateCore

/// 选的这一套（Loadout）：哪种烟、哪个打火机、火和烟雾的颜色、在哪抽。每一款长什么样在 KitTests。
struct LoadoutTests {
    @Test func everyKindOfLighterHasSkins() {
        var seen: [LighterSkin] = []
        for kind in LighterKind.allCases {
            #expect(kind.skins.count >= 3)
            for skin in kind.skins {
                #expect(skin.kind == kind)
                #expect(skin.shape.kind == kind)
            }
            seen += kind.skins
            // 有没有盖子，两处说的一样
            #expect(kind.spec.hasLid == kind.hasLid)
        }
        // 二十种外壳，一种都没漏
        #expect(seen.count == LighterSkin.allCases.count && seen.count == 20)
        #expect(Set(seen) == Set(LighterSkin.allCases))
    }

    @Test func eachKindOfLighterBurnsItsOwnWay() {
        // 防风的是一道直火、电弧没有火苗，别的都是软的一团
        #expect(LighterKind.torch.spec.flame == .jet)
        #expect(LighterKind.arc.spec.flame == .arc)
        for kind in [LighterKind.flip, .plastic, .match] {
            #expect(kind.spec.flame == .soft)
        }
        // 搓火轮、开盖的只有翻盖的那种：「迟到的火」只出在它上面
        #expect(LighterKind.allCases.filter { $0.spec.ignition == .wheel } == [.flip])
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
}

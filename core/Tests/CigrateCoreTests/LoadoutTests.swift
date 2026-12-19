import Foundation
import Testing
@testable import CigrateCore

struct LoadoutTests {
    @Test func theDefaultLoadoutIsTheBaseRecipe() {
        // 普通的烟、带爆珠、拉丝银的打火机：就是原型的那一款
        let base = Tuning()
        #expect(Loadout().recipe(from: base) == base)
    }

    @Test func eachKindHasItsOwnSizeAndLook() {
        let base = Tuning()
        let slim = CigaretteKind.slim.apply(to: base)
        let wide = CigaretteKind.wide.apply(to: base)
        let cigar = CigaretteKind.cigar.apply(to: base)
        #expect(slim.cigaretteWidth < base.cigaretteWidth)
        #expect(wide.cigaretteWidth > base.cigaretteWidth)
        #expect(cigar.cigaretteWidth > wide.cigaretteWidth)
        #expect(slim.look.filter == .white)
        #expect(wide.look == base.look)
        #expect(cigar.look.filter == .absent)
        #expect(cigar.look.isLeaf)
        // 雪茄烧得慢、烟灰挂得久
        #expect(cigar.burnIdleSec > base.burnIdleSec)
        #expect(cigar.ashMax > base.ashMax)
    }

    @Test func tunedValuesCarryOverToEveryKind() {
        var base = Tuning()
        base.puffCount = 100
        #expect(abs(CigaretteKind.regular.apply(to: base).puffCount - 100) < 1e-9)
        #expect(abs(CigaretteKind.slim.apply(to: base).puffCount - 80) < 1e-9)
        #expect(abs(CigaretteKind.cigar.apply(to: base).puffCount - 150) < 1e-9)
    }

    @Test func aCigarNeverHasACapsule() {
        let base = Tuning()
        #expect(Loadout(kind: .regular, capsule: true).recipe(from: base).capsule)
        #expect(!Loadout(kind: .regular, capsule: false).recipe(from: base).capsule)
        #expect(!Loadout(kind: .cigar, capsule: true).recipe(from: base).capsule)
        #expect(!RitualScene(tuning: Loadout(kind: .cigar).recipe(from: base), seed: 1).cigarette.hasCapsule)

        // 调参面板里关掉了爆珠，哪一种都没有
        var none = base
        none.capsule = false
        #expect(!Loadout(kind: .slim, capsule: true).recipe(from: none).capsule)
    }

    @Test func everyKindFitsOnTheStage() {
        for kind in CigaretteKind.allCases {
            let recipe = Loadout(kind: kind).recipe(from: Tuning())
            let scene = RitualScene(tuning: recipe, seed: 1)
            #expect(scene.cigarette.width == recipe.cigaretteWidth)
            #expect(scene.cigarette.look == recipe.look)
            let tip = scene.tipPosition
            #expect(tip.x > 10)
            #expect(tip.y > 90)
            #expect(scene.base.x < Stage.width - 20)
        }
    }

    @Test func everySkinLooksDifferent() {
        var seen: [LighterLook] = []
        for skin in LighterSkin.allCases {
            let look = skin.look
            #expect(look.metal.count == 6)
            #expect(!seen.contains(look))
            seen.append(look)
            #expect(Loadout(skin: skin).recipe(from: Tuning()).lighterLook == look)
        }
        #expect(LighterSkin.chrome.look == LighterLook())
    }

    @Test func theNewKindsHaveTheirOwnLook() {
        let base = Tuning()
        var seen: [CigaretteLook] = []
        for kind in CigaretteKind.allCases where kind != .wide {
            // 粗支只是尺寸不一样，样子跟普通的一样；别的每一种都长得不一样
            let look = kind.apply(to: base).look
            #expect(!seen.contains(look))
            seen.append(look)
        }
        let superslim = CigaretteKind.superslim.apply(to: base)
        #expect(superslim.cigaretteWidth < CigaretteKind.slim.apply(to: base).cigaretteWidth)
        #expect(CigaretteKind.black.apply(to: base).look.paper < 0x404040)
        #expect(CigaretteKind.rolled.apply(to: base).look.isRolled)
        let cigarillo = CigaretteKind.cigarillo.apply(to: base)
        #expect(cigarillo.look.isLeaf)
        #expect(cigarillo.cigaretteWidth < CigaretteKind.cigar.apply(to: base).cigaretteWidth)
        #expect(cigarillo.burnIdleSec > base.burnIdleSec)
    }

    @Test func onlyPaperCigarettesTakeACapsule() {
        // 茄衣卷的、手卷的没有爆珠
        for kind in CigaretteKind.allCases {
            let look = kind.apply(to: Tuning()).look
            #expect(kind.allowsCapsule == (!look.isLeaf && !look.isRolled))
            let recipe = Loadout(kind: kind, capsule: true).recipe(from: Tuning())
            #expect(recipe.capsule == kind.allowsCapsule)
        }
    }

    @Test func theSmokeTintGoesIntoTheRecipe() {
        #expect(Loadout().recipe(from: Tuning()).smokeTint == .natural)
        for tint in SmokeTint.allCases {
            var loadout = Loadout()
            loadout.smokeTint = tint
            #expect(loadout.recipe(from: Tuning()).smokeTint == tint)
        }
    }

    @Test func eachSmokeTintHasItsShades() {
        // 本色就是原型里的烟的颜色
        #expect(SmokeTint.natural.shades == [SmokeShade(207, 215, 228)])
        for tint in SmokeTint.allCases {
            let count = tint.shades.count
            #expect(count == (tint == .rainbow ? SmokeTint.rainbowSteps : 1))
            for shade in tint.shades {
                #expect((0...255).contains(shade.r) && (0...255).contains(shade.g) && (0...255).contains(shade.b))
            }
            // 画在哪里、什么时候，挑的那一份都在范围里
            for y in stride(from: -200.0, through: 1200, by: 37) {
                for time in [0.0, 3.3, 41.7, 1234.5] {
                    let index = tint.shade(x: 195, y: y, time: time)
                    #expect(index >= 0 && index < count)
                }
            }
        }
        // 彩虹的一缕烟从下往上换颜色
        let picked = Set(stride(from: 0.0, through: 460, by: 10).map { SmokeTint.rainbow.shade(x: 195, y: $0, time: 0) })
        #expect(picked.count == SmokeTint.rainbowSteps)
    }

    @Test func anOldLookStillLoads() throws {
        // 以前存的外观还没有后来加的那几样：读出来用默认的
        let old = Data(#"{"filter":"white","paper":16777215,"isLeaf":false}"#.utf8)
        let look = try JSONDecoder().decode(CigaretteLook.self, from: old)
        #expect(look.filter == .white)
        #expect(look.paper == 0xFFFFFF)
        #expect(look.band == nil)
        #expect(look.filterColor == CigaretteLook().filterColor)
        #expect(look.trim == CigaretteLook().trim)
        #expect(look.perforated)
        #expect(!look.isRolled)
        // 以前存的配方没有烟雾的颜色：用本色
        let tuning = try JSONDecoder().decode(Tuning.self, from: Data(#"{"ashMax": 50}"#.utf8))
        #expect(tuning.smokeTint == .natural)
        #expect(tuning.ashMax == 50)
    }

    @Test func aRecipeSurvivesSavingAndLoading() throws {
        let recipe = Loadout(kind: .cigar, capsule: true, skin: .blackDiamonds).recipe(from: Tuning())
        let data = try JSONEncoder().encode(recipe)
        #expect(try JSONDecoder().decode(Tuning.self, from: data) == recipe)
        // 新加的几种外观、烟雾的颜色也存得下、读得回
        for kind in [CigaretteKind.rolled, .black, .superslim, .cigarillo] {
            var loadout = Loadout(kind: kind)
            loadout.smokeTint = .rainbow
            let more = loadout.recipe(from: Tuning())
            #expect(try JSONDecoder().decode(Tuning.self, from: JSONEncoder().encode(more)) == more)
        }
    }
}

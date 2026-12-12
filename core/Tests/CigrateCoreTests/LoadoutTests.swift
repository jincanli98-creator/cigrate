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

    @Test func aRecipeSurvivesSavingAndLoading() throws {
        let recipe = Loadout(kind: .cigar, capsule: true, skin: .blackDiamonds).recipe(from: Tuning())
        let data = try JSONEncoder().encode(recipe)
        #expect(try JSONDecoder().decode(Tuning.self, from: data) == recipe)
    }
}

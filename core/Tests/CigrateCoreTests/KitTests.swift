import Foundation
import Testing
@testable import CigrateCore

/// 烟和打火机的样子：现成的都有、自己做的存得下读得出。
struct KitTests {
    @Test func everyKindHasAShape() {
        for kind in CigaretteKind.allCases {
            let shape = kind.shape
            #expect(CigaretteShape.radii.contains(shape.radius) && CigaretteShape.lengths.contains(shape.length))
            #expect(shape.filterLength < shape.length / 2)
            // 茄衣卷的、手卷的没有爆珠
            #expect(!(kind.allowsCapsule && (shape.isLeaf || shape.isRolled)))
        }
        // 没有两种长得一样
        for (i, a) in CigaretteKind.allCases.enumerated() {
            for b in CigaretteKind.allCases.dropFirst(i + 1) {
                #expect(a.shape != b.shape)
            }
        }
    }

    /// 十二种打火机一种一样料子，没有两个长得一样；光面的是自己做的时候用的。火柴没有自己的料子。
    @Test func everySkinIsMadeOfSomethingElse() {
        let shapes = LighterSkin.allCases.filter { $0 != .match }.map(\.shape)
        #expect(LighterSkin.match.shape == LighterSkin.chrome.shape)
        #expect(Set(shapes.map(\.stuff)) == Set(LighterStuff.allCases).subtracting([.plain]))
        #expect(shapes.count == LighterStuff.allCases.count - 1)
        for shape in shapes {
            #expect(shape.print.isBlank)
            // 有几样颜色能换，就有几样不一样的颜色
            #expect(Set([shape.base, shape.second, shape.third].prefix(shape.stuff.colors)).count == shape.stuff.colors)
        }
    }

    /// 着色器里是第几种：从 0 排起，不重不漏。鼓出来多少、几样光都在范围里。
    @Test func everyStuffHasItsOwnNumber() {
        #expect(LighterStuff.allCases.map(\.code).sorted() == (0..<LighterStuff.allCases.count).map(Double.init))
        for stuff in LighterStuff.allCases {
            #expect(stuff.rise >= 0 && stuff.rise < 0.3 && (1...3).contains(stuff.colors))
            #expect(stuff.finish.x >= 0 && stuff.finish.y >= 0 && stuff.finish.z >= 0 && stuff.finish.w >= 0)
        }
        // 光面的漆上面有一层亮，磨砂的、金属的没有
        #expect(LighterShape(metal: 0, matte: 0.3).finish.y > 0)
        #expect(LighterShape(metal: 0, matte: 0.9).finish.y == 0 && LighterShape().finish.y == 0)
    }

    /// 自己做的那几块尺寸对得上：打火机合着、开着都装得进画的那一块里。
    @Test func theLighterFitsItsBoxes() {
        let skin = Lighter.skin, top: Double = skin.y, foot: Double = skin.y - skin.w
        for box in [Lighter.shutBox, Lighter.openBox] {
            #expect(box.x - box.z < skin.x && box.x + box.z > skin.x + skin.z)
            #expect(box.y - box.w < foot && box.y + box.w > top)
        }
        // 盖子绕着左上角翻过去，三个角都还在盒子里
        let c = cos(Lighter.lid), s = sin(Lighter.lid)
        for corner in [V2(skin.z, 0), V2(skin.z, top), V2(0, top)] {
            let x: Double = skin.x + c * corner.x - s * corner.y, y: Double = s * corner.x + c * corner.y
            #expect(abs(x - Lighter.openBox.x) < Lighter.openBox.z && abs(y - Lighter.openBox.y) < Lighter.openBox.w)
        }
        #expect(Lighter.luck > 0.5 && Lighter.luck <= 1 && Lighter.strikes > Lighter.opens)
    }

    @Test func ownThingsSurviveAFile() throws {
        var cigarette = OwnCigarette(date: Date(timeIntervalSince1970: 1_798_000_000))
        cigarette.name = "星空"
        cigarette.shape.paper = 0x22304F
        cigarette.shape.radius = 0.3
        cigarette.shape.print = Print(motif: .stars, color: 0xF3E3B0, isFoil: true, text: "最后一根", photo: "a.jpg")
        cigarette.shape.feelLikeItsSize()
        var lighter = OwnLighter(date: Date(timeIntervalSince1970: 1_798_000_001))
        lighter.shape = LighterShape(stuff: .dragon, base: 0x3EBF8E, second: 0x112233, print: Print(motif: .dots))
        let own = OwnThings(cigarettes: [cigarette], lighters: [lighter])
        let back = try JSONDecoder().decode(OwnThings.self, from: JSONEncoder().encode(own))
        #expect(back == own)
        #expect(back.photos == ["a.jpg"])
        #expect(OwnThings().isEmpty && !own.isEmpty)
    }

    @Test func oddFilesStillDecode() throws {
        // 以后加了新花纹、又拿回旧版本来读：不认识的当成没有；离谱的数收回来
        let text = """
        {"radius": 9, "length": 1, "filter": "gold", "print": {"motif": "hologram", "zoom": 90, "text": "一二三四五六七八九十甲乙丙丁"}}
        """
        let shape = try JSONDecoder().decode(CigaretteShape.self, from: Data(text.utf8))
        #expect(shape.radius == CigaretteShape.radii.upperBound && shape.length == CigaretteShape.lengths.lowerBound)
        #expect(shape.filter == .cork && shape.print.motif == .plain && shape.print.zoom == 4)
        #expect(shape.print.text.count == Print.longest)
        let lighter = try JSONDecoder().decode(LighterShape.self, from: Data("{\"stuff\": \"glass\"}".utf8))
        #expect(lighter == LighterShape())
    }

    /// 早先做的塑料打火机：读进来是同样颜色、同样印着字的翻盖，按钮的颜色、已经拿掉的花纹不看。
    @Test func oldPlasticLightersBecomeFlipOnes() throws {
        let text = """
        {"kind": "plastic", "base": 4112270, "accent": 255, "cap": 9, "trim": 14267487, "metal": 0, "matte": 0.4,
         "print": {"motif": "pins", "text": "再等等", "ink": 16777215}}
        """
        let old = try JSONDecoder().decode(LighterShape.self, from: Data(text.utf8))
        #expect(old.stuff == .plain && old.base == 4_112_270 && old.metal == 0 && old.matte == 0.4)
        #expect(old.print.text == "再等等" && old.print.motif == .plain && old.print.ink == 0xFFFFFF)
        #expect(try JSONDecoder().decode(LighterShape.self, from: JSONEncoder().encode(old)) == old)
    }

    @Test func theLoadoutPicksWhatWasMade() {
        let made = OwnCigarette(name: "x", shape: CigaretteShape(radius: 0.3), date: .now)
        let own = OwnThings(cigarettes: [made])
        var loadout = Loadout()
        #expect(loadout.kit(own: own).cigarette.radius == 0.40)
        #expect(loadout.kit(own: own).cigarette.hasCapsule)
        loadout.capsule = false
        #expect(!loadout.kit(own: own).cigarette.hasCapsule)
        loadout.ownCigarette = made.id
        #expect(loadout.kit(own: own).cigarette == made.shape)
        // 删掉了：用回现成的
        #expect(loadout.kit(own: OwnThings()).cigarette.radius == 0.40)
        loadout.flameSize = 9
        #expect(loadout.kit(own: own).flameSize == Loadout.flameSizes.upperBound)
    }

    @Test func thickerMeansSlowerAndDenser() {
        var thin = CigaretteShape(radius: 0.215), thick = CigaretteShape(radius: 0.64)
        thin.feelLikeItsSize()
        thick.feelLikeItsSize()
        #expect(thin.puff < 1 && thick.puff > 1 && thin.burn > thick.burn && thin.light < thick.light)
    }

    @Test func everyFlameHasColours() {
        for tint in FlameTint.allCases {
            let c = tint.fire(at: 3)
            for v in [c.outer, c.inner, c.root, c.light] {
                #expect(v.x >= 0 && v.y >= 0 && v.z >= 0 && max(v.x, v.y, v.z) <= 1.01 && max(v.x, v.y, v.z) > 0.3)
            }
        }
        for tint in SmokeTint.allCases {
            #expect(tint.tone.x > 0.3)
        }
    }
}

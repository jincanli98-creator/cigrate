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

    @Test func everySkinHasAShapeOfItsKind() {
        for (i, skin) in LighterSkin.allCases.enumerated() {
            #expect(skin.shape.kind == skin.kind)
            for other in LighterSkin.allCases.dropFirst(i + 1) {
                #expect(skin.shape != other.shape)
            }
        }
        for kind in LighterKind.allCases {
            let moves = kind.moves
            #expect(moves.on > 0.4 && moves.on < 1.3)
            #expect((moves.open != nil) == kind.hasLid)
            // 自己动手点的那一份：有盖子的才要开盖，开了盖才打；一下打不着也别老打不着
            let feel = kind.feel
            #expect((feel.opens != nil) == kind.hasLid)
            #expect(feel.strikes > (feel.opens ?? 0) && feel.strikes < 1)
            #expect(feel.luck > 0.5 && feel.luck <= 1 && feel.fuse < 0.2)
            // 画法那份（闪光灯、声音看它）说的是同一类火
            switch kind.spec.flame {
            case .soft: #expect(kind.build.fire == .soft)
            case .jet: #expect(kind.build.fire == .jet)
            case .arc: #expect(kind.build.fire == .arc)
            }
        }
    }

    @Test func patternsRunRoundTheSides() {
        for kind in LighterKind.allCases {
            // 侧面那一条要有地方画，圆角不会比半边还厚
            #expect(kind.build.side > 0.5 && kind.build.edge.x < kind.build.edge.y)
        }
        // 铺满的花纹、照片，顶上接着折过去；只在正中的、整个一个样的不用
        #expect(LighterShape(print: Print(motif: .marble)).isWrapped)
        #expect(LighterShape(print: Print(photo: "a.jpg")).isWrapped)
        #expect(!LighterShape().isWrapped && !LighterShape(print: Print(text: "再等等")).isWrapped)
        #expect(LighterSkin.allCases.filter(\.shape.isWrapped) == [.blackDiamonds])
    }

    @Test func ownThingsSurviveAFile() throws {
        var cigarette = OwnCigarette(date: Date(timeIntervalSince1970: 1_798_000_000))
        cigarette.name = "星空"
        cigarette.shape.paper = 0x22304F
        cigarette.shape.radius = 0.3
        cigarette.shape.print = Print(motif: .stars, color: 0xF3E3B0, isFoil: true, text: "最后一根", photo: "a.jpg")
        cigarette.shape.feelLikeItsSize()
        var lighter = OwnLighter(date: Date(timeIntervalSince1970: 1_798_000_001))
        lighter.shape = LighterShape(kind: .plastic, base: 0x3EBF8E, metal: 0, print: Print(motif: .dots))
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
        let lighter = try JSONDecoder().decode(LighterShape.self, from: Data("{\"kind\": \"laser\"}".utf8))
        #expect(lighter.kind == .flip)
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
            for fire in [Fire.soft, .jet, .arc] {
                let c = tint.fire(fire, time: 3)
                for v in [c.outer, c.inner, c.root, c.light] {
                    #expect(v.x >= 0 && v.y >= 0 && v.z >= 0 && max(v.x, v.y, v.z) <= 1.01 && max(v.x, v.y, v.z) > 0.3)
                }
            }
        }
        for tint in SmokeTint.allCases {
            #expect(tint.tone.x > 0.3)
        }
    }
}

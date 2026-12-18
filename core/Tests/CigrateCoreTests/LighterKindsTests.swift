import Foundation
import Testing
@testable import CigrateCore

/// 别的几类打火机（塑料的、防风的、电弧的、火柴）、火的颜色和大小。都从 RitualScene 走，跟手指在屏幕上做的一样。
struct LighterKindsTests {
    private let frame = 1.0 / 60

    /// 用这一类打火机（它的第一种外壳）、一打就着的配方。
    private func recipe(_ kind: LighterKind, sure: Bool = true) -> Tuning {
        var loadout = Loadout()
        loadout.skin = kind.skins[0]
        var tuning = loadout.recipe(from: Tuning())
        if sure {
            tuning.igniteChance = 1
        }
        return tuning
    }

    private func run(_ scene: inout RitualScene, seconds: Double, tuning: Tuning) {
        for _ in 0..<Int((seconds / frame).rounded()) {
            scene.update(seconds: frame, tuning: tuning)
        }
    }

    /// 点一下 p。
    private func tap(_ scene: inout RitualScene, at p: Vec, tuning: Tuning) {
        scene.touchBegan(at: p)
        scene.touchEnded(tuning: tuning)
    }

    /// 手指贴着火扇过去（WindTests 里的那一下）。
    private func fan(_ scene: inout RitualScene, tuning: Tuning) {
        let base = scene.lighter.flameBase
        let from = Vec(x: base.x - 100, y: base.y - 25), to = Vec(x: base.x + 100, y: base.y - 25)
        scene.touchBegan(at: from)
        for step in 1...18 {
            let share = Double(step) / 18
            scene.touchMoved(to: Vec(x: from.x + (to.x - from.x) * share, y: from.y + (to.y - from.y) * share),
                             tuning: tuning)
            scene.update(seconds: frame, tuning: tuning)
        }
        scene.touchEnded(tuning: tuning)
    }

    @Test func theDefaultIsStillThePrototypesLighter() {
        let base = Tuning()
        #expect(base.lighter == LighterSpec())
        #expect(base.flameTint == .natural)
        #expect(LighterKind.flip.spec == LighterSpec())
        #expect(LighterSkin.chrome.kind == .flip)
        // 自然色的火苗就是原型的颜色
        #expect(FlameTint.natural.colors(for: .soft, time: 3) == FlameColors.candle)
        #expect(Loadout().recipe(from: base) == base)
    }

    @Test func everyKindHasSkinsAndFitsTheStage() {
        for kind in LighterKind.allCases {
            #expect(!kind.skins.isEmpty)
            for skin in kind.skins {
                #expect(skin.look.metal.count == 6)
            }
            for floor in [800.0, 640.0] {
                var scene = RitualScene(tuning: recipe(kind), seed: 3)
                scene.stage = Stage(height: floor + 60, floor: floor)
                let spec = scene.lighter.spec
                #expect(spec == kind.spec)
                let rest = scene.lighterRest
                #expect(rest.x >= spec.leftRoom && rest.x <= Stage.width - spec.rightRoom)
                #expect(rest.y >= 150 && rest.y <= floor - spec.bottomRoom)
                // 整个机身（火柴盒）在画面里，底边离按钮至少 90
                let dock = scene.dock
                #expect(dock.x - spec.width / 2 >= 0)
                #expect(dock.x + spec.width / 2 + 10 <= Stage.width)
                #expect(dock.y + spec.height <= floor - 90)
                // 按住拖的地方按得着
                #expect(scene.lighter.contains(scene.lighter.grip))
            }
        }
    }

    @Test func pickingAnotherKindSwapsTheLighter() {
        var scene = RitualScene(tuning: Tuning(), seed: 4)
        let torch = recipe(.torch)
        scene.reset(tuning: torch)
        #expect(scene.lighter.spec == LighterKind.torch.spec)
        #expect(scene.lighter.x == scene.lighterRest.x && scene.lighter.y == scene.lighterRest.y)
        scene.reset(tuning: Tuning())
        #expect(scene.lighter.spec == LighterSpec())
        #expect(scene.lighterRest == Vec(x: 124, y: 600))
    }

    @Test func aPlasticLighterBurnsOnlyWhileHeld() {
        let tuning = recipe(.plastic)
        var scene = RitualScene(tuning: tuning, seed: 5)
        #expect(!scene.lighter.hasLid)
        #expect(scene.lesson == .wheel)
        let wheel = scene.lighter.striker
        scene.touchBegan(at: Vec(x: wheel.x, y: wheel.y - 8))
        scene.touchMoved(to: Vec(x: wheel.x, y: wheel.y + 6), tuning: tuning)
        #expect(scene.takeEvents() == [.wheel, .ignite])
        #expect(scene.lighter.isLit)

        // 按着别松，手指挪到哪打火机跟到哪
        let before = Vec(x: scene.lighter.x, y: scene.lighter.y)
        scene.touchMoved(to: Vec(x: wheel.x + 20, y: wheel.y + 6), tuning: tuning)
        scene.touchMoved(to: Vec(x: wheel.x + 40, y: wheel.y - 30), tuning: tuning)
        #expect(abs(scene.lighter.x - (before.x + 40)) < 0.001)
        #expect(abs(scene.lighter.y - (before.y - 36)) < 0.001)
        run(&scene, seconds: 0.3, tuning: tuning)
        #expect(scene.lighter.isLit)

        // 一松手就灭，不多搓一下
        scene.touchEnded(tuning: tuning)
        #expect(!scene.lighter.isLit)
        #expect(scene.takeEvents() == [.flameOut])
    }

    @Test func aTorchClicksOnAndOffAndShrugsOffWind() {
        let tuning = recipe(.torch)
        var scene = RitualScene(tuning: tuning, seed: 6)
        #expect(scene.lesson == .wheel)
        tap(&scene, at: scene.lighter.striker, tuning: tuning)
        #expect(scene.takeEvents() == [.wheel, .ignite])
        #expect(scene.lighter.isLit)
        run(&scene, seconds: 0.5, tuning: tuning)
        #expect(scene.lighter.hums)

        // 吹不灭
        fan(&scene, tuning: tuning)
        run(&scene, seconds: 0.3, tuning: tuning)
        #expect(scene.lighter.isLit)
        _ = scene.takeEvents()

        // 再按一下是关掉；点机身也是按
        tap(&scene, at: Vec(x: scene.lighter.x, y: scene.lighter.y + 60), tuning: tuning)
        #expect(scene.takeEvents() == [.wheel, .flameOut])
        #expect(!scene.lighter.isLit)
        #expect(!scene.lighter.hums)
    }

    @Test func pressingTheButtonAndMovingDragsInstead() {
        let tuning = recipe(.arc)
        var scene = RitualScene(tuning: tuning, seed: 7)
        scene.setLid(open: true)
        run(&scene, seconds: 0.5, tuning: tuning)
        _ = scene.takeEvents()
        let button = scene.lighter.striker
        let before = Vec(x: scene.lighter.x, y: scene.lighter.y)
        scene.touchBegan(at: button)
        scene.touchMoved(to: Vec(x: button.x + 30, y: button.y - 40), tuning: tuning)
        scene.touchEnded(tuning: tuning)
        #expect(scene.takeEvents().isEmpty)
        #expect(!scene.lighter.isLit)
        #expect(abs(scene.lighter.x - (before.x + 30)) < 0.001)
        #expect(abs(scene.lighter.y - (before.y - 40)) < 0.001)
    }

    @Test func anArcLighterNeedsItsCapAndStopsByItself() {
        let tuning = recipe(.arc)
        var scene = RitualScene(tuning: tuning, seed: 8)
        #expect(scene.lighter.hasLid)
        #expect(scene.lesson == .lid)
        // 盖子合着，按按钮的地方就是按在机身上：打开盖子
        tap(&scene, at: scene.lighter.striker, tuning: tuning)
        #expect(scene.takeEvents() == [.lidOpen])
        run(&scene, seconds: 0.5, tuning: tuning)
        #expect(scene.lesson == .wheel)

        tap(&scene, at: scene.lighter.striker, tuning: tuning)
        #expect(scene.takeEvents() == [.wheel, .ignite])
        #expect(scene.lighter.isLit)
        // 电弧的正中间点得着烟，旁边一点就不行
        let center = scene.lighter.flameBase
        #expect(scene.lighter.heats(center, tuning: tuning))
        #expect(!scene.lighter.heats(Vec(x: center.x, y: center.y - 30), tuning: tuning))

        // 着九秒自己停，盖子还开着
        run(&scene, seconds: 9.5, tuning: tuning)
        #expect(!scene.lighter.isLit)
        #expect(scene.takeEvents().contains(.flameOut))
        #expect(scene.lighter.wantsOpen)
    }

    @Test func aMatchStrikesOnTheBoxBurnsDownAndIsReplaced() {
        let tuning = recipe(.match)
        var scene = RitualScene(tuning: tuning, seed: 9)
        #expect(scene.lesson == .wheel)
        let strip = scene.strikerStrip
        let reach = scene.lighter.spec.strikerReach
        let grab = scene.lighter.grip
        let head = Vec(x: scene.lighter.x, y: scene.lighter.y)
        // 捏住火柴棍，把火柴头挪到擦皮的上头：挪过去的那一段不算划
        scene.touchBegan(at: grab)
        let top = Vec(x: strip.x, y: strip.y - reach + 3)
        scene.touchMoved(to: Vec(x: grab.x + top.x - head.x, y: grab.y + top.y - head.y), tuning: tuning)
        #expect(abs(scene.lighter.x - top.x) < 0.001 && abs(scene.lighter.y - top.y) < 0.001)
        #expect(scene.takeEvents().isEmpty)
        // 顺着擦皮往下划
        for step in 1...4 {
            let y = top.y + Double(step) * 9
            scene.touchMoved(to: Vec(x: grab.x + top.x - head.x, y: grab.y + y - head.y), tuning: tuning)
        }
        #expect(scene.takeEvents() == [.wheel, .ignite])
        #expect(scene.lighter.isLit)
        scene.touchEnded(tuning: tuning)

        // 一根烧十几秒，烧完了灭，冒一小股烟
        run(&scene, seconds: 16.5, tuning: tuning)
        #expect(!scene.lighter.isLit)
        #expect(scene.takeEvents().contains(.flameOut))
        #expect(!scene.lighter.canStrike)
        // 过一会儿盒子里冒出新的一根
        run(&scene, seconds: 2, tuning: tuning)
        #expect(scene.lighter.canStrike)
        #expect(scene.lighter.x == scene.lighterRest.x && scene.lighter.y == scene.lighterRest.y)
    }

    @Test func aDraftOrAFlickPutsOutAMatch() {
        let tuning = recipe(.match)
        var scene = RitualScene(tuning: tuning, seed: 10)
        scene.strike(tuning: tuning)
        #expect(scene.lighter.isLit)
        run(&scene, seconds: 0.4, tuning: tuning)
        fan(&scene, tuning: tuning)
        run(&scene, seconds: 0.3, tuning: tuning)
        #expect(!scene.lighter.isLit)
        #expect(scene.takeEvents().contains(.flameOut))

        var shaken = RitualScene(tuning: tuning, seed: 11)
        shaken.strike(tuning: tuning)
        _ = shaken.takeEvents()
        shaken.flick()
        #expect(!shaken.lighter.isLit)
        #expect(shaken.takeEvents() == [.flameOut])
    }

    @Test func theFirstPuffPutsAwayEveryKind() {
        for kind in LighterKind.allCases {
            let tuning = recipe(kind)
            var scene = RitualScene(tuning: tuning, seed: 12)
            scene.setLid(open: true)
            run(&scene, seconds: 0.5, tuning: tuning)
            scene.strike(tuning: tuning)
            #expect(scene.lighter.isLit)
            scene.ignite(tuning: tuning)
            run(&scene, seconds: 0.5, tuning: tuning)
            _ = scene.takeEvents()
            scene.startInhale()
            #expect(!scene.lighter.isLit)
            run(&scene, seconds: 3, tuning: tuning)
            #expect(scene.lighter.x == scene.lighterRest.x && scene.lighter.y == scene.lighterRest.y)
        }
    }

    @Test func theFlameCanBeResized() {
        let base = Tuning()
        var loadout = Loadout()
        loadout.flameSize = 1.5
        let big = loadout.recipe(from: base)
        #expect(abs(big.flameHeight - base.flameHeight * 1.5) < 1e-9)
        #expect(abs(big.flameWidth - base.flameWidth * 1.25) < 1e-9)
        loadout.flameSize = 9
        #expect(abs(loadout.recipe(from: base).flameHeight - base.flameHeight * Loadout.flameSizes.upperBound) < 1e-9)
        loadout.flameSize = 1
        loadout.flameTint = .rainbow
        let tinted = loadout.recipe(from: base)
        #expect(tinted.flameTint == .rainbow)
        #expect(tinted.flameHeight == base.flameHeight)
    }

    @Test func everyTintHasItsOwnColors() {
        for style in [LighterSpec.Flame.soft, .jet, .arc] {
            let colors = FlameTint.allCases.map { $0.colors(for: style, time: 0) }
            for (index, color) in colors.enumerated() {
                for other in colors[(index + 1)...] {
                    #expect(color != other)
                }
            }
        }
        // 彩虹一直在变
        #expect(FlameTint.rainbow.colors(for: .soft, time: 0) != FlameTint.rainbow.colors(for: .soft, time: 2))
    }

    @Test func theRecipeStillRoundTrips() throws {
        var loadout = Loadout()
        loadout.skin = .arcRose
        loadout.flameTint = .violet
        loadout.flameSize = 1.3
        let tuning = loadout.recipe(from: Tuning())
        let data = try JSONEncoder().encode(tuning)
        let decoded = try JSONDecoder().decode(Tuning.self, from: data)
        #expect(decoded == tuning)
        // 以前存的配方没有这两样：读出来是翻盖的、本色的
        var old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Tuning())) as? [String: Any] ?? [:]
        old.removeValue(forKey: "lighter")
        old.removeValue(forKey: "flameTint")
        let legacy = try JSONDecoder().decode(Tuning.self, from: JSONSerialization.data(withJSONObject: old))
        #expect(legacy.lighter == LighterSpec())
        #expect(legacy.flameTint == .natural)
    }
}

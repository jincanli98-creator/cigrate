import Foundation
import Testing
@testable import CigrateCore

/// 「窗边」那个近景：一根烟从自己打火走到窗亮起来，还有吹气、上划、甩、歪手机、见闻、不对劲。
struct CloseSceneTests {
    private typealias Event = CloseScene.Event

    private func scenery(_ place: Backdrop = .rooftop, _ seat: Seat = .window, days: Double = 9,
                         resisted: Int = 12) -> Scenery {
        var scenery = Scenery()
        scenery.place = place
        scenery.seat = seat
        scenery.days = days
        scenery.resisted = resisted
        return scenery
    }

    private func opened(_ kit: Kit = Kit(), at scenery: Scenery? = nil, seed: UInt64 = 7) -> CloseScene {
        var scene = CloseScene(seed: seed)
        scene.kit = kit
        scene.scenery = scenery ?? self.scenery()
        scene.open()
        return scene
    }

    private func kit(_ skin: LighterSkin, burn: Double = 1) -> Kit {
        var cigarette = CigaretteShape()
        cigarette.burn = burn
        return Kit(cigarette: cigarette, lighter: skin.shape)
    }

    @discardableResult
    private func run(_ scene: inout CloseScene, _ seconds: Double) -> [Event] {
        var events: [Event] = []
        for _ in 0..<Int((seconds * 60).rounded()) {
            scene.advance(1.0 / 60)
            events += scene.takeEvents()
        }
        return events
    }

    /// 按住 seconds 秒，松手。
    @discardableResult
    private func hold(_ scene: inout CloseScene, _ seconds: Double, at point: V2 = V2(0, 500)) -> [Event] {
        scene.touchBegan(at: point)
        let events = run(&scene, seconds)
        scene.touchEnded()
        return events
    }

    /// 打火机从底下拿上来，歇在右下角了。
    private func ready(_ kit: Kit = Kit(), at scenery: Scenery? = nil) -> CloseScene {
        var scene = opened(kit, at: scenery)
        run(&scene, 3.2)
        return scene
    }

    /// 点着了、第一口也吐完了的一根（自己点着的那条路）。
    private func lit(_ kit: Kit = Kit(), at scenery: Scenery? = nil, seed: UInt64 = 7) -> CloseScene {
        var scene = opened(kit, at: scenery, seed: seed)
        run(&scene, 0.3)
        scene.act()
        run(&scene, 8.6)
        return scene
    }

    /// 手指按在打火机上的地方。
    private let body = V2(110, 700)

    /// 手指按着，从 a 拖到 b，走 seconds 秒。
    @discardableResult
    private func drag(_ scene: inout CloseScene, from a: V2, to b: V2, _ seconds: Double = 0.4) -> [Event] {
        let steps = max(1, Int((seconds * 60).rounded()))
        var events: [Event] = []
        for i in 1...steps {
            let k: Double = Double(i) / Double(steps)
            scene.touchMoved(to: V2(K.mix(a.x, b.x, k), K.mix(a.y, b.y, k)))
            events += run(&scene, 1.0 / 60)
        }
        return events
    }

    /// 火着着、手指按着（按在 finger）：把火送到烟头上，烤到着。
    private func bring(_ scene: inout CloseScene, from finger: V2) -> [Event] {
        let goal = K.screen(scene.goal())
        // 火柴捏在火头底下一点，别的是按在哪就从哪拖
        let to = scene.kit.lighter.kind == .match ? V2(goal.x - 8, goal.y + 86)
            : V2(finger.x + goal.x - scene.at.x, finger.y + goal.y - scene.at.y)
        return drag(&scene, from: finger, to: to) + run(&scene, 1.6)
    }

    /// 自己动手点着，照每一类的点法；最后手指还按着。
    private func lightByHand(_ scene: inout CloseScene) -> [Event] {
        let kind = scene.kit.lighter.kind
        var events: [Event] = [], finger = body
        if kind.hasLid {
            // 点一下，翻开盖子
            events += hold(&scene, 0.1, at: body)
            events += run(&scene, 0.3)
        }
        switch kind {
        case .match:
            // 顺着盒边划过去
            finger = V2(60, 700)
            scene.touchBegan(at: V2(-180, 700))
            events += run(&scene, 0.2)
            events += drag(&scene, from: V2(-180, 700), to: finger, 0.3)
            events += run(&scene, 0.4)
        case .flip:
            // 再点一下，打着；松开手火还着
            events += hold(&scene, 0.1, at: body)
            events += run(&scene, 0.4)
            scene.touchBegan(at: body)
        case .plastic, .torch, .arc:
            // 按住才有火
            scene.touchBegan(at: body)
            events += run(&scene, 0.4)
        }
        return events + bring(&scene, from: finger)
    }

    // MARK: - 打火

    @Test func thePictureFadesInFromBlack() {
        var scene = opened()
        #expect(scene.frame().exposure == 0)
        run(&scene, 2)
        #expect(scene.frame().exposure > 1)
        #expect(scene.focus < 0.1)
        #expect(scene.phase == .waiting)
    }

    /// 打火机一开始就在画面里，合着盖子，歇在右下角，不挡着烟。
    @Test(arguments: [LighterSkin.chrome, .plasticRed, .torchGunmetal, .arcBlack, .matchRed])
    func theLighterWaitsInTheCorner(_ skin: LighterSkin) {
        let scene = ready(kit(skin)), frame = scene.frame()
        #expect(scene.phase == .waiting && scene.lifted == 1 && frame.hasLighter)
        #expect(frame.flame.x > 70 && frame.flame.x < 150 && frame.flame.y > 500 && frame.flame.y < 660)
        #expect(scene.lid == 0 && scene.flame == 0 && frame.grip.near < 0.05)
        // 滤嘴整段露在外面：爆珠捏得到
        #expect(scene.offered == CloseScene.offering)
    }

    @Test(arguments: [LighterSkin.chrome, .plasticRed, .torchGunmetal, .arcBlack, .matchRed])
    func theCigaretteIsLitByHand(_ skin: LighterSkin) {
        var scene = ready(kit(skin))
        let events = lightByHand(&scene)
        #expect(events.contains(.wheel))
        #expect(events.filter { $0 == .ignite }.count == 1)
        #expect(events.contains(.cigLit))
        #expect(events.contains(.lidOpen) == skin.kind.hasLid)
        #expect(scene.isLit)
        // 点着以后还按着，就是吸第一口
        #expect(events.contains(.inhale))
        run(&scene, 0.5)
        scene.touchEnded()
        #expect(scene.phase == .smoking)
        #expect(run(&scene, 1).contains(.exhale))
        #expect(scene.puffs == 1)
        // 打火机收回去，火灭了
        run(&scene, 1.2)
        #expect(scene.flame < 0.01 && scene.lifted == 0 && scene.lid < 0.05)
    }

    /// 翻盖的：点一下开，再点一下着，松了手火还在；着着火点一下，合上。
    @Test func theFlipLighterOpensStrikesAndCloses() {
        var scene = ready()
        #expect(hold(&scene, 0.1, at: body) == [.lidOpen])
        run(&scene, 0.4)
        #expect(scene.lid > 1.5 && scene.phase == .waiting)
        var events = hold(&scene, 0.1, at: body) + run(&scene, 0.4)
        #expect(events.contains(.wheel) && events.contains(.ignite))
        run(&scene, 1)
        #expect(scene.phase == .lighting && scene.flame > 0.9 && !scene.isSnapped)
        events = hold(&scene, 0.1, at: body) + run(&scene, 0.6)
        #expect(events.contains(.lidClose))
        #expect(scene.phase == .waiting && scene.flame < 0.01 && !scene.isLit)
    }

    /// 塑料的、防风的、电弧的：按住才有火，一松手就灭。
    @Test(arguments: [LighterSkin.plasticRed, .torchGunmetal, .arcBlack])
    func othersBurnOnlyWhileHeld(_ skin: LighterSkin) {
        var scene = ready(kit(skin))
        if skin.kind.hasLid {
            hold(&scene, 0.1, at: body)
            run(&scene, 0.3)
        }
        #expect(hold(&scene, 0.8, at: body).contains(.ignite))
        #expect(run(&scene, 0.5).contains(.flameOut))
        #expect(scene.phase == .waiting && scene.flame < 0.01)
    }

    /// 眼看要点着的时候拿开：吸也跟着停（早先「还在吸」一直留着，吸气声会响个没完）。
    @Test func takingTheFlameAwayStopsTheInhale() {
        var scene = ready(kit(.plasticRed))
        scene.touchBegan(at: body)
        run(&scene, 0.4)
        let goal = K.screen(scene.goal()), to = V2(body.x + goal.x - scene.at.x, body.y + goal.y - scene.at.y)
        drag(&scene, from: body, to: to, 0.3)
        for _ in 0..<60 where !scene.isDrawing {
            run(&scene, 0.02)
        }
        #expect(scene.isDrawing && !scene.isLit && scene.isSnapped)
        scene.touchEnded()
        run(&scene, 1)
        #expect(scene.phase == .waiting && !scene.isDrawing && scene.draw < 0.05 && scene.catching < 0.4)
        #expect(lightByHand(&scene).contains(.cigLit))
    }

    /// 点在窗玻璃上什么都不会发生。
    @Test func aTapOnTheWindowDoesNothing() {
        var scene = ready()
        #expect(hold(&scene, 0.1, at: V2(20, 300)).isEmpty)
        #expect(run(&scene, 0.5).isEmpty)
        #expect(scene.phase == .waiting && scene.lid == 0)
    }

    /// 打着了放在一边，人走开了：自己合上，屏幕才能熄。
    @Test func aForgottenFlameGoesOut() {
        var scene = ready()
        hold(&scene, 0.1, at: body)
        run(&scene, 0.3)
        hold(&scene, 0.1, at: body)
        run(&scene, 0.5)
        #expect(scene.phase == .lighting)
        #expect(run(&scene, CloseScene.unattended + 1).contains(.lidClose))
        #expect(scene.phase == .waiting && scene.flame < 0.01)
    }

    @Test func blowingPutsASoftFlameOut() {
        var scene = ready()
        hold(&scene, 0.1, at: body)
        run(&scene, 0.3)
        hold(&scene, 0.1, at: body)
        run(&scene, 0.4)
        scene.blow = 0.9
        #expect(run(&scene, 0.4).contains(.flameOut))
        scene.blow = 0
        #expect(scene.phase == .waiting)
        // 盖子还开着：再打一下
        #expect((hold(&scene, 0.1, at: body) + run(&scene, 0.3)).contains(.ignite))

        // 防风的吹不灭
        var torch = ready(kit(.torchGunmetal))
        torch.touchBegan(at: body)
        run(&torch, 0.4)
        torch.blow = 1
        #expect(!run(&torch, 0.5).contains(.flameOut) && torch.flame > 0.9)
    }

    /// 火柴：烧到头、被吹灭都得换一根新的，换上来以后照样划得着。
    @Test func aSpentMatchIsReplaced() {
        for blows in [true, false] {
            var scene = ready(kit(.matchRed))
            scene.touchBegan(at: V2(-180, 700))
            run(&scene, 0.2)
            #expect(drag(&scene, from: V2(-180, 700), to: V2(60, 700), 0.3).contains(.ignite))
            scene.touchEnded()
            run(&scene, 0.3)
            #expect(scene.phase == .lighting)
            scene.blow = blows ? 0.9 : 0
            #expect(run(&scene, blows ? 0.4 : 10.5).contains(.flameOut))
            scene.blow = 0
            #expect(scene.phase == .waiting)
            run(&scene, 1.6)
            #expect(scene.lifted == 1 && scene.flameAge == 0)
            #expect(lightByHand(&scene).contains(.cigLit))
        }
    }

    /// 擦皮上只碰了一下，划不着。
    @Test func aShortScrapeDoesNotLightTheMatch() {
        var scene = ready(kit(.matchRed))
        scene.touchBegan(at: V2(-60, 700))
        run(&scene, 0.2)
        #expect(!drag(&scene, from: V2(-60, 700), to: V2(-30, 700), 0.1).contains(.ignite))
        scene.touchEnded()
        #expect(!run(&scene, 0.5).contains(.ignite) && scene.phase == .waiting)
    }

    /// 刚点着那一刻手指没按着：头一口自己吐出来，打火机自己收走。
    @Test func lettingGoOnceItCatchesIsFine() {
        var scene = ready()
        hold(&scene, 0.1, at: body)
        run(&scene, 0.3)
        hold(&scene, 0.1, at: body)
        run(&scene, 0.4)
        scene.touchBegan(at: body)
        let goal = K.screen(scene.goal()), to = V2(body.x + goal.x - scene.at.x, body.y + goal.y - scene.at.y)
        drag(&scene, from: body, to: to, 0.3)
        scene.touchEnded()
        #expect(scene.isSnapped)
        let events = run(&scene, 4)
        #expect(events.contains(.cigLit) && events.contains(.exhale) && events.contains(.lidClose))
        #expect(scene.phase == .smoking && scene.puffs == 1 && scene.lifted == 0)
    }

    // MARK: - 一整根

    @Test func aWholeCigaretteEndsWithAWindow() {
        // 烧得快一点的一根：测试里不用真的走两分半
        var scene = lit(kit(.chrome, burn: 2))
        var events: [Event] = []
        for _ in 0..<14 where scene.phase == .smoking {
            events += hold(&scene, 2.6)
            events += run(&scene, 2.6)
            if scene.phase == .smoking, scene.ash > 1 {
                hold(&scene, 0.05)
                events += run(&scene, 0.3)
            }
        }
        #expect(scene.phase == .ending)
        #expect(events.contains(.ash) && events.contains(.stub))
        let stats = scene.endStats
        #expect((stats?.puffs ?? 0) >= 3)
        #expect((stats?.seconds ?? 0) > 15)
        #expect(scene.freshWindow == 12)
        #expect(!scene.isWindowLit)
        events = run(&scene, 3)
        #expect(events.contains(.window) && scene.isWindowLit)
        run(&scene, 4.2)
        #expect(scene.isCardDue && scene.fresh > 0.9 && scene.zoom.z > 1.3)
        // 换一根：记录里多了一次，那扇窗接着亮着；打火机又回到右下角
        scene.scenery.resisted = 13
        scene.startOver()
        #expect(scene.phase == .waiting && scene.puffs == 0 && !scene.isLit && scene.windowsBefore == 13)
    }

    /// 乱按一气：什么时候问，给显卡的数都是正经的数。
    @Test(arguments: [(Backdrop.train, Seat.window), (Backdrop.train, Seat.front), (Backdrop.train, Seat.back),
                      (Backdrop.plane, Seat.front), (Backdrop.plane, Seat.below)])
    func nothingEverBlowsUp(_ place: Backdrop, _ seat: Seat) {
        var scene = opened(kit(.plasticBlue), at: scenery(place, seat))
        var outside = Outside(town: Town.shared)
        var dice = Mulberry(9)
        var sprites = Sprites(limit: 900)
        for i in 0..<900 {
            if i % 37 == 5 { scene.touchBegan(at: V2(dice() * 390 - 195, dice() * 844)) }
            if i % 5 == 0 { scene.touchMoved(to: V2(dice() * 390 - 195, dice() * 844)) }
            if i % 53 == 50 { scene.touchEnded() }
            if i % 211 == 0 { scene.shake() }
            scene.tiltTarget = dice() * 4 - 2
            scene.blow = i % 90 < 20 ? dice() : 0
            scene.advance(dice() * 0.05)
            if i % 15 == 0 {
                let frame = scene.frame()
                #expect(isSane(frame))
                outside.look(frame.view)
                sprites.reset()
                scene.mouth.fill(&sprites)
                #expect(sprites.data.allSatisfy(isSane))
            }
        }
    }

    private func isSane(_ v: SIMD4<Float>) -> Bool {
        v.x.isFinite && v.y.isFinite && v.z.isFinite && v.w.isFinite
    }

    private func isSane(_ frame: CloseScene.Frame) -> Bool {
        let numbers: [Double] = [
            frame.hold.tip.x, frame.hold.tip.y, frame.hold.tip.z, frame.hold.left, frame.grip.wick.x, frame.grip.wick.y,
            frame.grip.wick.z, frame.ember.x, frame.ember.y, frame.ember.z, frame.flame.x, frame.flame.y, frame.flame.z,
            frame.flame.w, frame.bend, frame.shine, frame.fire, frame.lid, frame.wheel, frame.haze, frame.jet.w,
            frame.exposure, frame.view.blur, frame.view.shift.x, frame.view.shift.y, frame.view.lean.x,
            frame.view.lean.y, frame.view.progress, frame.view.dim,
        ]
        return numbers.allSatisfy { $0.isFinite && abs($0) < 1e5 } && frame.hold.tip.z > 3 && frame.grip.wick.z > 3
    }

    /// 不在那座城里抽的，抽完还在那儿：远处亮起一盏灯，眼睛移过去，停在底下那几行字的上头。
    @Test(arguments: [(Backdrop.train, Seat.window), (Backdrop.train, Seat.front), (Backdrop.train, Seat.back),
                      (Backdrop.plane, Seat.window), (Backdrop.plane, Seat.front), (Backdrop.plane, Seat.below),
                      (Backdrop.sea, Seat.window), (Backdrop.dark, Seat.window)])
    func smokingElsewhereEndsRightThere(_ place: Backdrop, _ seat: Seat) throws {
        var scene = lit(at: scenery(place, seat))
        #expect(scene.place == place && scene.seat == seat)
        let light = scene.light
        scene.stub()
        #expect(scene.phase == .ending)
        #expect(run(&scene, 3).contains(.window))
        #expect(scene.place == place && scene.light >= light)
        run(&scene, 7)
        #expect(scene.isCardDue && scene.place == place && scene.fresh > 0.9)
        let home = try #require(Outside.home(place, seat)), view = scene.frame().view
        #expect(abs(home.x + view.shift.x) < 120)
        #expect(abs(home.y + view.shift.y - CloseScene.windowAt) < 14)
        // 往下看的，地面慢慢停住：脚底下那扇窗才不会跟着跑掉
        #expect(place != .plane || seat != .below || scene.speed < 10)
        scene.startOver()
        run(&scene, 4)
        #expect(scene.place == place && K.hypot(scene.lean.x, scene.lean.y) < 1 && scene.fresh < 0.05)
    }

    /// 没真的在路上：一根烟就是一程，烟往下烧，那座城就近了；换一根，又从远处走起。
    @Test func oneCigaretteIsOneTrip() {
        let way = Scenery.stretch(.window)
        var scene = lit(kit(.chrome, burn: 2), at: scenery(.train))
        #expect(scene.journey >= way.lowerBound && scene.journey < 0.7)
        for _ in 0..<14 where scene.phase == .smoking {
            hold(&scene, 2.6)
            run(&scene, 2.6)
        }
        #expect(scene.phase == .ending)
        run(&scene, 8)
        #expect(scene.journey > way.upperBound - 0.03 && scene.journey <= way.upperBound)
        scene.startOver()
        #expect(scene.journey == way.lowerBound && scene.light == 0)
        // 坐在车尾的反过来：刚从城里出来，越走越远
        #expect(Scenery.stretch(.back).upperBound < way.lowerBound)
        #expect(opened(at: scenery(.train, .back)).journey == Scenery.stretch(.back).lowerBound)
    }

    /// 真的在路上：走到哪照钟点，跟烟烧了多少没关系。
    @Test func aRealTripFollowsTheClock() {
        var there = scenery(.plane)
        there.isOnTrip = true
        there.progress = 0.7
        var scene = lit(at: there)
        #expect(abs(scene.journey - 0.7) < 0.001)
        there.progress = 0.72
        scene.change(kit: scene.kit, scenery: there)
        run(&scene, 12)
        #expect(abs(scene.journey - 0.72) < 0.002)
    }

    /// 抽完的时候窗外正走着的那一件接着走完，不会忽然没了；走完也不出新的。
    @Test func whatIsPassingFinishesPassing() {
        var scene = lit(at: scenery(.plane))
        scene.preview(.nightFlight, at: 8, seed: 2)
        run(&scene, 0.1)
        scene.stub()
        run(&scene, 4)
        #expect(scene.happening?.kind == .nightFlight && (scene.happening?.time ?? 0) > 11.5)
        run(&scene, 5)
        #expect(scene.happening == nil)
    }

    // MARK: - 吐

    @Test func theMouthfulWaitsForABlow() {
        var scene = lit()
        scene.listensForBlow = true
        hold(&scene, 1.5)
        #expect(scene.isHolding && scene.hint == .blow)
        // 不吹就一直含着
        var events = run(&scene, 4)
        #expect(!events.contains(.exhale) && !events.contains(.blow))
        #expect(scene.isHolding && scene.hint == .tap && scene.puff == 0)
        scene.blow = 0.6
        events = run(&scene, 0.5)
        #expect(events.contains(.blow) && scene.puff > 0.2 && scene.blown == 1)
        run(&scene, 3)
        scene.blow = 0
        #expect(!scene.isHolding && !scene.isExhaling)
        #expect(scene.mouth.puffCount > 5)
    }

    @Test func aTapLetsTheMouthfulOut() {
        var scene = lit()
        scene.listensForBlow = true
        hold(&scene, 1.5)
        run(&scene, 0.5)
        hold(&scene, 0.05)
        let events = run(&scene, 1)
        #expect(events.contains(.exhale) && !events.contains(.ash))
        #expect(!scene.isHolding && scene.puffs == 2)
    }

    /// 含着一口就走开了：过一阵自己吐掉，这一根照样抽得完（不然屏幕一直亮着）。
    @Test func aForgottenMouthfulIsLetOut() {
        var scene = lit(kit(.chrome, burn: 3))
        scene.listensForBlow = true
        hold(&scene, 1.5)
        #expect(scene.isHolding)
        #expect(!run(&scene, CloseScene.forgotten - 2).contains(.exhale))
        #expect(run(&scene, 4).contains(.exhale))
        #expect(!scene.isHolding)
        run(&scene, 70)
        #expect(scene.phase == .ending)
    }

    @Test func halfABlowIsFinishedByItself() {
        var scene = lit()
        scene.listensForBlow = true
        hold(&scene, 2.5)
        run(&scene, 0.4)
        scene.blow = 0.5
        run(&scene, 0.3)
        scene.blow = 0
        #expect(run(&scene, 4).contains(.exhale))
        #expect(!scene.isHolding)
    }

    @Test func theJustReleasedMicrophoneIsNotTrusted() {
        var scene = lit()
        scene.listensForBlow = true
        scene.blow = 1
        scene.touchBegan(at: V2(0, 500))
        run(&scene, 1.5)
        #expect(scene.isDeafToBlow)
        scene.touchEnded()
        #expect(!run(&scene, 0.15).contains(.blow))
        #expect(run(&scene, 0.4).contains(.blow))
    }

    @Test func blowingHardScattersLongAsh() {
        var scene = lit()
        run(&scene, 1)
        hold(&scene, 3)
        run(&scene, 3)
        #expect(scene.ash > CloseScene.looseAsh)
        let before = scene.ash
        scene.blow = 1
        #expect(run(&scene, 0.5).contains(.ashBlown))
        #expect(scene.ash < before && !scene.bits.isEmpty)
        // 轻轻吹不掉
        var soft = lit()
        hold(&soft, 3)
        run(&soft, 3)
        soft.blow = 0.4
        #expect(!run(&soft, 0.6).contains(.ashBlown))
    }

    @Test func aFlickUpwardsBlowsHard() {
        func puffOut(swipe: Bool) -> CloseScene {
            var scene = lit()
            scene.touchBegan(at: V2(0, 700))
            run(&scene, 1.4)
            for i in 1...6 where swipe {
                scene.touchMoved(to: V2(0, 700 - Double(i) * 32))
                scene.advance(1.0 / 60)
            }
            scene.touchEnded()
            return scene
        }
        var usual = puffOut(swipe: false), hard = puffOut(swipe: true)
        #expect(usual.exhaleForce == 0 && usual.blown == 0)
        #expect(hard.exhaleForce > 0.6 && hard.blown == 1)
        #expect(hard.exhaleDuration < usual.exhaleDuration)
        run(&usual, 0.7)
        run(&hard, 0.7)
        // 又窄又快
        #expect(hard.plume.spread < 0.7 && usual.plume == CloseScene.Plume())
        #expect(hard.thin > 0.3 && usual.thin < 0.01)
    }

    @Test func plumesFollowTheStrength() {
        let soft = CloseScene.Plume(blown: 0.1), usual = CloseScene.Plume(blown: 0.45), hard = CloseScene.Plume(blown: 1)
        #expect(soft.spread > usual.spread && usual.spread > hard.spread)
        #expect(soft.power < usual.power && usual.power < hard.power)
        #expect(soft.life > hard.life)
        #expect(hard.hardness == 1 && soft.hardness == 0)
        #expect(CloseScene.Plume(push: 0) == CloseScene.Plume())
    }

    @Test func aRingFloatsUp() {
        var scene = lit()
        #expect(scene.canRing)
        scene.ring()
        #expect(scene.takeEvents().contains(.ring))
        #expect(scene.mouth.ringCount == 1)
    }

    // MARK: - 嘴边、甩、歪

    @Test func thePhoneAtTheLipsIsADrag() {
        var scene = lit()
        scene.lips(near: true)
        #expect(run(&scene, 1).contains(.inhale))
        scene.lips(near: false)
        #expect(run(&scene, 1).contains(.exhale))
        #expect(scene.puffs == 2)
        // 忘了拿开：吸满了自己松口
        scene.lips(near: true)
        run(&scene, 8)
        #expect(scene.puffs == 3 && scene.draw < 0.1)
    }

    @Test func aShakeFlicksAshOrPlaysWithTheLid() {
        var scene = ready()
        // 甩开，再甩上
        scene.shake()
        #expect(run(&scene, 0.5) == [.lidOpen])
        #expect(scene.lid > 1.5 && scene.phase == .waiting)
        scene.shake()
        #expect(run(&scene, 0.5) == [.lidClose])
        // 甩开以后点一下就打着；着着火一甩，合上灭了
        scene.shake()
        run(&scene, 0.3)
        #expect((hold(&scene, 0.1, at: body) + run(&scene, 0.4)).contains(.ignite))
        scene.shake()
        #expect(run(&scene, 0.5).contains(.lidClose))
        #expect(scene.phase == .waiting && scene.flame < 0.01)
        var burning = lit()
        burning.shake()
        #expect(burning.takeEvents().contains(.ash))
    }

    @Test func ashFallsSoonerWhenThePhoneLeansOver() {
        var upright = lit(), leaning = lit()
        leaning.tiltTarget = 1.3
        for i in 0..<2 {
            let a = hold(&upright, 2.6) + run(&upright, 3), b = hold(&leaning, 2.6) + run(&leaning, 3)
            #expect(!a.contains(.ashFall))
            if i == 1 { #expect(leaning.ash < upright.ash || b.contains(.ashFall)) }
        }
        #expect(abs(leaning.tilt - 1.3) < 0.01)
        // 火苗朝真的上面
        #expect(leaning.frame().flame.w > upright.frame().flame.w + 1)
        // 减弱动态效果：不跟
        var calm = opened()
        calm.isCalm = true
        calm.tiltTarget = 1
        run(&calm, 1)
        #expect(calm.tilt == 0)
    }

    // MARK: - 爆珠

    /// 点烟以前就能捏，点得快、点得慢都一样；按下去以后划开了的不算。
    @Test(arguments: [0.05, 0.25, 0.8])
    func theCapsulePopsBeforeLighting(_ seconds: Double) {
        var minty = Kit()
        minty.cigarette.hasCapsule = true
        var scene = ready(minty)
        hold(&scene, seconds, at: V2(10, 700))
        #expect(scene.takeEvents() == [.capsule])
        #expect(scene.isCapsulePopped && scene.phase == .waiting && scene.lid == 0)
        run(&scene, 1.5)
        #expect(scene.frame().popped > 0.9)
        // 抽起来是薄荷色的
        #expect(lightByHand(&scene).contains(.cigLit))
        #expect(scene.isCapsulePopped)
        var swiped = ready(minty)
        swiped.touchBegan(at: V2(10, 700))
        drag(&swiped, from: V2(10, 700), to: V2(10, 600), 0.2)
        swiped.touchEnded()
        #expect(!swiped.isCapsulePopped)
    }

    /// 从屏幕底边划回桌面，系统把那一下收走：不算点了滤嘴，也不算弹灰；正吸着的照样松口。
    @Test func aCancelledTouchIsNotATap() {
        var minty = Kit()
        minty.cigarette.hasCapsule = true
        var scene = opened(minty)
        run(&scene, 0.5)
        scene.touchBegan(at: V2(10, 830))
        run(&scene, 0.1)
        scene.touchEnded(isCancelled: true)
        #expect(!scene.isCapsulePopped && scene.takeEvents().isEmpty)
        var smoking = lit()
        smoking.touchBegan(at: V2(0, 500))
        run(&smoking, 0.1)
        smoking.touchEnded(isCancelled: true)
        #expect(!run(&smoking, 0.3).contains(.ash))
        smoking.touchBegan(at: V2(0, 500))
        run(&smoking, 1.5)
        smoking.touchEnded(isCancelled: true)
        #expect(run(&smoking, 1).contains(.exhale))
    }

    @Test func theCapsulePopsOnce() {
        var minty = Kit()
        minty.cigarette.hasCapsule = true
        // 头一次用：先教捏爆珠，捏过了再教怎么点着
        var scene = ready(minty)
        #expect(scene.hint == .capsule)
        hold(&scene, 0.05, at: V2(10, 700))
        #expect(scene.takeEvents() == [.capsule])
        hold(&scene, 0.05, at: V2(10, 700))
        #expect(scene.takeEvents().isEmpty)
        run(&scene, 3)
        // 捏破了再按那儿，就是去拿打火机
        #expect(scene.lid > 1.5 && scene.hint == .strike)
        #expect(scene.isCapsulePopped && scene.mint > 0.9)
        #expect(scene.frame().tone.y > scene.frame().tone.x)
        // 没有爆珠的捏不破
        var plain = opened()
        run(&plain, 0.5)
        hold(&plain, 0.05, at: V2(10, 700))
        #expect(!plain.isCapsulePopped)
    }

    // MARK: - 窗外

    @Test func sightingsComeOnTimeAndAnswerATap() {
        var scene = lit()
        let now = scene.smokingSeconds
        scene.plan = SightingPlan(slots: [.init(sighting: .cat, start: now + 0.5, seed: 3)])
        run(&scene, 0.4)
        #expect(scene.happening == nil)
        run(&scene, 3)
        #expect(scene.happening?.kind == .cat)
        var outside = Outside(town: Town.shared)
        outside.look(scene.frame().view)
        guard let spot = outside.spot else {
            Issue.record("猫不知道在哪")
            return
        }
        scene.spot = spot
        hold(&scene, 0.05, at: V2(spot.x, spot.y))
        #expect(scene.isReacting)
        #expect(!scene.takeEvents().contains(.ash))
        run(&scene, Sighting.cat.reactionSeconds + 0.1)
        #expect(!scene.isReacting)
    }

    @Test func halfOfTheTunnelsGoDark() {
        var scene = lit(at: scenery(.train))
        scene.preview(.tunnel, at: Sighting.tunnel.duration * 0.5, seed: 3)
        run(&scene, 0.05)
        #expect(scene.blackout == 1)
        scene.lightsCanFail = false
        #expect(scene.blackout == 0)
        scene.lightsCanFail = true
        scene.preview(.tunnel, at: Sighting.tunnel.duration * 0.5, seed: 2)
        run(&scene, 0.05)
        #expect(scene.blackout == 0)
        // 坐在最前头的先看见洞口、后进洞：灯也灭得晚一点
        for (seat, isDark) in [(Seat.window, true), (Seat.back, true), (Seat.front, false)] {
            var early = lit(at: scenery(.train, seat))
            early.preview(.tunnel, at: Sighting.tunnel.duration * 0.33, seed: 3)
            run(&early, 0.05)
            #expect((early.blackout == 1) == isDark, "\(seat)")
        }
    }

    /// 换个位子坐：黑一下，从那边亮起来；手上的烟还是那根，捏破的爆珠也还是破的。
    @Test func aSeatChangeStartsFromBlack() {
        var cigarette = CigaretteShape()
        cigarette.hasCapsule = true
        let kit = Kit(cigarette: cigarette, lighter: LighterSkin.chrome.shape)
        var scene = opened(kit, at: scenery(.plane))
        run(&scene, 3)
        scene.popCapsule()
        #expect(scene.isCapsulePopped)
        scene.change(kit: kit, scenery: scenery(.plane, .front))
        #expect(scene.seat == .front && scene.light == 0 && scene.isCapsulePopped)
        run(&scene, 1.5)
        #expect(scene.light > 0.8)
        // 抽着的时候不换：等下一根
        var burning = lit(at: scenery(.plane))
        burning.change(kit: burning.kit, scenery: scenery(.plane, .below))
        #expect(burning.seat == .window)
        burning.stub()
        run(&burning, 7)
        burning.startOver()
        #expect(burning.seat == .below && burning.light == 0)
    }

    @Test func aPlaceChangeStartsFromBlack() {
        var scene = opened()
        run(&scene, 2)
        scene.change(kit: Kit(), scenery: scenery(.sea))
        #expect(scene.place == .sea && scene.light == 0)
        run(&scene, 1.5)
        #expect(scene.light > 0.8)
        // 只是多忍住了一次：画面不黑
        scene.change(kit: Kit(), scenery: scenery(.sea, resisted: 40))
        #expect(scene.windowsBefore == 40 && scene.light > 0.8)
        // 抽着的时候不换：等下一根
        var burning = lit()
        burning.change(kit: kit(.brass), scenery: scenery(.sea))
        #expect(burning.place == .rooftop && burning.kit == Kit())
    }

    @Test func thePlaneBumpsTheHand() {
        var scene = lit(at: scenery(.plane))
        var bumped = false
        for _ in 0..<50 where !bumped {
            bumped = run(&scene, 1).contains(.bump)
        }
        #expect(bumped && scene.jolt > 0)
    }

    // MARK: - 不对劲

    /// 照平常的样子抽上一会儿，等安排的那一样出来。
    private func smokeUntil(_ kind: Oddity, _ kit: Kit = Kit(), place: Backdrop = .rooftop) -> CloseScene {
        var scene = opened(kit, at: scenery(place))
        scene.oddityCue = OddityCue(kind: kind, after: 4, window: 12)
        // 一小步一小步地走：一出来就停在那儿
        func wait(_ seconds: Double) {
            for _ in 0..<Int(seconds / 0.05) where scene.oddity == nil {
                run(&scene, 0.05)
            }
        }
        wait(0.3)
        scene.act()
        wait(8.6)
        for _ in 0..<4 where scene.oddity == nil {
            wait(4.2)
            // 已经出来了就别再碰：手指一碰，自己冒上来的打火机就缩回去了
            guard scene.oddity == nil else { break }
            scene.touchBegan(at: V2(0, 500))
            wait(2)
            scene.touchEnded()
            wait(1.6)
            guard scene.oddity == nil else { break }
            hold(&scene, 0.05)
            wait(0.1)
        }
        return scene
    }

    @Test(arguments: [Oddity.hangingAsh, .returningSmoke, .restlessLighter, .otherBreath, .borrowedWindow, .phantomPuff,
                      .strangeFlame])
    func theOddityShowsUp(_ kind: Oddity) {
        var scene = smokeUntil(kind)
        #expect(scene.oddity == kind)
        switch kind {
        case .hangingAsh:
            #expect(scene.bits.contains { $0.hang > 0 })
            // 停一秒多，碎开
            run(&scene, 1.7)
            #expect(!scene.bits.contains { $0.hang > 0 })
        case .returningSmoke:
            let before = scene.mouth.puffCount
            run(&scene, 1.9)
            #expect(scene.mouth.puffCount < before)
        case .restlessLighter:
            #expect(run(&scene, 2.5).contains(.lidClose))
        case .otherBreath:
            run(&scene, 1)
            #expect(scene.mouth.puffCount > 5)
        case .borrowedWindow:
            #expect(scene.borrowed != nil)
        case .phantomPuff:
            // 烧下去一截，可是不算你吸的一口
            let before = scene.burnt, puffs = scene.puffs
            run(&scene, 1.5)
            #expect(scene.draw > 0.8 && scene.burnt > before + 0.1)
            run(&scene, 1.5)
            #expect(scene.draw < 0.1 && scene.puffs == puffs)
        case .lateFlame, .strangeFlame:
            break
        }
        #expect(isSane(scene.frame()))
    }

    @Test func theLateFlameLightsItself() {
        func struck() -> CloseScene {
            var scene = ready()
            scene.oddityCue = OddityCue(kind: .lateFlame, after: 4)
            hold(&scene, 0.1, at: body)
            run(&scene, 0.3)
            return scene
        }
        var scene = struck()
        var events = hold(&scene, 0.2, at: body)
        #expect(events.contains(.wheel) && !events.contains(.ignite))
        // 手拿开了，过一会儿它自己着
        events = run(&scene, CloseScene.lateBy - 0.1)
        #expect(!events.contains(.ignite))
        events = run(&scene, 0.3)
        #expect(events.contains(.ignite) && events.contains(.oddity))
        #expect(scene.oddity == .lateFlame)
        scene.touchBegan(at: body)
        #expect(bring(&scene, from: body).contains(.cigLit))

        // 不等它、接着又搓的：第三下照常着，不算
        var stubborn = struck()
        events = hold(&stubborn, 0.1, at: body) + run(&stubborn, 0.2) + hold(&stubborn, 0.1, at: body)
        events += run(&stubborn, 0.2)
        #expect(events.filter { $0 == .wheel }.count == 2 && !events.contains(.ignite))
        events = hold(&stubborn, 0.1, at: body) + run(&stubborn, 0.4)
        #expect(events.contains(.ignite) && stubborn.oddity == nil)
    }

    @Test func theStrangeFlameChangesColourAndBack() {
        var scene = ready()
        scene.oddityCue = OddityCue(kind: .strangeFlame, after: 4)
        let usual = Kit().flameTint.fire(.soft, time: 0)
        hold(&scene, 0.1, at: body)
        run(&scene, 0.3)
        hold(&scene, 0.1, at: body)
        run(&scene, 1.5)
        #expect(scene.oddity == .strangeFlame && scene.strange > 0.9)
        #expect(scene.frame().colors.outer.y > usual.outer.y * 2)
        run(&scene, 3)
        #expect(scene.strange == 0 && scene.flame > 0.9)
        scene.touchBegan(at: body)
        #expect(bring(&scene, from: body).contains(.cigLit))
    }

    @Test func withoutACueNothingOddHappens() {
        var scene = lit()
        for _ in 0..<3 {
            hold(&scene, 1.5)
            #expect(!run(&scene, 3).contains(.oddity))
        }
        #expect(scene.oddity == nil && scene.strange == 0 && scene.borrowed == nil)
    }

    // MARK: - 那一行字

    @Test func theHintsFollowTheHand() {
        var scene = opened()
        #expect(scene.hint == .none)
        run(&scene, 3.2)
        #expect(scene.hint == .lid)
        hold(&scene, 0.1, at: body)
        #expect(scene.hint == .none)
        run(&scene, 1.2)
        #expect(scene.hint == .strike)
        hold(&scene, 0.1, at: body)
        run(&scene, 1.4)
        #expect(scene.hint == .bring)
        // 会了就不再说，换一种点法的打火机再教一次
        scene.learned = [.flip]
        #expect(scene.hint == .none)
        var plastic = ready(kit(.plasticBlue)), match = ready(kit(.matchRed))
        plastic.learned = [.flip]
        match.learned = [.flip, .hold]
        #expect(plastic.hint == .hold && match.hint == .scrape)
        var burning = lit()
        #expect(burning.hint == .draw)
        burning.learned = [.draw]
        #expect(burning.hint == .none)
    }

    @Test(arguments: [LighterSkin.chrome, .plasticRed, .torchGunmetal, .arcBlack, .matchRed])
    func voiceOverCanDoItAll(_ skin: LighterSkin) {
        var scene = opened(kit(skin))
        run(&scene, 0.3)
        scene.act()
        let events = run(&scene, 8.6)
        #expect(events.contains(.cigLit) && events.filter { $0 == .ignite }.count == 1)
        #expect(scene.phase == .smoking && scene.puffs == 1)
        scene.act()
        #expect(run(&scene, 4).contains(.exhale))
        #expect(scene.puffs == 2)
    }

    /// 卡片出来的时候，新亮的那扇窗在它上头看得见，画面底下也没有露边。
    @Test(arguments: [0, 12, 17, 60, 143, 233, 323])
    func theFreshWindowStaysAboveTheCard(_ resisted: Int) {
        var scene = lit(at: scenery(resisted: resisted))
        scene.stub()
        run(&scene, 10)
        #expect(scene.isCardDue)
        let m = MyWindows.all[scene.freshWindow], view = scene.frame().view
        #expect(abs(m.x + view.shift.x) < 180)
        #expect(abs(m.y + view.shift.y - CloseScene.windowAt) < 12)
        #expect(m.y + (K.height - m.y - view.shift.y) / view.zoom.z < K.height + 40)
    }

    // MARK: - 举起来看

    /// 五类打火机都一样：举上来，点一下真的打着，再点一下灭，放下去就跟没拿过一样。
    @Test(arguments: [LighterSkin.chrome, .plasticBlue, .torchTitanium, .arcBlack, .matchRed])
    func theLighterCanBeHeldUp(_ skin: LighterSkin) {
        var scene = opened(kit(skin))
        run(&scene, 0.3)
        scene.raise(.init(item: .lighter, room: 420))
        run(&scene, 1)
        #expect(scene.raised.y == 1 && scene.raised.x == 0)
        #expect(scene.flame < 0.01 && scene.hint == .none)
        // 合着的时候整个露在面板上头
        let shut = skin.kind.shut, grip = scene.frame().grip, isMatch = skin.kind == .match
        let middle = isMatch ? grip.boxOrigin : K.add(grip.origin, grip.y, shut.y * CloseScene.big)
        let at = K.screen(middle), half: Double = shut.w * K.focal * at.z
        #expect(abs(at.x) < 40)
        #expect(at.y - half > 40 && at.y + half < 420)
        // 嘴上那根收下去了，不挡在它前头
        #expect(K.screen(scene.frame().hold.tip).y > 700)
        // 点一下
        scene.touchBegan(at: V2(0, 200))
        run(&scene, 0.1)
        scene.touchEnded()
        let events = run(&scene, 3)
        #expect(scene.stand?.isBurning == true)
        #expect(events.filter { $0 == .ignite }.count == 1)
        #expect(scene.flame > 0.9)
        #expect(scene.phase == .waiting && !scene.isLit && scene.puffs == 0)
        let fire = scene.frame().flameSpot
        #expect(abs(fire.x) < 80 && fire.y > 60 && fire.y < 330)
        // 举着看的火柴不会烧完
        run(&scene, 20)
        #expect(scene.flame > 0.9)
        scene.act()
        run(&scene, 1)
        #expect(scene.flame < 0.05)
        scene.raise(nil)
        run(&scene, 1)
        #expect(scene.raised == .zero && scene.lid < 0.01)
        // 歇回右下角，照常点烟
        run(&scene, 3)
        #expect(scene.lifted == 1)
        #expect(lightByHand(&scene).contains(.cigLit))
    }

    /// 举着的烟两头都看得见，最长的也是：改长短的时候才看得出来。
    @Test(arguments: [7.0, 8.3, 9.6], [440.0, 500, 550])
    func theHeldCigaretteFitsAboveThePanel(_ length: Double, _ room: Double) {
        var long = Kit()
        long.cigarette.length = length
        var scene = opened(long)
        run(&scene, 0.3)
        scene.raise(.init(item: .cigarette, room: room))
        run(&scene, 1)
        let q = scene.frame().hold
        for end in [q.tip, K.add(q.tip, q.axis, -q.left)] {
            let at = K.screen(end)
            #expect(abs(at.x) < 180)
            #expect(at.y > 36 && at.y < room - 10)
        }
    }

    @Test func fingersTurnWhatIsHeldUp() {
        var scene = opened()
        run(&scene, 0.3)
        scene.raise(.init(item: .cigarette))
        run(&scene, 1)
        #expect(scene.raised.x == 1)
        let before = scene.turn.x
        scene.touchBegan(at: V2(0, 200))
        run(&scene, 0.4)
        scene.touchMoved(to: V2(90, 210))
        run(&scene, 0.1)
        #expect(scene.turn.x > before + 0.5)
        scene.touchEnded()
        #expect(scene.stand?.isBurning == false)
        // 举着东西的时候按着不放，不算点烟、不算吸
        scene.touchBegan(at: V2(0, 200))
        run(&scene, 2)
        #expect(scene.phase == .waiting && scene.flame == 0)
        scene.touchEnded()
        scene.raise(nil)
        run(&scene, 1)
        #expect(scene.raised == .zero)
    }

    /// 看烟雾是什么颜色：举着的那根冒着细烟，烟头亮着，放下来还是没点过的。
    @Test func theHeldCigaretteSmokes() {
        var scene = opened()
        run(&scene, 0.3)
        scene.raise(.init(item: .cigarette, isBurning: true))
        run(&scene, 2.5)
        let frame = scene.frame(), tip = K.screen(frame.hold.tip)
        #expect(scene.embers > 0.9 && frame.isLit > 0.9)
        #expect(tip.y > 100 && tip.y < 330 && abs(tip.x) < 90)
        #expect(!scene.isLit && scene.burnt == 0)
        scene.raise(nil)
        run(&scene, 1.2)
        #expect(scene.embers < 0.01 && scene.frame().isLit < 0.01)
    }

    /// 举着打着的时候换成另一类：手上这个收下去，新的那个上来自己打着。
    @Test func swappingTheHeldLighterRelightsIt() {
        var scene = opened(kit(.chrome))
        run(&scene, 0.3)
        scene.raise(.init(item: .lighter, isBurning: true))
        run(&scene, 2.5)
        #expect(scene.flame > 0.9)
        scene.change(kit: kit(.brass), scenery: scenery())
        #expect(scene.flame > 0.9)
        scene.change(kit: kit(.torchGunmetal), scenery: scenery())
        #expect(scene.flame == 0)
        let events = run(&scene, 2.5)
        #expect(events.contains(.ignite) && scene.flame > 0.9)
    }
}

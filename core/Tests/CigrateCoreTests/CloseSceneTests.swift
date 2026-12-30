import Foundation
import Testing
@testable import CigrateCore

/// 「窗边」那个近景：一根烟从自己打火走到窗亮起来，还有上划、甩、歪手机、见闻、不对劲。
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
        return Kit(cigarette: cigarette, lighter: skin.shape, isMatch: skin == .match)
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

    /// 打火机从底下拿上来，站好了。
    private func ready(_ kit: Kit = Kit(), at scenery: Scenery? = nil, seed: UInt64 = 7) -> CloseScene {
        var scene = opened(kit, at: scenery, seed: seed)
        run(&scene, 3.2)
        return scene
    }

    /// 点着了、第一口也吐完了的一根（自己点着的那条路）。
    private func lit(_ kit: Kit = Kit(), at scenery: Scenery? = nil, seed: UInt64 = 7) -> CloseScene {
        var scene = opened(kit, at: scenery, seed: seed)
        run(&scene, 0.3)
        scene.act()
        run(&scene, 6.4)
        hold(&scene, 1.2)
        run(&scene, 3)
        return scene
    }

    /// 走到烟头着了的那一刻，最多 seconds 秒。
    @discardableResult
    private func runUntilLit(_ scene: inout CloseScene, _ seconds: Double = 6) -> [Event] {
        var events: [Event] = []
        for _ in 0..<Int((seconds * 60).rounded()) where !scene.isLit {
            events += run(&scene, 1.0 / 60)
        }
        return events
    }

    /// 手指按在打火机身上的地方。
    private func body(_ scene: CloseScene) -> V2 {
        scene.grip().spot(V3(0, -2.4, 0))
    }

    /// 火轮在画面上哪。
    private func wheel(_ scene: CloseScene) -> V2 {
        scene.grip().spot(Lighter.wheel)
    }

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

    /// 点一下打火机：翻开盖子，或者合上。
    @discardableResult
    private func tapLid(_ scene: inout CloseScene) -> [Event] {
        let finger = body(scene)
        hold(&scene, 0.1, at: finger)
        return run(&scene, 0.4)
    }

    /// 火轮往下搓过这么一小段，就是打一下。
    private let stroke = V2(0, 14)

    /// 在火轮上往下搓，打一下，松开。
    @discardableResult
    private func roll(_ scene: inout CloseScene) -> [Event] {
        let from = wheel(scene)
        scene.touchBegan(at: from)
        var events = drag(&scene, from: from, to: from + stroke, 0.1)
        events += run(&scene, 0.2)
        scene.touchEnded()
        return events
    }

    /// 打着火。一下不一定着，最多三下。
    @discardableResult
    private func strike(_ scene: inout CloseScene) -> [Event] {
        var events: [Event] = []
        for _ in 0..<3 where scene.flameTo == 0 {
            events += roll(&scene)
        }
        return events
    }

    /// 火着着：抓着打火机，把火拖到烟头下面，烤到着；手指不松开。
    private func bring(_ scene: inout CloseScene) -> [Event] {
        var finger = body(scene)
        scene.touchBegan(at: finger)
        var events: [Event] = []
        // 分几回拖：头几个点是拿起来，末了那一回才对得准
        for _ in 0..<3 where !scene.isLit {
            let to = finger + scene.goal() - scene.at
            events += drag(&scene, from: finger, to: to, 0.2)
            finger = to
        }
        return events + runUntilLit(&scene, 3)
    }

    /// 自己动手点着，从盖子合着的时候起；最后手指还按着。
    private func lightByHand(_ scene: inout CloseScene) -> [Event] {
        var events: [Event] = []
        if scene.lidTo == 0 {
            events += tapLid(&scene)
        }
        events += strike(&scene)
        return events + bring(&scene)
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

    /// 一打开：整根烟斜着摆在眼前，整个打火机站在它左下边，合着盖子；都在画面里，也不让底下的标签栏挡着。
    @Test func theLighterStandsByTheCigarette() {
        let scene = ready(), frame = scene.frame(), grip = frame.grip, skin = Lighter.skin
        #expect(scene.phase == .waiting && scene.lifted == 1 && frame.hasLighter)
        #expect(scene.lid == 0 && scene.flame == 0 && scene.closeness == 0)
        // 机身的四个角
        let half: Double = skin.z / 2, foot: Double = skin.y - skin.w
        for corner in [V3(-half, skin.y, 0), V3(half, skin.y, 0), V3(-half, foot, 0), V3(half, foot, 0)] {
            let at = grip.spot(corner)
            #expect(abs(at.x) < 190 && at.y > 340 && at.y < 762, "\(corner)")
        }
        // 烟的两头都看得见
        let q = frame.hold, tip = K.spot(q.tip), end = K.spot(K.add(q.tip, q.axis, -q.left))
        #expect(abs(tip.x) < 90 && tip.y > 300 && tip.y < 400)
        #expect(abs(end.x) < 180 && end.y > 520 && end.y < 700)
        // 火轮不压在烟上，按下去就是按着它
        #expect(K.away(wheel(scene), tip, end) > 40)
    }

    /// 盖子翻开也整个在画面里；拖到烟头下面的时候，最多一个角贴着边。
    @Test func theOpenLidStaysInThePicture() {
        var scene = ready()
        tapLid(&scene)
        run(&scene, 0.5)
        /// 盖子最靠左的那个角在画面上哪（x）。
        func edge() -> Double {
            let c = cos(Lighter.lid), s = sin(Lighter.lid), wide = Lighter.skin.z, top = Lighter.skin.y
            let x: Double = Lighter.skin.x + c * wide - s * top, y: Double = s * wide + c * top
            return min(scene.grip().spot(V3(x, y, -0.66)).x, scene.grip().spot(V3(x, y, 0.66)).x)
        }
        #expect(edge() > -scene.width / 2 + 8)
        strike(&scene)
        let start = body(scene), by = scene.goal() - scene.at
        scene.touchBegan(at: start)
        drag(&scene, from: start, to: start + by, 0.3)
        #expect(edge() > -scene.width / 2 - 12)
        scene.touchEnded()
    }

    @Test func theCigaretteIsLitByHand() {
        var scene = ready()
        var events = lightByHand(&scene)
        #expect(events.contains(.wheel))
        #expect(events.filter { $0 == .ignite }.count == 1)
        #expect(events.contains(.cigLit))
        #expect(events.contains(.lidOpen))
        #expect(scene.isLit && scene.phase == .smoking && scene.closeness < 0.1)
        // 手指一直按着：烟拿到跟前以前不算吸，到了接着就是头一口
        #expect(!events.contains(.inhale))
        events = run(&scene, 2.6)
        #expect(events.contains(.inhale) && scene.closeness == 1)
        scene.touchEnded()
        #expect(run(&scene, 1).contains(.exhale))
        #expect(scene.puffs == 1)
        // 打火机合上、收走了，火灭了
        #expect(events.contains(.lidClose))
        #expect(scene.flame < 0.01 && scene.lifted == 0 && scene.lid < 0.05 && !scene.frame().hasLighter)
    }

    /// 翻盖的：点一下开盖，在火轮上往下搓，着了松开手火还在；再点一下合上，就灭。
    @Test func theFlipLighterOpensStrikesAndCloses() {
        var scene = ready()
        #expect(tapLid(&scene) == [.lidOpen])
        #expect(scene.lid > 1.5 && scene.phase == .waiting)
        let events = strike(&scene)
        #expect(events.contains(.wheel) && events.contains(.ignite))
        run(&scene, 1)
        #expect(!scene.isTouched && scene.phase == .lighting && scene.flame > 0.9 && scene.catching == 0)
        #expect(tapLid(&scene).contains(.lidClose))
        run(&scene, 0.3)
        #expect(scene.phase == .waiting && scene.flame < 0.01 && !scene.isLit)
    }

    /// 打一下不一定着：没着说一声再来一下，连着两下没着，第三下一定着。
    @Test func aMissedStrikeIsTriedAgain() {
        var missed = 0
        for seed in 0..<24 {
            var scene = ready(seed: UInt64(seed))
            tapLid(&scene)
            for i in 1...3 where scene.flameTo == 0 {
                #expect(roll(&scene).contains(.wheel))
                if scene.flameTo == 0 {
                    missed += 1
                    #expect(i < 3 && scene.hint == .again && scene.phase == .waiting)
                }
            }
            #expect(scene.flameTo == 1 && scene.phase == .lighting)
        }
        #expect(missed > 0)
    }

    /// 眼看要着的时候拿开：烟头又凉下去；拖回来接着烤，照样着。
    @Test func takingTheFlameAwayCoolsTheTip() {
        var scene = ready()
        tapLid(&scene)
        strike(&scene)
        let start = body(scene), by = scene.goal() - scene.at
        scene.touchBegan(at: start)
        drag(&scene, from: start, to: start + by, 0.3)
        run(&scene, 0.4)
        #expect(scene.isToasting && scene.catching > 0.3 && !scene.isLit)
        let before = scene.catching
        drag(&scene, from: start + by, to: start + by + V2(90, 60), 0.2)
        run(&scene, 0.3)
        #expect(!scene.isToasting && scene.catching < before && !scene.isLit)
        scene.touchEnded()
        #expect(bring(&scene).contains(.cigLit))
    }

    /// 点在窗玻璃上什么都不会发生。
    @Test func aTapOnTheWindowDoesNothing() {
        var scene = ready()
        #expect(hold(&scene, 0.1, at: V2(150, 250)).isEmpty)
        #expect(run(&scene, 0.5).isEmpty)
        #expect(scene.phase == .waiting && scene.lid == 0 && scene.moved == .zero)
    }

    /// 没点着的烟，手指推得动一点；推到边上为止，火照样送得到烟头下面。
    @Test func theCigaretteCanBeNudged() {
        var scene = ready()
        let q = scene.hold(), before = K.spot(q.tip), start = K.spot(K.add(q.tip, q.axis, -4))
        scene.touchBegan(at: start)
        #expect(drag(&scene, from: start, to: start + V2(40, -30), 0.2).isEmpty)
        scene.touchEnded()
        let after = K.spot(scene.hold().tip)
        #expect(abs(after.x - before.x - 40) < 8 && abs(after.y - before.y + 30) < 8)
        let now = K.spot(K.add(scene.hold().tip, scene.hold().axis, -4))
        scene.touchBegan(at: now)
        drag(&scene, from: now, to: now + V2(900, -900), 0.2)
        scene.touchEnded()
        #expect(scene.moved.x <= 60 && scene.moved.y >= -120)
        #expect(lightByHand(&scene).contains(.cigLit))
    }

    /// 打着了放在一边，人走开了：自己合上，屏幕才能熄。
    @Test func aForgottenFlameGoesOut() {
        var scene = ready()
        tapLid(&scene)
        strike(&scene)
        #expect(scene.phase == .lighting)
        #expect(run(&scene, CloseScene.unattended + 1).contains(.lidClose))
        #expect(scene.phase == .waiting && scene.flame < 0.01)
    }


    /// 火凑上去就松了手：它自己停在那儿烤着，着了打火机自己收走，烟自己拿过来，等着人吸。
    @Test func lettingGoUnderTheTipIsFine() {
        var scene = ready()
        tapLid(&scene)
        strike(&scene)
        let start = body(scene), by = scene.goal() - scene.at
        scene.touchBegan(at: start)
        drag(&scene, from: start, to: start + by, 0.3)
        scene.touchEnded()
        #expect(!scene.isLit)
        let events = run(&scene, 4)
        #expect(events.contains(.cigLit) && events.contains(.lidClose) && !events.contains(.inhale))
        #expect(scene.phase == .smoking && scene.puffs == 0 && scene.lifted == 0 && scene.closeness == 1)
    }

    /// 点着以后，烟从眼前落下来、拿到嘴边：一路连着走，不跳。
    @Test(arguments: [0.0, 0.8])
    func theCigaretteComesDownSmoothly(_ tilt: Double) {
        var scene = ready()
        scene.tiltTarget = tilt
        scene.act()
        runUntilLit(&scene)
        #expect(scene.isLit && scene.closeness == 0)
        let from = K.spot(scene.hold().tip)
        var last = from, farthest = 0.0, was = 0.0
        for _ in 0..<130 {
            run(&scene, 1.0 / 60)
            let now = K.spot(scene.hold().tip)
            farthest = max(farthest, K.hypot(now.x - last.x, now.y - last.y))
            #expect(scene.closeness >= was)
            last = now
            was = scene.closeness
        }
        #expect(farthest < 14 && scene.closeness == 1)
        #expect(last.y > from.y + 100)
    }

    /// 烟还没拿到跟前就按下来：先记着，到了才开始吸；在那以前松手，什么都不算。
    @Test func pressingEarlyWaitsForTheCigarette() {
        var scene = ready()
        scene.act()
        runUntilLit(&scene)
        hold(&scene, 0.1)
        #expect(!run(&scene, 0.1).contains(.ash))
        scene.touchBegan(at: V2(0, 500))
        var events = run(&scene, 0.6)
        #expect(!events.contains(.inhale) && !scene.isPressed)
        events = run(&scene, 2)
        #expect(events.contains(.inhale) && scene.isPressed)
        scene.touchEnded()
        #expect(scene.puffs == 1)
    }

    /// 手机歪着，火苗朝真的上面歪过去，照样够得着烟头。
    @Test(arguments: [-0.6, 0.7])
    func aTiltedPhoneStillLights(_ tilt: Double) {
        var scene = ready()
        scene.tiltTarget = tilt
        run(&scene, 0.6)
        #expect(lightByHand(&scene).contains(.cigLit))
    }

    // MARK: - 一整根

    @Test func aWholeCigaretteEndsWithAWindow() {
        // 烧得快一点的一根：测试里不用真的走三分钟
        var scene = lit(kit(.chrome, burn: 3))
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
        // 换一根：记录里多了一次，那扇窗接着亮着；烟和打火机又摆回眼前
        scene.scenery.resisted = 13
        scene.startOver()
        #expect(scene.phase == .waiting && scene.puffs == 0 && !scene.isLit && scene.windowsBefore == 13)
        run(&scene, 3)
        #expect(scene.closeness == 0 && scene.lifted == 1 && scene.at == scene.restAt)
    }

    /// 一口接一口的、隔好久才吸一口的，一根都在三分钟上下；一口下去看得出短了一截。
    @Test(arguments: [(3.6, 0.6), (3.6, 1.5), (3.0, 5.0), (2.5, 9.0), (1.5, 20.0)])
    func aCigaretteLastsAboutThreeMinutes(_ drag: Double, _ rest: Double) {
        var scene = lit()
        let before = scene.burnt
        hold(&scene, 3)
        #expect(scene.burnt > before + 0.1)
        while scene.phase == .smoking, scene.smokingSeconds < 400 {
            run(&scene, rest)
            hold(&scene, drag)
        }
        #expect(scene.phase == .ending)
        #expect((145...205).contains(scene.smokingSeconds))
        // 不管怎么赶，都不会烧进滤嘴里
        #expect(scene.burnt < scene.kit.cigarette.length * 0.5 + 0.6)
    }

    /// 粗的抽得久一点，细的短一点，差不出半分钟多。
    @Test(arguments: CigaretteKind.allCases)
    func everyKindLastsAboutThreeMinutes(_ kind: CigaretteKind) {
        #expect((160...215).contains(kind.shape.seconds))
        var own = kind.shape
        for radius in [CigaretteShape.radii.lowerBound, 0.4, CigaretteShape.radii.upperBound] {
            own.radius = radius
            own.feelLikeItsSize()
            #expect((160...215).contains(own.seconds))
        }
    }

    /// 乱按一气：什么时候问，给显卡的数都是正经的数。
    @Test(arguments: [(Backdrop.train, Seat.window), (Backdrop.train, Seat.front), (Backdrop.train, Seat.back),
                      (Backdrop.plane, Seat.front), (Backdrop.plane, Seat.below)])
    func nothingEverBlowsUp(_ place: Backdrop, _ seat: Seat) {
        var scene = opened(kit(.moss), at: scenery(place, seat))
        var outside = Outside(town: Town.shared)
        var dice = Mulberry(9)
        var sprites = Sprites(limit: 900)
        for i in 0..<900 {
            if i % 37 == 5 { scene.touchBegan(at: V2(dice() * 390 - 195, dice() * 844)) }
            if i % 5 == 0 { scene.touchMoved(to: V2(dice() * 390 - 195, dice() * 844)) }
            if i % 53 == 50 { scene.touchEnded() }
            if i % 211 == 0 { scene.shake() }
            scene.tiltTarget = dice() * 4 - 2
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

    /// 荧光海：海水一碰就亮，一会儿就灭；碰在天上不算，别的地方没有。
    @Test func theSeaLightsUpWhereItIsTouched() {
        var scene = lit(at: scenery(.sea))
        #expect(scene.glimmers.isEmpty)
        scene.touchBegan(at: V2(-150, 720))
        #expect(scene.glimmers.count == 1)
        for i in 1...20 {
            scene.touchMoved(to: V2(-150 + Double(i) * 8, 720 - Double(i) * 4))
            run(&scene, 1.0 / 60)
        }
        scene.touchEnded()
        #expect(scene.glimmers.count > 10 && scene.frame().view.glimmers.count == scene.glimmers.count)
        run(&scene, Outside.Glimmer.life + 0.1)
        #expect(scene.glimmers.isEmpty)
        hold(&scene, 0.1, at: V2(0, 200))
        #expect(scene.glimmers.isEmpty)
        // 划个不停，也只留这么几片
        scene.touchBegan(at: V2(0, 700))
        for i in 0..<200 {
            scene.touchMoved(to: V2(i % 2 == 0 ? 40 : 0, 700))
            run(&scene, 1.0 / 60)
        }
        #expect(scene.glimmers.count <= Outside.Glimmer.limit)
        var town = lit()
        hold(&town, 0.1, at: V2(0, 700))
        #expect(town.glimmers.isEmpty)
    }

    /// 没真的在路上：一根烟就是一程，烟往下烧，那座城就近了；换一根，又从远处走起。
    @Test func oneCigaretteIsOneTrip() {
        let way = Scenery.stretch(.window)
        var scene = lit(kit(.chrome, burn: 3), at: scenery(.train))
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

    /// 吸一口，松手；swipe 是松手的时候往上使劲一划。
    private func puffOut(_ scene: inout CloseScene, swipe: Bool) {
        scene.touchBegan(at: V2(0, 700))
        run(&scene, 1.4)
        for i in 1...6 where swipe {
            scene.touchMoved(to: V2(0, 700 - Double(i) * 32))
            scene.advance(1.0 / 60)
        }
        scene.touchEnded()
    }

    /// 松手就吐，不用等什么。
    @Test func lettingGoBreathesOut() {
        var scene = lit()
        hold(&scene, 1.5)
        #expect(run(&scene, 1).contains(.exhale))
        run(&scene, 3)
        #expect(!scene.isExhaling && scene.puffs == 2 && scene.blown == 0)
        #expect(scene.mouth.puffCount > 5)
    }

    /// 往上使劲一划：攒长了的烟灰也一起吹散。平常松手的，烟灰还挂着。
    @Test func aHardPuffScattersLongAsh() {
        func longAsh() -> CloseScene {
            var scene = lit()
            for _ in 0..<3 {
                hold(&scene, 3)
                run(&scene, 3)
            }
            return scene
        }
        var hard = longAsh(), soft = longAsh()
        #expect(hard.ash > CloseScene.looseAsh)
        let before = hard.ash
        puffOut(&hard, swipe: true)
        #expect(run(&hard, 1).contains(.ashBlown))
        #expect(hard.ash < before && !hard.bits.isEmpty)
        puffOut(&soft, swipe: false)
        #expect(!run(&soft, 1).contains(.ashBlown))
    }

    @Test func aFlickUpwardsBlowsHard() {
        var usual = lit(), hard = lit()
        puffOut(&usual, swipe: false)
        puffOut(&hard, swipe: true)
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
        let usual = CloseScene.Plume(push: 0), half = CloseScene.Plume(push: 0.5), hard = CloseScene.Plume(push: 1)
        #expect(usual.spread > half.spread && half.spread > hard.spread)
        #expect(usual.power < half.power && half.power < hard.power)
        #expect(usual.life > hard.life)
        #expect(hard.hardness == 1 && usual.hardness == 0)
        #expect(usual == CloseScene.Plume())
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
        // 甩开以后搓着；着着火一甩，合上灭了
        scene.shake()
        run(&scene, 0.3)
        #expect(strike(&scene).contains(.ignite))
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
        var fell = false
        for _ in 0..<5 {
            #expect(!(hold(&upright, 2.6) + run(&upright, 3)).contains(.ashFall))
            fell = (hold(&leaning, 2.6) + run(&leaning, 3)).contains(.ashFall) || fell
        }
        #expect(fell && leaning.ash < upright.ash)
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
        hold(&scene, seconds, at: scene.capsuleAt)
        #expect(scene.takeEvents() == [.capsule])
        #expect(scene.isCapsulePopped && scene.phase == .waiting && scene.lid == 0)
        run(&scene, 1.5)
        #expect(scene.frame().popped > 0.9)
        // 抽起来是薄荷色的
        #expect(lightByHand(&scene).contains(.cigLit))
        #expect(scene.isCapsulePopped)
        // 按下去划开了：是在挪烟
        var swiped = ready(minty)
        let start = swiped.capsuleAt
        swiped.touchBegan(at: start)
        drag(&swiped, from: start, to: start - V2(0, 60), 0.2)
        swiped.touchEnded()
        #expect(!swiped.isCapsulePopped && swiped.moved.y < -40)
    }

    /// 从屏幕底边划回桌面，系统把那一下收走：不算点了滤嘴，也不算弹灰；正吸着的照样松口。
    @Test func aCancelledTouchIsNotATap() {
        var minty = Kit()
        minty.cigarette.hasCapsule = true
        var scene = ready(minty)
        scene.touchBegan(at: scene.capsuleAt)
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
        let bead = scene.capsuleAt
        hold(&scene, 0.05, at: bead)
        #expect(scene.takeEvents() == [.capsule])
        hold(&scene, 0.05, at: bead)
        #expect(scene.takeEvents().isEmpty)
        run(&scene, 3)
        #expect(scene.lid == 0 && scene.hint == .lid)
        #expect(scene.isCapsulePopped && scene.mint > 0.9)
        #expect(scene.frame().tone.y > scene.frame().tone.x)
        // 没有爆珠的捏不破
        var plain = ready()
        hold(&plain, 0.05, at: bead)
        #expect(!plain.isCapsulePopped && plain.takeEvents().isEmpty)
        // 点烟以前没捏的，抽着的时候点底下正中也捏得破
        var late = lit(minty)
        hold(&late, 0.05, at: V2(10, 800))
        #expect(late.takeEvents() == [.capsule] && late.isCapsulePopped)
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
        wait(6.4)
        for _ in 0..<4 where scene.oddity == nil {
            wait(4.2)
            // 已经出来了就别再碰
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

    @Test(arguments: [Oddity.hangingAsh, .returningSmoke, .otherBreath, .borrowedWindow, .phantomPuff, .strangeFlame])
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
        case .lateFlame, .strangeFlame, .restlessLighter:
            break
        }
        #expect(isSane(scene.frame()))
    }

    /// 早先安排过「自己动的打火机」的（0.2 (21) 以前），现在什么都不出：点着以后打火机收走了就不再上来。
    @Test func theLighterStaysAwayWhileSmoking() {
        var scene = lit()
        scene.oddityCue = OddityCue(kind: .restlessLighter, after: 4)
        for _ in 0..<3 {
            hold(&scene, 1.5)
            let events = run(&scene, 6)
            #expect(!events.contains(.oddity) && !events.contains(.lidOpen))
            #expect(scene.lifted == 0 && !scene.frame().hasLighter)
        }
        #expect(scene.oddity == nil)
    }

    @Test func theLateFlameLightsItself() {
        func struck() -> CloseScene {
            var scene = ready()
            scene.oddityCue = OddityCue(kind: .lateFlame, after: 4)
            tapLid(&scene)
            return scene
        }
        var scene = struck()
        var events = roll(&scene)
        #expect(events.contains(.wheel) && !events.contains(.ignite))
        // 手拿开了，过一会儿它自己着
        events = run(&scene, CloseScene.lateBy - 0.1)
        #expect(!events.contains(.ignite) && scene.hint == .none)
        events = run(&scene, 0.3)
        #expect(events.contains(.ignite) && events.contains(.oddity))
        #expect(scene.oddity == .lateFlame)
        #expect(bring(&scene).contains(.cigLit))

        // 不等它、接着又搓的：第三下照常着，不算
        var stubborn = struck()
        events = roll(&stubborn)
        events += run(&stubborn, 0.2)
        events += roll(&stubborn)
        events += run(&stubborn, 0.2)
        #expect(events.filter { $0 == .wheel }.count == 2 && !events.contains(.ignite))
        events = roll(&stubborn)
        #expect(events.contains(.ignite) && stubborn.oddity == nil)
    }

    @Test func theStrangeFlameChangesColourAndBack() {
        var scene = ready()
        scene.oddityCue = OddityCue(kind: .strangeFlame, after: 4)
        let usual = Kit().flameTint.fire(at: 0)
        tapLid(&scene)
        strike(&scene)
        run(&scene, 1.3)
        #expect(scene.oddity == .strangeFlame && scene.strange > 0.9)
        #expect(scene.frame().colors.outer.y > usual.outer.y * 2)
        run(&scene, 3)
        #expect(scene.strange == 0 && scene.flame > 0.9)
        #expect(bring(&scene).contains(.cigLit))

        // 变着颜色的时候点着了：打火机等它变回来再收，烟也等着
        var quick = ready()
        quick.oddityCue = OddityCue(kind: .strangeFlame, after: 4)
        quick.act()
        runUntilLit(&quick)
        #expect(quick.isLit && quick.strange > 0.9)
        run(&quick, 1)
        #expect(quick.flame > 0.9 && quick.closeness == 0)
        run(&quick, 4)
        #expect(quick.strange == 0 && quick.closeness == 1 && quick.lifted == 0)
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
        tapLid(&scene)
        #expect(scene.hint == .strike)
        strike(&scene)
        #expect(scene.hint == .bring)
        // 火凑到烟头下面了：手指还按着，也说一声再烤一会儿
        let start = body(scene), by = scene.goal() - scene.at
        scene.touchBegan(at: start)
        drag(&scene, from: start, to: start + by, 0.3)
        run(&scene, 0.2)
        #expect(scene.hint == .toast)
        // 会了就不再说
        scene.learned = [.wheel]
        #expect(scene.hint == .none)
        var burning = lit()
        #expect(burning.hint == .draw)
        burning.learned = [.draw]
        #expect(burning.hint == .none)
    }

    @Test func voiceOverCanDoItAll() {
        var scene = opened()
        run(&scene, 0.3)
        scene.act()
        let events = run(&scene, 6.4)
        #expect(events.contains(.cigLit) && events.filter { $0 == .ignite }.count == 1)
        #expect(events.contains(.lidOpen))
        #expect(scene.phase == .smoking && scene.puffs == 0 && scene.closeness == 1)
        // 再按一次是吸一口
        scene.act()
        #expect(run(&scene, 4).contains(.exhale))
        #expect(scene.puffs == 1)
    }

    /// 火已经自己打着了的，再按「点火」：替他送到烟头下面。
    @Test func voiceOverCanFinishTheJob() {
        var scene = ready()
        tapLid(&scene)
        strike(&scene)
        #expect(scene.phase == .lighting)
        scene.act()
        #expect(run(&scene, 4).contains(.cigLit))
        #expect(scene.phase == .smoking)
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

    // MARK: - 火柴

    /// 捏在手上的那根，手指捏的地方。
    private func stick(_ scene: CloseScene) -> V2 {
        scene.grip().spot(V3(0, -3, 0))
    }

    /// 点一下火柴盒。
    @discardableResult
    private func tapBox(_ scene: inout CloseScene, _ seconds: Double = 1.6) -> [Event] {
        let box = scene.matchbox().spot(V3(0, -1, 0))
        var events = hold(&scene, 0.1, at: box)
        events += run(&scene, seconds)
        return events
    }

    /// 捏着火柴，顺着盒边从上划到下，松手。
    @discardableResult
    private func scrape(_ scene: inout CloseScene) -> [Event] {
        let from = stick(scene), by = scene.strip.foot - scene.at
        scene.touchBegan(at: from)
        var events = drag(&scene, from: from, to: from + by, 0.35)
        events += run(&scene, 0.2)
        scene.touchEnded()
        return events
    }

    /// 盒子站好了、抽出来一根的。
    private func holdingAMatch(seed: UInt64 = 7) -> CloseScene {
        var scene = ready(kit(.match), seed: seed)
        tapBox(&scene)
        return scene
    }

    /// 点一下盒子，抽屉推开、抽出来一根；再点一下，放回去、合上。
    @Test func theMatchboxOpensAndCloses() {
        var scene = ready(kit(.match))
        #expect(scene.hint == .box && scene.stick.out == 0 && scene.lid == 0)
        #expect(scene.frame().matches != nil && scene.frame().matches?.stick == nil)
        #expect(tapBox(&scene) == [.boxOpen])
        #expect(scene.stick.out == 1 && scene.lid > 0.95 && scene.hint == .scrape && scene.phase == .waiting)
        #expect(scene.frame().matches?.stick != nil)
        #expect(tapBox(&scene, 1.4) == [.boxClose])
        #expect(scene.stick.out == 0 && scene.lid < 0.02 && scene.hint == .box)
        #expect(scene.frame().matches?.stick == nil)
    }

    /// 抽出来的那根头挨着盒边的上头：手指顺着往下一划就着，一趟里总会着，只着一回。
    @Test func aMatchIsStruckDownTheSide() {
        for seed in 0..<16 {
            var scene = holdingAMatch(seed: UInt64(seed))
            #expect(scene.at == scene.strip.top)
            let events = scrape(&scene)
            #expect(events.contains(.scrape) && events.filter { $0 == .matchLit }.count == 1)
            #expect(!events.contains(.ignite) && !events.contains(.wheel))
            run(&scene, 0.5)
            // 松开手，火还着着，火柴停在松手的地方
            #expect(scene.phase == .lighting && scene.flame > 0.9 && !scene.isTouched && scene.hint == .hurry)
            #expect(scene.frame().foot == 1 && scene.frame().fire > 0.5)
        }
    }

    /// 离盒边远远地划，什么都不会着；拿回来贴着盒边才行。
    @Test func aMatchNeedsTheSideOfTheBox() {
        var scene = holdingAMatch()
        let from = stick(scene)
        scene.touchBegan(at: from)
        #expect(drag(&scene, from: from, to: from + V2(110, -60), 0.3).isEmpty)
        #expect(drag(&scene, from: from + V2(110, -60), to: from + V2(110, 120), 0.3).isEmpty)
        #expect(scene.at.x > scene.strip.top.x + 60)
        scene.touchEnded()
        #expect(run(&scene, 1).isEmpty && scene.phase == .waiting && scene.stick.out == 1)
    }

    /// 着着的火柴拿到烟头下面，烤一会儿烟就着；然后自己甩灭，跟盒子一起收走，烟拿到跟前接着就是头一口。
    @Test func theCigaretteIsLitWithAMatch() {
        var scene = holdingAMatch()
        let from = stick(scene), by = scene.strip.foot - scene.at
        scene.touchBegan(at: from)
        var events = drag(&scene, from: from, to: from + by, 0.35)
        events += run(&scene, 0.6)
        #expect(events.contains(.matchLit) && scene.phase == .lighting)
        // 手指不抬，接着往上拖
        let now = from + by, up = scene.goal() - scene.at
        events += drag(&scene, from: now, to: now + up, 0.4)
        events += runUntilLit(&scene, 3)
        #expect(events.contains(.cigLit) && !events.contains(.matchOut))
        events = run(&scene, 2.6)
        #expect(events.contains(.matchOut) && events.contains(.inhale) && !events.contains(.boxClose))
        #expect(scene.lifted == 0 && scene.flame < 0.01 && !scene.frame().hasLighter)
        scene.touchEnded()
        #expect(run(&scene, 1).contains(.exhale))
    }

    /// 着了没拿去点：十五秒烧完，掉下去，自己再抽一根，照样划得着。
    @Test func aMatchBurnsOutAndTheNextOneComes() {
        var scene = holdingAMatch()
        scrape(&scene)
        #expect(run(&scene, 10).isEmpty && scene.flame > 0.9 && scene.charred > 1)
        #expect(run(&scene, Matchbox.lasts - 9.7) == [.matchOut])
        #expect(scene.phase == .waiting && scene.stick.isUsedUp && scene.hint == .none)
        run(&scene, 2)
        #expect(!scene.stick.isUsedUp && scene.stick.used == 1 && scene.stick.out == 1 && scene.charred == 0)
        #expect(scene.flame < 0.01 && scene.hint == .scrape)
        #expect(scrape(&scene).contains(.matchLit))
    }

    /// 换一根、放回去、合上，抽屉都是一点一点地走，不会忽然跳一截；合严了再推开，又是满满一盒。
    @Test func theDrawerNeverJumps() {
        var scene = holdingAMatch()
        func watch(_ seconds: Double) {
            for _ in 0..<Int(seconds * 60) {
                let was = scene.slid, had = scene.stick.used
                run(&scene, 1.0 / 60)
                #expect(abs(scene.slid - was) < 0.25)
                #expect(had == 0 || scene.stick.used > 0 || scene.slid < 0.05)
            }
        }
        scrape(&scene)
        run(&scene, 0.5)
        scene.shake()
        watch(2.5)
        #expect(scene.stick.used == 1 && scene.stick.out == 1 && scene.lid > 0.95)
        scene.shake()
        watch(1.5)
        #expect(scene.lid < 0.02 && scene.stick.out == 0 && scene.stick.used == 0)
        scene.shake()
        watch(1.5)
        #expect(scene.stick.used == 0 && scene.stick.out == 1 && scene.lid > 0.95)
    }

    /// 甩一下（点一下）着着的火柴是甩灭，盒子还开着，接着又抽出来一根；手上那根没着的时候甩，是放回去、合上。
    @Test func aBurningMatchIsShakenOut() {
        var scene = holdingAMatch()
        scrape(&scene)
        run(&scene, 0.5)
        scene.shake()
        #expect(run(&scene, 0.3) == [.matchOut])
        #expect(scene.phase == .waiting && scene.flame < 0.05 && scene.mouth.puffCount > 0)
        // 正往下掉的时候再甩，不理
        scene.shake()
        #expect(run(&scene, 2.2).isEmpty)
        #expect(scene.stick.out == 1 && scene.lid > 0.95)
        scrape(&scene)
        run(&scene, 0.5)
        let finger = stick(scene)
        #expect(hold(&scene, 0.1, at: finger).isEmpty)
        #expect(run(&scene, 2.4) == [.matchOut])
        scene.shake()
        #expect(run(&scene, 1.4) == [.boxClose])
    }

    /// 没拖、只点了一下手上那根：自己划一趟，擦两下。
    @Test func aTapOnTheMatchStrikesIt() {
        var scene = holdingAMatch(), events: [Event] = []
        for _ in 0..<3 where scene.flameTo == 0 {
            let finger = stick(scene)
            events += hold(&scene, 0.1, at: finger)
            events += run(&scene, 0.8)
        }
        #expect(events.contains(.scrape) && events.contains(.matchLit) && scene.phase == .lighting)
    }

    /// 旁白的「点火」：抽一根、划着、送到烟头下面，一路自己来。
    @Test func voiceOverCanUseAMatchToo() {
        var scene = opened(kit(.match))
        run(&scene, 0.3)
        scene.act()
        let events = run(&scene, 8)
        #expect(events.contains(.boxOpen) && events.contains(.cigLit))
        #expect(events.filter { $0 == .matchLit }.count == 1 && events.filter { $0 == .matchOut }.count == 1)
        #expect(scene.phase == .smoking && scene.puffs == 0 && scene.closeness == 1)
    }

    /// 「迟到的火」：划了一趟只蹦火星，手拿开以后它自己着。不等它、接着又划的，照常着，不算。
    @Test func theLateFlameComesToAMatchToo() {
        var scene = holdingAMatch()
        scene.oddityCue = OddityCue(kind: .lateFlame, after: 4)
        var events = scrape(&scene)
        #expect(events.contains(.scrape) && !events.contains(.matchLit))
        events = run(&scene, CloseScene.lateBy + 0.2)
        #expect(events.contains(.matchLit) && events.contains(.oddity) && scene.oddity == .lateFlame)

        var stubborn = holdingAMatch()
        stubborn.oddityCue = OddityCue(kind: .lateFlame, after: 4)
        scrape(&stubborn)
        for _ in 0..<3 where stubborn.flameTo == 0 {
            // 划到底下的，先拿回上头
            let finger = stick(stubborn), back = stubborn.strip.top - stubborn.at
            stubborn.touchBegan(at: finger)
            drag(&stubborn, from: finger, to: finger + back, 0.2)
            stubborn.touchEnded()
            if stubborn.flameTo == 0 {
                scrape(&stubborn)
            }
        }
        #expect(stubborn.flameTo == 1 && stubborn.oddity == nil)
    }

    // MARK: - 举起来看

    /// 举着火柴看：抽屉推开着，自己划着一根，一直着着，不会烧完；点一下甩灭，再点一下又划着一根。
    @Test func matchesCanBeHeldUp() {
        var scene = opened(kit(.match))
        run(&scene, 0.3)
        scene.raise(.init(item: .lighter, isBurning: true, room: 350))
        var events = run(&scene, 3)
        #expect(events.filter { $0 == .matchLit }.count == 1 && !events.contains(.boxOpen))
        #expect(scene.flame > 0.9 && scene.phase == .waiting && scene.hint == .none)
        /// 盒子和推开的抽屉最高到哪、最低到哪。
        func ends() -> (top: Double, foot: Double) {
            let box = scene.matchbox(), half = Matchbox.half
            var top = 844.0, foot = 0.0
            for side in [-half.x, half.x] {
                for back in [-half.z, half.z] {
                    top = min(top, box.spot(V3(side, half.y + scene.slid, back)).y)
                    foot = max(foot, box.spot(V3(side, -half.y, back)).y)
                }
            }
            return (top, foot)
        }
        // 自己慢慢地转着，转到哪一面都不钻到手机的小岛后头去，底下也不压着名字
        for _ in 0..<30 {
            run(&scene, 1)
            #expect(ends().top > 49 && ends().foot < 320)
        }
        #expect(scene.flame > 0.9 && scene.charred <= 0.5)
        let frame = scene.frame(), fire = frame.flameSpot, box = K.spot(scene.matchbox().origin)
        #expect(fire.x > box.x + 80 && fire.x < 180 && fire.y > 60 && fire.y < 250)
        #expect(frame.matches?.stick != nil && frame.studio == 1)
        func tap() -> [Event] {
            scene.touchBegan(at: V2(0, 200))
            var events = run(&scene, 0.1)
            scene.touchEnded()
            events += run(&scene, 3)
            return events
        }
        #expect(tap() == [.matchOut])
        #expect(scene.flame < 0.01 && scene.lid > 0.95 && scene.frame().matches?.stick == nil)
        #expect(ends().top > 49 && ends().foot < 335)
        events = tap()
        #expect(events.contains(.matchLit) && scene.flame > 0.9)
        // 放下去：跟没拿过一样
        scene.raise(nil)
        run(&scene, 2.4)
        #expect(scene.raised == .zero && scene.lifted == 1 && scene.flame < 0.01 && scene.lid == 0)
        #expect(scene.stick.out == 0 && scene.phase == .waiting)
    }

    /// 举着的时候在打火机和火柴之间换：新的那一样从头点一遍。
    @Test func swappingBetweenALighterAndMatches() {
        var scene = opened(kit(.chrome))
        run(&scene, 0.3)
        scene.raise(.init(item: .lighter, isBurning: true))
        run(&scene, 2.5)
        scene.change(kit: kit(.match), scenery: scenery())
        #expect(scene.flame == 0 && scene.frame().matches != nil)
        #expect(run(&scene, 2.5).contains(.matchLit) && scene.flame > 0.9)
        scene.change(kit: kit(.dragon), scenery: scenery())
        #expect(scene.flame == 0 && scene.frame().matches == nil)
        #expect(run(&scene, 2.5).contains(.ignite) && scene.flame > 0.9 && scene.lid > 1.5)
    }

    /// 举上来，点一下真的打着，再点一下灭，放下去就跟没拿过一样。
    @Test func theLighterCanBeHeldUp() {
        var scene = opened(kit(.dragon))
        run(&scene, 0.3)
        scene.raise(.init(item: .lighter, room: 420))
        run(&scene, 1)
        #expect(scene.raised.y == 1 && scene.raised.x == 0)
        #expect(scene.flame < 0.01 && scene.hint == .none)
        // 合着的时候整个露在面板上头
        let shut = Lighter.shutBox, grip = scene.frame().grip
        let at = K.screen(K.add(grip.origin, grip.y, shut.y * CloseScene.big)), half: Double = shut.w * K.focal * at.z
        #expect(abs(at.x) < 40)
        #expect(at.y - half > 40 && at.y + half < 420)
        // 摆着的那根烟收下去了，不挡在它前头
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
        // 一直举着看，不会自己灭
        run(&scene, 20)
        #expect(scene.flame > 0.9)
        scene.act()
        run(&scene, 1)
        #expect(scene.flame < 0.05)
        scene.raise(nil)
        run(&scene, 1)
        #expect(scene.raised == .zero && scene.lid < 0.01)
        // 站回原来的地方，照常点烟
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

    /// 挑「在哪抽」：手里的都放下去，窗外看得清清楚楚；按着、甩一下都不点烟，也不会点着什么。收了又都回来。
    @Test func bothHandsGoDownToLookOutside() {
        var scene = opened(kit(.dragon))
        run(&scene, 3)
        #expect(scene.lifted == 1)
        scene.raise(.init(item: .nothing, room: 350))
        run(&scene, 1.5)
        let frame = scene.frame()
        #expect(scene.stowed == 1 && scene.raised == .zero && scene.lifted == 0)
        #expect(!frame.hasLighter && frame.view.focus < 0.05)
        // 整根烟都收到屏幕底下去了，只剩窗外
        #expect(K.screen(frame.hold.tip).y > K.height + 30)
        // 往下看了一点点，城多露出来一截；雨夜照效果图，一点不动
        #expect(abs(frame.view.shift.y + 50) < 8 && Outside.glance(.rain, .window) == 0)
        scene.touchBegan(at: V2(0, 200))
        run(&scene, 0.1)
        scene.touchEnded()
        scene.act()
        scene.shake()
        let touched: [Event] = [.lidOpen, .wheel, .ignite, .cigLit, .inhale]
        #expect(!run(&scene, 3).contains { touched.contains($0) })
        #expect(scene.stand?.isBurning == false && scene.flame == 0 && scene.lid < 0.01 && !scene.isLit)
        // 换到挑烟的那一页：烟从底下举上来
        scene.raise(.init(item: .cigarette, room: 350))
        run(&scene, 1)
        #expect(scene.stowed == 0 && scene.raised.x == 1)
        scene.raise(.init(item: .nothing, room: 350))
        run(&scene, 1)
        scene.raise(nil)
        run(&scene, 3)
        #expect(scene.stowed == 0 && scene.lifted == 1)
        #expect(lightByHand(&scene).contains(.cigLit))
    }

    /// 挑「在哪抽」的时候底下半截是面板：往下看一点，海平线、远处的灯露在名字上头，窗框跟着走。收了又回原样。
    @Test(arguments: [(Backdrop.sea, Seat.window, 430.0), (Backdrop.train, Seat.window, 446.0),
                      (Backdrop.train, Seat.front, 436.0), (Backdrop.train, Seat.back, 436.0),
                      (Backdrop.plane, Seat.window, 452.0), (Backdrop.plane, Seat.front, 452.0)])
    func theHorizonShowsAboveThePanel(_ place: Backdrop, _ seat: Seat, _ horizon: Double) {
        var scene = opened(at: scenery(place, seat))
        run(&scene, 1)
        scene.raise(.init(item: .nothing, room: 350))
        run(&scene, 1.5)
        let view = scene.frame().view, line: Double = horizon + view.shift.y
        #expect(line > 270 && line < 330)
        #expect(abs(view.lean.y - view.shift.y) < 8)
        scene.raise(nil)
        run(&scene, 1)
        #expect(scene.frame().view.lean == .zero)
    }

    /// 选款面板上摆的样子（照效果图）：打着火的时候翻开的盖子、火苗、机身都露在名字上头，合上、打着都不出画面。
    @Test(arguments: Loadout.flameSteps)
    func theLitLighterFitsAboveThePanel(_ size: Double) {
        var kit = kit(.dragon)
        kit.flameSize = size
        var scene = opened(kit)
        run(&scene, 0.3)
        scene.raise(.init(item: .lighter, isBurning: true, room: 350))
        run(&scene, 3)
        let frame = scene.frame(), grip = frame.grip
        #expect(scene.flame > 0.9 && scene.lid > 1.8)
        #expect(frame.flame.y - frame.flame.z > 24 && frame.flame.y < 230)
        // 机身的下沿；翻开的盖子最左边
        let foot = grip.spot(V3(0, Lighter.skin.y - Lighter.skin.w, 0))
        #expect(foot.y > 330 && foot.y < 385)
        let lid = grip.spot(V3(-5, 1, 0))
        #expect(lid.x > -195 && lid.x < -100)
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

    /// 举着打着的时候换一个料子：手上的火不灭，盖子也不合。
    @Test func swappingTheHeldLighterKeepsItLit() {
        var scene = opened(kit(.chrome))
        run(&scene, 0.3)
        scene.raise(.init(item: .lighter, isBurning: true))
        run(&scene, 2.5)
        #expect(scene.flame > 0.9)
        for skin in LighterSkin.allCases where skin != .match {
            scene.change(kit: kit(skin), scenery: scenery())
            #expect(run(&scene, 0.2).isEmpty && scene.flame > 0.9 && scene.lid > 1.5)
        }
    }
}

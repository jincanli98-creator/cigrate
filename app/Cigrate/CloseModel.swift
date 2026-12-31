import Observation
import QuartzCore
import SwiftUI
import UIKit

/// 「窗边」这一页的脑子：手里拿着 core 的 CloseScene（一根烟从打火到城里亮起一扇窗的整套状态），一帧一帧往前走，
/// 把声音、震动、闪光灯、手机的动静接上，再叫 CloseRenderer 画出来。
/// 界面上要跟着变的（哪一行字、「掐灭」露不露）只在变了的时候才改，SwiftUI 不用跟着一帧一帧重画。
@MainActor
@Observable
final class CloseModel {
    /// 画面上那一行字，这会儿说的是什么。
    enum Line: Hashable {
        case none
        /// 刚换了个位子坐：说一声现在在哪。
        case view(Backdrop, Seat)
        case hint(CloseScene.Hint)
        /// 头一回碰上的见闻，先说一声「新的见闻」。
        case new(Sighting)
        case sighting(Sighting)
        /// 点中了它以后。
        case reaction(Sighting)
        /// 隧道里车厢的灯灭了。
        case dark
        /// 还能怎么玩。
        case tip(Tip)
        /// 一阵烟瘾通常几分钟就过去；isPast 是已经熬过三分钟了。
        case craving(isPast: Bool)
        /// 这一阵，过去了。
        case over
    }

    /// 抽完的这一根留下了什么。
    struct Ending: Equatable {
        /// 记录里的哪一条：抽完就记上了，回答了再补进去。
        var id: UUID
        /// 抽完的那一刻。
        var date: Date
        /// 在哪抽的、坐在哪个位子。
        var place: Backdrop
        var seat: Seat
        var note: SmokeNote
        var oddity: Oddity?
        /// 点亮的是第几扇你的窗。
        var window: Int
    }

    // MARK: - 界面看的

    private(set) var phase = CloseScene.Phase.closed
    private(set) var line = Line.none
    private(set) var isTouched = false
    private(set) var canStub = false
    private(set) var canRing = false
    private(set) var isCardDue = false
    /// 隧道里车厢的灯这会儿灭着：画面上只剩烟头那点光，字也暗下去。
    private(set) var isDark = false
    /// 这台手机画不出这个画面（碰不上，留一条退路）。
    private(set) var isBroken = false
    private(set) var ending: Ending?
    /// 现在几点：在路上的时候一秒换一次。「离到站」拿它去减。
    private(set) var now = Date.now
    /// 举着的东西点着没有（选款的面板开着的时候）。
    private(set) var isShownBurning = false

    /// 选款的面板开着。
    var isPicking = false
    /// 出发、在路上的那个面板开着。
    var showsTrip = false
    /// 这一程到站了的卡片开着。
    var showsArrival = false

    // MARK: - 自己用的

    @ObservationIgnored private(set) var scene = CloseScene()
    @ObservationIgnored private(set) var renderer: CloseRenderer?
    /// 选款面板上的小样，画过的留着。
    @ObservationIgnored let thumbs = Thumbs()
    @ObservationIgnored weak var canvas: CloseCanvas?
    @ObservationIgnored var voiceOver = false
    @ObservationIgnored private var store: Store?
    @ObservationIgnored private var starting: Task<Void, Never>?
    @ObservationIgnored private var beating: Task<Void, Never>?
    /// 这一页露在外面；App 在前台。
    @ObservationIgnored private var isShowing = false
    @ObservationIgnored private var isActive = true
    /// 画面备好了没有；开头那一页是不是还盖在上面。
    @ObservationIgnored private var isReady = false
    @ObservationIgnored private var isCovered = false
    /// 上一帧、上一拍是什么时候。
    @ObservationIgnored private var last = 0.0
    @ObservationIgnored private var lastBeat = 0.0
    /// 要换上的那一套、身上这一套。
    @ObservationIgnored private var wanted: Kit?
    @ObservationIgnored private var worn: Kit?
    /// 画好了、正穿在身上的是哪个打火机（手上换成火柴了也还留着，换回来不用重画）；火柴盒的纸画过没有。
    @ObservationIgnored private var shell: LighterShape?
    @ObservationIgnored private var hasBox = false
    @ObservationIgnored private var dressing: Task<Void, Never>?
    /// 窗外正碰上的那一件；它到跟前了没有（坐在最前头的，先远远看见）；这一根里碰上过的几件。
    @ObservationIgnored private var current: Sighting?
    @ObservationIgnored private var hasArrived = false
    @ObservationIgnored private var seen: [Sighting] = []
    /// 那一行字说到什么时候（CloseScene.time）。
    @ObservationIgnored private var viewUntil = 0.0
    @ObservationIgnored private var newUntil = 0.0
    @ObservationIgnored private var sightingUntil = 0.0
    @ObservationIgnored private var reactionUntil = 0.0
    @ObservationIgnored private var wasReacting = false
    /// 「一阵烟瘾……」说过几句了，正说着的那一句说到什么时候。
    @ObservationIgnored private var cravingLines = 0
    @ObservationIgnored private var cravingUntil = 0.0
    /// 这一根里说的那一样玩法，说到什么时候。
    @ObservationIgnored private var tip: Tip?
    @ObservationIgnored private var tipUntil = 0.0
    /// 什么时候起可以再看距离传感器：手指在屏幕顶上划过会挡住它，屏幕会突然暗掉。
    @ObservationIgnored private var lipsResumeAt = Date.distantPast
    @ObservationIgnored private var refreshedAt = Date.distantPast
    /// 画得太慢已经多久了；这一趟抽着的时候，最重的那会儿一帧几秒。
    @ObservationIgnored private var slowFor = 0.0
    @ObservationIgnored private var heaviest = 0.0
    /// 云端截图：画面停住不动；自己演示到第几步。
    @ObservationIgnored private var isFrozen = false
    @ObservationIgnored private var demo: [(at: Double, act: Act)] = []
    @ObservationIgnored private var demoClock = 0.0

    /// 甩多猛（重力的几倍）算甩。估的：设置最底下「测试版」里有读数，照着调。
    static let flickForce = 1.8

    /// 上一回在「窗边」的时候，显卡画一帧用了几秒、最慢的一帧几秒、一秒画出来几张；画了几成清楚（手机吃不消就少画几个点）。
    /// 设置里「读数」那一页看。
    private(set) static var lastCost = 0.0
    private(set) static var lastSlowest = 0.0
    private(set) static var lastRate = 0.0
    private(set) static var lastClarity = 1.0
    /// 数一秒里画了几张：从什么时候数起、数到几了。
    @ObservationIgnored private var counted = (since: 0.0, frames: 0)

    /// 一阵烟瘾按多久算（秒）；点着以后多久先说一句。
    private static let craving = 180.0
    private static let cravingFirst = 45.0
    /// 点着以后多久，说一样还能怎么玩。
    private static let tipAt = 16.0
}

// MARK: - 露出来、收起来

extension CloseModel {
    /// 这一页露出来了。头一回：备声音、准备画面，好了从黑里亮起来。
    func appear(_ store: Store) {
        self.store = store
        isShowing = true
        scene.learned = Guide.learned()
        scene.softens = UserDefaults.standard.bool(forKey: AppSettings.soften)
        hushForTravel()
        if starting == nil {
            if PreviewScreen.requested == nil {
                // 声音先备好，免得第一声响的时候卡一下
                Sounds.warmUp()
            }
            starting = Task { await start() }
            startBeating()
        }
        refresh()
        wake()
        canvas?.isPaused = false
    }

    func disappear() {
        isShowing = false
        rest()
        pause()
    }

    /// 退到后台、锁屏：传感器停；回来了再开。
    func turn(active: Bool) {
        isActive = active
        guard isShowing else { return }
        if active {
            last = 0
            refresh()
            wake()
            canvas?.isPaused = false
        } else {
            rest()
            pause()
        }
    }

    /// 出发了、到站了：窗外换了，手机的喇叭跟着关上、打开。
    func moved() {
        guard let store else { return }
        rest()
        hushForTravel()
        refresh()
        if isShowing, isActive {
            wake()
        }
    }

    /// 换了个位子坐：窗外换过去，说一声现在坐在哪。挑着款式的时候不说，面板上写着呢。
    func sat() {
        refresh()
        viewUntil = isPicking ? 0 : scene.time + 2.6
        show()
    }

    private func start() async {
        guard let made = await CloseRenderer.shared() else {
            isBroken = true
            return
        }
        renderer = made
        guard let store else { return }
        await dress(store.kit)
        // 准备的这一会儿里又换过款式的，接着换
        wear(store.kit)
        isReady = true
        openUp()
        arrange()
        show()
    }

    /// 画面备好了，也没有别的盖着（第一次打开有开头那一页）：从黑里亮起来。
    private func openUp() {
        guard isReady, !isCovered, scene.phase == .closed else { return }
        scene.open()
        show()
    }

    /// 开头那一页盖在上面、又收起来了。盖着的时候不开场、不出声，不然亮起来的那一下没人看见。
    func cover(_ isCovered: Bool) {
        self.isCovered = isCovered
        openUp()
    }

    /// 开始留意手机有没有被甩、歪了多少、有没有贴到嘴边。
    private func wake() {
        guard PreviewScreen.requested == nil else { return }
        Motion.start()
    }

    /// 这一页看不见了：传感器停下，一直响着的声音也停。
    private func rest() {
        scene.lips(near: false)
        scene.touchEnded(isCancelled: true)
        Motion.stop()
        hush()
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func hush() {
        Sounds.silence()
        Flashlight.off()
        Haptics.breathe(false, level: 0)
    }

    /// 画布停下的时候，看看这台手机还能不能多画几个点。
    private func pause() {
        canvas?.isPaused = true
        canvas?.settle(heaviest: heaviest)
        heaviest = 0
    }

    /// 真的在路上（走着一程）旁边坐着人：手机的喇叭不出声，戴着耳机才有声音。别的都照常
    /// （早先闪光灯、甩一下、贴到嘴边在路上也关着：2026-12-30 用户在飞机上那一程里点火，发现闪光灯不闪，以为坏了）。
    private func hushForTravel() {
        Sounds.isQuiet = store?.isOnTrip ?? false
    }

    /// 屏幕的长宽变了（大小不一样的手机）：画面一律高 844，宽跟着比例走。
    func shape(wide: Double, tall: Double) {
        let width: Double = K.height * wide / tall
        if abs(scene.width - width) > 0.5 {
            scene.width = width
        }
    }

    /// 开着「减弱动态效果」：不晃、不推镜头，也不跟着手机歪。
    func setCalm(_ calm: Bool) {
        scene.isCalm = calm
    }
}

// MARK: - 换款式

extension CloseModel {
    /// 换上这一套。外皮在后台画，画着的时候又改了的，画完手上这份接着画最新的，中间的跳过。
    func wear(_ kit: Kit) {
        wanted = kit
        guard dressing == nil, renderer != nil else { return }
        dressing = Task {
            while let next = wanted, next != worn {
                guard await dress(next) else { break }
            }
            dressing = nil
        }
    }

    /// 画好外皮，跟尺寸、颜色一起换上。已经点着了的不换，等下一根。
    @discardableResult
    private func dress(_ kit: Kit) async -> Bool {
        guard let renderer else { return false }
        let newCigarette = worn?.cigarette != kit.cigarette
        let newLighter = !kit.isMatch && shell != kit.lighter, newBox = kit.isMatch && !hasBox
        if newCigarette || newLighter || newBox {
            typealias Pairs = (paper: CloseArt.Pair?, metal: CloseArt.Pair?, box: CloseArt.Pair?)
            let made = await Task.detached(priority: .userInitiated) { () -> Pairs in
                (newCigarette ? CloseArt.cigarette(kit.cigarette, photo: Photos.load(kit.cigarette.print.photo)) : nil,
                 newLighter ? CloseArt.lighter(kit.lighter, photo: Photos.load(kit.lighter.print.photo)) : nil,
                 newBox ? CloseArt.box() : nil)
            }.value
            guard scene.phase == .waiting || scene.phase == .closed else { return false }
            renderer.wear(cigarette: made.paper.map { renderer.skins($0) },
                          lighter: made.metal.map { renderer.shell(kit.lighter, $0) },
                          box: made.box.map { renderer.skins($0) })
            if newLighter {
                shell = kit.lighter
            }
            hasBox = hasBox || newBox
        }
        worn = kit
        scene.change(kit: kit, scenery: store?.scenery() ?? scene.scenery)
        return true
    }

    /// 窗外照现在的记录、钟点换一遍：亮着几扇窗、这一程走到哪了、是不是圣诞那几天。
    func refresh() {
        guard let store else { return }
        refreshedAt = .now
        now = .now
        scene.change(kit: scene.kit, scenery: store.scenery())
    }

    /// 把烟或者打火机举到眼前（选款、自己做的时候）；nil 是放下。
    func raise(_ stand: CloseScene.Stand?) {
        scene.raise(stand)
        show()
    }
}

// MARK: - 手上的动作

extension CloseModel {
    func touchBegan(at p: V2) {
        // 选款的面板刚打开、还没举起来的那一下：别把烟点了（挑「在哪抽」的那一页也只给看，CloseScene 自己不理）
        guard !isPicking || scene.stand != nil else { return }
        Motion.watchLips(false)
        prepareToLight()
        scene.touchBegan(at: p)
        show()
    }

    func touchMoved(to p: V2) {
        scene.touchMoved(to: p)
    }

    /// isCancelled 是系统把这一下收走了（从底边划回桌面）：松手，不算点了一下。
    func touchEnded(isCancelled: Bool = false) {
        scene.touchEnded(isCancelled: isCancelled)
        lipsResumeAt = .now + 0.7
        show()
    }

    /// 不用按着屏幕也能抽（旁白的按钮）：没点着就点火，点着了就吸一口。
    func act() {
        prepareToLight()
        scene.act()
    }

    func ring() {
        scene.ring()
    }

    func stub() {
        scene.stub()
        show()
    }

    /// 手机贴到嘴边了，或者拿开了（距离传感器变了）。
    func lipsChanged() {
        // 先把到这一刻为止的补上（屏幕暗着的时候画面不一定在刷新），再告诉它是贴上了还是拿开了
        catchUp()
        scene.lips(near: Motion.isAtLips)
    }

    /// 回答了（或者跳过）「现在还想抽吗」：补到刚抽完的那一条上，换一根新的。
    func record(_ craving: Craving?) {
        guard let store, let ending else { return }
        if let craving {
            store.answer(craving, for: ending.id)
        }
        self.ending = nil
        renew()
    }

    /// 换新的一根，回到窗边（在路上的，回到车窗、舷窗）。
    private func renew() {
        guard let store else { return }
        seen = []
        cravingLines = 0
        cravingUntil = 0
        tip = nil
        refresh()
        scene.startOver()
        renderer?.air()
        wear(store.kit)
        show()
    }

    /// 手指按下去、还没点着：这一根有没有出在打火机上的「不对劲」，这会儿排好（点着了再看一次别的）。
    /// 点火要按好几下，每一下都排一遍也没关系：算出来是一样的。
    private func prepareToLight() {
        guard scene.phase == .waiting, scene.stand == nil else { return }
        scene.lightsCanFail = odditiesAreOn || OddityPick.current == .darkTunnel
        scene.oddityCue = plannedOddity().flatMap { $0.kind.comesBeforeLighting ? $0 : nil }
    }
}

// MARK: - 一帧

extension CloseModel {
    /// 画布每一帧来叫一次：往前走一步，再画出来。
    func frame(on canvas: CloseCanvas) {
        let now = CACurrentMediaTime(), elapsed: Double = last > 0 ? now - last : 0
        if Motion.isAtLips {
            catchUp()
        } else {
            last = now
            step(elapsed)
        }
        guard !isCovered, let renderer, renderer.isDressed else { return }
        if canvas.look(at: scene.scenery.place, from: scene.scenery.seat) {
            forgetPace()
        }
        guard let drawable = canvas.currentDrawable else { return }
        renderer.gpu.begin()
        renderer.draw(scene, seconds: isFrozen ? 0 : scene.frameSeconds, to: drawable.texture)
        renderer.gpu.end(presenting: drawable)
        scene.spot = renderer.outside.spot
        keepCount(now, cost: renderer.gpu.cost)
        // 手机吃不消了：少画几个点
        Self.lastClarity = canvas.clarity
        slowFor = renderer.gpu.cost > 0.014 ? slowFor + min(elapsed, 0.1) : 0
        if scene.phase == .smoking {
            heaviest = max(heaviest, renderer.gpu.cost)
        }
        if slowFor > 1.2 {
            canvas.thin()
            forgetPace()
        }
    }

    /// 画多少个点变了：一帧几秒从头量。
    private func forgetPace() {
        slowFor = 0
        heaviest = 0
        renderer?.gpu.forgetCost()
    }

    /// 记几个数给「读数」那一页看：画一帧多久、最慢的一帧、一秒几张。停过一回（切走、锁屏）的重新数。
    private func keepCount(_ now: Double, cost: Double) {
        Self.lastCost = cost
        if counted.since == 0 || now - counted.since > 3 {
            counted = (now, 0)
            Self.lastSlowest = 0
            return
        }
        Self.lastSlowest = max(Self.lastSlowest, cost)
        counted.frames += 1
        if now - counted.since >= 1 {
            Self.lastRate = Double(counted.frames) / (now - counted.since)
            counted = (now, 0)
        }
    }

    /// 贴在嘴边吸的时候屏幕是暗的，画面不一定还在刷新：欠下的时间一段一段补上（最多补 4 秒），不然这一口就白吸了。
    private func catchUp() {
        let now = CACurrentMediaTime()
        var owed: Double = last > 0 ? min(now - last, 4) : 0
        last = now
        while owed > 0.0001 {
            let one = min(owed, 0.1)
            step(one)
            owed -= one
        }
    }

    private func step(_ elapsed: Double) {
        guard elapsed > 0, !isFrozen, scene.phase != .closed else { return }
        let seconds = min(elapsed, 0.1)
        feel()
        play(seconds)
        scene.advance(seconds)
        react(seconds)
        show()
    }

    /// 身体的动作：手机是不是被甩了一下、手机拿歪了多少。
    private func feel() {
        if Motion.takeFlick(force: Self.flickForce) {
            scene.shake()
        }
        // 手上一直有一点点抖：变了半度多才算数
        let tilt = tiltNow
        if abs(tilt - scene.tiltTarget) > 0.012 {
            scene.tiltTarget = tilt
        }
    }

    /// 手机现在歪了多少（弧度，见 Motion.tilt）。云端截图可以当启动参数给一个假的。
    private var tiltNow: Double {
        if PreviewScreen.requested != nil {
            // 启动参数里给的是度数；写不了负号，过了 180 算往左（325 就是左边低 35 度）
            let degrees = UserDefaults.standard.double(forKey: AppSettings.previewTilt)
            return (degrees > 180 ? degrees - 360 : degrees) * .pi / 180
        }
        return scene.isCalm ? 0 : Motion.tilt()
    }

    /// 这一步里出了什么事：放震动、声音、闪光灯，记下来。
    private func react(_ seconds: Double) {
        let events = scene.takeEvents()
        learn(events)
        if events.contains(.cigLit) {
            planSightings()
            if scene.oddity == nil {
                // 一根最多一样：打火的时候已经出过了，就不再安排别的
                scene.oddityCue = plannedOddity()
            }
        }
        for event in events {
            Haptics.play(event, force: scene.exhaleForce)
            Sounds.play(event, exhale: scene.exhaleDuration, force: scene.exhaleForce)
            Flashlight.play(event)
            switch event {
            case .stub: finish()
            case .oddity:
                if let kind = scene.oddity {
                    // 画面上不出字，抽完的卡片上才说它叫什么
                    store?.addOddity(kind)
                    OddityPick.happened(.oddity(kind))
                }
            default: break
            }
        }
        // 楼缝里来了一阵大风
        Sounds.gust(level: scene.draft.gust)
        // 烟丝烧着的噼啪声：火苗烤着烟头、快着的时候，吸的时候零星地响；没人吸、烟头自己亮起来的那一口也有
        let isCatching = scene.isToasting && scene.catching > 0.2
        let crackles: Double = isCatching ? 9 : (scene.isDrawing ? 14 : (scene.isPhantomPuff ? 11 : 0))
        if crackles > 0, Double.random(in: 0..<1) < seconds * crackles {
            Sounds.crackle()
            Haptics.crackle()
        }
        // 吸气的气流声和那一阵震动：按住的时候一直有，越吸越重
        Sounds.breathe(scene.isDrawing || scene.isPhantomPuff, seconds: seconds)
        Haptics.breathe(scene.isDrawing, level: scene.draw)
        watchOutside()
    }

    /// 抽完了：这一根是什么时候、在哪、留下了什么，先记住，也马上记进记录里。
    private func finish() {
        guard let store else { return }
        let stats = scene.endStats ?? CloseScene.Stats(puffs: scene.puffs, seconds: scene.smokingSeconds,
                                                       blown: scene.blown)
        let place = scene.place, seat = scene.seat
        let note = SmokeNote(place: place, seat: seat, windFromLeft: scene.breeze.isFromLeft, stats: stats, seen: seen,
                             oddPuff: scene.oddity == nil ? nil : scene.oddityPuff)
        // 点亮的是第几扇，要在记进去以前数
        let date = Date.now, window = store.journal.resistedCount
        let id = store.addVirtualSmoke(oddity: scene.oddity, note: note, date: date)
        ending = Ending(id: id, date: date, place: place, seat: seat, note: note, oddity: scene.oddity, window: window)
        // 圣诞那几天忍住的，新亮的那扇窗马上就是彩色的
        refresh()
        Motion.watchLips(false)
        hush()
    }

    /// 做成过哪一步，就记下来：那一步以后不再教。
    private func learn(_ events: [CloseScene.Event]) {
        var done = scene.learned
        for event in events {
            switch event {
            case .cigLit: done.insert(scene.kit.isMatch ? .match : .wheel)
            case .ash: done.insert(.ash)
            case .capsule: done.insert(.capsule)
            default: break
            }
        }
        if scene.puffs >= 2 {
            done.insert(.draw)
        }
        if done != scene.learned {
            scene.learned = done
            Guide.save(done)
        }
    }
}

// MARK: - 窗外、不对劲

extension CloseModel {
    /// 窗外碰上了一件小事，或者点中了它。
    private func watchOutside() {
        guard let store, let now = scene.happening else {
            current = nil
            wasReacting = false
            return
        }
        let kind = now.kind
        if current != kind {
            current = kind
            hasArrived = false
            seen.append(kind)
            sightingUntil = scene.time + 4.5
            reactionUntil = 0
            if store.journal.timesSeen(kind) == 0 {
                newUntil = scene.time + 3
            }
            store.addSighting(kind)
            if kind == .tunnel, OddityPick.current == .darkTunnel {
                OddityPick.happened(.darkTunnel)
            }
        }
        if !hasArrived, now.time >= kind.delay(from: scene.seat) {
            hasArrived = true
            // 路上的那几样到跟前的时候手上有一阵（对面来车的轰隆、进隧道的闷响、过桥的咣当），雪橇是远远的一串铃铛
            if kind.isFelt {
                Haptics.arrival(kind)
                Sounds.sighting(kind, isTapped: false)
            }
            // 车厢里的空气也被推了一把：手上的烟晃两下
            scene.nudge(kind.shove)
        }
        if scene.isReacting, !wasReacting {
            reactionUntil = scene.time + kind.reactionSeconds + 1.2
            Haptics.sighting(kind)
            Sounds.sighting(kind, isTapped: true)
        }
        wasReacting = scene.isReacting
    }

    /// 点着了：排好这一根里窗外会碰上什么。同一天里一根一根不一样，第一根先给一颗流星；
    /// 圣诞那几天还没碰上过雪橇的话，先给雪橇。
    private func planSightings() {
        guard let store, PreviewScreen.requested == nil || PreviewScreen.requested == .smoking else { return }
        if OddityPick.current == .darkTunnel, store.place == .train {
            // 测试版里点名要看隧道灭灯：这一根的窗外就这一件
            scene.plan = .darkTunnel
            return
        }
        let count = store.journal.resistedCount
        scene.plan = SightingPlan(seed: today * 31 + count, scenery: store.scenery(), isFirstEver: count == 0,
                                  owed: store.journal.owesSleigh(now: .now) ? .sleigh : nil)
    }

    private var today: Int {
        Int(Date.now.timeIntervalSince1970 / 86_400)
    }

    /// 设置里开着「偶尔有一根不对劲」（没设过算开着）。
    private var odditiesAreOn: Bool {
        let defaults = UserDefaults.standard
        return defaults.object(forKey: AppSettings.oddities) == nil || defaults.bool(forKey: AppSettings.oddities)
    }

    /// 这一根有没有「不对劲」、是哪一样（大多数时候没有，见 OddityPlan）：手指头一回按下去的时候看一次，点着了再看一次，
    /// 算出来总是一样的。设置里能关；开着旁白的时候不安排（都是看的）。
    /// 测试版里点名要了哪一样（OddityPick）：不碰运气，这一根就出它，别的都不出。
    private func plannedOddity() -> OddityCue? {
        guard !voiceOver, let store else { return nil }
        let count = store.journal.resistedCount, tint = scene.kit.flameTint
        if let pick = OddityPick.current {
            guard let kind = pick.oddity else { return nil }
            return OddityPlan.requested(kind, count: count, place: store.place, tint: tint)
        }
        guard PreviewScreen.requested == nil, odditiesAreOn else { return nil }
        // 上一根出过的话，这一根不安排
        return OddityPlan.cue(count: count, day: today, place: store.place, tint: tint, seen: store.journal.oddKinds,
                              justHad: store.journal.virtualSmokes.last?.oddity != nil)
    }
}

// MARK: - 告诉界面

extension CloseModel {
    /// 界面看的那几样，变了的才改：没变也去写一遍的话，SwiftUI 会跟着一帧一帧重画。
    private func show() {
        update(\.phase, scene.phase)
        update(\.line, lineNow())
        update(\.isTouched, scene.isTouched)
        update(\.canStub, scene.canStub)
        update(\.canRing, scene.canRing)
        update(\.isCardDue, scene.isCardDue && ending != nil)
        update(\.isDark, scene.blackout > 0.95)
        update(\.isShownBurning, scene.stand?.isBurning ?? false)
    }

    private func update<Value: Equatable>(_ path: ReferenceWritableKeyPath<CloseModel, Value>, _ value: Value) {
        if self[keyPath: path] != value {
            self[keyPath: path] = value
        }
    }

    /// 那一行字这会儿说什么。画面上只有这一行：要紧的先说，说完就淡掉。
    private func lineNow() -> Line {
        guard !isPicking, scene.stand == nil else { return .none }
        if scene.phase == .ending {
            return scene.isLastLineDue ? .over : .none
        }
        if scene.phase == .waiting, scene.time < viewUntil, scene.place.seats.count > 1 {
            return .view(scene.place, scene.seat)
        }
        let hint = scene.hint
        if let kind = scene.happening?.kind {
            if scene.time < reactionUntil { return .reaction(kind) }
            if scene.blackout > 0.95 { return .dark }
            if scene.time < newUntil { return .new(kind) }
            if scene.time < sightingUntil { return .sighting(kind) }
        }
        if hint != .none {
            return .hint(hint)
        }
        return idleLine()
    }

    /// 熬着的时候，手上闲着、没别的话，说一两句：还能怎么玩（一根烟一样，头一根不说）；一阵烟瘾几分钟就过去；
    /// 三分钟了，多半已经过去。
    private func idleLine() -> Line {
        guard scene.phase == .smoking else { return .none }
        if let tip, scene.time < tipUntil { return .tip(tip) }
        if scene.time < cravingUntil { return .craving(isPast: cravingLines > 1) }
        guard !scene.isTouched, !scene.isExhaling else { return .none }
        let time = scene.smokingSeconds
        /// 下一句「一阵烟瘾……」该在什么时候说。
        let due = cravingLines == 0 ? Self.cravingFirst : Self.craving
        if tip == nil, time > Self.tipAt, time < Self.cravingFirst, (store?.journal.resistedCount ?? 0) > 0,
           let next = Guide.nextTip(isCalm: scene.isCalm) {
            tip = next
            tipUntil = scene.time + 4.5
            Guide.tell(next)
        } else if time > due, cravingLines < 2 {
            cravingLines = time > Self.craving ? 2 : 1
            cravingUntil = scene.time + 5
        }
        return .none
    }
}

// MARK: - 一秒三十下的节拍

extension CloseModel {
    /// 环境声的渐入渐出、倒计时靠它；贴在嘴边吸的时候屏幕是暗的，画面不一定还在刷新，也靠它往前算。
    private func startBeating() {
        beating = Task { [weak self] in
            while !Task.isCancelled {
                self?.beat()
                try? await Task.sleep(for: .milliseconds(33))
            }
        }
    }

    private func beat() {
        guard let store else { return }
        let time = CACurrentMediaTime(), seconds: Double = min(max(time - lastBeat, 0), 0.2)
        lastBeat = time
        // 环境声跟着画面走：抽着的时候到站了、换了地方，画面等这一根抽完才换
        let place = scene.phase == .closed ? store.place : scene.place
        Sounds.ambience(isShowing && isActive && !isCovered ? place : nil, seconds: seconds)
        guard isShowing, isActive else { return }
        // 在路上：一秒换一次钟点；从后台回来的头一拍差得多，马上就换。不在路上的，一分钟看一次就够
        let trip = store.journal.activeTrip
        if abs(Date.now.timeIntervalSince(refreshedAt)) >= (trip == nil ? 60 : 1) {
            refresh()
            tend()
        }
        // 这一程到点了：手上没有点着的烟的时候，把到站的卡片拿出来
        if let trip, !showsArrival, !showsTrip, !isPicking, scene.phase == .waiting, !scene.isTouched,
           trip.hasArrived(at: .now) {
            if trip.isStale(at: .now) {
                // 到站好几个小时了才回来：人早就下车了，这一程悄悄记完，不再说「下车后的第一根」
                store.endTrip()
            } else {
                showsArrival = true
            }
        }
        // 点着的时候别让屏幕自己熄掉：手没碰着屏幕，烟还在烧
        let isBurning = scene.phase == .smoking || scene.phase == .lighting
        if UIApplication.shared.isIdleTimerDisabled != isBurning {
            UIApplication.shared.isIdleTimerDisabled = isBurning
        }
        // 抽着、手指没按着屏幕（刚抬起来也不算）：留意手机有没有贴到嘴边
        if scene.phase == .smoking, !scene.isTouched, Date.now >= lipsResumeAt {
            Motion.watchLips(true)
        }
        if Motion.isAtLips {
            catchUp()
        }
    }

    /// 手机发烫了：一秒画三十张就够。
    private func tend() {
        let state = ProcessInfo.processInfo.thermalState, isHot = state == .serious || state == .critical
        canvas?.preferredFramesPerSecond = isHot ? 30 : 60
    }
}

// MARK: - 云端截图

extension CloseModel {
    /// 自己演示的时候做的一下。
    enum Act {
        case press, release, flick, ring, stub
    }

    /// 演示、录视频用的剧本：自己点着、烟落下来，吸三口、吐一个烟圈、弹灰，掐灭。
    private static let script: [(at: Double, act: Act)] = [
        (1.0, .press), (6.4, .press), (9.0, .release), (12.2, .press), (14.8, .release), (16.4, .ring), (17.8, .flick),
        (18.8, .press), (21.2, .release), (24.6, .stub),
    ]

    private func play(_ seconds: Double) {
        guard !demo.isEmpty else { return }
        demoClock += seconds
        while let next = demo.first, next.at <= demoClock {
            demo.removeFirst()
            perform(next.act)
        }
    }

    private func perform(_ act: Act) {
        switch act {
        case .press:
            prepareToLight()
            if scene.phase == .waiting {
                // 没点着的那一下：自己开盖、打火、送到烟头下面
                scene.act()
            } else {
                scene.touchBegan(at: V2(0, 520))
            }
        case .release: scene.touchEnded()
        case .flick: scene.flick()
        case .ring: scene.ring()
        case .stub: scene.stub()
        }
    }

    /// 往前算 seconds 秒，不画、不出声。
    private func skip(_ seconds: Double) {
        for _ in 0..<Int((seconds * 60).rounded()) {
            scene.advance(1.0 / 60)
            let events = scene.takeEvents()
            if events.contains(.stub) {
                finish()
            }
        }
    }

    /// 云端截图、录视频：直接摆到要看的那一步（见 AppInfo.swift 的 PreviewScreen）。
    private func arrange() {
        let defaults = UserDefaults.standard
        switch PreviewScreen.requested {
        case .picker, .own:
            skip(2)
            isPicking = true
        case .arrival:
            skip(3)
            showsArrival = true
        case .trip:
            skip(3)
            showsTrip = true
        case .smoking:
            demo = Self.script
        case .sighting:
            // 抽着，窗外摆上要截的那一件，停在半路上不动
            light()
            let kind = Sighting(rawValue: defaults.string(forKey: "sighting") ?? "") ?? .cat
            // 「-sightingSeed 1」换一种摆法：编号 3 的隧道里灯会灭，编号 2 的不会
            let seed = defaults.double(forKey: "sightingSeed"), isTapped = defaults.bool(forKey: "sightingTap")
            scene.preview(kind, at: kind.duration * 0.45, seed: seed > 0 ? seed : 3, tapped: isTapped ? 0.1 : nil)
            skip(0.3)
            current = kind
            hasArrived = true
            if isTapped {
                reactionUntil = scene.time + 9
            } else {
                sightingUntil = scene.time + 9
            }
            isFrozen = true
        case .asking:
            // 抽上几口再掐灭，停在问「现在还想抽吗」的地方
            if let kind = Oddity(rawValue: defaults.string(forKey: "oddity") ?? "") {
                // 「-oddity otherBreath」：这一根里出过这一样，看卡片上怎么说它
                scene.oddityCue = OddityCue(kind: kind, after: 0)
            }
            // 「-seen shootingStar,cat」：这一根里窗外碰上过这几样
            seen = (defaults.string(forKey: "seen") ?? "").split(separator: ",")
                .compactMap { Sighting(rawValue: String($0)) }
            light()
            // 「-puffs 8」：吸几口再掐（没写是两口）。口数多的每口之间隔得久一点，卡片上是像样的一根（商店截图用）
            let puffs = max(2, defaults.integer(forKey: "puffs"))
            for _ in 0..<puffs {
                scene.touchBegan(at: V2(0, 520))
                skip(2.4)
                scene.touchEnded()
                skip(puffs > 2 ? 14 : 5)
            }
            scene.stub()
            skip(10.5)
        default:
            break
        }
    }

    /// 自己点着，等烟拿到跟前。
    private func light() {
        skip(1)
        scene.act()
        skip(8.6)
    }
}

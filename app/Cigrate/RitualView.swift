import Combine
import SwiftUI
import UIKit

/// 「抽一根」：打开打火机、搓着火、把火苗凑到烟头上 → 按住屏幕吸、松开吐 → 弹灰、吐烟圈 → 掐灭（或者烧完）
/// → 问一句「现在还想抽吗」→ 记一次忍住了。滤嘴里有爆珠的，按一下滤嘴捏破，之后的烟带薄荷色。
/// 烟可以拖着挪地方；没点着的时候右上角能换款式、换场景（LoadoutPanel）。
/// 也可以用身体来抽：手指划过把烟搅开，吸完对着手机吹气把烟吐出来（Breath，要麦克风），
/// 手机顶部贴近嘴边就是吸、甩一下弹烟灰（Motion）。手机拿歪了，火苗和烟还是朝真的上面、烟灰朝真的下面
/// （Motion.tilt 读重力，交给 RitualScene.tiltTarget）。
/// 抽着的时候窗外偶尔碰上一件小事（Sighting：流星、一只猫……），点一下有点反应，碰上过的记进见闻。
/// 路上（高铁、飞机）有路上的：对面来车、隧道、过江，雷暴云、极光；前三样来的时候手上有一阵震动。
/// 点着以后标签栏收起来、底下才出按钮，整个屏幕只剩画面；抽完的卡片上，城里为这一根亮一扇窗。
///
/// 画面照浏览器原型（prototype/）重写：状态和每一帧的计算在 core 的 RitualScene，画法在 ScenePainter，
/// 这里只管把它们接到屏幕上：每帧算一步、把手指和按钮变成动作、放震动、最后记一笔。
struct RitualView: View {
    /// 底下那一排按钮离安全区底边多远。烟的位置跟着按钮定（见 Stage.floor）。
    private static let controlsBottom: CGFloat = 12
    /// 烟雾那一层按一半的分辨率画，再放大回去：烟本来就是糊的，看不出差别，能省下大部分绘制。
    /// （原型也是这么做的，烟雾单独画在一张小画布上。）
    private static let smokeShrink: CGFloat = 0.5

    @Environment(Store.self) private var store
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scene = RitualScene()
    /// 第一次用的引导：哪几步的手势已经做成过了，做成过的不再在画面上演示（GuidePainter）。
    @State private var learned = Guide.learned()
    @State private var lastTick: Date?
    @State private var didPrepare = false
    /// 云端录视频时自动演示到第几步了。
    @State private var demoStep = 0
    /// 手指按着屏幕。松开或者被系统打断都会自己变回 false。
    @GestureState private var isPressing = false
    /// 这一次按下去已经告诉过 RitualScene 了。
    @State private var isTouching = false
    /// 选款的面板开着。
    @State private var showsPicker = false
    /// 出发、在路上的那个面板开着没有。
    @State private var showsTrip = PreviewScreen.requested == .trip
    /// 这一程到站了的卡片开着没有。
    @State private var showsArrival = false
    /// 现在几点，在路上的时候一秒换一次（beat 里换）。顶上那行「离到站」拿它去减。
    @State private var tripNow = Date.now
    /// 存下来的烟的位置，跟 RitualScene 里的不一样了就再存一次。
    @State private var savedPlace = Vec(x: 0, y: 0)
    @Environment(\.scenePhase) private var scenePhase
    /// 这一页正露在外面（标签页切走了以后它还留着，只是看不见）。
    @State private var isVisible = false
    /// 麦克风的权限给没给（没问过的话，右上角有个「用嘴吹」的按钮）。
    @State private var micAccess = Breath.Access.unknown
    /// 什么时候起可以再看距离传感器。手指按着屏幕、刚抬起来的一小会儿不看：
    /// 手指在屏幕顶上划（那里正是烟飘到的地方）会挡住传感器，屏幕会突然暗掉。
    @State private var lipsResumeAt = Date.distantPast
    /// 这一根里窗外会碰上的小事：点着的时候排好。
    @State private var sightings = SightingPlan.none
    /// 这一根里已经碰上、记进见闻的那几件（按出现的秒数认）。
    @State private var noticed: Set<Double> = []
    /// 点中了窗外的那件小事：是哪一件（出现的秒数）、点着以后第几秒点的、点在哪。
    @State private var sightingTap: (start: Double, at: Double, point: Vec)?
    /// 这一次按下去点中了窗外的小事：这一下不交给 RitualScene（不吸气、不搅烟）。
    @State private var touchIsSighting = false
    /// 这一根是什么时候抽完的：卡片上写的就是它，回答得晚了也记在这一刻。
    @State private var finishedAt = Date.now
    /// 头一回碰上的那一样：按钮上面那一行先说一声「新的见闻」（见 sightingLine）。
    @State private var discovery: Sighting?
    @State private var discoveryAt = Date.distantPast
    /// 标签栏还在的时候屏幕底下让出多少。点着以后标签栏收起来，烟和打火机还照原来的位置，不跟着往下挪。
    @State private var readyInset: CGFloat = 0

    /// 一秒三十下的节拍：环境声的渐入渐出靠它；贴在嘴边吸的时候屏幕是暗的，画面不一定还在刷新，也靠它往前算。
    private let heartbeat = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            // 画面铺满整个屏幕，包括状态栏和标签栏底下
            let full = CGSize(width: proxy.size.width + insets.leading + insets.trailing,
                              height: proxy.size.height + insets.top + insets.bottom)
            let bottomInset: CGFloat = scene.phase == .ready || readyInset == 0 ? insets.bottom : readyInset
            let stage = RitualView.stage(full: full, bottomInset: bottomInset)
            ZStack {
                layers(full: full, stage: stage)
                    .ignoresSafeArea()
                if store.place.isTravel {
                    // 在路上：屏幕压暗一点，旁边的人不那么容易看见
                    Color.black.opacity(0.2)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                }
                hud(hintLift: hintLift(full: full, bottom: insets.bottom))
                    .opacity(isDark ? 0.45 : 1)
                    .animation(.easeInOut(duration: 0.25), value: isDark)
                if scene.phase == .done {
                    endCard
                        .transition(.opacity)
                }
                if showsArrival, let trip = store.journal.activeTrip {
                    arrivalCard(trip)
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.4), value: scene.phase == .done)
            .animation(.easeInOut(duration: 0.4), value: showsArrival)
            // 点着以后只剩画面：标签栏收起来，抽完回到没点着的样子再出来
            .toolbar(scene.phase == .ready ? .visible : .hidden, for: .tabBar)
            .onChange(of: insets.bottom, initial: true) { _, inset in
                if scene.phase == .ready {
                    readyInset = inset
                }
            }
            .sheet(isPresented: $showsTrip) {
                TripSheet {
                    showsArrival = true
                }
            }
            .onAppear {
                if PreviewScreen.requested == nil {
                    // 设置里点过「再演示一遍怎么抽」的话，这里重新读一遍
                    learned = Guide.learned()
                }
                hushForTravel()
                prepare(stage: stage)
                isVisible = true
                wake()
            }
            .onChange(of: store.place) { _, _ in
                // 出发了、到站了：窗外换了，安静的玩法跟着开关
                rest()
                hushForTravel()
                if store.place.isTravel {
                    // 麦克风彻底关掉：声音会话换回跟着静音开关走的那一种
                    Breath.stop(forGood: true)
                }
                if scene.phase == .ready {
                    scene.reset(tuning: store.recipe)
                }
                if isVisible, scenePhase == .active {
                    wake()
                }
            }
            .onChange(of: store.loadout) { _, _ in
                // 换了款式：手上这一根还没点的话，马上换成新的
                if scene.phase == .ready {
                    scene.reset(tuning: store.recipe)
                }
            }
            .onDisappear {
                isVisible = false
                rest()
            }
            .onChange(of: scenePhase) { _, phase in
                // 退到后台、锁屏：麦克风和传感器都停；回来了再开
                if phase == .active {
                    if isVisible {
                        wake()
                    }
                } else {
                    rest()
                }
            }
            .onChange(of: scene.phase) { _, phase in
                if phase == .done {
                    finishedAt = .now
                    hush()
                    // 抽完的卡片上，城里为这一根亮了一扇窗
                    Haptics.window()
                }
                if phase != .ready {
                    showsPicker = false
                }
                // 只在抽着的时候留意手机有没有贴到嘴边（什么时候开由 beat 定）
                if phase != .smoking {
                    Motion.watchLips(false)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIDevice.proximityStateDidChangeNotification)) { _ in
                lipsChanged()
            }
            .onReceive(heartbeat) { _ in
                beat()
            }
        }
    }

    /// 屏幕有多大，换成原型画面的单位（宽 390）。
    private static func stage(full: CGSize, bottomInset: CGFloat) -> Stage {
        let unit = max(Double(full.width), 1) / Stage.width
        let floor = Double(full.height - bottomInset - controlsBottom)
        return Stage(height: Double(full.height) / unit, floor: floor / unit)
    }

    // MARK: - 画面

    /// 三层画布：背景、烟和打火机，烟雾，掉下来的烟灰。有东西在动的时候每一帧往前算一步。
    /// 手指按在哪、怎么动，交给 RitualScene 去分是搓火轮、拖打火机还是吸气。
    private func layers(full: CGSize, stage: Stage) -> some View {
        // 画面上没有东西在动就停下来不刷新，手指一碰又会动起来。
        // 云端演示没有手指，全靠每一帧的 demo 往下走，所以一直刷新。
        // 场景里的雨、浪、星星一直在动；在听吹气的时候也要一直读麦克风。
        let isStill = store.place == .dark && !Breath.isListening
        // 画面上正演示着手势的时候也要一直刷新（开着「减弱动态效果」的话手势是不动的，不用）
        let isGuiding = shownLesson != nil && !reduceMotion
        let isIdle = !scene.needsAnimation && isStill && !isGuiding && PreviewScreen.requested != .smoking
        return TimelineView(.animation(minimumInterval: 1.0 / 60, paused: isIdle)) { timeline in
            let painter = ScenePainter(scene: staged(stage), tuning: store.recipe, scenery: store.scenery(),
                                       sighting: sightingFrame(height: stage.height))
            let guide = GuidePainter(scene: painter.scene, tuning: painter.tuning, isStill: reduceMotion)
            let lesson = shownLesson
            let shrink = RitualView.smokeShrink
            let pixels = Double(displayScale)
            ZStack {
                Canvas(opaque: true) { context, size in
                    let unit = Double(size.width) / Stage.width
                    context.scaleBy(x: unit, y: unit)
                    painter.drawBackground(context)
                    painter.drawEmberLight(context)
                    painter.drawCigarette(context)
                    painter.drawEmberHalo(context)
                    painter.drawCapsulePop(context)
                    painter.drawLighter(context)
                    painter.drawFlame(context)
                    painter.drawSparks(context)
                }
                Color.clear.overlay(alignment: .topLeading) {
                    Canvas { context, size in
                        let unit = Double(size.width) / Stage.width
                        painter.drawSmoke(context, unit: unit, pixelsPerUnit: unit * pixels)
                    }
                    .frame(width: full.width * shrink, height: full.height * shrink)
                    .scaleEffect(1 / shrink, anchor: .topLeading)
                    .opacity(0.86)
                }
                Canvas { context, size in
                    let unit = Double(size.width) / Stage.width
                    context.scaleBy(x: unit, y: unit)
                    painter.drawDebris(context)
                    painter.drawBlackout(context)
                    painter.drawInhaleRing(context)
                    if let lesson {
                        guide.draw(context, lesson: lesson)
                    }
                }
            }
            .onChange(of: timeline.date) { _, now in
                tick(now, stage: stage)
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($isPressing) { _, pressing, _ in
                    pressing = true
                }
                .onChanged { value in
                    touch(value, stage: stage, full: full)
                }
                .onEnded { _ in
                    release()
                }
        )
        .onChange(of: isPressing) { _, pressing in
            // 被系统打断的时候不会有 onEnded，只有这里知道
            if !pressing {
                release()
            }
        }
        .accessibilityHidden(true)
    }

    /// 手指抬起来了。多调几次没关系。
    private func release() {
        if isTouching {
            lipsResumeAt = Date.now.addingTimeInterval(0.7)
        }
        isTouching = false
        if touchIsSighting {
            // 这一下点的是窗外的小事，RitualScene 不知道有这一下
            touchIsSighting = false
            return
        }
        scene.touchEnded(tuning: store.recipe)
        // 烟被拖到了新地方：记下来，下次打开还在那（云端截图时不记）
        if scene.place != savedPlace, PreviewScreen.requested == nil {
            savedPlace = scene.place
            Store.saveCigarettePlace(scene.place)
        }
    }

    /// 手指按下去或者挪了：换成原型画面的坐标交给 RitualScene。
    private func touch(_ value: DragGesture.Value, stage: Stage, full: CGSize) {
        let unit = max(Double(full.width), 1) / Stage.width
        if touchIsSighting {
            return
        }
        if !isTouching {
            let pressed = Vec(x: Double(value.startLocation.x) / unit, y: Double(value.startLocation.y) / unit)
            if tapSighting(at: pressed, height: stage.height) {
                isTouching = true
                touchIsSighting = true
                Motion.watchLips(false)
                return
            }
            isTouching = true
            // 手指在屏幕上的时候不看距离传感器（见 lipsResumeAt）
            Motion.watchLips(false)
            // 碰了画面就把选款的面板收起来
            showsPicker = false
            scene.stage = stage
            let start = value.startLocation
            scene.touchBegan(at: Vec(x: Double(start.x) / unit, y: Double(start.y) / unit))
        }
        let now = value.location
        scene.touchMoved(to: Vec(x: Double(now.x) / unit, y: Double(now.y) / unit), tuning: store.recipe)
    }

    // MARK: - 窗外的小事

    /// 窗外这会儿正碰上的那一件、走到哪了。只在抽着的时候有。
    /// 云端截图（-previewScreen sighting）的时候停在半路上不动，好截得到。
    private var currentSighting: (slot: SightingPlan.Slot, progress: Double)? {
        guard scene.phase == .smoking else { return nil }
        if PreviewScreen.requested == .sighting, let slot = sightings.slots.first {
            let progress: Double = switch slot.sighting {
            case .fireworks: 0.62
            case .lightning: 0.06
            case .shootingStar: 0.35
            // 鸟飞到 0.45 正好在烟后面，截不到
            case .birds: 0.7
            // 雷暴云停在刚亮过一下的地方
            case .storm: 0.46
            // 雪橇停在正从月亮前面过的地方
            case .sleigh: 0.51
            default: 0.45
            }
            return (slot, progress)
        }
        return sightings.active(at: scene.smokingSeconds)
    }

    /// 画的时候用的样子：在哪、走到哪了、被点中了以后过了几秒。
    private func sightingFrame(height: Double) -> SightingFrame? {
        guard let current = currentSighting else { return nil }
        let slot = current.slot
        var frame = SightingFrame(sighting: slot.sighting, progress: current.progress, seed: slot.seed, height: height,
                                  place: store.place)
        // 测试版里点名要看隧道灭灯的，「不对劲」关着也灭
        frame.lightsCanFail = odditiesAreOn || sightings == .darkTunnel
        if let tap = sightingTap, tap.start == slot.start {
            let since = scene.smokingSeconds - tap.at
            if since < slot.sighting.reactionSeconds {
                frame.reaction = max(0, since)
                frame.tap = tap.point
            }
        }
        if PreviewScreen.requested == .sighting, UserDefaults.standard.bool(forKey: "sightingTap") {
            frame.reaction = slot.sighting.reactionSeconds * 0.3
            frame.tap = frame.position
        }
        return frame
    }

    /// 手指按下去的地方是不是窗外那件小事：是的话它有点反应（这一下就不算吸气了）。
    private func tapSighting(at point: Vec, height: Double) -> Bool {
        guard let frame = sightingFrame(height: height), frame.isHit(point),
              let slot = currentSighting?.slot else { return false }
        if let tap = sightingTap, tap.start == slot.start, scene.smokingSeconds - tap.at < slot.sighting.reactionSeconds {
            // 反应还没完：再点也一样
            return true
        }
        sightingTap = (slot.start, scene.smokingSeconds, point)
        // 含着那一口、在听吹气的时候不震：麦克风会把震动当成吹气
        if !scene.isHolding {
            Haptics.sighting(slot.sighting)
            Sounds.sighting(slot.sighting, isTapped: true)
        }
        return true
    }

    /// 每一帧：窗外刚出现了一件，记进见闻；头一回碰上的说一声。
    private func notice() {
        guard PreviewScreen.requested == nil, let slot = currentSighting?.slot, !noticed.contains(slot.start) else {
            return
        }
        noticed.insert(slot.start)
        // 路上的那几样来的时候手上有一阵（对面来车的轰隆、进隧道的闷响、过桥的咣当），雪橇是远远的一串铃铛。
        // 含着那一口、在听吹气的时候不震：麦克风会把震动当成吹气
        if slot.sighting.isFelt, !scene.isHolding {
            Haptics.arrival(slot.sighting)
            Sounds.sighting(slot.sighting, isTapped: false)
        }
        // 车厢里的空气也被推了一把：手上的烟晃两下
        scene.nudge(slot.sighting.shove)
        let isNew = store.journal.timesSeen(slot.sighting) == 0
        store.addSighting(slot.sighting)
        if sightings == .darkTunnel {
            OddityPick.happened(.darkTunnel)
        }
        if isNew {
            discovery = slot.sighting
            discoveryAt = .now
        }
    }

    /// 点着了：排好这一根里窗外会碰上什么。同一天里一根一根不一样，第一根先给一颗流星；
    /// 圣诞那几天还没碰上过雪橇的话，先给雪橇。
    private func planSightings() {
        noticed = []
        sightingTap = nil
        if OddityPick.current == .darkTunnel, store.place == .train {
            // 测试版里点名要看隧道灭灯：这一根的窗外就这一件
            sightings = .darkTunnel
            return
        }
        let day = Int(Date.now.timeIntervalSince1970 / 86_400)
        let count = store.journal.resistedCount
        sightings = SightingPlan(seed: day * 31 + count, scenery: store.scenery(), isFirstEver: count == 0,
                                 owed: store.journal.owesSleigh(now: .now) ? .sleigh : nil)
    }

    /// 设置里开着「偶尔有一根不对劲」（没设过算开着）。
    private var odditiesAreOn: Bool {
        let defaults = UserDefaults.standard
        return defaults.object(forKey: AppSettings.oddities) == nil || defaults.bool(forKey: AppSettings.oddities)
    }

    /// 这一根有没有「不对劲」、是哪一样（大多数时候没有，见 OddityPlan）：头一回碰打火机的时候看一次，点着了再看一次，
    /// 算出来总是一样的。设置里能关；开着旁白的时候不安排（都是看的）。
    /// 测试版里点名要了哪一样（OddityPick）：不碰运气，这一根就出它，别的都不出。
    private func plannedOddity(lighter: Lighter) -> OddityCue? {
        guard !voiceOver else { return nil }
        let count = store.journal.resistedCount
        if let pick = OddityPick.current {
            guard let kind = pick.oddity else { return nil }
            return OddityPlan.requested(kind, count: count, place: store.place, lighter: lighter.spec,
                                        tint: store.recipe.flameTint)
        }
        guard PreviewScreen.requested == nil, odditiesAreOn else { return nil }
        let day = Int(Date.now.timeIntervalSince1970 / 86_400)
        // 上一根出过的话，这一根不安排
        return OddityPlan.cue(count: count, day: day, place: store.place,
                              lighter: lighter.spec, tint: store.recipe.flameTint, seen: store.journal.oddKinds,
                              justHad: store.journal.virtualSmokes.last?.oddity != nil)
    }

    /// 隧道里车厢的灯这会儿灭着：画面上只剩烟头那点光，数字和按钮也暗下去。
    private var isDark: Bool {
        (sightingFrame(height: Stage().height)?.blackout ?? 0) > 0.95
    }

    /// 窗外那件小事的那一行字：被点中了说它怎么了，没点说是什么。头一回碰上的，开头几秒先说一声「新的见闻」。
    /// 只在按钮上面这一行说：早先顶上另弹一块「新的见闻」，跟用时、倒计时、进度挤在一起，
    /// 像游戏里的任务提示，抢了烟的戏（2026-12-22 去掉的）。
    private var sightingLine: String? {
        guard let slot = currentSighting?.slot else { return nil }
        if let tap = sightingTap, tap.start == slot.start, scene.smokingSeconds - tap.at < slot.sighting.reactionSeconds + 1.2 {
            return slot.sighting.reactionLine
        }
        if isDark {
            return tr("车厢的灯灭了，只剩你手里这一点光")
        }
        if discovery == slot.sighting, Date.now.timeIntervalSince(discoveryAt) < 3 {
            return tr("新的见闻 · %@", slot.sighting.title)
        }
        return slot.sighting.line
    }

    /// 画的时候用的那一份：带上现在的屏幕大小。
    private func staged(_ stage: Stage) -> RitualScene {
        var copy = scene
        copy.stage = stage
        return copy
    }

    // MARK: - 画面上面的文字和按钮

    /// hintLift 是按钮上面那行提示要往上让多少（见 hintLift(full:bottom:)）。
    private func hud(hintLift: CGFloat) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 28) {
                Group {
                    if scene.cigarette.isLit {
                        stat(SmokeNoteRows.clock(scene.smokingSeconds), tr("用时"))
                        stat(String(scene.puffs), tr("口"))
                    } else {
                        stat(String(store.journal.resistedCount(on: .now)), tr("今天忍住的次数"))
                    }
                }
                .allowsHitTesting(false)
                Spacer(minLength: 0)
                if scene.phase == .ready {
                    if micAccess == .unknown, Breath.isWanted {
                        blowButton
                    }
                    if store.journal.activeTrip == nil {
                        tripButton
                    }
                    pickerButton
                } else if scene.phase == .smoking, Breath.isListening {
                    // 在听吹气：吹得越使劲越亮（也好看出来麦克风听到了没有）
                    Image(systemName: "wind")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(amberColor)
                        .opacity(0.25 + 0.75 * min(1, scene.blow * 1.5))
                        .frame(width: 44, height: 44)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }

            if let trip = store.journal.activeTrip, scene.phase != .done {
                tripBar(trip)
                    .padding(.top, 10)
            }

            if scene.cigarette.isLit, scene.phase != .done {
                cravingBar
                    .padding(.top, 10)
                    .allowsHitTesting(false)
            }

            if showsPicker, scene.phase == .ready {
                LoadoutPanel()
                    .padding(.top, 12)
                    .transition(.opacity)
            }

            Spacer(minLength: 0)

            ZStack {
                if let hint {
                    Text(hint)
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(hintColor)
                        .shadow(color: .black.opacity(0.8), radius: 6, y: 1)
                        .transition(.opacity)
                }
            }
            .frame(height: 22)
            .padding(.bottom, 16 + hintLift)
            .animation(.easeInOut(duration: 0.3), value: hint == nil)
            .allowsHitTesting(false)

            controls
                .frame(height: 50)
                .animation(.easeOut(duration: 0.35), value: scene.phase == .smoking)
        }
        .padding(.horizontal, 22)
        .padding(.top, 12)
        .padding(.bottom, RitualView.controlsBottom)
    }

    /// 按钮上面那行提示要是正好压在脚下那一道的亮边上（女儿墙的压顶、窗台、椅背的上沿），往上让一让，
    /// 让到亮边上面：不然字被横着切一刀（天台上抽着的时候正好压着）。不碰着就不动。
    private func hintLift(full: CGSize, bottom: CGFloat) -> CGFloat {
        let unit: Double = max(Double(full.width), 1) / Stage.width
        guard let ledge = BackdropPainter.ledge(store.place, height: Double(full.height) / unit,
                                                isChristmas: Christmas.isOn(.now)) else { return 0 }
        let top: Double = ledge.top * unit, cap: Double = ledge.cap * unit
        // 那行字的中线在哪：按钮（高 50）上面隔 16，自己占 22 高
        let middle: Double = Double(full.height - bottom - RitualView.controlsBottom) - 50 - 16 - 11
        let half = 11.0
        guard middle + half > top - 4, middle - half < top + cap + 2 else { return 0 }
        return CGFloat(middle + half - (top - 6))
    }

    /// 右上角的按钮：打开、收起选款的面板。只在还没点着的时候有。
    private var pickerButton: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                showsPicker.toggle()
            }
        } label: {
            Image(systemName: showsPicker ? "xmark" : "square.grid.2x2")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(inkColor)
                .frame(width: 44, height: 44)
                .background(Color(hex: 0x160F0A).opacity(0.55), in: Circle())
                .overlay(Circle().stroke(amberColor.opacity(0.45), lineWidth: 1))
        }
        .accessibilityLabel(tr("换一款"))
    }

    /// 右上角的「用嘴吹」：还没问过麦克风权限的时候才有。点了以后系统弹框问，给了就开始听吹气。
    private var blowButton: some View {
        Button {
            Task {
                if await Breath.ask() {
                    Breath.start()
                }
                micAccess = Breath.access
            }
        } label: {
            Label(tr("用嘴吹"), systemImage: "wind")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(inkColor)
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(Color(hex: 0x160F0A).opacity(0.55), in: Capsule())
                .overlay(Capsule().stroke(amberColor.opacity(0.45), lineWidth: 1))
        }
    }

    /// 点着以后数字下面的那一条：一阵烟瘾通常几分钟就过去，这一条三分钟走满。
    /// 右上角的按钮：不方便抽的一程（高铁、飞机）要出发了。只在还没点着、没在路上的时候有。
    private var tripButton: some View {
        Button {
            showsPicker = false
            showsTrip = true
        } label: {
            Image(systemName: "tram.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(softInkColor)
                .frame(width: 44, height: 44)
                .background(Color.black.opacity(0.28), in: Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.14)))
        }
        .accessibilityLabel(tr("不方便抽的这一程"))
    }

    /// 在路上：离到站还有多久，和一条走到哪了的进度。没点着的时候点它，打开这一程的面板。
    /// 到站的钟点是记下来的，剩多久照现在的钟点算（tripNow）：App 退出去再回来，中间过的时间照算。
    /// 早先用 TimelineView(.periodic) 给的时刻，退出去再回来倒计时看着像停过（0.1 (13) 用户碰上的）。
    private func tripBar(_ trip: Trip) -> some View {
        let now = tripNow
        return Group {
            HStack(spacing: 0) {
                Button {
                    showsTrip = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: trip.kind.icon)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(amberColor)
                        Text(trip.hasArrived(at: now) ? tr("到站了") : tr("离到站"))
                            .font(.caption)
                            .foregroundStyle(softInkColor)
                        if !trip.hasArrived(at: now) {
                            Text(TripSheet.span(trip.remaining(at: now)))
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(inkColor)
                        }
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.white.opacity(0.14))
                            Capsule()
                                .fill(amberColor)
                                .frame(width: 64 * trip.progress(at: now))
                        }
                        .frame(width: 64, height: 3)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(Color.black.opacity(0.3), in: Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.12)))
                }
                .disabled(scene.phase != .ready)
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
            }
        }
    }

    private var cravingBar: some View {
        let share: Double = min(1, scene.smokingSeconds / RitualView.cravingSeconds)
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.14))
                    Capsule()
                        .fill(amberColor)
                        .frame(width: 132 * share)
                }
                .frame(width: 132, height: 3)
                Text(share >= 1 ? tr("三分钟了，这一阵多半已经过去") : tr("一阵烟瘾通常几分钟就过去"))
                    .font(.caption)
                    .foregroundStyle(softInkColor)
                    .shadow(color: .black.opacity(0.7), radius: 5, y: 1)
            }
            Spacer(minLength: 0)
        }
    }

    /// 一阵烟瘾按多久算（秒）：点着以后那一条走满要这么久。
    private static let cravingSeconds = 180.0

    private func stat(_ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(Theme.serif(32))
                .monospacedDigit()
                .foregroundStyle(inkColor)
                .contentTransition(.numericText())
            Text(caption)
                .font(.footnote)
                .foregroundStyle(softInkColor)
        }
    }

    /// 现在要在画面上演示的那一步手势：还没做成过的才演示。
    /// 开着旁白的时候不画：画面是看不见的，底下换成了「点火」按钮。选款的面板开着的时候也不画：人在挑款式，不是在学手势。
    private var shownLesson: Lesson? {
        guard !voiceOver, !showsPicker, let lesson = scene.lesson, !learned.contains(lesson) else { return nil }
        return lesson
    }

    /// 这一帧里做成了哪一步，就记下来：那一步的手势以后不再演示。
    private func learn(from events: [RitualScene.Event]) {
        var done = learned
        for event in events {
            switch event {
            case .lidOpen: done.insert(.lid)
            case .ignite: done.insert(.wheel)
            case .cigLit: done.insert(.flame)
            case .blow: done.insert(.blow)
            default: break
            }
        }
        if done != learned {
            learned = done
            Guide.save(done)
        }
    }

    /// 按钮上面的那一行提示。
    private var hint: String? {
        if scene.phase == .ready {
            // 开着旁白的时候底下是「点火」按钮，不用教怎么用打火机
            if voiceOver { return nil }
            let lighter = scene.lighter
            if lighter.hasLid, !lighter.wantsOpen {
                return Motion.wantsFlick ? tr("轻点打火机，或者甩一下手机，打开盖子") : tr("轻点打火机，打开盖子")
            }
            if !lighter.isLit {
                switch lighter.spec.ignition {
                case .wheel:
                    return scene.justMissed ? tr("没打着，再搓一下") : tr("在火轮上往下搓")
                case .wheelHold:
                    return scene.justMissed ? tr("没打着，再搓一下") : tr("在火轮上往下搓，搓着了按住别松")
                case .button:
                    return scene.justMissed ? tr("没打着，再按一下") : tr("按一下打火机，打着火")
                case .arc:
                    return tr("按一下正面的按钮")
                case .strike:
                    if !lighter.canStrike { return tr("这根烧完了，换一根") }
                    return scene.justMissed ? tr("没划着，再划一下") : tr("捏住火柴，在火柴盒侧面往下划")
                }
            }
            if scene.cigarette.lightProgress > 0.05 { return tr("再烤一会儿") }
            switch lighter.spec.ignition {
            case .wheelHold: return tr("按住别松，把火苗拖到烟头下面")
            case .arc: return tr("把电弧凑到烟头上")
            case .strike: return tr("趁着火柴没烧完，凑到烟头下面")
            case .wheel, .button: return tr("把火苗拖到烟头下面")
            }
        }
        guard scene.phase == .smoking else { return nil }
        if scene.isInhaling {
            if scene.inhaleIsFull { return tr("吸满了，松开") }
            return tr("吸气 %@ 秒", String(format: "%.1f", scene.inhaleSeconds))
        }
        if scene.isHolding {
            // 不吹就一直含着。等了好一会儿还没听到：说一声，再给一条不用吹的路（麦克风听不出来的时候不至于卡住）
            return scene.blowIsOverdue ? tr("没听到吹气。再吹一口，或者点一下屏幕") : tr("对着手机底部吹气，把烟吐出来")
        }
        if scene.isExhaling { return tr("慢慢吐气") }
        if scene.puffs == 0 {
            return Breath.isListening ? tr("按住屏幕吸气，松开后对着手机吹气") : tr("按住屏幕吸气，松开吐气")
        }
        if let line = sightingLine {
            return line
        }
        // 头几口每吸完一口教一样；不想学的，过几口就不提了
        var tips: [String] = []
        // 头一样是怎么吐：开着麦克风的，轻吹、重吹不一样；没开的，松手时划一下
        tips.append(Breath.isListening ? tr("轻轻吹、使劲吹，烟不一样") : tr("松手时往上一划，烟吐得更远"))
        if Motion.wantsLips {
            tips.append(tr("也可以把手机顶部贴到嘴边吸"))
        }
        if scene.cigarette.hasCapsule, !scene.cigarette.isCapsulePopped {
            tips.append(tr("按一下滤嘴，捏破爆珠"))
        }
        tips.append(tr("用手指划过烟雾，把烟搅开"))
        if Motion.wantsFlick {
            tips.append(tr("甩一下手机，弹掉烟灰"))
        }
        if Motion.wantsTilt, !reduceMotion {
            tips.append(tr("把手机歪一歪，烟还是往上飘"))
        }
        return scene.puffs <= tips.count ? tips[scene.puffs - 1] : nil
    }

    @ViewBuilder
    private var controls: some View {
        switch scene.phase {
        case .ready where voiceOver:
            // 打火机要看着屏幕拖，开着旁白用不了，换成一个按钮直接点着
            Button(tr("点火")) {
                scene.ignite(tuning: store.recipe)
            }
            .buttonStyle(StageButtonStyle(kind: .primary))
        case .smoking:
            HStack(spacing: 10) {
                Button(tr("弹灰")) {
                    scene.dropAsh()
                }
                .buttonStyle(StageButtonStyle())
                Button(tr("吐烟圈")) {
                    scene.blowRing()
                }
                .buttonStyle(StageButtonStyle())
                Button(tr("掐灭")) {
                    scene.finish(.stub, tuning: store.recipe)
                }
                .buttonStyle(StageButtonStyle(kind: .quiet))
            }
            .transition(.opacity.combined(with: .offset(y: 16)))
        case .ready, .ending, .done:
            // 没点着的时候底下什么都不摆，只剩画面
            Color.clear
        }
    }

    /// 这一根留下的那几行：抽完的卡片上写的，回答了以后跟着这一次记下来。
    private var note: SmokeNote {
        let stats = scene.endStats ?? RitualScene.Stats(puffs: scene.puffs, seconds: scene.smokingSeconds,
                                                        blown: scene.blown)
        let seen = sightings.slots.filter { noticed.contains($0.start) }.map(\.sighting)
        return SmokeNote(place: store.place, windFromLeft: scene.breeze.isFromLeft, stats: stats, seen: seen,
                         oddPuff: scene.oddity == nil ? nil : scene.oddityPuff)
    }

    /// 这一根结束以后盖在画面上的那张记录卡：几点抽完的、在哪；城里为这一根亮了一扇窗（圈出来）；
    /// 几口、多久、什么风、窗外碰上了什么、哪里不对劲（SmokeNoteRows）；开头写的那句为什么想戒；问一句还想不想抽。
    /// 不说「你没有真的抽」、不写「+1」（2026-12-26 改的）：是把这一根记下来，不是给人打分。
    private var endCard: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()
            Color(hex: 0x060403)
                .opacity(0.5)
                .ignoresSafeArea()
            // 小屏的手机、字调大了的，一屏放不下就能往下滑：回答的按钮在最底下，不能够不着
            ViewThatFits(in: .vertical) {
                recordCard
                ScrollView {
                    recordCard
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private var recordCard: some View {
        // 这一根点亮的是第几扇你的窗（回答了才记下来，所以这会儿还没算进去）
        let window = store.journal.resistedCount
        return VStack(spacing: 0) {
            Text(finishedAt.formatted(.dateTime.hour().minute().locale(AppLanguage.locale)))
                .font(Theme.serif(44))
                .monospacedDigit()
                .foregroundStyle(inkColor)
            Text(finishedAt.formatted(.dateTime.month(.abbreviated).day().weekday(.abbreviated)
                .locale(AppLanguage.locale)) + " · " + store.place.title)
                .font(.footnote)
                .foregroundStyle(amberColor)
                .padding(.top, 2)
                .padding(.bottom, 14)
            if window < Skyline.mine.count {
                // 跟记录页顶上是同一片城：新亮的那一扇圈出来
                // 高矮不能再少：你的窗最靠下的那几扇要露在女儿墙上面（Skyline.mineLimit）
                SkylineView(scenery: litScenery(window + 1), highlight: window)
                    .frame(height: 142)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.white.opacity(0.1)))
            }
            Text(RitualView.windowLine(window, at: finishedAt))
                .font(.footnote)
                .foregroundStyle(softInkColor)
                .multilineTextAlignment(.center)
                .padding(.top, 8)
                .padding(.bottom, 12)
            // 抽着的时候「不对劲」什么都没说，这会儿才告诉你它叫什么
            SmokeNoteRows(note: note, oddity: scene.oddity)
                .padding(.vertical, 12)
                .overlay(alignment: .top) { divider }
                .overlay(alignment: .bottom) { divider }
            if let reason = store.journal.reason {
                // 开头自己写的那句「为什么想戒」
                Text(reason)
                    .font(Theme.serif(16, .regular))
                    .italic()
                    .foregroundStyle(inkColor)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.top, 10)
            }
            Text(tr("现在还想抽吗？"))
                .font(.subheadline)
                .foregroundStyle(hintColor)
                .padding(.top, 16)
                .padding(.bottom, 10)
            HStack(spacing: 8) {
                ForEach(Craving.allCases, id: \.self) { craving in
                    Button(craving.title) {
                        record(craving)
                    }
                    .buttonStyle(StageButtonStyle(height: 46))
                }
            }
            Button(tr("跳过")) {
                record(nil)
            }
            .font(.subheadline)
            .foregroundStyle(softInkColor)
            .padding(.top, 14)
        }
        .frame(maxWidth: 320)
        .padding(24)
    }

    /// 天台的样子，亮着 resisted 扇你的窗（抽完的卡片上：把这一根的那一扇也算进去）。
    private func litScenery(_ resisted: Int) -> Scenery {
        var view = store.journal.scenery(place: .rooftop, now: .now)
        view.resisted = resisted
        if view.isChristmas {
            // 圣诞那几天：这一根的那一扇是彩色的
            view.festive.insert(resisted - 1)
        }
        return view
    }

    /// 抽完的卡片上，城里亮了一扇窗的那句话。window 是第几扇你的窗：圣诞那几天亮的是彩色的，
    /// 平安夜、圣诞节当天单说一声。
    private static func windowLine(_ window: Int, at now: Date) -> String {
        guard Christmas.isOn(now), window < Skyline.mine.count else { return tr("城里又亮了一扇窗") }
        switch Christmas.feast(on: now) {
        case .eve: return tr("平安夜，城里又亮了一扇窗")
        case .day: return tr("圣诞节，城里又亮了一扇窗")
        case nil: return tr("城里又亮了一扇彩色的窗")
        }
    }

    /// 这一程到站了：走了多久、路上忍住了几次，再轻轻提一句下车后的那一根。
    private func arrivalCard(_ trip: Trip) -> some View {
        let now = Date.now
        let seconds: Double = max(0, min(now, trip.arrival).timeIntervalSince(trip.start))
        return ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()
            Color(hex: 0x060403)
                .opacity(0.5)
                .ignoresSafeArea()
            VStack(spacing: 0) {
                Text(trip.kind.title)
                    .font(.footnote)
                    .tracking(4)
                    .foregroundStyle(amberColor)
                Text(tr("到站了"))
                    .font(Theme.serif(28))
                    .foregroundStyle(inkColor)
                    .padding(.top, 10)
                    .padding(.bottom, 26)
                HStack(spacing: 0) {
                    endStat(TripSheet.span(seconds), tr("这一程"))
                    endStat(String(store.journal.resistedCount(during: trip, now: now)), tr("忍住"))
                }
                .padding(.vertical, 18)
                .overlay(alignment: .top) { divider }
                .overlay(alignment: .bottom) { divider }
                Text(tr("下车后的第一根，也可以先点一根空的。"))
                    .font(.subheadline)
                    .foregroundStyle(softInkColor)
                    .multilineTextAlignment(.center)
                    .padding(.top, 22)
                    .padding(.bottom, 26)
                Button(tr("好")) {
                    store.endTrip()
                    showsArrival = false
                }
                .buttonStyle(StageButtonStyle(kind: .primary, height: 46))
            }
            .frame(maxWidth: 300)
            .padding(24)
        }
    }

    private func endStat(_ value: String, _ caption: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(Theme.serif(22))
                .monospacedDigit()
                .foregroundStyle(inkColor)
            Text(caption)
                .font(.caption)
                .foregroundStyle(softInkColor)
        }
        .frame(maxWidth: .infinity)
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.14))
            .frame(height: 1)
    }

    // MARK: - 流程

    /// 每一帧：往前算一步，该震的震一下。
    private func tick(_ now: Date, stage: Stage) {
        defer { lastTick = now }
        // 云端截「不对劲」、截吹气的时候，画面停在摆好的那一下（见 prepare）
        if PreviewScreen.requested == .oddity || PreviewScreen.requested == .blow { return }
        guard let previous = lastTick else { return }
        let elapsed = now.timeIntervalSince(previous)
        guard elapsed > 0 else { return }
        // 切到别的 App 再回来会隔很久；跟原型一样，一步最多按 0.05 秒算
        let seconds = min(elapsed, 0.05)
        // 贴在嘴边吸的时候屏幕是暗的，画面可能隔很久才刷新一次：那一段时间要补上（最多补 4 秒），不然这一口就白吸了
        var owed: Double = scene.isAtLips ? min(elapsed, 4) : seconds

        let tuning = store.recipe
        var next = scene
        next.stage = stage
        // 身体的动作：对着手机吹气有多使劲、手机是不是被甩了一下、手机拿歪了多少
        next.listensForBlow = Breath.isListening
        next.blow = Breath.strength(floor: tuning.blowFloor, ceiling: tuning.blowCeiling, seconds: seconds,
                                    deaf: next.isDeafToBlow)
        if Motion.takeFlick(force: tuning.flickForce) {
            next.flick()
        }
        // 手上一直有一点点抖：变了半度多才算数，不然画面永远停不下来（RitualScene 会慢一点点跟过去，看不出一格一格的）
        let tilt = tiltNow
        if abs(tilt - next.tiltTarget) > 0.012 {
            next.tiltTarget = tilt
        }
        if PreviewScreen.requested == .smoking {
            RitualView.demo(&next, step: &demoStep, tuning: tuning)
        }
        while owed > 0.000_001 {
            let step = min(owed, 0.05)
            next.update(seconds: step, tuning: tuning)
            owed -= step
        }
        let events = next.takeEvents()
        learn(from: events)
        if next.phase == .ready, next.oddity == nil, !events.isEmpty,
           next.oddityCue == nil || OddityPick.current != nil {
            // 这一根头一回碰打火机（开盖、搓火轮、打着了）：出在打火机上的那两样，点着以前就得排好。
            // 测试版里点名要的，每碰一下都再看一次：开了盖子才想起来去设置里挑的，这一根也算数
            next.oddityCue = plannedOddity(lighter: next.lighter).flatMap { $0.kind.comesBeforeLighting ? $0 : nil }
        }
        if events.contains(.cigLit) {
            planSightings()
            if next.oddity == nil {
                // 一根最多一样：打火的时候已经出过了，就不再安排别的
                next.oddityCue = plannedOddity(lighter: next.lighter)
            }
            // 天台上下着雨（圣诞那几天是大雪）：隔一阵有一滴打在烟头上。一根烟的工夫里天气不会变，点着的时候看一次就够
            next.isWet = isWetOutside
        }
        if events.contains(.oddity), let kind = next.oddity {
            // 这一根里的那一样「不对劲」出来了：记进记录。画面上不出字，抽完的卡片上才说它叫什么
            store.addOddity(kind)
            OddityPick.happened(.oddity(kind))
        }
        // 烟丝烧着的噼啪声：正在点的时候、吸的时候零星地响（原型 update 里的 SFX.crackle，一秒大概 9 下、14 下）
        let isCatching = !next.cigarette.isLit && next.cigarette.lightProgress > scene.cigarette.lightProgress
        // 没人吸、烟头自己亮起来的那一口（Oddity.phantomPuff）也有
        let crackles: Double = isCatching ? 9 : (next.isInhaling ? 14 : (next.isPhantomPuff ? 11 : 0))
        scene = next
        let body = next.lighter.spec.body
        for event in events {
            Haptics.play(event, force: next.exhaleForce, lighter: body)
            Sounds.play(event, exhale: next.exhaleDuration, force: next.exhaleForce, lighter: body)
            Flashlight.play(event, lighter: body)
        }
        // 防风打火机喷着火、电弧开着：一直嘶嘶、嗡嗡地响
        Sounds.hum(next.lighter.spec.flame, level: next.lighter.isLit ? next.lighter.flame : 0)
        // 天台上来了一阵大风。含着那一口、在听吹气的时候不出声：麦克风会把喇叭里的风当成人在吹
        Sounds.gust(level: next.isHolding ? 0 : next.draft.gust)
        notice()
        if crackles > 0, Double.random(in: 0..<1) < seconds * crackles {
            Sounds.crackle()
            Haptics.crackle()
        }
        // 吸气的气流声和那一阵震动：按住的时候一直有，越吸越重
        Sounds.breathe(next.isInhaling || next.isPhantomPuff, seconds: seconds)
        Haptics.breathe(next.isInhaling, level: next.inhaleSeconds / max(tuning.inhaleMax, 0.1))
    }

    /// 站在露天的地方淋着雨（雪）没有：只有天台。「雨夜」是隔着玻璃看雨，淋不着。
    private var isWetOutside: Bool {
        store.place == .rooftop && store.scenery().isRaining
    }

    /// 吸气的声音和震动马上停（这一根抽完了、切到别的页了：每一帧的 tick 不一定还在跑）。
    /// 在路上（高铁、飞机）旁边坐着人：手机的喇叭不出声，不听吹气，不看甩动和距离传感器，不闪闪光灯。
    private func hushForTravel() {
        let quiet = store.place.isTravel
        Sounds.isQuiet = quiet
        Breath.isQuiet = quiet
        Motion.isQuiet = quiet
        Flashlight.isQuiet = quiet
    }

    private func hush() {
        Sounds.silence()
        Flashlight.off()
        Haptics.breathe(false, level: 0)
    }

    /// 这一页露出来了（或者从后台回来了）：开始听吹气、留意手机有没有被甩、有没有贴到嘴边。
    private func wake() {
        guard PreviewScreen.requested == nil else { return }
        micAccess = Breath.access
        Breath.start()
        Motion.start()
    }

    /// 这一页看不见了（切到别的页、退到后台）：麦克风、传感器都停下，一直响着的声音也停。
    private func rest() {
        if scene.isAtLips {
            scene.lips(near: false, tuning: store.recipe)
        }
        Breath.stop()
        Motion.stop()
        hush()
    }

    /// 手机贴到嘴边了，或者拿开了（距离传感器变了）。
    private func lipsChanged() {
        let near = Motion.isAtLips
        // 先把到这一刻为止的补上（屏幕暗着的时候画面不一定在刷新），再告诉它是贴上了还是拿开了
        tick(.now, stage: scene.stage)
        scene.lips(near: near, tuning: store.recipe)
    }

    /// 手机现在歪了多少（弧度，见 Motion.tilt）。开着「减弱动态效果」的不跟；云端截图可以当启动参数给一个假的。
    private var tiltNow: Double {
        if PreviewScreen.requested != nil {
            // 启动参数里给的是度数；写不了负号，过了 180 算往左（325 就是左边低 35 度）
            let degrees = UserDefaults.standard.double(forKey: AppSettings.previewTilt)
            return (degrees > 180 ? degrees - 360 : degrees) * .pi / 180
        }
        return reduceMotion ? 0 : Motion.tilt()
    }

    /// 一秒三十下的节拍。
    private func beat() {
        Sounds.ambience(isVisible ? store.place : nil, seconds: 1.0 / 30)
        // 画面停着的时候（暗处、没东西在动）手机歪了：告诉 RitualScene 一声，它会让画面再动起来
        // （塑料打火机里的液体要跟着流）。画面在动的时候每一帧的 tick 自己会说
        if isVisible, scenePhase == .active {
            let tilt = tiltNow
            if abs(tilt - scene.tiltTarget) > 0.012 {
                scene.tiltTarget = tilt
            }
        }
        // 在路上：顶上那行「离到站」一秒换一次钟点。从后台回来的头一拍差得多，马上就换
        if store.journal.activeTrip != nil, abs(Date.now.timeIntervalSince(tripNow)) >= 1 {
            tripNow = .now
        }
        // 这一程到点了：手上没有点着的烟的时候，把到站的卡片拿出来
        if isVisible, !showsArrival, !showsTrip, scene.phase == .ready,
           let trip = store.journal.activeTrip, trip.hasArrived(at: .now) {
            if trip.isStale(at: .now) {
                // 到站好几个小时了才回来：人早就下车了，这一程悄悄记完，不再说「下车后的第一根」
                store.endTrip()
            } else {
                showsArrival = true
            }
        }
        // 抽着、手指没按着屏幕（刚抬起来也不算）：留意手机有没有贴到嘴边
        if isVisible, scenePhase == .active, scene.phase == .smoking, !isTouching, Date.now >= lipsResumeAt {
            Motion.watchLips(true)
        }
        // 贴在嘴边吸着：画面可能没在刷新，靠这里往前算（吸气的声音和震动才会越来越重）
        if scene.isAtLips {
            tick(.now, stage: scene.stage)
        }
    }

    /// 回答了（或者跳过）「现在还想抽吗」：记一次忍住了，换一根新的。
    private func record(_ craving: Craving?) {
        store.addVirtualSmoke(craving: craving, oddity: scene.oddity, note: note, date: finishedAt)
        scene.reset(tuning: store.recipe)
        sightings = .none
        discovery = nil
    }

    /// 画面出现时：没点着的那一根照现在的配方换一根（调参面板里可能刚改过）。
    /// 云端截图、录视频的话直接摆到要看的那一步（见 AppInfo.swift 的 PreviewScreen）。
    private func prepare(stage: Stage) {
        let tuning = store.recipe
        scene.stage = stage
        if scene.phase == .ready {
            scene.reset(tuning: tuning)
        }
        guard !didPrepare else { return }
        didPrepare = true
        if PreviewScreen.requested == nil {
            // 上次把烟拖到哪了，还摆在那
            savedPlace = Store.savedCigarettePlace()
            scene.placeCigarette(savedPlace)
            // 要听吹气的话先把麦克风开了（声音会话跟着定下来），再备声音：免得声音的引擎搭两遍。
            // 声音先备好，免得第一声响的时候卡一下
            Breath.start()
            Sounds.warmUp()
        }

        switch PreviewScreen.requested {
        case .picker:
            showsPicker = true
        case .arrival:
            showsArrival = true
        case .smoking:
            // 录视频：从打开打火机开始演示，后面每一帧由 demo 接着做
            scene.setLid(open: true)
        case .lighter:
            // 打火机打着了摆在那：开盖、打着（火柴先拿出来举着再划），等火苗稳了
            var next = scene
            next.stage = stage
            var sure = tuning
            sure.igniteChance = 1
            next.setLid(open: true)
            if next.lighter.spec.ignition == .strike {
                let grab = next.lighter.grip
                next.touchBegan(at: grab)
                next.touchMoved(to: Vec(x: grab.x + 30, y: grab.y - 60), tuning: sure)
                next.touchEnded(tuning: sure)
            }
            for _ in 0..<20 {
                next.update(seconds: 1.0 / 30, tuning: sure)
            }
            next.strike(tuning: sure)
            for _ in 0..<36 {
                next.update(seconds: 1.0 / 30, tuning: sure)
            }
            _ = next.takeEvents()
            scene = next
        case .sighting:
            // 先自己抽上八秒多（停在两口之间），窗外摆上要截的那一件，当它是头一回碰上
            var next = scene
            next.stage = stage
            next.ignite(tuning: tuning)
            var step = 0
            for _ in 0..<(17 * 15) {
                RitualView.demo(&next, step: &step, tuning: tuning)
                next.update(seconds: 1.0 / 30, tuning: tuning)
            }
            _ = next.takeEvents()
            scene = next
            let kind = Sighting(rawValue: UserDefaults.standard.string(forKey: "sighting") ?? "") ?? .cat
            // 「-sightingSeed 1」换一种摆法：编号 3 的隧道里灯会灭，编号 2 的不会
            let seed = UserDefaults.standard.double(forKey: "sightingSeed")
            sightings = SightingPlan(slots: [SightingPlan.Slot(sighting: kind, start: 0, seed: seed > 0 ? seed : 3)])
            discovery = kind
        case .asking:
            // 先自己抽上十几秒再掐灭，停在问「现在还想抽吗」的地方
            var next = scene
            next.stage = stage
            next.ignite(tuning: tuning)
            if let kind = Oddity(rawValue: UserDefaults.standard.string(forKey: "oddity") ?? "") {
                // 「-oddity otherBreath」：这一根里出过这一样，看卡片上怎么说它
                next.oddityCue = OddityCue(kind: kind, after: 0)
            }
            var step = 0
            for _ in 0..<(16 * 30) {
                RitualView.demo(&next, step: &step, tuning: tuning)
                next.update(seconds: 1.0 / 30, tuning: tuning)
            }
            next.finish(.stub, tuning: tuning)
            for _ in 0..<(2 * 30) {
                next.update(seconds: 1.0 / 30, tuning: tuning)
            }
            _ = next.takeEvents()
            scene = next
            // 「-seen shootingStar,cat」：这一根里窗外碰上过这几样
            let seen = (UserDefaults.standard.string(forKey: "seen") ?? "").split(separator: ",")
                .compactMap { Sighting(rawValue: String($0)) }
            sightings = SightingPlan(slots: seen.enumerated().map { index, kind in
                SightingPlan.Slot(sighting: kind, start: Double(index), seed: 1)
            })
            noticed = Set(sightings.slots.map(\.start))
        case .oddity:
            // 自己抽上几秒，让要看的那一样「不对劲」出来，停在看得最清楚的那一下（tick 里不再往前走）
            var next = scene
            next.stage = stage
            let kind = Oddity(rawValue: UserDefaults.standard.string(forKey: "oddity") ?? "") ?? .hangingAsh
            next.oddityCue = OddityCue(kind: kind, after: 0, window: store.journal.resistedCount)
            if kind.comesBeforeLighting {
                // 出在打火机上的：开盖、搓一下，停在火自己着了、变了颜色的那一下
                var sure = tuning
                sure.igniteChance = 1
                next.setLid(open: true)
                RitualView.advance(&next, seconds: 0.6, tuning: sure)
                next.strike(tuning: sure)
                RitualView.advance(&next, seconds: kind == .lateFlame ? 1 : 1.6, tuning: sure)
                _ = next.takeEvents()
                scene = next
                return
            }
            next.ignite(tuning: tuning)
            // 每一样：先吸几秒、等几秒、弹不弹灰，出来以后再走几秒停下
            var inhale = 0.0, wait = 0.0, hold = 0.0
            var dropsAsh = false
            switch kind {
            case .hangingAsh:
                inhale = 2
                wait = 2.4
                dropsAsh = true
                hold = 0.75
            case .returningSmoke:
                inhale = 1.5
                wait = 2
                hold = 0.75
            case .restlessLighter:
                hold = 0.27
            case .otherBreath:
                hold = 1.3
            case .borrowedWindow:
                wait = 0.5
            case .phantomPuff:
                hold = 1.3
            case .lateFlame, .strangeFlame:
                break
            }
            if kind != .restlessLighter, kind != .otherBreath, kind != .phantomPuff {
                RitualView.advance(&next, seconds: 1, tuning: tuning)
            }
            if inhale > 0 {
                next.startInhale()
                RitualView.advance(&next, seconds: inhale, tuning: tuning)
                next.endInhale(tuning: tuning)
            }
            RitualView.advance(&next, seconds: wait, tuning: tuning)
            if dropsAsh {
                next.dropAsh()
            }
            if kind == .borrowedWindow {
                // 停在吸着气、那扇窗最亮的时候
                next.startInhale()
                RitualView.advance(&next, seconds: 1, tuning: tuning)
            }
            RitualView.advance(&next, seconds: hold, tuning: tuning)
            _ = next.takeEvents()
            scene = next
        case .blow:
            // 先放着攒一截烟灰，吸一口，再照要看的那么使劲吐出来
            var next = scene
            next.stage = stage
            next.ignite(tuning: tuning)
            RitualView.advance(&next, seconds: 16, tuning: tuning)
            let swipes = UserDefaults.standard.bool(forKey: "swipe")
            let strength = UserDefaults.standard.double(forKey: "blow")
            next.listensForBlow = !swipes
            next.startInhale()
            RitualView.advance(&next, seconds: 1.6, tuning: tuning)
            if swipes {
                next.endInhale(tuning: tuning, push: 1)
                RitualView.advance(&next, seconds: 0.55, tuning: tuning)
            } else {
                next.endInhale(tuning: tuning)
                RitualView.advance(&next, seconds: 0.3, tuning: tuning)
                next.blow = strength
                // 使劲吹的停在烟灰刚散开的时候，轻轻吹的多等一会儿，等它漫开
                RitualView.advance(&next, seconds: strength > 0.6 ? 0.5 : 1.7, tuning: tuning)
            }
            _ = next.takeEvents()
            scene = next
        default:
            break
        }
    }

    /// 往前算 seconds 秒（一步三十分之一秒）。摆云端截图的画面用。
    private static func advance(_ scene: inout RitualScene, seconds: Double, tuning: Tuning) {
        for _ in 0..<Int((seconds * 30).rounded()) {
            scene.update(seconds: 1.0 / 30, tuning: tuning)
        }
    }

    /// 云端录视频没人按：先用打火机点着（搓到打着为止，再把火苗拖到烟头下面；火柴是划着了凑过去），
    /// 然后照固定的节奏自己抽：每 4 秒吸 2 秒，中间吐一个烟圈、弹一次烟灰，抽到第 12 秒捏破爆珠；
    /// 第 8 秒多用手指从左下往右上划一道，把刚吐出来的烟搅开。
    /// step：0 还在打火，1 正拖着打火机，2 点着了，3 吐过烟圈了，4 弹过烟灰了，5 捏过爆珠了。
    private static func demo(_ scene: inout RitualScene, step: inout Int, tuning: Tuning) {
        if scene.phase == .ready {
            light(&scene, step: &step, tuning: tuning)
            return
        }
        if step < 2 {
            // 点着了：松手
            scene.touchEnded(tuning: tuning)
            step = 2
        }
        let time = scene.smokingSeconds
        let beat = time.truncatingRemainder(dividingBy: 4)
        let shouldInhale = beat >= 1 && beat < 3
        if shouldInhale, !scene.isInhaling {
            scene.startInhale()
        } else if !shouldInhale, scene.isInhaling {
            scene.endInhale(tuning: tuning)
        }
        if step == 2, time >= 4.3 {
            scene.blowRing()
            step = 3
        } else if step == 3, time >= 7.6 {
            scene.dropAsh()
            step = 4
        } else if step == 4, time >= 12 {
            scene.popCapsule()
            step = 5
        }
        // 划一道：0.7 秒里从左下划到右上
        let swipe: Double = (time - 8.2) / 0.7
        if swipe >= 0, swipe <= 1 {
            let high = scene.stage.height
            let finger = Vec(x: 50 + 290 * swipe, y: high * (0.62 - 0.24 * swipe))
            if !scene.isTouched {
                scene.touchBegan(at: finger)
            }
            scene.touchMoved(to: finger, tuning: tuning)
        } else if swipe > 1, scene.isTouched {
            scene.touchEnded(tuning: tuning)
        }
    }

    /// 演示的前一半：用打火机把烟点着。走的是跟手指一样的那几个入口。
    /// 火柴是捏着它先挪到火柴盒的擦皮上、来回划到着，再凑过去。
    private static func light(_ scene: inout RitualScene, step: inout Int, tuning: Tuning) {
        let lighter = scene.lighter
        if lighter.spec.ignition == .strike, !lighter.isLit {
            scrapeMatch(&scene, step: &step, tuning: tuning)
            return
        }
        if !lighter.isLit {
            // 盖子开了以后，上一把火星灭了就再搓一下（按一下），直到打着
            if lighter.canStrike, lighter.sparks.isEmpty, scene.time > 0.7 {
                scene.strike(tuning: tuning)
            }
            return
        }
        guard lighter.flame > (lighter.spec.ignition == .strike ? 0.5 : 0.9) else { return }
        // 让烟头落在火最好点的地方（翻盖的是火苗的半腰：火苗的根在打火机位置的左上 (−6, −56)）
        let tip = scene.tipPosition
        let heat = lighter.heatSpot(tuning: tuning)
        let dx: Double = tip.x - heat.x
        let dy: Double = tip.y - heat.y
        let distance = (dx * dx + dy * dy).squareRoot()
        // 抓着机身（翻盖的是 (x, y + 40)）：第一下要挪过 6 才算拖，后面每一帧挪一小段
        let grab = lighter.grip
        let reach: Double = step == 0 ? 7 : 4
        let share: Double = min(1, reach / max(distance, 0.001))
        if step == 0 {
            scene.touchBegan(at: grab)
            step = 1
        }
        scene.touchMoved(to: Vec(x: grab.x + dx * share, y: grab.y + dy * share), tuning: tuning)
    }

    /// 划火柴：捏住火柴，先把火柴头挪到擦皮的上头，再在擦皮上来回划，直到划着。
    private static func scrapeMatch(_ scene: inout RitualScene, step: inout Int, tuning: Tuning) {
        let lighter = scene.lighter
        guard scene.time > 0.7, lighter.canStrike, lighter.appear >= 1 else { return }
        let grab = lighter.grip
        if step == 0 {
            scene.touchBegan(at: grab)
            step = 1
        }
        let head = Vec(x: lighter.x, y: lighter.y)
        let strip = scene.strikerStrip
        let reach = lighter.spec.strikerReach - 5
        var target: Vec
        if abs(head.x - strip.x) > 1 || abs(head.y - strip.y) > reach + 1 {
            // 还没到擦皮上：往擦皮的上头走
            target = Vec(x: strip.x, y: strip.y - reach)
        } else {
            // 在擦皮上来回划
            target = Vec(x: strip.x, y: strip.y - reach * cos(scene.time * 7))
        }
        let dx: Double = target.x - head.x, dy: Double = target.y - head.y
        let distance = (dx * dx + dy * dy).squareRoot()
        let share: Double = min(1, 8 / max(distance, 0.001))
        scene.touchMoved(to: Vec(x: grab.x + dx * share, y: grab.y + dy * share), tuning: tuning)
    }
}

extension Oddity {
    /// 叫什么。出来的时候不说，抽完的卡片上、记录页里才说。
    var title: String {
        switch self {
        case .hangingAsh: tr("不肯掉的灰")
        case .returningSmoke: tr("收回去的一口烟")
        case .restlessLighter: tr("自己动的打火机")
        case .otherBreath: tr("对面的一口烟")
        case .borrowedWindow: tr("跟着你亮的窗")
        case .phantomPuff: tr("没人吸的那一口")
        case .lateFlame: tr("迟到的火")
        case .strangeFlame: tr("变了颜色的火")
        }
    }

    /// 系统图标的名字。
    var icon: String {
        switch self {
        case .hangingAsh: "pause.fill"
        case .returningSmoke: "arrow.uturn.backward"
        case .restlessLighter: "flame"
        case .otherBreath: "wind"
        case .borrowedWindow: "lightbulb.fill"
        case .phantomPuff: "person.fill.questionmark"
        case .lateFlame: "hourglass"
        case .strangeFlame: "paintpalette.fill"
        }
    }
}

extension Sighting {
    /// 见闻里的名字。
    var title: String {
        switch self {
        case .shootingStar: tr("流星")
        case .cat: tr("一只猫")
        case .nightFlight: tr("夜航的飞机")
        case .lantern: tr("孔明灯")
        case .fireworks: tr("远处的烟花")
        case .birds: tr("一群鸟")
        case .boat: tr("海上的船")
        case .lightning: tr("闪电")
        case .passingTrain: tr("对面来的车")
        case .tunnel: tr("隧道")
        case .bridge: tr("过江")
        case .storm: tr("远处的雷暴")
        case .aurora: tr("极光")
        case .sleigh: tr("雪橇")
        }
    }

    /// 见闻里的小图标。
    var icon: String {
        switch self {
        case .shootingStar: "sparkle"
        case .cat: "cat.fill"
        case .nightFlight: "airplane"
        case .lantern: "flame.fill"
        case .fireworks: "sparkles"
        case .birds: "bird.fill"
        case .boat: "sailboat.fill"
        case .lightning: "cloud.bolt.fill"
        case .passingTrain: "tram.fill"
        case .tunnel: "tram.fill.tunnel"
        case .bridge: "water.waves"
        case .storm: "cloud.bolt.rain.fill"
        case .aurora: "rainbow"
        case .sleigh: "gift.fill"
        }
    }

    /// 正碰上的时候，按钮上面那一行。
    var line: String {
        switch self {
        case .shootingStar: tr("流星——点一下，许个愿")
        case .cat: tr("一只猫从墙上走过")
        case .nightFlight: tr("一架夜航的飞机")
        case .lantern: tr("谁放了一盏孔明灯")
        case .fireworks: tr("远处在放烟花")
        case .birds: tr("一群鸟飞过去")
        case .boat: tr("海上有一条船")
        case .lightning: tr("打闪了")
        case .passingTrain: tr("对面来车了")
        case .tunnel: tr("进隧道了，玻璃上映着你的火星")
        case .bridge: tr("过江了")
        case .storm: tr("远处的云里在打闪")
        case .aurora: tr("窗外有极光")
        case .sleigh: tr("天上飞过一架雪橇——点一下")
        }
    }

    /// 点中了以后那一行（点不着的那几样用不上，跟上面一样）。
    var reactionLine: String {
        switch self {
        case .shootingStar: tr("愿望收下了")
        case .cat: tr("它回头看了你一眼")
        case .nightFlight: tr("飞机闪了闪灯")
        case .lantern: tr("灯飞得更高了")
        case .fireworks: tr("又放了一朵")
        case .birds: tr("鸟群散开了")
        case .boat: tr("船上的灯回了你一下")
        case .lightning: tr("打闪了")
        case .passingTrain, .tunnel, .bridge: line
        case .storm: tr("它又亮了一下")
        case .aurora: tr("极光亮了起来")
        case .sleigh: tr("铃铛响了，撒下来一把亮光")
        }
    }
}

extension Craving {
    /// 「现在还想抽吗」的三个回答。
    var title: String {
        switch self {
        case .gone: tr("不想了")
        case .less: tr("好一点了")
        case .same: tr("还是想")
        }
    }
}

// 画面上文字的颜色，照原型（prototype/index.html）的。
private let inkColor = Color(hex: 0xF1E8D8)
private let softInkColor = Color(hex: 0xCDBFA9)
private let amberColor = Color(hex: 0xE8A654)
private let hintColor = Color(hex: 0xF2DCAE)

/// 画面上的胶囊按钮，照原型的样子：半透明的深底、琥珀色的细边。
private struct StageButtonStyle: ButtonStyle {
    enum Kind {
        /// 最主要的动作（点火）：实心的琥珀色。
        case primary
        case normal
        /// 不那么显眼的（掐灭）：灰边。
        case quiet
    }

    var kind = Kind.normal
    var height: CGFloat = 50

    func makeBody(configuration: Configuration) -> some View {
        StageButtonLabel(configuration: configuration, kind: kind, height: height)
    }
}

/// 按钮能不能点要从环境里读，ButtonStyle 自己读不到，所以单独放一个视图。
private struct StageButtonLabel: View {
    let configuration: ButtonStyleConfiguration
    let kind: StageButtonStyle.Kind
    let height: CGFloat
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(.system(size: 15, weight: kind == .primary ? .semibold : .regular))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(foreground)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .background(background, in: Capsule())
            .overlay(Capsule().stroke(border, lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(isEnabled ? 1 : 0.28)
    }

    private var foreground: Color {
        switch kind {
        case .primary: Color(hex: 0x1B120A)
        case .normal: Color(hex: 0xF3E2C2)
        case .quiet: Color(hex: 0xCFC5B6)
        }
    }

    private var background: Color {
        if kind == .primary {
            return amberColor.opacity(configuration.isPressed ? 0.8 : 1)
        }
        return configuration.isPressed ? amberColor.opacity(0.25) : Color(hex: 0x160F0A).opacity(0.55)
    }

    private var border: Color {
        switch kind {
        case .primary: amberColor
        case .normal: amberColor.opacity(0.45)
        case .quiet: Color.white.opacity(0.2)
        }
    }
}

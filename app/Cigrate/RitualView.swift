import SwiftUI

/// 「抽一根」：打开打火机、搓着火、把火苗凑到烟头上 → 按住屏幕吸、松开吐 → 弹灰、吐烟圈 → 掐灭（或者烧完）
/// → 问一句「现在还想抽吗」→ 记一次忍住了。滤嘴里有爆珠的，按一下滤嘴捏破，之后的烟带薄荷色。
/// 烟可以拖着挪地方；没点着的时候右上角能换款式（LoadoutPanel）。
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
    @State private var scene = RitualScene()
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
    /// 存下来的烟的位置，跟 RitualScene 里的不一样了就再存一次。
    @State private var savedPlace = Vec(x: 0, y: 0)

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            // 画面铺满整个屏幕，包括状态栏和标签栏底下
            let full = CGSize(width: proxy.size.width + insets.leading + insets.trailing,
                              height: proxy.size.height + insets.top + insets.bottom)
            let stage = RitualView.stage(full: full, bottomInset: insets.bottom)
            ZStack {
                layers(full: full, stage: stage)
                    .ignoresSafeArea()
                hud
                if scene.phase == .done {
                    endCard
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.4), value: scene.phase == .done)
            .onAppear {
                prepare(stage: stage)
            }
            .onChange(of: store.loadout) { _, _ in
                // 换了款式：手上这一根还没点的话，马上换成新的
                if scene.phase == .ready {
                    scene.reset(tuning: store.recipe)
                }
            }
            .onDisappear {
                hush()
            }
            .onChange(of: scene.phase) { _, phase in
                if phase == .done {
                    hush()
                }
                if phase != .ready {
                    showsPicker = false
                }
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
        let isIdle = !scene.needsAnimation && PreviewScreen.requested != .smoking
        return TimelineView(.animation(minimumInterval: 1.0 / 60, paused: isIdle)) { timeline in
            let painter = ScenePainter(scene: staged(stage), tuning: store.recipe)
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
                    painter.drawInhaleRing(context)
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
        isTouching = false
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
        if !isTouching {
            isTouching = true
            // 碰了画面就把选款的面板收起来
            showsPicker = false
            scene.stage = stage
            let start = value.startLocation
            scene.touchBegan(at: Vec(x: Double(start.x) / unit, y: Double(start.y) / unit))
        }
        let now = value.location
        scene.touchMoved(to: Vec(x: Double(now.x) / unit, y: Double(now.y) / unit), tuning: store.recipe)
    }

    /// 画的时候用的那一份：带上现在的屏幕大小。
    private func staged(_ stage: Stage) -> RitualScene {
        var copy = scene
        copy.stage = stage
        return copy
    }

    // MARK: - 画面上面的文字和按钮

    private var hud: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 28) {
                Group {
                    if scene.cigarette.isLit {
                        stat(RitualView.clock(scene.smokingSeconds), tr("用时"))
                        stat(String(scene.puffs), tr("口"))
                    } else {
                        stat(String(store.journal.resistedCount(on: .now)), tr("今天忍住的次数"))
                    }
                }
                .allowsHitTesting(false)
                Spacer(minLength: 0)
                if scene.phase == .ready {
                    pickerButton
                }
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
            .padding(.bottom, 16)
            .animation(.easeInOut(duration: 0.3), value: hint == nil)
            .allowsHitTesting(false)

            controls
                .frame(height: 50)
        }
        .padding(.horizontal, 22)
        .padding(.top, 12)
        .padding(.bottom, RitualView.controlsBottom)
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

    private func stat(_ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 30, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(inkColor)
                .contentTransition(.numericText())
            Text(caption)
                .font(.footnote)
                .foregroundStyle(softInkColor)
        }
    }

    /// 按钮上面的那一行提示。
    private var hint: String? {
        if scene.phase == .ready {
            // 开着旁白的时候底下是「点火」按钮，不用教怎么用打火机
            if voiceOver { return nil }
            if !scene.lighter.wantsOpen { return tr("轻点打火机，打开盖子") }
            if !scene.lighter.isLit {
                return scene.justMissed ? tr("没打着，再搓一下") : tr("在火轮上往下搓")
            }
            return scene.cigarette.lightProgress > 0.05 ? tr("再烤一会儿") : tr("把火苗拖到烟头下面")
        }
        guard scene.phase == .smoking else { return nil }
        if scene.isInhaling {
            if scene.inhaleIsFull { return tr("吸满了，松开") }
            return tr("吸气 %@ 秒", String(format: "%.1f", scene.inhaleSeconds))
        }
        if scene.isExhaling { return tr("慢慢吐气") }
        if scene.puffs == 0 { return tr("按住屏幕吸气，松开吐气") }
        // 头几口提醒一下有爆珠；不想捏的，过几口就不提了
        if scene.cigarette.hasCapsule, !scene.cigarette.isCapsulePopped, scene.puffs <= 3 {
            return tr("按一下滤嘴，捏破爆珠")
        }
        return nil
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
        case .ready, .smoking, .ending:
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
            .disabled(scene.phase != .smoking)
        case .done:
            Color.clear
        }
    }

    /// 这一根结束以后盖在画面上的那张卡片：吸了几口、用了多久，问一句还想不想抽。
    private var endCard: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()
            Color(hex: 0x060403)
                .opacity(0.5)
                .ignoresSafeArea()
            VStack(spacing: 0) {
                Text(tr("这一根"))
                    .font(.footnote)
                    .tracking(4)
                    .foregroundStyle(amberColor)
                Text(tr("你没有真的抽"))
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(inkColor)
                    .multilineTextAlignment(.center)
                    .padding(.top, 10)
                    .padding(.bottom, 26)
                HStack(spacing: 0) {
                    endStat(String(scene.endStats?.puffs ?? 0), tr("口"))
                    endStat(RitualView.clock(scene.endStats?.seconds ?? 0), tr("用时"))
                    endStat("+1", tr("忍住"))
                }
                .padding(.vertical, 18)
                .overlay(alignment: .top) { divider }
                .overlay(alignment: .bottom) { divider }
                Text(tr("现在还想抽吗？"))
                    .font(.subheadline)
                    .foregroundStyle(hintColor)
                    .padding(.top, 26)
                    .padding(.bottom, 12)
                VStack(spacing: 10) {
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
                .padding(.top, 18)
            }
            .frame(maxWidth: 300)
            .padding(24)
        }
    }

    private func endStat(_ value: String, _ caption: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 24, weight: .semibold))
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

    /// 比如「1:05」。
    private static func clock(_ seconds: Double) -> String {
        let total = max(0, Int(seconds))
        return String(total / 60) + ":" + String(format: "%02d", total % 60)
    }

    // MARK: - 流程

    /// 每一帧：往前算一步，该震的震一下。
    private func tick(_ now: Date, stage: Stage) {
        defer { lastTick = now }
        guard let previous = lastTick else { return }
        // 切到别的 App 再回来会隔很久；跟原型一样，一步最多按 0.05 秒算
        let seconds = min(now.timeIntervalSince(previous), 0.05)
        guard seconds > 0 else { return }

        let tuning = store.recipe
        var next = scene
        next.stage = stage
        if PreviewScreen.requested == .smoking {
            RitualView.demo(&next, step: &demoStep, tuning: tuning)
        }
        next.update(seconds: seconds, tuning: tuning)
        let events = next.takeEvents()
        // 烟丝烧着的噼啪声：正在点的时候、吸的时候零星地响（原型 update 里的 SFX.crackle，一秒大概 9 下、14 下）
        let isCatching = !next.cigarette.isLit && next.cigarette.lightProgress > scene.cigarette.lightProgress
        let crackles: Double = isCatching ? 9 : (next.isInhaling ? 14 : 0)
        scene = next
        for event in events {
            Haptics.play(event)
            Sounds.play(event, exhale: next.exhaleDuration)
        }
        if crackles > 0, Double.random(in: 0..<1) < seconds * crackles {
            Sounds.crackle()
            Haptics.crackle()
        }
        // 吸气的气流声和那一阵震动：按住的时候一直有，越吸越重
        Sounds.breathe(next.isInhaling, seconds: seconds)
        Haptics.breathe(next.isInhaling, level: next.inhaleSeconds / max(tuning.inhaleMax, 0.1))
    }

    /// 吸气的声音和震动马上停（这一根抽完了、切到别的页了：每一帧的 tick 不一定还在跑）。
    private func hush() {
        Sounds.silence()
        Haptics.breathe(false, level: 0)
    }

    /// 回答了（或者跳过）「现在还想抽吗」：记一次忍住了，换一根新的。
    private func record(_ craving: Craving?) {
        store.addVirtualSmoke(craving: craving)
        scene.reset(tuning: store.recipe)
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
            // 声音先备好，免得第一声响的时候卡一下
            Sounds.warmUp()
        }

        switch PreviewScreen.requested {
        case .picker:
            showsPicker = true
        case .smoking:
            // 录视频：从打开打火机开始演示，后面每一帧由 demo 接着做
            scene.setLid(open: true)
        case .asking:
            // 先自己抽上十几秒再掐灭，停在问「现在还想抽吗」的地方
            var next = scene
            next.stage = stage
            next.ignite(tuning: tuning)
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
        default:
            break
        }
    }

    /// 云端录视频没人按：先用打火机点着（搓到打着为止，再把火苗拖到烟头下面），
    /// 然后照固定的节奏自己抽：每 4 秒吸 2 秒，中间吐一个烟圈、弹一次烟灰，抽到第 12 秒捏破爆珠。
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
    }

    /// 演示的前一半：用打火机把烟点着。走的是跟手指一样的那几个入口。
    private static func light(_ scene: inout RitualScene, step: inout Int, tuning: Tuning) {
        let lighter = scene.lighter
        if !lighter.isLit {
            // 盖子开了以后，上一把火星灭了就再搓一下，直到打着
            if lighter.canStrike, lighter.sparks.isEmpty, scene.time > 0.7 {
                scene.strike(tuning: tuning)
            }
            return
        }
        guard lighter.flame > 0.9 else { return }
        // 火苗的根在打火机位置的左上 (−6, −56)，要让烟头落在火苗的半腰
        let tip = scene.tipPosition
        let dx: Double = tip.x + 6 - lighter.x
        let dy: Double = tip.y + 56 + tuning.flameHeight * 0.5 - lighter.y
        let distance = (dx * dx + dy * dy).squareRoot()
        // 抓着机身：第一下要挪过 6 才算拖，后面每一帧挪一小段
        let grab = Vec(x: lighter.x, y: lighter.y + 40)
        let reach: Double = step == 0 ? 7 : 4
        let share: Double = min(1, reach / max(distance, 0.001))
        if step == 0 {
            scene.touchBegan(at: grab)
            step = 1
        }
        scene.touchMoved(to: Vec(x: grab.x + dx * share, y: grab.y + dy * share), tuning: tuning)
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

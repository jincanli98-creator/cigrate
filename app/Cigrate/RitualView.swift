import SwiftUI

/// 「抽一根」：点火 → 按住屏幕吸、松开吐 → 弹灰、吐烟圈 → 掐灭（或者烧完）→ 问一句「现在还想抽吗」→ 记一次忍住了。
///
/// 画面照浏览器原型（prototype/）重写：状态和每一帧的计算在 core 的 RitualScene，画法在 ScenePainter，
/// 这里只管把它们接到屏幕上：每帧算一步、把手指和按钮变成动作、放震动、最后记一笔。
/// 原型里的打火机还没搬过来，点火先是一个按钮。
struct RitualView: View {
    /// 底下那一排按钮离安全区底边多远。烟的位置跟着按钮定（见 Stage.floor）。
    private static let controlsBottom: CGFloat = 12
    /// 烟雾那一层按一半的分辨率画，再放大回去：烟本来就是糊的，看不出差别，能省下大部分绘制。
    /// （原型也是这么做的，烟雾单独画在一张小画布上。）
    private static let smokeShrink: CGFloat = 0.5

    @Environment(Store.self) private var store
    @Environment(\.displayScale) private var displayScale
    @State private var scene = RitualScene()
    @State private var lastTick: Date?
    @State private var didPrepare = false
    /// 云端录视频时自动演示到第几步了。
    @State private var demoStep = 0
    @GestureState private var isPressing = false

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
        }
    }

    /// 屏幕有多大，换成原型画面的单位（宽 390）。
    private static func stage(full: CGSize, bottomInset: CGFloat) -> Stage {
        let unit = max(Double(full.width), 1) / Stage.width
        let floor = Double(full.height - bottomInset - controlsBottom)
        return Stage(height: Double(full.height) / unit, floor: floor / unit)
    }

    // MARK: - 画面

    /// 三层画布：背景和烟、烟雾、掉下来的烟灰。点着以后每一帧往前算一步；按住就是在吸。
    private func layers(full: CGSize, stage: Stage) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !scene.needsAnimation)) { timeline in
            let painter = ScenePainter(scene: staged(stage), tuning: store.tuning)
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
        )
        .onChange(of: isPressing) { _, pressing in
            // 没在抽的时候 RitualScene 自己不理
            if pressing {
                scene.startInhale()
            } else {
                scene.endInhale(tuning: store.tuning)
            }
        }
        .accessibilityHidden(true)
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
                if scene.cigarette.isLit {
                    stat(RitualView.clock(scene.smokingSeconds), tr("用时"))
                    stat(String(scene.puffs), tr("口"))
                } else {
                    stat(String(store.journal.resistedCount(on: .now)), tr("今天忍住的次数"))
                }
                Spacer(minLength: 0)
            }
            .allowsHitTesting(false)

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
        guard scene.phase == .smoking else { return nil }
        if scene.isInhaling {
            if scene.inhaleIsFull { return tr("吸满了，松开") }
            return tr("吸气 %@ 秒", String(format: "%.1f", scene.inhaleSeconds))
        }
        if scene.isExhaling { return tr("慢慢吐气") }
        if scene.puffs == 0 { return tr("按住屏幕吸气，松开吐气") }
        return nil
    }

    @ViewBuilder
    private var controls: some View {
        switch scene.phase {
        case .ready:
            Button(tr("点火")) {
                scene.ignite(tuning: store.tuning)
            }
            .buttonStyle(StageButtonStyle(kind: .primary))
        case .smoking, .ending:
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
                    scene.finish(.stub, tuning: store.tuning)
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

        let tuning = store.tuning
        var next = scene
        next.stage = stage
        if PreviewScreen.requested == .smoking {
            RitualView.demo(&next, step: &demoStep, tuning: tuning)
        }
        next.update(seconds: seconds, tuning: tuning)
        let events = next.takeEvents()
        scene = next
        for event in events {
            Haptics.play(event)
        }
    }

    /// 回答了（或者跳过）「现在还想抽吗」：记一次忍住了，换一根新的。
    private func record(_ craving: Craving?) {
        store.addVirtualSmoke(craving: craving)
        scene.reset(tuning: store.tuning)
    }

    /// 画面出现时：没点着的那一根照现在的配方换一根（调参面板里可能刚改过）。
    /// 云端截图、录视频的话直接摆到要看的那一步（见 AppInfo.swift 的 PreviewScreen）。
    private func prepare(stage: Stage) {
        let tuning = store.tuning
        if scene.phase == .ready {
            scene.reset(tuning: tuning)
        }
        guard !didPrepare else { return }
        didPrepare = true

        switch PreviewScreen.requested {
        case .smoking:
            scene.ignite(tuning: tuning)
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

    /// 云端录视频没人按：照固定的节奏自己抽。每 4 秒吸 2 秒，中间吐一个烟圈、弹一次烟灰。
    private static func demo(_ scene: inout RitualScene, step: inout Int, tuning: Tuning) {
        let time = scene.smokingSeconds
        let beat = time.truncatingRemainder(dividingBy: 4)
        let shouldInhale = beat >= 1 && beat < 3
        if shouldInhale, !scene.isInhaling {
            scene.startInhale()
        } else if !shouldInhale, scene.isInhaling {
            scene.endInhale(tuning: tuning)
        }
        if step == 0, time >= 4.3 {
            scene.blowRing()
            step = 1
        } else if step == 1, time >= 7.6 {
            scene.dropAsh()
            step = 2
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

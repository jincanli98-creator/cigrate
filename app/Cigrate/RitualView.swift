import SwiftUI
import UIKit

/// 「窗边」：屏幕底边就是嘴，手里一根烟，眼前一扇窗。按住点上、按住吸，松手吐，点一下弹灰，划过去搅烟，越抽越短；
/// 抽完烟收下去，镜头推到城里，一扇窗为这一次亮起来，再轻轻问一句「现在还想抽吗」，记一次忍住了。
/// 也可以用身体来抽：吸完对着手机吹气把烟吐出来（Breath，要麦克风），手机顶部贴近嘴边就是吸、甩一下弹烟灰（Motion）。
///
/// 画面在 CloseRenderer（Metal），一根烟的状态在 core 的 CloseScene，接到一起在 CloseModel；
/// 这里只有画面上面的那点字：一行会淡掉的话，四个角上的小字，抽完的卡片，选款的面板。
/// 2026-12-29 重做的：早先烟和打火机整个摆在画面里，周围全是计时、口数、进度、提示和按钮，用户说「很一般」。
struct RitualView: View {
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var model = CloseModel()
    /// 开头那一页还盖在上面（第一次打开）。
    var isCovered = false
    /// 去「记录」、去「设置」：这一页上没有标签栏，靠角上的小字过去。
    let go: (RootTab) -> Void

    var body: some View {
        @Bindable var model = model
        GeometryReader { proxy in
            let screen = Screen(proxy)
            ZStack {
                Color.black
                CloseView(model: model)
                    .accessibilityHidden(true)
                if store.isOnTrip {
                    // 在路上：屏幕压暗一点，旁边的人不那么容易看见
                    Color.black.opacity(0.18)
                        .allowsHitTesting(false)
                }
                onScreen(screen)
                    .opacity(model.isDark ? 0.4 : 1)
                    .animation(.easeInOut(duration: 0.25), value: model.isDark)
                if model.isCardDue, let ending = model.ending {
                    EndCard(ending: ending, reason: store.journal.reason, screen: screen) { model.record($0) }
                        .transition(.opacity)
                }
                if model.isPicking {
                    LoadoutPanel(model: model, screen: screen)
                        .transition(.move(edge: .bottom))
                }
                if model.showsArrival, let trip = store.journal.activeTrip {
                    ArrivalCard(trip: trip, resisted: store.journal.resistedCount(during: trip, now: .now)) {
                        store.endTrip()
                        model.showsArrival = false
                    }
                    .transition(.opacity)
                }
            }
            .frame(width: screen.size.width, height: screen.size.height)
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.9), value: model.isCardDue)
            .animation(.easeInOut(duration: 0.4), value: model.showsArrival)
            .animation(.easeOut(duration: 0.35), value: model.isPicking)
        }
        .ignoresSafeArea(.keyboard)
        .toolbar(.hidden, for: .tabBar)
        .persistentSystemOverlays(.hidden)
        .sheet(isPresented: $model.showsTrip) {
            TripSheet {
                model.showsArrival = true
            }
        }
        .onChange(of: reduceMotion, initial: true) { _, calm in model.setCalm(calm) }
        .onChange(of: voiceOver, initial: true) { _, on in model.voiceOver = on }
        .onChange(of: isCovered, initial: true) { _, covered in model.cover(covered) }
        .onAppear { model.appear(store) }
        .onDisappear { model.disappear() }
        .onChange(of: scenePhase) { _, phase in model.turn(active: phase == .active) }
        // 选着高铁的窗又真的上了高铁：窗外没换，安静的玩法要跟着开
        .onChange(of: [store.place.rawValue, store.isOnTrip ? "trip" : ""]) { _, _ in model.moved() }
        .onChange(of: store.kit) { _, kit in model.wear(kit) }
        .onChange(of: model.line) { _, line in
            // 开着旁白的，那一行字念出来
            if voiceOver, let words = words(line) {
                AccessibilityNotification.Announcement(words.title).post()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.proximityStateDidChangeNotification)) { _ in
            model.lipsChanged()
        }
    }

    // MARK: - 画面上的字

    @ViewBuilder
    private func onScreen(_ screen: Screen) -> some View {
        overShade(screen)
        line(screen)
        top(screen)
        bottom(screen)
        if model.isBroken {
            Text(tr("这台手机画不出这扇窗。"))
                .font(Theme.serif(17, .regular))
                .foregroundStyle(Ink.line.opacity(0.8))
        }
    }

    /// 收尾的时候画面是城，那两行字常常压在亮着窗的楼上：顶上先压暗一截，新亮的那扇窗在它底下。
    private func overShade(_ screen: Screen) -> some View {
        LinearGradient(stops: [.init(color: .black.opacity(0.62), location: 0), .init(color: .black.opacity(0.52), location: 0.5),
                               .init(color: .black.opacity(0.2), location: 0.78), .init(color: .clear, location: 1)],
                       startPoint: .top, endPoint: .bottom)
            .frame(height: screen.size.height * 0.31)
            .frame(maxHeight: .infinity, alignment: .top)
            .opacity(model.line == .over ? 1 : 0)
            .animation(.easeInOut(duration: 0.9), value: model.line == .over)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// 那一行字：离顶上七分之一的地方，说完就淡掉。
    private func line(_ screen: Screen) -> some View {
        ZStack(alignment: .top) {
            if let words = words(model.line) {
                VStack(spacing: 8) {
                    Text(words.title)
                        .font(Theme.serif(19, .regular))
                        .tracking(Ink.tracking(19, 0.16))
                        .foregroundStyle(Ink.line.opacity(0.88))
                    if let small = words.small {
                        Text(small)
                            .font(Theme.serif(15, .regular))
                            .tracking(Ink.tracking(15, 0.12))
                            .foregroundStyle(Ink.line.opacity(0.8))
                    }
                }
                .lineSpacing(6)
                .multilineTextAlignment(.center)
                .shadow(color: .black.opacity(model.line == .over ? 0.9 : 0), radius: 3)
                .shadow(color: .black.opacity(0.7), radius: 9)
                .id(model.line)
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.9), value: model.line)
        .padding(.horizontal, 34)
        .padding(.top, max(screen.size.height * 0.135, screen.top + 46) + (isOnTheWay ? 26 : 0))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(false)
        .accessibilityHidden(voiceOver)
    }

    private struct Words {
        var title: String
        var small: String?
    }

    private func words(_ line: CloseModel.Line) -> Words? {
        switch line {
        case .none: nil
        case .hint(let hint): words(hint).map { Words(title: $0) }
        case .new(let kind): Words(title: tr("新的见闻 · %@", kind.title))
        case .sighting(let kind): Words(title: kind.line)
        case .reaction(let kind): Words(title: kind.reactionLine)
        case .dark: Words(title: tr("车厢的灯灭了，只剩你手里这一点光"))
        case .tip(let tip): Words(title: tip.title)
        case .craving(let isPast):
            Words(title: isPast ? tr("三分钟了，这一阵多半已经过去") : tr("一阵烟瘾通常几分钟就过去"))
        case .over: Words(title: tr("这一阵，过去了"), small: model.ending.map { windowLine($0) })
        }
    }

    private func words(_ hint: CloseScene.Hint) -> String? {
        switch hint {
        case .none: nil
        case .light: tr("按住，点上")
        case .draw: Breath.isListening ? tr("按住吸，松手，再吹出来") : tr("按住吸，松手吐")
        case .ash: tr("点一下，弹灰")
        case .blow: tr("对着手机吹，把烟吐出来")
        case .tap: tr("没听到。再吹一口，或者点一下")
        case .capsule: tr("点一下滤嘴，捏破爆珠")
        }
    }

    /// 城里亮了一扇窗的那句话。圣诞那几天亮的是彩色的，平安夜、圣诞节当天单说一声。
    private func windowLine(_ ending: CloseModel.Ending) -> String {
        guard Christmas.isOn(ending.date), ending.window < MyWindows.count else { return tr("城里亮了一扇窗，是你的") }
        switch Christmas.feast(on: ending.date) {
        case .eve: return tr("平安夜，城里亮了一扇窗，是你的")
        case .day: return tr("圣诞节，城里亮了一扇窗，是你的")
        case nil: return tr("城里亮了一扇彩色的窗，是你的")
        }
    }

    private var isOnTheWay: Bool {
        store.journal.activeTrip != nil && model.phase != .ending
    }

    // MARK: - 角上的小字

    /// 没点着的时候，顶上四个小字：记录、设置，出发、换一款。点着就淡掉。在路上的，底下一行离到站还有多久。
    private func top(_ screen: Screen) -> some View {
        let isQuiet = model.phase == .waiting && !model.isTouched && !model.isPicking && !model.showsArrival
        let isOut = isQuiet || model.isBroken
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button(tr("记录")) { go(.stats) }
                Button(tr("设置")) { go(.settings) }
                Spacer(minLength: 0)
                if store.journal.activeTrip == nil {
                    Button(tr("出发")) { model.showsTrip = true }
                }
                Button(tr("换一款")) { model.isPicking = true }
            }
            .buttonStyle(CornerButtonStyle())
            .opacity(isOut ? 1 : 0)
            .allowsHitTesting(isOut)
            .accessibilityHidden(!isOut)
            if let trip = store.journal.activeTrip, isOnTheWay {
                tripLine(trip, isOut: isOut)
            }
        }
        .animation(.easeInOut(duration: isOut ? 0.8 : 0.4), value: isOut)
        .padding(.horizontal, 10)
        .padding(.top, max(screen.top, 14))
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// 在路上：离到站还有多久。没点着的时候点它，打开这一程的面板。
    /// 到站的钟点是记下来的，剩多久照现在的钟点算（model.now）：App 退出去再回来，中间过的时间照算。
    private func tripLine(_ trip: Trip, isOut: Bool) -> some View {
        let now = model.now
        return Button {
            model.showsTrip = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: trip.kind.icon)
                    .font(.system(size: 11))
                    .foregroundStyle(Ink.amber.opacity(0.9))
                if trip.hasArrived(at: now) {
                    Text(tr("到站了"))
                } else {
                    Text(tr("离到站"))
                    Text(TripSheet.span(trip.remaining(at: now)))
                        .monospacedDigit()
                }
            }
            .font(Theme.serif(13, .regular))
            .tracking(Ink.tracking(13, 0.08))
            .foregroundStyle(Ink.line.opacity(isOut ? 0.72 : 0.42))
            .shadow(color: .black.opacity(0.7), radius: 8)
            .frame(minWidth: 120, minHeight: 34)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isOut)
        .opacity(model.isPicking ? 0 : 1)
        .accessibilityElement(children: .combine)
    }

    /// 点着以后，底下两个角：左边「掐灭」，右边「烟圈」（麦克风还没问过的，上面多一个「用嘴吹」）。按着的时候都淡掉。
    private func bottom(_ screen: Screen) -> some View {
        let isIdle = model.phase == .smoking && !model.isTouched
        let asksForMic = isIdle && model.micAccess == .unknown && Breath.isWanted && !store.isOnTrip
        return HStack(alignment: .bottom, spacing: 0) {
            corner(tr("掐灭"), isOut: isIdle && model.canStub) { model.stub() }
            Spacer(minLength: 0)
            if voiceOver, model.phase == .waiting || model.phase == .smoking, !model.isPicking {
                // 按住不放、松手吐，开着旁白不好做，换成一个按钮
                Button(model.phase == .waiting ? tr("点火") : tr("吸一口")) { model.act() }
                    .buttonStyle(StageButtonStyle(kind: .primary))
                    .frame(maxWidth: 150)
                Spacer(minLength: 0)
            }
            VStack(alignment: .trailing, spacing: 0) {
                corner(tr("用嘴吹"), isOut: asksForMic) { model.askToListen() }
                corner(tr("烟圈"), isOut: isIdle && model.canRing) { model.ring() }
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, max(screen.bottom - 12, 12))
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    private func corner(_ title: String, isOut: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(CornerButtonStyle())
            .opacity(isOut ? 1 : 0)
            .allowsHitTesting(isOut)
            .accessibilityHidden(!isOut)
            .animation(.easeInOut(duration: isOut ? 0.8 : 0.3), value: isOut)
    }
}

/// 整个屏幕多大，顶上、底下各让开多少（灵动岛、那条横杠）。画面铺满屏幕，字自己让开。
struct Screen {
    let size: CGSize
    let top: CGFloat
    let bottom: CGFloat

    init(_ proxy: GeometryProxy) {
        let insets = proxy.safeAreaInsets
        size = CGSize(width: proxy.size.width + insets.leading + insets.trailing,
                      height: proxy.size.height + insets.top + insets.bottom)
        top = insets.top
        bottom = insets.bottom
    }
}

/// 抽完以后，从底下淡出来的那几行：几点抽完的、在哪，几口、多久、什么风、窗外碰上了什么、哪里不对劲（SmokeNoteRows），
/// 开头写的那句为什么想少抽，问一句还想不想抽。上面就是真的那座城，新亮的那扇窗停在字的上头（CloseScene.windowAt）。
/// 不说「你没有真的抽」、不写「+1」：是把这一根记下来，不是给人打分。
private struct EndCard: View {
    let ending: CloseModel.Ending
    let reason: String?
    let screen: Screen
    let answer: (Craving?) -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: screen.size.height * CGFloat(CloseScene.windowAt / K.height) + 44)
            // 小屏的手机、字调大了的，放不下就能往下滑：回答的按钮在最底下，不能够不着
            ViewThatFits(in: .vertical) {
                rows
                ScrollView { rows }
                    .scrollIndicators(.hidden)
            }
        }
        .frame(maxWidth: .infinity)
        .background {
            LinearGradient(stops: [.init(color: .clear, location: 0.36), .init(color: .black.opacity(0.58), location: 0.52),
                                   .init(color: .black.opacity(0.84), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
        }
    }

    private var rows: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(ending.date.formatted(.dateTime.hour().minute().locale(AppLanguage.locale)))
                    .font(Theme.serif(30))
                    .monospacedDigit()
                    .foregroundStyle(Ink.plain)
                Text(ending.date.formatted(.dateTime.month(.abbreviated).day().weekday(.abbreviated)
                    .locale(AppLanguage.locale)) + " · " + ending.place.title)
                    .font(.footnote)
                    .foregroundStyle(Ink.amber)
            }
            .padding(.bottom, 14)
            SmokeNoteRows(note: ending.note, oddity: ending.oddity)
            if let reason {
                // 开头自己写的那句「为什么想少抽」
                Text(reason)
                    .font(Theme.serif(16, .regular))
                    .italic()
                    .foregroundStyle(Ink.plain.opacity(0.9))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.top, 16)
            }
            Text(tr("现在还想抽吗？"))
                .font(Theme.serif(17, .regular))
                .tracking(Ink.tracking(17, 0.1))
                .foregroundStyle(Ink.line.opacity(0.9))
                .padding(.top, 20)
                .padding(.bottom, 12)
            HStack(spacing: 8) {
                ForEach(Craving.allCases, id: \.self) { craving in
                    Button(craving.title) { answer(craving) }
                        .buttonStyle(StageButtonStyle())
                }
            }
            Button(tr("跳过")) { answer(nil) }
                .buttonStyle(CornerButtonStyle())
                .padding(.top, 4)
        }
        .frame(maxWidth: 340)
        .padding(.horizontal, 26)
        .padding(.top, 8)
        .padding(.bottom, max(screen.bottom, 12))
    }
}

/// 这一程到站了：走了多久、路上忍住了几次，再轻轻提一句下车后的那一根。
private struct ArrivalCard: View {
    let trip: Trip
    let resisted: Int
    let done: () -> Void

    var body: some View {
        let seconds: Double = max(0, min(Date.now, trip.arrival).timeIntervalSince(trip.start))
        ZStack {
            Color.black.opacity(0.62)
            VStack(spacing: 0) {
                Text(trip.kind.title)
                    .font(.footnote)
                    .tracking(4)
                    .foregroundStyle(Ink.amber)
                Text(tr("到站了"))
                    .font(Theme.serif(28))
                    .foregroundStyle(Ink.plain)
                    .padding(.top, 10)
                    .padding(.bottom, 26)
                HStack(spacing: 0) {
                    figure(TripSheet.span(seconds), tr("这一程"))
                    figure(String(resisted), tr("忍住"))
                }
                .padding(.vertical, 18)
                .overlay(alignment: .top) { divider }
                .overlay(alignment: .bottom) { divider }
                Text(tr("下车后的第一根，也可以先点一根空的。"))
                    .font(.subheadline)
                    .foregroundStyle(Ink.soft)
                    .multilineTextAlignment(.center)
                    .padding(.top, 22)
                    .padding(.bottom, 26)
                Button(tr("好"), action: done)
                    .buttonStyle(StageButtonStyle(kind: .primary))
            }
            .frame(maxWidth: 300)
            .padding(24)
        }
    }

    private func figure(_ value: String, _ caption: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(Theme.serif(22))
                .monospacedDigit()
                .foregroundStyle(Ink.plain)
            Text(caption)
                .font(.caption)
                .foregroundStyle(Ink.soft)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.14))
            .frame(height: 1)
    }
}

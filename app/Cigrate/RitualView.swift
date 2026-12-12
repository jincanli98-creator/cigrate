import SwiftUI

/// 「抽一根」：点火 → 按住吸 → 弹灰 → 掐灭（或者烧完）→ 问一句「现在还想抽吗」→ 记一次忍住了。
///
/// 现在的画面是占位的（几个色块），只为了把整个流程跑通。正式的烟、火、烟雾、打火机
/// 等浏览器原型（prototype/）定下来以后照着重画：换掉 CigaretteCanvas，流程和记录不用动。
/// 烧得多快这些数值都在 Tuning 里（跟原型的参数同名），画面只管照 Cigarette 的几个数去画。
struct RitualView: View {
    private enum Phase {
        case ready, smoking, asking
    }

    @Environment(Store.self) private var store
    @State private var phase = Phase.ready
    @State private var cigarette = Cigarette()
    @State private var inhaling = false
    @State private var lastTick: Date?

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 24) {
                header
                Spacer()
                stage
                Text(tr("按住烟，吸一口"))
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                    .opacity(phase == .smoking ? 1 : 0)
                Spacer()
                controls
            }
            .padding(24)
        }
        .onAppear(perform: applyPreview)
    }

    private var header: some View {
        VStack(spacing: 4) {
            Text(String(store.journal.resistedCount(on: .now)))
                .font(.system(size: 56, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.text)
                .contentTransition(.numericText())
            Text(tr("今天忍住的次数"))
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
        }
        .padding(.top, 24)
    }

    /// 烟。点着以后每一帧往前算一步；按住就是在吸。
    private var stage: some View {
        TimelineView(.animation(paused: phase != .smoking)) { timeline in
            CigaretteCanvas(cigarette: cigarette)
                .onChange(of: timeline.date) { _, now in
                    tick(now)
                }
        }
        .frame(height: 140)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if phase == .smoking { inhaling = true }
                }
                .onEnded { _ in
                    inhaling = false
                }
        )
    }

    @ViewBuilder
    private var controls: some View {
        switch phase {
        case .ready:
            Button(tr("点火"), action: light)
                .buttonStyle(EmberButtonStyle())
        case .smoking:
            HStack(spacing: 12) {
                Button(tr("弹灰"), action: flick)
                    .buttonStyle(OutlineButtonStyle())
                Button(tr("掐灭"), action: end)
                    .buttonStyle(OutlineButtonStyle())
            }
        case .asking:
            VStack(spacing: 12) {
                Text(tr("现在还想抽吗？"))
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.text)
                ForEach(Craving.allCases, id: \.self) { craving in
                    Button(craving.title) { finish(craving) }
                        .buttonStyle(OutlineButtonStyle())
                }
                Button(tr("跳过")) { finish(nil) }
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                    .padding(.top, 4)
            }
        }
    }

    // MARK: - 流程

    private func light() {
        cigarette = Cigarette()
        cigarette.light(tuning: store.tuning)
        lastTick = nil
        phase = .smoking
        Haptics.ignite()
    }

    private func tick(_ now: Date) {
        defer { lastTick = now }
        guard phase == .smoking, let previous = lastTick else { return }
        if PreviewScreen.requested == .smoking {
            // 云端录视频：没人按，自己吸两秒、停两秒
            inhaling = Int(now.timeIntervalSinceReferenceDate) % 4 < 2
        }
        // 切到别的 App 再回来会隔很久，一步最多按 0.1 秒算
        let seconds = min(now.timeIntervalSince(previous), 0.1)
        if cigarette.step(seconds: seconds, inhaling: inhaling, tuning: store.tuning) > 0 {
            Haptics.ashFell()
        }
        if cigarette.isBurnedOut {
            end()
        }
    }

    private func flick() {
        if cigarette.flickAsh() > 0 {
            Haptics.flick()
        }
    }

    /// 掐灭或者烧完了：这一根结束，问一句还想不想抽。
    private func end() {
        cigarette.stubOut()
        inhaling = false
        phase = .asking
        Haptics.stubOut()
    }

    private func finish(_ craving: Craving?) {
        withAnimation {
            store.addVirtualSmoke(craving: craving)
        }
        cigarette = Cigarette()
        phase = .ready
    }

    /// 云端截图、录视频时直接摆到要看的那一步（见 AppInfo.swift 的 PreviewScreen）。
    private func applyPreview() {
        switch PreviewScreen.requested {
        case .smoking:
            light()
        case .asking:
            light()
            cigarette.step(seconds: 20, inhaling: true, tuning: store.tuning)
            end()
        default:
            break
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

private let filterColor = Color(hex: 0xC98A4B)
private let paperColor = Color(hex: 0xEDEAE2)
private let ashColor = Color(hex: 0x6F6F73)

/// 占位的画法：一根横着的烟，滤嘴在左，从右往左烧；右端是烟灰和火头。
private struct CigaretteCanvas: View {
    let cigarette: Cigarette

    var body: some View {
        // 画的时候只用这一份数值
        let state = cigarette
        Canvas { context, size in
            let thickness = min(size.height, 26)
            let top = (size.height - thickness) / 2
            let left = size.width * 0.1
            // 整根烟占画面宽度的八成；scale 把 Cigarette 里的长度换成画面上的点
            let scale = size.width * 0.8 / (Cigarette.filterLength + Cigarette.tobaccoLength)
            let filterWidth = Cigarette.filterLength * scale
            let paperWidth = (Cigarette.tobaccoLength - state.burn) * scale
            let ashWidth = state.ashLength * scale
            let tip = left + filterWidth + paperWidth

            context.fill(Path(CGRect(x: left, y: top, width: filterWidth, height: thickness)),
                         with: .color(filterColor))
            context.fill(Path(CGRect(x: left + filterWidth, y: top, width: paperWidth, height: thickness)),
                         with: .color(paperColor))
            context.fill(Path(CGRect(x: tip, y: top, width: ashWidth, height: thickness)),
                         with: .color(ashColor))

            guard state.isLit else { return }
            // 火头：一条亮边加一圈光晕，吸的时候更亮、更大
            let glow = min(state.glow, 1)
            let halo = thickness * (1 + glow * 2)
            context.fill(Path(ellipseIn: CGRect(x: tip - halo / 2, y: size.height / 2 - halo / 2,
                                                width: halo, height: halo)),
                         with: .color(Theme.ember.opacity(0.3 * glow)))
            context.fill(Path(CGRect(x: tip - 3, y: top, width: 6, height: thickness)),
                         with: .color(Theme.ember.opacity(0.4 + 0.6 * glow)))
        }
        .accessibilityHidden(true)
    }
}

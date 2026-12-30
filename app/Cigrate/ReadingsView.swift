import SwiftUI
import UIKit

/// 「读数」：只有测试版有（设置 → 测试版）。这台手机现在觉得出什么、「窗边」的画面跟不跟得上，都摆在一屏里，截一张图就够看。
/// 早先只有甩的那一下有数（量的是去掉了重力以后的），放着不动全是 0，用户说「比如重力，我只有甩它才有数值」。
/// 现在受的力一直有（放着不动正好是 1），甩得最猛的一下留着不掉，再加上前后仰、贴近嘴边、闪光灯、手机热不热。
struct ReadingsView: View {
    @Environment(Store.self) private var store
    @State private var gauge = Gauge()

    var body: some View {
        PageFrame(scenery: store.journal.scenery(place: .rooftop, now: .now), shade: 0.2, isScrolled: false) { space in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    pull
                    group(tr("手上的动作")) {
                        row(tr("左右歪了多少"), degrees(gauge.now?.tilt))
                        PageRule()
                        row(tr("前后仰了多少"), degrees(gauge.now?.lean))
                        PageRule()
                        row(tr("认出甩了几下"), String(gauge.flicks))
                        PageRule()
                        row(tr("贴近过几次"), gauge.isNear ? tr("正贴着") : String(gauge.nears))
                    }
                    flash
                    group(tr("上一回在窗边"), note: tr("一帧超过 14 毫秒，手机会自己画得粗一点。")) {
                        row(tr("画一帧"), milliseconds(CloseModel.lastCost))
                        PageRule()
                        row(tr("最慢的一帧"), milliseconds(CloseModel.lastSlowest))
                        PageRule()
                        row(tr("一秒画几张"), CloseModel.lastRate > 0 ? number(CloseModel.lastRate, 0) : "—")
                        PageRule()
                        row(tr("画了几成清楚"), CloseModel.lastCost > 0 ? number(CloseModel.lastClarity * 100, 0) + "%" : "—")
                        PageRule()
                        row(tr("手机热不热"), Self.warmth(gauge.heat))
                    }
                }
                .padding(.horizontal, PageLook.side)
                .padding(.top, space.top + 6)
                .padding(.bottom, space.bottomRoom)
            }
            .scrollIndicators(.hidden)
        }
        .navigationTitle(tr("读数"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .task { await gauge.watch() }
        .onDisappear { gauge.stop() }
    }

    // MARK: - 重力

    /// 一颗小球落在一个圈里：重力往哪拉，它就滚到哪边（竖直拿着在最底下，平放着在正中）；甩一下它跟着跳。
    /// 旁边是这会儿受的力，和甩得最猛的那一下。
    private var pull: some View {
        HStack(spacing: 20) {
            Bowl(at: gauge.now?.pull ?? .zero, isLive: gauge.now != nil)
                .frame(width: 128, height: 128)
            VStack(alignment: .leading, spacing: 4) {
                PageLabel(tr("手机受的力"))
                Text(gauge.now.map { number($0.force, 2) } ?? "—")
                    .font(Theme.serif(46, .regular))
                    .monospacedDigit()
                    .foregroundStyle(PageLook.glow)
                PageNote(tr("重力的几倍。放着不动就是 1。"))
                HStack(spacing: 10) {
                    Text(tr("最猛的一下 %@", number(gauge.peak, 1)))
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(PageLook.ink)
                    Button(tr("清零")) { gauge.reset() }
                        .font(.subheadline)
                        .foregroundStyle(PageLook.gold)
                }
                .padding(.top, 8)
                PageNote(tr("手给的劲过了 %@，算甩了一下。", number(CloseModel.flickForce, 1)))
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GlassPane(radius: 26))
    }

    // MARK: - 闪光灯

    private var flash: some View {
        group(tr("闪光灯")) {
            HStack {
                Text(gauge.canFlash ? tr("能用") : tr("这会儿用不了"))
                    .foregroundStyle(PageLook.ink)
                Spacer(minLength: 8)
                Button(tr("闪一下")) { Flashlight.tryOut() }
                    .foregroundStyle(PageLook.gold)
                    .disabled(!gauge.canFlash)
            }
            .frame(minHeight: 44)
        }
    }

    // MARK: - 一行一行

    private func group(_ title: String, note: String? = nil, @ViewBuilder rows: () -> some View) -> some View {
        SettingsGroup(title: title, note: note, content: rows)
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(PageLook.dim)
            Spacer(minLength: 8)
            Text(value)
                .monospacedDigit()
                .foregroundStyle(PageLook.ink)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    private func number(_ value: Double, _ places: Int) -> String {
        value.formatted(.number.precision(.fractionLength(places)))
    }

    private func degrees(_ value: Double?) -> String {
        value.map { number($0, 1) + "°" } ?? "—"
    }

    private func milliseconds(_ seconds: Double) -> String {
        seconds > 0 ? tr("%@ 毫秒", number(seconds * 1000, 1)) : "—"
    }

    private static func warmth(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .fair: tr("有一点热")
        case .serious: tr("热了")
        case .critical: tr("很热")
        default: tr("不热")
        }
    }
}

/// 那只碗：两圈细线，一颗亮着的小球。
private struct Bowl: View {
    let at: CGPoint
    let isLive: Bool

    var body: some View {
        GeometryReader { proxy in
            let r: CGFloat = min(proxy.size.width, proxy.size.height) / 2, ball: CGFloat = 20
            // 甩得猛的时候别滚到圈外面去
            let far: CGFloat = max(1, hypot(at.x, at.y))
            ZStack {
                Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                Circle().strokeBorder(Color.white.opacity(0.08), lineWidth: 1).padding(r * 0.5)
                if isLive {
                    Circle()
                        .fill(PageLook.glow)
                        .frame(width: ball, height: ball)
                        .shadow(color: PageLook.gold.opacity(0.9), radius: 12)
                        .offset(x: at.x / far * (r - ball * 0.8), y: at.y / far * (r - ball * 0.8))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// 一眼一眼看着传感器：这会儿受的力、歪了多少；甩得最猛的一下、认出甩了几下、贴近过几次，都留着。
@MainActor
@Observable
private final class Gauge {
    private(set) var now: Motion.Reading?
    private(set) var peak = 0.0
    private(set) var flicks = 0
    private(set) var isNear = false
    private(set) var nears = 0
    private(set) var canFlash = false
    private(set) var heat = ProcessInfo.ThermalState.nominal

    /// 这一页露着的时候一直看，一秒六十次：甩的那一下很短，看得稀了会漏掉最猛的那一刻。
    func watch() async {
        guard PreviewScreen.requested == nil else {
            // 云端截图：模拟器里没有传感器，摆几个示例的数
            now = Motion.Reading(force: 1.02, push: 0.03, tilt: -11.7, lean: 34.2, pull: CGPoint(x: -0.17, y: 0.81))
            peak = 2.4
            flicks = 2
            nears = 1
            canFlash = true
            return
        }
        // 平时只在「窗边」露着的时候开
        Motion.start(always: true)
        Motion.watchLips(true)
        canFlash = Flashlight.isAvailable
        while !Task.isCancelled {
            look()
            try? await Task.sleep(for: .milliseconds(16))
        }
    }

    private func look() {
        now = Motion.reading()
        if let now {
            peak = max(peak, now.push)
        }
        if Motion.takeFlick(force: CloseModel.flickForce) {
            flicks += 1
        }
        let near = Motion.isAtLips
        if near != isNear {
            isNear = near
            if near {
                nears += 1
            }
        }
        let warm = ProcessInfo.processInfo.thermalState
        if warm != heat {
            heat = warm
        }
    }

    func reset() {
        peak = 0
        flicks = 0
        nears = 0
    }

    func stop() {
        Motion.stop()
        Flashlight.off()
    }
}

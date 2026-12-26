import SwiftUI
import UIKit

/// 调参面板，只有测试版有（设置 → 测试版）。
/// 手感要在真机上反复试，每改一个数就等一次云端编译太慢：这里拖滑块，回「抽一根」马上能试，
/// 试好了点「复制数值」发给开发，写进 Tuning 的默认值（原型里的默认值也跟着改）。
/// 分组、名字和范围照抄原型（prototype/proto.js 的 SCHEMA）；爆珠、气流和用身体来抽这两组、「场景自己的风」原型里还没有。
/// 最后那一组底下有麦克风和加速度现在的读数：对着手机吹气、甩一下，看读数是多少，再把门槛调到合适。
struct TuningView: View {
    @Environment(Store.self) private var store
    @State private var copied = false

    var body: some View {
        Form {
            Section(tr("细烟")) {
                slider(tr("发射密度"), \.wispRate, 20...160)
                slider(tr("上升速度"), \.wispRise, 20...160)
                slider(tr("停留时间（秒）"), \.wispLife, 1.5...9)
                slider(tr("起始粗细"), \.wispWidth0, 0.5...6)
                slider(tr("散开后粗细"), \.wispWidth1, 10...120)
                slider(tr("浓度"), \.wispAlpha, 0.05...1.5)
                slider(tr("摆动幅度"), \.wispSway, 0...90)
                slider(tr("摆动快慢"), \.wispSwayFreq, 0.2...3)
            }

            Section(tr("吐出的烟")) {
                slider(tr("烟量"), \.puffCount, 10...160)
                slider(tr("喷出速度"), \.puffSpeed, 100...1200)
                slider(tr("扩散角度"), \.puffSpread, 0.05...1.2)
                slider(tr("停留时间（秒）"), \.puffLife, 1.5...9)
                slider(tr("起始大小"), \.puffSize0, 8...80)
                slider(tr("散开后大小"), \.puffSize1, 60...400)
                slider(tr("浓度"), \.puffAlpha, 0.03...0.6)
                slider(tr("空气阻力"), \.puffDrag, 0.3...4)
                slider(tr("翻卷强度"), \.turbulence, 0...120)
            }

            Section(tr("燃烧")) {
                slider(tr("不吸时烧完一根（秒）"), \.burnIdleSec, 30...600)
                slider(tr("吸气时加速倍数"), \.burnInhaleMul, 1...25)
                slider(tr("平时火星亮度"), \.emberIdle, 0...1)
                slider(tr("吸气时火星亮度"), \.emberInhale, 0.3...1.5)
                slider(tr("变暗用时（秒）"), \.emberDecay, 0.2...4)
                slider(tr("一口最长（秒）"), \.inhaleMax, 1...6)
                slider(tr("烟灰自己掉的长度"), \.ashMax, 20...140)
            }

            Section(tr("爆珠")) {
                toggle(tr("滤嘴里有爆珠"), \.capsule)
            }

            Section(tr("打火机和火苗")) {
                slider(tr("火苗高度"), \.flameHeight, 30...120)
                slider(tr("火苗宽度"), \.flameWidth, 8...30)
                slider(tr("抖动幅度"), \.flameFlicker, 0...0.6)
                slider(tr("拖动时歪斜"), \.flameLean, 0...1.5)
                slider(tr("一次打着的概率"), \.igniteChance, 0.2...1)
                slider(tr("点着烟要烤多久（秒）"), \.lightTime, 0.2...3)
            }

            Section(tr("气流和用身体来抽")) {
                slider(tr("手指带动空气的劲"), \.stirGrip, 0.1...1)
                slider(tr("手指搅动的范围"), \.stirRadius, 20...100)
                slider(tr("气流平息用时（秒）"), \.windSettle, 0.3...4)
                slider(tr("吹气的风速"), \.blowSpeed, 100...1200)
                slider(tr("多响算在吹气（分贝）"), \.blowFloor, -60...(-10))
                slider(tr("多响算使足了劲（分贝）"), \.blowCeiling, -40...0)
                slider(tr("吹到一半停了，几秒后自己吐完"), \.holdBreath, 0.5...6)
                slider(tr("甩多猛才算（重力的倍数）"), \.flickForce, 0.8...4)
                slider(tr("跟着重力走几成"), \.tiltFollow, 0...1.5)
                SensorReadout()
            }

            Section(tr("环境")) {
                slider(tr("横向风"), \.wind, -60...60)
                slider(tr("场景自己的风（几成）"), \.breeze, 0...2)
                slider(tr("燃烧快进倍数"), \.timeScale, 1...20)
            }

            Section {
                Button(copied ? tr("已复制") : tr("复制数值")) {
                    UIPasteboard.general.string = store.tuningJSON
                    copied = true
                }
                Button(tr("恢复默认"), role: .destructive) {
                    store.setTuning(Tuning())
                    copied = false
                }
            }
        }
        .navigationTitle(tr("调参面板"))
        .onAppear {
            // 读数要麦克风和加速度都开着（平时只在「抽一根」开着的时候开）
            Breath.start()
            Motion.start()
        }
        .onDisappear {
            Breath.stop()
            Motion.stop()
        }
    }

    /// 开关：改了以后从下一根烟开始算。
    private func toggle(_ title: String, _ keyPath: WritableKeyPath<Tuning, Bool> & Sendable) -> some View {
        let value = Binding(get: { store.tuning[keyPath: keyPath] },
                            set: { newValue in
                                var tuning = store.tuning
                                tuning[keyPath: keyPath] = newValue
                                store.setTuning(tuning)
                                copied = false
                            })
        return Toggle(title, isOn: value)
    }

    private func slider(_ title: String, _ keyPath: WritableKeyPath<Tuning, Double> & Sendable,
                        _ range: ClosedRange<Double>) -> some View {
        let value = Binding(get: { store.tuning[keyPath: keyPath] },
                            set: { newValue in
                                var tuning = store.tuning
                                tuning[keyPath: keyPath] = newValue
                                store.setTuning(tuning)
                                copied = false
                            })
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(value.wrappedValue.formatted(.number.precision(.fractionLength(2))))
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondary)
            }
            Slider(value: value, in: range)
        }
    }
}

/// 麦克风和加速度现在的读数，一秒刷新二十次：对着它调上面的门槛。
private struct SensorReadout: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.05)) { _ in
            let heard = Breath.reading
            VStack(alignment: .leading, spacing: 6) {
                row(tr("麦克风低频响度（分贝）"), heard.map { $0.low })
                row(tr("麦克风整体响度（分贝）"), heard.map { $0.all })
                row(tr("周围平常的低频响度（分贝）"), heard.flatMap { $0.ambient })
                row(tr("刚才甩的力度（重力的倍数）"), Motion.recentPush())
                row(tr("手机歪了多少（度）"), Motion.tiltDegrees())
            }
        }
    }

    private func row(_ title: String, _ value: Double?) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value.map { $0.formatted(.number.precision(.fractionLength(1))) } ?? "—")
                .monospacedDigit()
                .foregroundStyle(Theme.secondary)
        }
        .font(.footnote)
    }
}

import SwiftUI
import UIKit

/// 调参面板，只有测试版有（设置 → 测试版）。
/// 手感要在真机上反复试，每改一个数就等一次云端编译太慢：这里拖滑块，回「抽一根」马上能试，
/// 试好了点「复制数值」发给开发，写进 Tuning 的默认值（原型里的默认值也跟着改）。
/// 分组、名字和范围照抄原型（prototype/proto.js 的 SCHEMA）；爆珠那一组原型里还没有。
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

            Section(tr("环境")) {
                slider(tr("横向风"), \.wind, -60...60)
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

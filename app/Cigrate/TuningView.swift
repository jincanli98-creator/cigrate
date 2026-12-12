import SwiftUI
import UIKit

/// 调参面板，只有测试版有（设置 → 测试版）。
/// 手感要在真机上反复试，每改一个数就等一次云端编译太慢：这里拖滑块，回「抽一根」马上能试，
/// 试好了点「复制数值」发给开发，写进 Tuning 的默认值（原型里的默认值也跟着改）。
/// 以后加了烟雾、震动的参数也放这里。
struct TuningView: View {
    @Environment(Store.self) private var store
    @State private var copied = false

    var body: some View {
        Form {
            Section {
                // 名字和范围照抄原型（prototype/proto.js 的 SCHEMA）
                slider(tr("不吸时烧完一根（秒）"), \.burnIdleSec, 30...600)
                slider(tr("吸气时加速倍数"), \.burnInhaleMul, 1...25)
                slider(tr("平时火星亮度"), \.emberIdle, 0...1)
                slider(tr("吸气时火星亮度"), \.emberInhale, 0.3...1.5)
                slider(tr("变暗用时（秒）"), \.emberDecay, 0.2...4)
                slider(tr("烟灰自己掉的长度"), \.ashMax, 20...140)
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

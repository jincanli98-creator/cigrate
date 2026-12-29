import SwiftUI

/// 「读数」：只有测试版有（设置 → 测试版）。几样照感觉估的门槛，拿真的手机对一对：
/// 对着手机吹一口气、甩一下，看读数到多少；上面写着现在从多少算起（CloseModel 的 blowFloor、blowCeiling、flickForce）。
/// 最底下是「窗边」的画面在这台手机上跟不跟得上。
struct ReadingsView: View {
    var body: some View {
        // 二十分之一秒重画一次；这一页不是盖在「窗边」上面的，用定时的重画没有妨碍
        TimelineView(.periodic(from: .now, by: 0.05)) { _ in
            let heard = Breath.reading
            Form {
                Section {
                    row(tr("气流声（分贝）"), heard.map { $0.low })
                    row(tr("整体的响度（分贝）"), heard.map { $0.all })
                    row(tr("周围平常的气流声（分贝）"), heard.flatMap { $0.ambient })
                } header: {
                    Text(tr("对着手机吹一口"))
                } footer: {
                    Text(tr("从 %@ 起算在吹，到 %@ 算使足了劲。", number(CloseModel.blowFloor), number(CloseModel.blowCeiling)))
                }
                Section {
                    row(tr("刚才那一下有多猛（重力的倍数）"), Motion.recentPush())
                    row(tr("手机歪了多少（度）"), Motion.tiltDegrees())
                } header: {
                    Text(tr("甩一下、拿歪一点"))
                } footer: {
                    Text(tr("过了 %@ 算甩了一下。", number(CloseModel.flickForce)))
                }
                Section {
                    row(tr("画一帧用了多少毫秒"), CloseModel.lastCost > 0 ? CloseModel.lastCost * 1000 : nil)
                    row(tr("画了几成清楚（百分之）"), CloseModel.lastCost > 0 ? CloseModel.lastClarity * 100 : nil)
                } header: {
                    Text(tr("上一回在窗边"))
                } footer: {
                    Text(tr("一帧超过 16 毫秒就跟不上了，手机会自己画得粗一点。"))
                }
            }
        }
        .navigationTitle(tr("读数"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            // 读数要麦克风和加速度都开着（平时只在「窗边」开着的时候开）
            Breath.start()
            Motion.start()
        }
        .onDisappear {
            Breath.stop()
            Motion.stop()
        }
    }

    private func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)))
    }

    private func row(_ title: String, _ value: Double?) -> some View {
        LabeledContent(title) {
            Text(value.map { $0.formatted(.number.precision(.fractionLength(1))) } ?? "—")
                .monospacedDigit()
        }
    }
}

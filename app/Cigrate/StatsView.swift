import SwiftUI

/// 「记录」：没抽真烟的天数、忍住了几次、省了多少钱；抽了真烟也在这里记一笔。
struct StatsView: View {
    @Environment(Store.self) private var store
    @State private var confirmingRealSmoke = false

    var body: some View {
        let journal = store.journal
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    // fixedSize：一排两格一样高（英文的说明有的一行、有的两行）
                    HStack(spacing: 12) {
                        StatCard(title: tr("没抽真烟的天数"), value: String(journal.smokeFreeDays(now: .now)))
                        StatCard(title: tr("今天忍住的次数"), value: String(journal.resistedCount(on: .now)))
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 12) {
                        StatCard(title: tr("一共忍住的次数"), value: String(journal.resistedCount))
                        StatCard(title: tr("省下的钱"), value: money(journal.moneySaved))
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if let rate = journal.reliefRate {
                        // 「现在还想抽吗」攒下来的回答：模拟抽烟到底有没有用，看这个数
                        StatCard(title: tr("抽完虚拟烟后没那么想抽了"),
                                 value: rate.formatted(.percent.precision(.fractionLength(0))))
                    }

                    Button(tr("我抽了一根真烟")) {
                        confirmingRealSmoke = true
                    }
                    .buttonStyle(OutlineButtonStyle())
                    .padding(.top, 24)
                }
                .padding(20)
            }
            .background(Theme.background)
            .navigationTitle(tr("记录"))
            .confirmationDialog(tr("记一根真烟？"), isPresented: $confirmingRealSmoke, titleVisibility: .visible) {
                Button(tr("记下来"), role: .destructive) {
                    store.addRealSmoke()
                }
                Button(tr("取消"), role: .cancel) {}
            } message: {
                Text(tr("天数从今天重新数，忍住的次数和省下的钱都还在。"))
            }
        }
    }

    /// 金额按手机所在地区的货币显示，查不到就按人民币。
    private func money(_ amount: Double) -> String {
        amount.formatted(.currency(code: Locale.current.currency?.identifier ?? "CNY"))
    }
}

/// 一格数字：上面小字说明，下面大数字。
private struct StatCard: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
            // 说明行数不一样时，数字都贴着底对齐
            Spacer(minLength: 8)
            Text(value)
                .font(.system(size: 32, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.text)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(16)
        .card()
    }
}

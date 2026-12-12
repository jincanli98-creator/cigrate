import SwiftUI

/// 「记录」：没抽真烟的天数、忍住了几次、少抽了几根、省了多少钱、一天里什么时候最想抽；
/// 抽了真烟也在这里记一笔。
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
                        // 照以前一天抽几根算出来的，跟点了多少根虚拟烟没关系
                        StatCard(title: tr("比以前少抽的烟"), value: String(Int(journal.cigarettesAvoided(now: .now))))
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 12) {
                        StatCard(title: tr("省下的钱"), value: money(journal.moneySaved(now: .now)))
                        if let rate = journal.reliefRate {
                            // 「现在还想抽吗」攒下来的回答：模拟抽烟到底有没有用，看这个数
                            StatCard(title: tr("抽完虚拟烟后没那么想抽了"),
                                     value: rate.formatted(.percent.precision(.fractionLength(0))))
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if journal.resistedCount > 0 {
                        HourCard(counts: journal.resistedByHour(), peak: journal.peakHour())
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
                Text(tr("天数从今天重新数，别的记录都还在。"))
            }
        }
    }

    /// 金额按手机所在地区的货币显示，查不到就按人民币。
    private func money(_ amount: Double) -> String {
        amount.formatted(.currency(code: Locale.current.currency?.identifier ?? "CNY"))
    }
}

/// 一天里什么时候想抽：24 根柱子，一个钟点一根；记录够多了，再说出最容易想抽的是哪个钟点。
private struct HourCard: View {
    /// 24 个数，下标是几点。
    let counts: [Int]
    /// 最容易想抽的钟点；记录太少是 nil。
    let peak: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("一天里什么时候想抽"))
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
            bars
            HStack(spacing: 0) {
                ForEach(["0", "6", "12", "18"], id: \.self) { hour in
                    Text(hour)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .font(.caption2)
            .monospacedDigit()
            .foregroundStyle(Theme.secondary)
            if let peak {
                HStack(alignment: .firstTextBaseline) {
                    Text(tr("最容易想抽的时候"))
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                    Spacer(minLength: 8)
                    Text(HourCard.span(peak))
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text)
                }
            } else {
                Text(tr("再多记几次，就能看出什么时候最容易想抽"))
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .card()
    }

    private var bars: some View {
        let top = CGFloat(max(counts.max() ?? 0, 1))
        return HStack(alignment: .bottom, spacing: 3) {
            ForEach(0..<24, id: \.self) { hour in
                let count = hour < counts.count ? counts[hour] : 0
                RoundedRectangle(cornerRadius: 2)
                    .fill(color(hour: hour, count: count))
                    .frame(maxWidth: .infinity)
                    .frame(height: max(3, 64 * CGFloat(count) / top))
            }
        }
        .frame(height: 64, alignment: .bottom)
        .accessibilityHidden(true)
    }

    private func color(hour: Int, count: Int) -> Color {
        if hour == peak { return Theme.ember }
        return count > 0 ? Theme.secondary : Theme.line
    }

    /// 比如「15:00–16:00」。
    private static func span(_ hour: Int) -> String {
        String(format: "%02d:00–%02d:00", hour, (hour + 1) % 24)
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

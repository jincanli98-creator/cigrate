import SwiftUI

/// 「这些说法的来源」：设置页最底下点进来。App 里说到身体的那两处是照谁的说法写的，点得开原文。
/// 苹果的要求（审核 1.4.1）：说到健康的话要有出处，还要提醒人去问医生；别的 App 因为只写「来源：某某」、点不开被拒过。
/// 以后 App 里再加说到身体的话，先在 HealthSource 里添上出处；找不到出处的不写。疗效不写。
struct SourcesView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text(tr("空燃不是医疗手段，也不替代医生。身体上的事、要不要用戒烟的药，请问医生。"))
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.text)
                ForEach(HealthSource.allCases, id: \.self) { source in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(source.title)
                            .font(.headline)
                            .foregroundStyle(Theme.amber)
                        Text(source.note)
                            .font(.subheadline)
                            .foregroundStyle(Theme.secondary)
                        Link(destination: source.url) {
                            HStack(alignment: .firstTextBaseline, spacing: 5) {
                                Text(source.page)
                                    .multilineTextAlignment(.leading)
                                Image(systemName: "arrow.up.right")
                                    .font(.footnote.weight(.semibold))
                                    .accessibilityHidden(true)
                            }
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.amber)
                            .padding(.top, 4)
                        }
                        .accessibilityHint(tr("在浏览器里打开"))
                    }
                }
                Text(tr("两处都是英文的网页。"))
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary.opacity(0.7))
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.background)
        .navigationTitle(tr("这些说法的来源"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// App 里说到身体的话，照的是哪里的说法。
enum HealthSource: CaseIterable {
    /// 记录页「身体在恢复」的八个时间点（core 的 Recovery）。
    case recovery
    /// 窗边、开头那一页说的「一阵烟瘾通常几分钟就过去」。
    case craving

    /// 原文在哪。2026-12-31 两处都打开核对过：世界卫生组织那一页列的正是那八个时间点；
    /// Smokefree.gov（美国国家癌症研究所办的戒烟网站）那一页说烟瘾来了可能很凶，但通常几分钟就淡下去。
    var url: URL {
        switch self {
        case .recovery:
            URL(string: "https://www.who.int/news-room/questions-and-answers/item/tobacco-health-benefits-of-smoking-cessation")!
        case .craving:
            URL(string: "https://smokefree.gov/challenges-when-quitting/cravings-triggers/how-manage-cravings")!
        }
    }

    var title: String {
        switch self {
        case .recovery: tr("身体在恢复的那八步")
        case .craving: tr("一阵烟瘾几分钟就过去")
        }
    }

    var note: String {
        switch self {
        case .recovery: tr("记录页上「身体在恢复」的八个时间点，照的是世界卫生组织公布的说法。那是一般的情况，每个人不一样。")
        case .craving: tr("窗边说的「一阵烟瘾通常几分钟就过去」，照的是美国国家癌症研究所的戒烟网站 Smokefree.gov 的说法：烟瘾来的时候可能很凶，但通常几分钟就淡下去。")
        }
    }

    /// 那一页叫什么。
    var page: String {
        switch self {
        case .recovery: tr("世界卫生组织：戒烟对健康的好处")
        case .craving: tr("Smokefree.gov：想抽的时候怎么办")
        }
    }
}

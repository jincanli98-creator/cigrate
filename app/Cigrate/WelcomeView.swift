import SwiftUI

/// 第一次打开的那两页。头一页讲清楚这是什么（不能抽、不想抽的时候来窗边待一根烟的时间），再问一句为什么想少抽
/// （熬过一阵烟瘾以后给自己看，可以不写）；下一页挑真烟怎么记、填以前是怎么买的（LogStyleView，算省了多少钱用）。
/// 早先只有一页，问的是以前一天抽几根（2026-12-31 改的，见 PackLedger）。
struct WelcomeView: View {
    @Environment(Store.self) private var store
    @State private var reason = ""
    /// 看到第二页了。
    @State private var isChoosing = false
    /// 两页都过了。
    var onDone: () -> Void

    var body: some View {
        if isChoosing {
            LogStyleView(style: .packs, done: onDone)
        } else {
            story
        }
    }

    private var story: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SkylineView(scenery: Scenery(place: .rooftop, days: Scenery.clearNight, resisted: 60,
                                             isChristmas: Christmas.isOn(.now)))
                    .frame(height: 210)
                    .clipShape(RoundedRectangle(cornerRadius: 22))
                    .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.white.opacity(0.08)))
                Text(tr("不能抽，或者不想抽的时候，来窗边待一根烟的时间。"))
                    .font(Theme.serif(24))
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 22)
                VStack(alignment: .leading, spacing: 12) {
                    point("flame", tr("点一根什么都没烧的烟，这一阵烟瘾几分钟就过去。"))
                    point("building.2", tr("每点一根空的，城里多亮一扇窗。真烟抽得比以前少，「记录」里的天就一点点亮起来。"))
                    point("tram.fill", tr("高铁、飞机上不方便抽，也可以来这儿撑到到站。"))
                }
                .padding(.top, 16)

                VStack(alignment: .leading, spacing: 0) {
                    Text(tr("为什么想少抽"))
                        .foregroundStyle(Theme.secondary)
                    TextField(tr("写一句给自己看，可以不写"), text: $reason, axis: .vertical)
                        .lineLimit(1...3)
                        .foregroundStyle(Theme.text)
                        .padding(.top, 8)
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
                .padding(.top, 24)

                Button(tr("下一步")) {
                    store.setReason(reason)
                    isChoosing = true
                }
                .buttonStyle(EmberButtonStyle())
                .padding(.top, 24)
                // 审核 1.4.3、1.4.1：说清楚不鼓励吸烟、不是医疗手段（商店描述里也要有这一句）
                Text(tr("空燃不鼓励吸烟，也不是医疗手段：它只陪你熬过想抽的那几分钟。"))
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 14)
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)
            .padding(.bottom, 28)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background.ignoresSafeArea())
        .onAppear {
            // 写过的（没点到最后就关了，又打开）先带出来
            reason = store.journal.reason ?? ""
        }
    }

    private func point(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.amber)
                .frame(width: 22)
                .padding(.top, 2)
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

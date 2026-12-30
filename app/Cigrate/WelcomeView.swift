import SwiftUI

/// 第一次打开的那一页：讲清楚这是什么（不能抽、不想抽的时候来窗边待一根烟的时间），问三件事：
/// 以前一天抽几根、一包多少钱（算省了多少钱用）、为什么想戒（熬过一阵烟瘾以后给自己看）。都可以不改、不写。
struct WelcomeView: View {
    @Environment(Store.self) private var store
    @AppStorage(AppSettings.currency) private var currency = ""
    @State private var perDay = Profile.usualPerDay
    @State private var packPrice = Money.usualPackPrice(AppSettings.chosenCurrency)
    @State private var reason = ""
    /// 点了「开始」。
    var onDone: () -> Void

    var body: some View {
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
                    Stepper(value: $perDay, in: 1...80) {
                        row(tr("以前一天抽几根"), String(perDay))
                    }
                    Divider().overlay(Theme.line).padding(.vertical, 12)
                    HStack {
                        Text(tr("一包多少钱"))
                            .foregroundStyle(Theme.secondary)
                        // 是哪种钱写在旁边，点一下能换：记录页里省下的钱就是照这种钱算的（自己写一个在设置里）
                        Menu {
                            Picker(tr("货币"), selection: chosenCurrency) {
                                Text(tr("跟着手机（%@）", Money.symbol(""))).tag("")
                                ForEach(Money.listed, id: \.self) { code in
                                    Text(Money.title(code)).tag(code)
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(Money.symbol(currency))
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.caption2)
                            }
                            .foregroundStyle(Theme.amber)
                            .frame(minWidth: 44, minHeight: 32, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .accessibilityLabel(tr("货币"))
                        Spacer(minLength: 8)
                        TextField("", value: $packPrice, format: .number.precision(.fractionLength(0...2)))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .font(Theme.serif(20))
                            .foregroundStyle(Theme.text)
                            .frame(maxWidth: 120)
                            .accessibilityLabel(tr("一包多少钱"))
                    }
                    Divider().overlay(Theme.line).padding(.vertical, 12)
                    Text(tr("为什么想少抽"))
                        .foregroundStyle(Theme.secondary)
                    TextField(tr("写一句给自己看，可以不写"), text: $reason, axis: .vertical)
                        .lineLimit(1...3)
                        .foregroundStyle(Theme.text)
                        .padding(.top, 8)
                }
                .padding(18)
                .card()
                .padding(.top, 24)

                Button(tr("开始")) {
                    var profile = store.journal.profile
                    profile.cigarettesPerDay = perDay
                    profile.packPrice = max(0, packPrice)
                    store.updateProfile(profile)
                    store.setReason(reason)
                    onDone()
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
            // 以前填过的（老用户更新上来）先带出来
            let profile = store.journal.profile
            perDay = max(1, profile.perDay)
            // 还没填过的（价钱还是出厂的那个数）：先填上这个地区大致的价钱
            packPrice = profile == Profile() ? Money.usualPackPrice(currency) : profile.packPrice
            reason = store.journal.reason ?? ""
        }
    }

    /// 换一种钱：价钱还没动过的话，换成那边大致的价钱。
    private var chosenCurrency: Binding<String> {
        Binding(get: { currency },
                set: { newValue in
                    if packPrice == Money.usualPackPrice(currency) {
                        packPrice = Money.usualPackPrice(newValue)
                    }
                    store.setCurrency(newValue)
                })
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

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(Theme.secondary)
            Spacer(minLength: 8)
            Text(value)
                .font(Theme.serif(20))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
                .padding(.trailing, 10)
        }
    }
}

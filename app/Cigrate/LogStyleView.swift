import SwiftUI

/// 真烟怎么记：两种里挑一种（买烟的时候记、抽一根记一根），再填以前是怎么买的：一个星期几包、一包多少钱，省了多少都对着它算。
/// 三个地方用同一页：第一次打开（WelcomeView 的下一页）、更新上来头一回点开「记录」（StatsView）、设置里点进去。
/// 版式在 prototype/pages/packs.html?p=choose（用户看了说「就按这个改」）。
/// 按了「就这样」才存；从设置里进来又返回的，什么都不动。
struct LogStyleView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppSettings.currency) private var currency = ""
    @State private var style: LogStyle
    /// 以前一个星期买几包、一包多少钱。
    @State private var weekly = 7.0
    @State private var price = 0.0
    /// 以前填过的带出来了没有：只带一次。
    @State private var isReady = false
    @State private var isScrolled = false
    @FocusState private var isTyping: Bool
    /// 挑好了接着干什么。没给就是从设置里推进来的：退回去。
    private let done: (() -> Void)?

    /// 一打开选着哪一种。
    init(style: LogStyle, done: (() -> Void)? = nil) {
        _style = State(initialValue: style)
        self.done = done
    }

    var body: some View {
        PageFrame(scenery: store.journal.scenery(place: .rooftop, now: .now), shade: 0.12, isScrolled: isScrolled) { space in
            ScrollViewReader { scroller in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(tr("真烟怎么记"))
                            .font(TitleFont.font(for: tr("真烟怎么记"), size: 32))
                            .tracking(Ink.tracking(32, 0.06))
                            .foregroundStyle(PageLook.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Text(tr("挑一种顺手的，以后在设置里随时能换。"))
                            .font(.system(size: 14.5))
                            .foregroundStyle(PageLook.dim)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 8)
                        HStack(alignment: .top, spacing: 12) {
                            way(.packs)
                            way(.sticks)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 22)
                        before
                            .padding(.top, 14)
                        cost
                            .padding(.top, 14)
                        Text(tr("两种记下的都留着，换来换去不会丢"))
                            .font(.system(size: 12.5))
                            .foregroundStyle(PageLook.faint)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 13)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, space.top + (done == nil ? 6 : 27))
                    // 底下留出那颗按钮的地方；正打着字的时候多留一截，那一行才滚得到键盘上面
                    .padding(.bottom, space.bottom + 84 + (isTyping ? 300 : 0))
                    .background(alignment: .top) {
                        ScrollMark(isScrolled: $isScrolled)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        isTyping = false
                    }
                }
                .scrollIndicators(.hidden)
                .coordinateSpace(.named(PageLook.space))
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: isTyping) { _, typing in
                    guard typing else { return }
                    withAnimation(.easeInOut(duration: 0.25)) {
                        scroller.scrollTo(LogStyleView.asks, anchor: UnitPoint(x: 0.5, y: 0.3))
                    }
                }
            }
        }
        // 放在架子外面：最底下那一截盖着一层暗的（PageFrame），按钮不能压在它底下
        .overlay(alignment: .bottom) {
            Button(tr("就这样")) {
                keep()
            }
            .buttonStyle(GoldButtonStyle())
            .padding(.horizontal, 20)
            .padding(.top, 34)
            .padding(.bottom, 8)
            .background {
                // 滚到按钮后面的字淡下去
                LinearGradient(colors: [PageLook.night.opacity(0), PageLook.night.opacity(0.72)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
            .opacity(isTyping ? 0 : 1)
            .ignoresSafeArea(.keyboard)
        }
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: fill)
    }

    /// 填以前怎么买的那一块的标记：打字的时候滚到它。
    private static let asks = "asks"

    // MARK: - 两种记法

    /// 一张卡：上面是真的样子（没有牌子的一包、一根），底下是名字和一句话。选中的一圈金边、右上角一个勾。
    private func way(_ one: LogStyle) -> some View {
        let isOn = one == style
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        return Button {
            guard !isOn else { return }
            withAnimation(.easeOut(duration: 0.18)) {
                style = one
            }
            Haptics.select()
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Image(one == .packs ? "log-pack" : "log-stick")
                    .resizable()
                    .frame(width: one == .packs ? 112 : 60, height: 142)
                    .frame(maxWidth: .infinity)
                    .frame(height: 148, alignment: .bottom)
                    .accessibilityHidden(true)
                Text(one.title)
                    .font(TitleFont.font(for: one.title, size: 19))
                    .tracking(Ink.tracking(19, 0.04))
                    .foregroundStyle(PageLook.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 18)
                words(one)
                    .font(.system(size: 13))
                    .lineSpacing(4.5)
                    .foregroundStyle(PageLook.dim)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                Spacer(minLength: 18)
            }
            .padding(.horizontal, 16)
            // 从设置里推进来的，上下多了返回和底栏：卡片不留空，底下「一年要花」那块才不被按钮压住
            .frame(maxWidth: .infinity, minHeight: done == nil ? nil : 306, maxHeight: .infinity, alignment: .topLeading)
            .background {
                GlassPane(radius: 26)
                if isOn {
                    shape.fill(RadialGradient(colors: [Color(hex: 0xFFBE6E).opacity(0.25), Color(hex: 0xFFBE6E).opacity(0.05)],
                                              center: UnitPoint(x: 0.5, y: 0.26), startRadius: 0, endRadius: 170))
                    shape.strokeBorder(PageLook.gold, lineWidth: 1.8)
                }
            }
            .overlay(alignment: .topTrailing) {
                if isOn {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(FullSetLook.dark)
                        .frame(width: 22, height: 22)
                        .background(FullSetLook.goldFill, in: Circle())
                        .padding(13)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }

    /// 卡上那句话：买烟的那种把「一两天一次」写亮一点，它的好处就是省事。
    private func words(_ one: LogStyle) -> Text {
        switch one {
        case .packs: Text.lit(tr("买一包点一下，一两天一次。看省了多少钱、一包能撑几天。"), tr("一两天一次"), color: PageLook.glow)
        case .sticks: Text(tr("抽一根点一下。再多看今天几根、几点抽得最多、身体恢复到哪了。"))
        }
    }

    // MARK: - 以前怎么买的

    private var before: some View {
        VStack(spacing: 0) {
            StepRow {
                weekly = Profile.weeklyStep(from: weekly, up: false)
            } more: {
                weekly = Profile.weeklyStep(from: weekly, up: true)
            } value: {
                StepNumber(PackCount.number(weekly))
            } label: {
                Text(tr("以前一个星期买几包"))
                    .fixedSize(horizontal: false, vertical: true)
            }
            PageRule()
            StepRow {
                price = Money.pricier(price, currency, up: false)
            } more: {
                price = Money.pricier(price, currency, up: true)
            } value: {
                PriceField(price: $price, currency: currency, isTyping: $isTyping)
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text(tr("一包多少钱"))
                    money
                }
            }
        }
        .font(.system(size: 15.5))
        .padding(.horizontal, 18)
        .padding(.vertical, 4)
        .background(GlassPane())
        .id(LogStyleView.asks)
    }

    /// 是哪种钱：点一下能换（自己写一个的在设置里）。
    private var money: some View {
        Menu {
            Picker(tr("货币"), selection: chosenCurrency) {
                Text(tr("跟着手机（%@）", Money.symbol(""))).tag("")
                ForEach(Money.listed, id: \.self) { code in
                    Text(Money.title(code)).tag(code)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(currency.hasPrefix(Money.own) ? Money.symbol(currency) : Money.title(Money.code(currency) ?? ""))
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9))
            }
            .font(.system(size: 12))
            .foregroundStyle(PageLook.gold)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
            .padding(.vertical, -8)
        }
        .accessibilityLabel(tr("货币"))
    }

    /// 照以前这样买，一年要花多少：下面省下的钱都是对着它的。
    private var cost: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(tr("照以前的买法"))
                Text(tr("一年要花"))
            }
            .font(.system(size: 14.5))
            .foregroundStyle(PageLook.dim)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Text(Money.text(weekly / 7 * 365 * price, currency, isWhole: true))
                .font(Theme.serif(44, .regular))
                .monospacedDigit()
                .foregroundStyle(PageLook.glow)
                .shadow(color: PageLook.gold.opacity(0.4), radius: 13)
                .lineLimit(1)
                .minimumScaleFactor(0.45)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 11)
        .background(GlassPane())
        .accessibilityElement(children: .combine)
    }

    // MARK: - 存取

    /// 以前填过的先带出来。加减号是一格一格走的，填过「一天几根」的凑到最近的那一格。
    private func fill() {
        guard !isReady else { return }
        isReady = true
        let profile = store.journal.profile
        weekly = Profile.weeklySteps.min { abs($0 - profile.weekly) < abs($1 - profile.weekly) } ?? 7
        // 什么都没填过的：先填上这个地区大致的价钱
        price = profile == Profile() ? Money.usualPackPrice(currency) : profile.packPrice
    }

    /// 换一种钱：价钱还没动过的话，换成那边大致的价钱。
    private var chosenCurrency: Binding<String> {
        Binding(get: { currency },
                set: { newValue in
                    if price == Money.usualPackPrice(currency) {
                        price = Money.usualPackPrice(newValue)
                    }
                    store.setCurrency(newValue)
                })
    }

    private func keep() {
        var profile = store.journal.profile
        profile.packsPerWeek = weekly
        if price != profile.packPrice {
            profile.packPrice = price
            // 以前的价改了：下一次记买烟先照新的填
            profile.buyPrice = nil
        }
        store.chooseLogStyle(style, profile: profile)
        Haptics.select()
        if let done {
            done()
        } else {
            dismiss()
        }
    }
}

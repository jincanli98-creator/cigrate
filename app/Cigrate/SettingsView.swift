import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// 「设置」：真烟怎么记、以前是怎么买的和货币（用来算省了多少钱）、窗外虚不虚、声音、震动和闪光灯、用身体来抽的几样、语言、小组件、备份、版本；
/// 测试版多两样：挑下一根出哪样「不对劲」、几样读数（重力、歪了多少、画面跟不跟得上）。
/// 样子是 2026-12-30 的第二版（见 PageStyle）：不用系统的灰列表，自己排——后面是虚掉的那座城，一组一块玻璃，
/// 每一行前面一个金色的小图标，开关是金色的。版式在 prototype/pages/index.html。
/// 这一页是静止的，系统的开关、加减、输入框在这里照常能用（不能用的是盖在「窗边」上面的东西，见 AGENTS.md）。
struct SettingsView: View {
    /// 最底下那一行的标记：云端截下半截的时候滚到它。
    private static let bottomRow = "bottom"

    /// 能打字的那几处；那一行的标记也用它，填的时候好把那一行滚到上面。
    private enum Field {
        case price, currency, reason
    }

    @Environment(Store.self) private var store
    @Environment(Shop.self) private var shop
    @Environment(\.openURL) private var openURL
    @AppStorage(AppSettings.language) private var language = ""
    @AppStorage(AppSettings.currency) private var currency = ""
    @AppStorage(AppSettings.soften) private var softensWindow = false
    @AppStorage(AppSettings.sound) private var soundOn = true
    @AppStorage(AppSettings.haptics) private var hapticsOn = true
    @AppStorage(AppSettings.flashlight) private var flashlightOn = true
    @AppStorage(AppSettings.lips) private var lipsOn = true
    @AppStorage(AppSettings.flick) private var flickOn = true
    @AppStorage(AppSettings.tilt) private var tiltOn = true
    @AppStorage(AppSettings.oddities) private var odditiesOn = true
    /// 测试版里点名要下一根出的那一样（OddityPick 存的名字），出过就空了。
    @AppStorage(AppSettings.nextOddity) private var nextOddity = ""
    @State private var isTestBuild = false
    /// 点了「联系我们」可这台手机上没有能发邮件的 App：邮箱复制好了，那一行换成一句话。
    @State private var didCopyContact = false
    /// 点过「再说一遍怎么抽」了：按钮换成一句话。
    @State private var guideWasReset = false
    /// 要导出的那一份记录；点「导出记录」的时候才编出来。
    @State private var exportFile: BackupFile?
    @State private var isExporting = false
    @State private var isImporting = false
    /// 读出来了、等着确认要不要换上的那份备份。
    @State private var pendingBackup: Backup?
    @State private var isConfirmingRestore = false
    /// 选的文件读不出来。
    @State private var backupFailed = false
    /// 点了「恢复购买」以后那一组底下说的话（没找到买过的）；nil 是平常那一句。
    @State private var restoreWord: String?
    /// 往上滚了没有：滚了，状态栏那一截盖上。
    @State private var isScrolled = false
    /// 点进了「真烟怎么记」。云端截图时「-previewScreen settings -opens logStyle」是一打开就在那一页。
    @State private var opensLogStyle = PreviewScreen.requested == .settings
        && UserDefaults.standard.string(forKey: "opens") == "logStyle"
    /// 正在哪一处打字。
    @FocusState private var field: Field?

    var body: some View {
        NavigationStack {
            // 后面总是夜里的那座城：这一页不讲天色
            PageFrame(scenery: store.journal.scenery(place: .rooftop, now: .now), shade: 0.2,
                      isScrolled: isScrolled) { space in
                ScrollViewReader { scroller in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 24) {
                            Text(tr("设置"))
                                .font(Theme.serif(34, .regular))
                                .tracking(Ink.tracking(34, 0.12))
                                .foregroundStyle(PageLook.ink)
                                .padding(.horizontal, 10)
                                .accessibilityAddTraits(.isHeader)
                            habits
                            window
                            feel
                            bodily
                            oddities
                            tongue
                            widget
                            fullSet
                            backups
                            if isTestBuild {
                                testing
                            }
                            about
                        }
                        .padding(.horizontal, PageLook.side)
                        .padding(.top, space.top + 10)
                        .padding(.bottom, space.bottomRoom)
                        .background(alignment: .top) {
                            ScrollMark(isScrolled: $isScrolled)
                        }
                    }
                    .scrollIndicators(.hidden)
                    .coordinateSpace(.named(PageLook.space))
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: field) { _, now in
                        // 键盘出来的时候这一页不跟着缩（见 PageFrame）：把正在填的那一行挪到上面，键盘挡不着
                        if let now {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                scroller.scrollTo(now, anchor: UnitPoint(x: 0.5, y: 0.22))
                            }
                        }
                    }
                    .task {
                        isTestBuild = await BuildInfo.isTestBuild()
                        if PreviewScreen.requested == .settingsMore {
                            // 云端截下半截：等这一页排好了再滚到底
                            try? await Task.sleep(for: .milliseconds(600))
                            // 停在底栏上面一点：最底下那一行不压在底栏底下
                            scroller.scrollTo(SettingsView.bottomRow, anchor: UnitPoint(x: 0.5, y: 0.84))
                        }
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $opensLogStyle) {
                LogStyleView(style: store.journal.logStyle)
            }
            .alert(tr("用这份备份换掉现在的记录？"), isPresented: $isConfirmingRestore,
                   presenting: pendingBackup) { backup in
                Button(tr("换上"), role: .destructive) {
                    store.restore(backup)
                }
                Button(tr("取消"), role: .cancel) {}
            } message: { backup in
                Text(tr("这份备份是从 %@ 开始记的。现在的记录会被换掉。", SettingsView.day(backup.journal.startDate)))
            }
            .alert(tr("这个文件读不出来"), isPresented: $backupFailed) {
                Button(tr("好"), role: .cancel) {}
            } message: {
                Text(tr("它不是这里导出的记录。"))
            }
        }
    }

    // MARK: - 一组一组的

    /// 抽烟习惯：真烟怎么记（点进去是 LogStyleView）、以前一个星期买几包、一包多少钱（算哪一种钱，也能自己写一个单位）、为什么想少抽。
    /// 「以前一天抽几根」2026-12-31 换成了一个星期买几包（用户说不是每天都抽得一样多，见 PackLedger）。
    /// 「一包几根」不问了（2026-12-30，用户说完全没必要）：存档里那个数还在，照它算（没改过的是 20），一根一根记的底下那行小字写着。
    private var habits: some View {
        SettingsGroup(title: tr("抽烟习惯"), note: habitsNote) {
            Button {
                opensLogStyle = true
            } label: {
                LinkLabel(icon: "square.and.pencil", title: tr("真烟怎么记"), value: store.journal.logStyle.title)
            }
            .buttonStyle(.plain)
            PageRule()
            Stepper {
                SettingTitle(icon: "calendar",
                             title: tr("以前一个星期买 %@ 包", PackCount.number(store.journal.profile.weekly)))
            } onIncrement: {
                stepWeekly(up: true)
            } onDecrement: {
                stepWeekly(up: false)
            }
            .frame(minHeight: SettingRow.height)
            PageRule()
            HStack(spacing: 6) {
                SettingTitle(icon: "banknote", title: tr("一包多少钱"))
                // 是哪种钱写在旁边：记录页里省下的钱就是照这种钱算的
                Text(Money.symbol(currency))
                    .foregroundStyle(PageLook.dim)
                    .accessibilityHidden(true)
                Spacer(minLength: 8)
                TextField("", value: packPrice, format: .number)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .font(Theme.serif(20, .regular))
                    .foregroundStyle(PageLook.ink)
                    .frame(width: 100)
                    .focused($field, equals: .price)
                    .accessibilityLabel(tr("一包多少钱"))
            }
            .frame(minHeight: SettingRow.height)
            .id(Field.price)
            PageRule()
            HStack(spacing: 8) {
                SettingTitle(icon: "dollarsign.circle", title: tr("货币"))
                Spacer(minLength: 8)
                Picker(tr("货币"), selection: chosenCurrency) {
                    Text(tr("跟着手机（%@）", Money.symbol(""))).tag("")
                    ForEach(Money.listed, id: \.self) { code in
                        Text(Money.title(code)).tag(code)
                    }
                    Text(tr("自己写")).tag(Money.own)
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .tint(PageLook.dim)
            }
            .frame(minHeight: SettingRow.height)
            if currency.hasPrefix(Money.own) {
                PageRule()
                HStack(spacing: 8) {
                    SettingTitle(icon: "pencil", title: tr("自己写"))
                    Spacer(minLength: 8)
                    TextField(tr("比如：元"), text: ownCurrency)
                        .multilineTextAlignment(.trailing)
                        .foregroundStyle(PageLook.ink)
                        .frame(maxWidth: 160)
                        .focused($field, equals: .currency)
                        .accessibilityLabel(tr("货币"))
                }
                .frame(minHeight: SettingRow.height)
                .id(Field.currency)
            }
            PageRule()
            VStack(alignment: .leading, spacing: 6) {
                Text(tr("为什么想少抽"))
                    .font(.footnote)
                    .foregroundStyle(PageLook.dim)
                TextField(tr("写一句给自己看，可以不写"), text: reason, axis: .vertical)
                    .lineLimit(1...3)
                    .foregroundStyle(PageLook.ink)
                    .focused($field, equals: .reason)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 14)
            .id(Field.reason)
        }
    }

    /// 点着以后，窗外虚不虚（平时是关着的：窗外一直看得清）。
    private var window: some View {
        SettingsGroup(note: tr("像眼睛看着火头那样，窗外的灯化成一片光斑。关着的时候，窗外一直看得清。")) {
            SwitchRow(icon: "camera.aperture", title: tr("点着以后，窗外虚掉"), isOn: $softensWindow)
        }
    }

    /// 声音、震动、闪光灯。
    private var feel: some View {
        SettingsGroup(title: tr("声音和手感"),
                      note: tr("手机开着静音的时候没有声音。闪光灯是火打着的那一下，手机背面亮一下。")) {
            SwitchRow(icon: "speaker.wave.2", title: tr("声音"), isOn: $soundOn)
            PageRule()
            SwitchRow(icon: "waveform", title: tr("震动"), isOn: $hapticsOn)
            PageRule()
            SwitchRow(icon: "bolt", title: tr("闪光灯"), isOn: $flashlightOn)
        }
    }

    /// 用身体来抽的那几样。
    private var bodily: some View {
        SettingsGroup(title: tr("用身体来抽"),
                      note: tr("贴近嘴边就是吸，拿开就是松口。贴近的时候屏幕会暗下来。")) {
            SwitchRow(icon: "mouth", title: tr("手机顶部贴近嘴边就吸"), isOn: $lipsOn)
            PageRule()
            SwitchRow(icon: "iphone.radiowaves.left.and.right", title: tr("甩一下手机弹烟灰"), isOn: $flickOn)
            PageRule()
            SwitchRow(icon: "gyroscope", title: tr("手机拿歪了，火和烟还是朝上"), isOn: $tiltOn)
            PageRule()
            // 第一次用的时候画面上会说一句怎么抽：做成过的不再说，这里可以让它从头再来一遍
            TapRow(icon: "arrow.counterclockwise", title: guideWasReset ? tr("下一根会再说一遍") : tr("再说一遍怎么抽"),
                   isAction: !guideWasReset) {
                Guide.reset()
                guideWasReset = true
            }
            .disabled(guideWasReset)
        }
    }

    /// 偶尔有一根不对劲。
    private var oddities: some View {
        SettingsGroup(note: tr("有的烟抽着抽着，会出一点不合常理的小事，碰上过的记在「记录」里。坐高铁过隧道，车厢的灯也可能灭几秒。")) {
            SwitchRow(icon: "questionmark.circle", title: tr("偶尔有一根不对劲"), isOn: $odditiesOn)
        }
    }

    /// 语言。
    private var tongue: some View {
        SettingsGroup {
            HStack(spacing: 8) {
                SettingTitle(icon: "globe", title: tr("语言"))
                Spacer(minLength: 8)
                Picker(tr("语言"), selection: chosenLanguage) {
                    ForEach(AppLanguage.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .tint(PageLook.dim)
            }
            .frame(minHeight: SettingRow.height)
        }
    }

    /// 桌面小组件：左边是它现在的样子（缩小了的），右边一句怎么加。
    private var widget: some View {
        SettingsGroup(title: tr("小组件")) {
            HStack(spacing: 14) {
                WidgetFace(journal: store.journal, shape: .small, now: .now, currency: currency)
                    .frame(width: 158, height: 158)
                    .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
                    .scaleEffect(0.54)
                    .frame(width: 85, height: 85)
                    .accessibilityHidden(true)
                Text(tr("长按桌面的空白处添加小组件，在列表里找到这个 App。锁屏上也能放。"))
                    .font(.subheadline)
                    .foregroundStyle(PageLook.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 14)
        }
    }

    /// 备份。两个选文件的页面各挂在自己的按钮上：挂在同一处的话只有后一个管用。
    private var backups: some View {
        SettingsGroup(title: tr("备份"),
                      note: tr("记录只存在这台手机上。用系统的备份换手机，它会跟着过去；删掉 App 就没了。想自己留一份，就导出到「文件」里，以后在这里恢复。")) {
            TapRow(icon: "square.and.arrow.up", title: tr("导出记录")) {
                exportFile = BackupFile(data: store.backupData)
                isExporting = true
            }
            .fileExporter(isPresented: $isExporting, document: exportFile, contentType: .json,
                          defaultFilename: BackupFile.filename()) { _ in
                exportFile = nil
            }
            PageRule()
            TapRow(icon: "square.and.arrow.down", title: tr("从备份恢复")) {
                isImporting = true
            }
            .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { result in
                readBackup(result)
            }
        }
    }

    /// 全套：买没买。没买的点进去看两种买法，买了的写着是哪一种；恢复购买也在这儿（换了手机、重装以后找回来）。
    private var fullSet: some View {
        SettingsGroup(note: restoreWord ?? tr("没买的款式，照样能在「换一款」里拿起来看、打着火。记录、小组件、备份一直免费。")) {
            NavigationLink {
                FullSetPage()
            } label: {
                LinkLabel(icon: "sparkles", title: tr("全套"), value: fullSetValue)
            }
            .buttonStyle(.plain)
            if shop.holding == .none {
                PageRule()
                TapRow(icon: "arrow.clockwise", title: tr("恢复购买"), isAction: true) {
                    restoreWord = nil
                    Task {
                        if !(await shop.restore()) {
                            restoreWord = tr("没找到买过的记录。")
                        }
                    }
                }
                .disabled(shop.isBusy)
            }
        }
    }

    /// 「全套」那一行右边写的：是哪一种，没买的是「看看」。
    private var fullSetValue: String {
        switch shop.holding {
        case .year: tr("一年")
        case .forever: tr("永久")
        case .none: shop.hasFullSet ? tr("测试版") : tr("看看")
        }
    }

    /// 只有测试版有的那一组。
    private var testing: some View {
        SettingsGroup(title: tr("测试版")) {
            // 商店里的商品还没建好的时候，测试的人靠它用得上要钱的款式
            SwitchRow(icon: "key", title: tr("当作买了全套"),
                      isOn: Binding(get: { shop.pretends }, set: { shop.pretend($0) }))
            PageRule()
            NavigationLink {
                OddityPickerView()
            } label: {
                LinkLabel(icon: "wand.and.stars", title: tr("下一根出哪样"),
                          value: OddityPick(stored: nextOddity)?.title ?? tr("碰运气"))
            }
            .buttonStyle(.plain)
            PageRule()
            NavigationLink {
                ReadingsView()
            } label: {
                LinkLabel(icon: "speedometer", title: tr("读数"))
            }
            .buttonStyle(.plain)
            if let error = store.saveError {
                PageRule()
                Text(tr("存盘出错：%@", error))
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 12)
            }
        }
    }

    /// 说法的来源、隐私说明、联系我们，和版本。
    private var about: some View {
        VStack(spacing: 22) {
            SettingsGroup {
                NavigationLink {
                    SourcesView()
                } label: {
                    LinkLabel(icon: "text.book.closed", title: tr("这些说法的来源"))
                }
                .buttonStyle(.plain)
                PageRule()
                NavigationLink {
                    PrivacyView()
                } label: {
                    LinkLabel(icon: "hand.raised", title: tr("隐私说明"))
                }
                .buttonStyle(.plain)
                // 苹果要求 App 里有找得到开发者的地方（审核 1.5）。邮箱还没定的时候没有这一行
                if !Contact.email.isEmpty {
                    PageRule()
                    TapRow(icon: "envelope", title: didCopyContact ? tr("邮箱复制好了") : tr("联系我们")) {
                        writeToUs()
                    }
                }
            }
            Text(tr("版本") + " " + appVersion)
                .font(.caption)
                .foregroundStyle(PageLook.faint)
                .frame(maxWidth: .infinity)
                .id(SettingsView.bottomRow)
        }
    }

    /// 联系我们：打开写邮件的界面；这台手机上没有能发邮件的 App，就把邮箱复制下来。
    private func writeToUs() {
        guard let url = URL(string: "mailto:" + Contact.email) else { return }
        openURL(url) { accepted in
            guard !accepted else { return }
            UIPasteboard.general.string = Contact.email
            didCopyContact = true
        }
    }

    // MARK: - 存取

    /// 为什么想戒：熬过一阵烟瘾以后给自己看的那句话。
    private var reason: Binding<String> {
        Binding(get: { store.journal.reason ?? "" },
                set: { store.setReason($0) })
    }

    /// 「抽烟习惯」底下那段小字：省了多少是怎么算的。
    private var habitsNote: String {
        let how = tr("省下的钱和天色都对着它算：以前这样买该花多少，减去真的花了多少。")
        return how + (store.journal.logStyle == .packs ? tr("刚买的先不扣，照以前的快慢该抽完了才算。")
            : tr("一包烟照 %@ 根算。", String(store.journal.profile.packSize)))
    }

    /// 以前一个星期买几包：一格一格走。
    private func stepWeekly(up: Bool) {
        var profile = store.journal.profile
        profile.packsPerWeek = Profile.weeklyStep(from: profile.weekly, up: up)
        store.updateProfile(profile)
    }

    private var packPrice: Binding<Double> {
        Binding(get: { store.journal.profile.packPrice },
                set: { newValue in
                    var profile = store.journal.profile
                    guard newValue != profile.packPrice else { return }
                    profile.packPrice = max(0, newValue)
                    // 下一次记买烟，先照新的价填
                    profile.buyPrice = nil
                    store.updateProfile(profile)
                })
    }

    /// 货币选的是哪一项：自己写的那种不管写了什么都算「自己写」。刚换成自己写的，先把原来的符号带过来。
    private var chosenCurrency: Binding<String> {
        Binding(get: { currency.hasPrefix(Money.own) ? Money.own : currency },
                set: { newValue in
                    store.setCurrency(newValue == Money.own ? Money.own + Money.symbol(currency) : newValue)
                })
    }

    /// 自己写的那个单位，最多十二个字母（中文是先打拼音的，留少了打不完）。
    private var ownCurrency: Binding<String> {
        Binding(get: { Money.symbol(currency) },
                set: { store.setCurrency(Money.own + String($0.prefix(12))) })
    }

    private var chosenLanguage: Binding<AppLanguage> {
        Binding(get: { AppLanguage(rawValue: language) ?? .current },
                set: { newValue in
                    AppLanguage.choose(newValue)
                    language = newValue.rawValue
                })
    }

    // MARK: - 备份

    /// 选好了备份文件：读出来，读得懂就问一句要不要换上，读不懂就说一声。
    private func readBackup(_ result: Result<URL, any Error>) {
        guard case .success(let url) = result else { return }
        // 从「文件」里选的文件，要先说一声才读得到
        let scoped = url.startAccessingSecurityScopedResource()
        let data = try? Data(contentsOf: url)
        if scoped {
            url.stopAccessingSecurityScopedResource()
        }
        let backup: Backup? = data.flatMap { Store.readBackup($0) }
        Task {
            // 选文件的那一页还在收起来，等它收完再弹框
            try? await Task.sleep(for: .milliseconds(400))
            if let backup {
                pendingBackup = backup
                isConfirmingRestore = true
            } else {
                backupFailed = true
            }
        }
    }

    /// 哪年哪月哪日，照现在的界面语言写。
    private static func day(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .long, time: .omitted, locale: AppLanguage.locale))
    }
}

private enum SettingRow {
    /// 一行至少多高。
    static let height: CGFloat = 56
}

/// 一组：上面可以有一个小标题，当中一块玻璃装着几行（行和行之间自己放 PageRule），底下可以有一段说明。
struct SettingsGroup<Content: View>: View {
    var title: String?
    var note: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                PageLabel(title)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 9)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) {
                content
            }
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity)
            .background(GlassPane(radius: 26))
            if let note {
                PageNote(note)
                    .padding(.horizontal, 10)
                    .padding(.top, 9)
            }
        }
    }
}

/// 一行的名目：前面一个金色的小图标，后面是字。
private struct SettingTitle: View {
    let icon: String
    let title: String
    var color = PageLook.ink

    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: icon)
                .font(.system(size: 17))
                .foregroundStyle(PageLook.gold)
                .frame(width: 26)
                .accessibilityHidden(true)
            Text(title)
                .foregroundStyle(color)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// 带开关的一行。
private struct SwitchRow: View {
    let icon: String
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            SettingTitle(icon: icon, title: title)
        }
        .tint(PageLook.gold)
        .frame(minHeight: SettingRow.height)
    }
}

/// 点一下做一件事的一行。isAction 的字是金色的（「再说一遍怎么抽」），别的后面带一个小箭头。
private struct TapRow: View {
    let icon: String
    let title: String
    var isAction = false
    let run: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: run) {
            HStack(spacing: 8) {
                SettingTitle(icon: icon, title: title,
                             color: isAction ? PageLook.gold : (isEnabled ? PageLook.ink : PageLook.dim))
                Spacer(minLength: 8)
                if !isAction, isEnabled {
                    RowArrow()
                }
            }
            .frame(minHeight: SettingRow.height)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 点进去是另一页的一行（放在 NavigationLink 里）：名目，右边可以有一个现在的值，最后一个小箭头。
private struct LinkLabel: View {
    let icon: String
    let title: String
    var value: String?

    var body: some View {
        HStack(spacing: 8) {
            SettingTitle(icon: icon, title: title)
            Spacer(minLength: 8)
            if let value {
                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(PageLook.dim)
            }
            RowArrow()
        }
        .frame(minHeight: SettingRow.height)
        .contentShape(Rectangle())
    }
}

/// 一行最右边的小箭头。
private struct RowArrow: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(PageLook.faint)
            .accessibilityHidden(true)
    }
}

/// 导出的那份备份：一个 JSON 文件，内容跟存在手机上的记录一样。
private struct BackupFile: FileDocument {
    static let readableContentTypes: [UTType] = [.json]

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }

    /// 文件名带上日期，比如「NotACig-2026-12-16」（扩展名系统会加）。
    static func filename(now: Date = .now) -> String {
        "NotACig-" + now.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
    }
}

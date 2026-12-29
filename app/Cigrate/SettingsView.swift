import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// 「设置」：抽烟习惯（用来算省了多少钱）、声音、震动和闪光灯、用身体来抽的几样、语言、小组件、备份、版本；
/// 测试版多两样：挑下一根出哪样「不对劲」、几样读数（吹气、甩手机、画面跟不跟得上）。
/// 样子是 2026-12-29 重做的（见 PageStyle）：不用系统的灰列表，自己排——一组一块淡底，每一行前面一个小图标，
/// 开关是琥珀色的。版式在 prototype/pages/index.html。这一页是静止的，系统的开关、加减、输入框在这里照常能用
/// （不能用的是盖在「窗边」上面的东西，见 AGENTS.md）。
struct SettingsView: View {
    /// 最底下那一行的标记：云端截下半截的时候滚到它。
    private static let bottomRow = "bottom"

    @Environment(Store.self) private var store
    @AppStorage(AppSettings.language) private var language = ""
    @AppStorage(AppSettings.sound) private var soundOn = true
    @AppStorage(AppSettings.haptics) private var hapticsOn = true
    @AppStorage(AppSettings.flashlight) private var flashlightOn = true
    @AppStorage(AppSettings.blow) private var blowOn = true
    @AppStorage(AppSettings.lips) private var lipsOn = true
    @AppStorage(AppSettings.flick) private var flickOn = true
    @AppStorage(AppSettings.tilt) private var tiltOn = true
    @AppStorage(AppSettings.oddities) private var odditiesOn = true
    /// 测试版里点名要下一根出的那一样（OddityPick 存的名字），出过就空了。
    @AppStorage(AppSettings.nextOddity) private var nextOddity = ""
    @State private var micAccess = Breath.Access.unknown
    @State private var isTestBuild = false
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
    /// 往下滚了没有：滚了，顶上那一行垫实。
    @State private var isScrolled = false
    /// 去「窗边」、去「记录」：这一页没有标签栏，靠顶上那一行小字。
    let go: (RootTab) -> Void

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                let top = proxy.safeAreaInsets.top
                ZStack(alignment: .top) {
                    ScrollViewReader { scroller in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 26) {
                                habits
                                feel
                                bodily
                                oddities
                                tongue
                                widget
                                backups
                                if isTestBuild {
                                    testing
                                }
                                about
                            }
                            .padding(.horizontal, PageLook.side)
                            .padding(.top, top + PageLook.barHeight + 14)
                            .padding(.bottom, 44)
                            .background(alignment: .top) {
                                ScrollMark(isScrolled: $isScrolled)
                            }
                        }
                        .coordinateSpace(.named(PageLook.space))
                        .scrollDismissesKeyboard(.interactively)
                        .task {
                            micAccess = Breath.access
                            isTestBuild = await BuildInfo.isTestBuild()
                            if PreviewScreen.requested == .settingsMore {
                                // 云端截下半截：等这一页排好了再滚到底
                                try? await Task.sleep(for: .milliseconds(600))
                                scroller.scrollTo(SettingsView.bottomRow, anchor: .bottom)
                            }
                        }
                    }
                    PageBar(title: tr("设置"), other: tr("记录"), top: top, isSolid: isScrolled) {
                        go(.ritual)
                    } onOther: {
                        go(.stats)
                    }
                }
                .ignoresSafeArea(edges: .top)
                .modifier(PageArrival())
            }
            .background(SettingsGlow())
            .toolbar(.hidden, for: .navigationBar)
            .toolbar(.hidden, for: .tabBar)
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

    /// 抽烟习惯：以前一天几根、一包几根、一包多少钱、为什么想少抽。
    private var habits: some View {
        SettingsGroup(title: tr("抽烟习惯"), note: tr("省下的钱照以前的抽法算：本来会抽的烟，减去记下的真烟。")) {
            Stepper(value: perDay, in: 1...99) {
                SettingTitle(icon: "calendar", title: tr("以前一天抽 %@ 根", String(store.journal.profile.perDay)))
            }
            .frame(minHeight: SettingRow.height)
            PageRule()
            Stepper(value: packSize, in: 1...40) {
                SettingTitle(icon: "shippingbox", title: tr("一包 %@ 根", String(store.journal.profile.packSize)))
            }
            .frame(minHeight: SettingRow.height)
            PageRule()
            HStack(spacing: 6) {
                SettingTitle(icon: "banknote", title: tr("一包多少钱"))
                // 是哪种钱写在旁边：记录页里省下的钱就是照这种钱算的
                Text(Money.symbol)
                    .foregroundStyle(Theme.secondary)
                    .accessibilityHidden(true)
                Spacer(minLength: 8)
                TextField("", value: packPrice, format: .number)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .font(Theme.serif(19))
                    .foregroundStyle(Theme.text)
                    .frame(width: 100)
                    .accessibilityLabel(tr("一包多少钱"))
            }
            .frame(minHeight: SettingRow.height)
            PageRule()
            VStack(alignment: .leading, spacing: 6) {
                Text(tr("为什么想少抽"))
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
                TextField(tr("写一句给自己看，可以不写"), text: reason, axis: .vertical)
                    .lineLimit(1...3)
                    .foregroundStyle(Theme.text)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 14)
        }
    }

    /// 声音、震动、闪光灯。
    private var feel: some View {
        SettingsGroup(title: tr("声音和手感"),
                      note: tr("手机开着静音的时候没有声音。闪光灯是火打着的那一下，手机背面亮一下；走一程的时候不闪。")) {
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
                      note: tr("吹气要用麦克风：只听气流有多大，不录音，也不上传。开着吹气的时候，手机的静音开关管不住声音，要安静就把上面的声音关掉。贴近嘴边的时候屏幕会暗下来。")) {
            SwitchRow(icon: "wind", title: tr("对着手机吹气，把烟吐出来"), isOn: blowChoice)
            if blowOn, micAccess == .unknown {
                PageRule()
                TapRow(icon: "mic", title: tr("允许使用麦克风"), isAction: true) {
                    askForMic()
                }
            } else if blowOn, micAccess == .denied {
                PageRule()
                TapRow(icon: "mic.slash", title: tr("麦克风没有打开，去系统设置里允许"), isAction: true) {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            }
            PageRule()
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
                .tint(Theme.secondary)
            }
            .frame(minHeight: SettingRow.height)
        }
    }

    /// 桌面小组件：左边是它现在的样子（缩小了的），右边一句怎么加。
    private var widget: some View {
        SettingsGroup(title: tr("小组件")) {
            HStack(spacing: 14) {
                WidgetFace(journal: store.journal, shape: .small, now: .now)
                    .frame(width: 158, height: 158)
                    .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
                    .scaleEffect(0.54)
                    .frame(width: 85, height: 85)
                    .accessibilityHidden(true)
                Text(tr("长按桌面的空白处添加小组件，在列表里找到这个 App。锁屏上也能放。"))
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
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

    /// 只有测试版有的那一组。
    private var testing: some View {
        SettingsGroup(title: tr("测试版")) {
            NavigationLink {
                OddityPickerView()
                    .toolbar(.hidden, for: .tabBar)
            } label: {
                LinkLabel(icon: "wand.and.stars", title: tr("下一根出哪样"),
                          value: OddityPick(stored: nextOddity)?.title ?? tr("碰运气"))
            }
            .buttonStyle(.plain)
            PageRule()
            NavigationLink {
                ReadingsView()
                    .toolbar(.hidden, for: .tabBar)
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

    /// 隐私说明和版本。
    private var about: some View {
        VStack(spacing: 22) {
            SettingsGroup {
                NavigationLink {
                    PrivacyView()
                        .toolbar(.hidden, for: .tabBar)
                } label: {
                    LinkLabel(icon: "hand.raised", title: tr("隐私说明"))
                }
                .buttonStyle(.plain)
            }
            Text(tr("版本") + " " + appVersion)
                .font(.caption)
                .foregroundStyle(Theme.secondary.opacity(0.7))
                .frame(maxWidth: .infinity)
                .id(SettingsView.bottomRow)
        }
    }

    // MARK: - 存取

    /// 为什么想戒：熬过一阵烟瘾以后给自己看的那句话。
    private var reason: Binding<String> {
        Binding(get: { store.journal.reason ?? "" },
                set: { store.setReason($0) })
    }

    private var perDay: Binding<Int> {
        Binding(get: { store.journal.profile.perDay },
                set: { newValue in
                    var profile = store.journal.profile
                    profile.cigarettesPerDay = newValue
                    store.updateProfile(profile)
                })
    }

    private var packSize: Binding<Int> {
        Binding(get: { store.journal.profile.packSize },
                set: { newValue in
                    var profile = store.journal.profile
                    profile.packSize = newValue
                    store.updateProfile(profile)
                })
    }

    private var packPrice: Binding<Double> {
        Binding(get: { store.journal.profile.packPrice },
                set: { newValue in
                    var profile = store.journal.profile
                    profile.packPrice = max(0, newValue)
                    store.updateProfile(profile)
                })
    }

    /// 「对着手机吹气」的开关：打开的时候没问过麦克风权限就问一下；关掉的时候把麦克风和声音会话都还原。
    private var blowChoice: Binding<Bool> {
        Binding(get: { blowOn },
                set: { newValue in
                    blowOn = newValue
                    if newValue {
                        askForMic()
                    } else {
                        Breath.stop(forGood: true)
                    }
                })
    }

    private func askForMic() {
        Task {
            if Breath.access == .unknown {
                _ = await Breath.ask()
            }
            micAccess = Breath.access
        }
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

/// 这一页的底：深色上面，顶上透出一团火光。
private struct SettingsGlow: View {
    var body: some View {
        ZStack {
            Theme.background
            RadialGradient(colors: [Theme.ember.opacity(0.16), Theme.ember.opacity(0)],
                           center: UnitPoint(x: 0.5, y: 0), startRadius: 0, endRadius: 340)
        }
        .ignoresSafeArea()
    }
}

private enum SettingRow {
    /// 一行至少多高。
    static let height: CGFloat = 54
}

/// 一组：上面可以有一个小标题，当中一块淡底装着几行（行和行之间自己放 PageRule），底下可以有一段说明。
private struct SettingsGroup<Content: View>: View {
    var title: String?
    var note: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                PageLabel(title)
                    .padding(.horizontal, 6)
                    .padding(.bottom, 9)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) {
                content
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            .background(PageLook.ground, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            if let note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(Theme.secondary.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 6)
                    .padding(.top, 9)
            }
        }
    }
}

/// 一行的名目：前面一个琥珀色的小图标，后面是字。
private struct SettingTitle: View {
    let icon: String
    let title: String
    var color = Theme.text

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 17))
                .foregroundStyle(Theme.amber)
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
        .tint(Theme.amber)
        .frame(minHeight: SettingRow.height)
    }
}

/// 点一下做一件事的一行。isAction 的字是琥珀色的（「允许使用麦克风」「再说一遍怎么抽」），别的后面带一个小箭头。
private struct TapRow: View {
    let icon: String
    let title: String
    var isAction = false
    let run: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: run) {
            HStack(spacing: 8) {
                SettingTitle(icon: icon, title: title, color: isAction ? Theme.amber : (isEnabled ? Theme.text : Theme.secondary))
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
                    .foregroundStyle(Theme.secondary)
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
            .foregroundStyle(Theme.secondary.opacity(0.6))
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

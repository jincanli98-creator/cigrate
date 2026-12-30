import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// 「设置」：抽烟习惯和货币（用来算省了多少钱）、窗外虚不虚、声音、震动和闪光灯、用身体来抽的几样、语言、小组件、备份、版本；
/// 测试版多两样：挑下一根出哪样「不对劲」、几样读数（吹气、甩手机、画面跟不跟得上）。
struct SettingsView: View {
    /// 最底下那一行的标记：云端截下半截的时候滚到它。
    private static let bottomRow = "bottom"

    @Environment(Store.self) private var store
    @AppStorage(AppSettings.language) private var language = ""
    @AppStorage(AppSettings.currency) private var currency = ""
    @AppStorage(AppSettings.soften) private var softensWindow = false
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

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroller in
                Form {
                    Section {
                        Stepper(tr("以前一天抽 %@ 根", String(store.journal.profile.perDay)), value: perDay, in: 1...99)
                        Stepper(tr("一包 %@ 根", String(store.journal.profile.packSize)), value: packSize, in: 1...40)
                        HStack {
                            Text(tr("一包多少钱"))
                            Text(Money.symbol(currency))
                                .foregroundStyle(Theme.secondary)
                                .accessibilityHidden(true)
                            Spacer()
                            TextField("", value: packPrice, format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 100)
                        }
                        Picker(tr("货币"), selection: chosenCurrency) {
                            Text(tr("跟着手机（%@）", Money.symbol(""))).tag("")
                            ForEach(Money.listed, id: \.self) { code in
                                Text(Money.title(code)).tag(code)
                            }
                            Text(tr("自己写")).tag(Money.own)
                        }
                        if currency.hasPrefix(Money.own) {
                            TextField(tr("比如：元"), text: ownCurrency)
                        }
                        TextField(tr("为什么想少抽"), text: reason, axis: .vertical)
                            .lineLimit(1...3)
                    } header: {
                        Text(tr("抽烟习惯"))
                    } footer: {
                        Text(tr("省下的钱照以前的抽法算：本来会抽的烟，减去记下的真烟。"))
                    }

                    Section {
                        Toggle(tr("点着以后，窗外虚掉"), isOn: $softensWindow)
                    } footer: {
                        Text(tr("像眼睛看着火头那样，窗外的灯化成一片光斑。关着的时候，窗外一直看得清。"))
                    }
                    .tint(Theme.ember)

                    Section {
                        Toggle(tr("声音"), isOn: $soundOn)
                        Toggle(tr("震动"), isOn: $hapticsOn)
                        Toggle(tr("闪光灯"), isOn: $flashlightOn)
                    } footer: {
                        Text(tr("手机开着静音的时候没有声音。闪光灯是火打着的那一下，手机背面亮一下；走一程的时候不闪。"))
                    }
                    .tint(Theme.ember)

                    Section {
                        Toggle(tr("对着手机吹气，把烟吐出来"), isOn: blowChoice)
                        if blowOn, micAccess == .unknown {
                            Button(tr("允许使用麦克风")) {
                                askForMic()
                            }
                        } else if blowOn, micAccess == .denied {
                            Button(tr("麦克风没有打开，去系统设置里允许")) {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    UIApplication.shared.open(url)
                                }
                            }
                        }
                        Toggle(tr("手机顶部贴近嘴边就吸"), isOn: $lipsOn)
                        Toggle(tr("甩一下手机弹烟灰"), isOn: $flickOn)
                        Toggle(tr("手机拿歪了，火和烟还是朝上"), isOn: $tiltOn)
                        // 第一次用的时候画面上会说一句怎么抽：做成过的不再说，这里可以让它从头再来一遍
                        Button(guideWasReset ? tr("下一根会再说一遍") : tr("再说一遍怎么抽")) {
                            Guide.reset()
                            guideWasReset = true
                        }
                        .disabled(guideWasReset)
                    } header: {
                        Text(tr("用身体来抽"))
                    } footer: {
                        Text(tr("吹气要用麦克风：只听气流有多大，不录音，也不上传。开着吹气的时候，手机的静音开关管不住声音，要安静就把上面的声音关掉。贴近嘴边的时候屏幕会暗下来。"))
                    }
                    .tint(Theme.ember)

                    Section {
                        Toggle(tr("偶尔有一根不对劲"), isOn: $odditiesOn)
                    } footer: {
                        Text(tr("有的烟抽着抽着，会出一点不合常理的小事，碰上过的记在「记录」里。坐高铁过隧道，车厢的灯也可能灭几秒。"))
                    }
                    .tint(Theme.ember)

                    Section {
                        Picker(tr("语言"), selection: chosenLanguage) {
                            ForEach(AppLanguage.allCases) { option in
                                Text(option.title).tag(option)
                            }
                        }
                    }

                    // 桌面小组件：左边是它现在的样子（缩小了的），右边一句怎么加
                    Section {
                        HStack(spacing: 14) {
                            WidgetFace(journal: store.journal, shape: .small, now: .now)
                                .frame(width: 158, height: 158)
                                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                                .scaleEffect(0.5)
                                .frame(width: 79, height: 79)
                                .accessibilityHidden(true)
                            Text(tr("长按桌面的空白处添加小组件，在列表里找到这个 App。锁屏上也能放。"))
                                .font(.subheadline)
                                .foregroundStyle(Theme.secondary)
                        }
                    } header: {
                        Text(tr("小组件"))
                    }

                    // 两个选文件的页面各挂在自己的按钮上：挂在同一处的话只有后一个管用
                    Section {
                        Button(tr("导出记录")) {
                            exportFile = BackupFile(data: store.backupData)
                            isExporting = true
                        }
                        .fileExporter(isPresented: $isExporting, document: exportFile, contentType: .json,
                                      defaultFilename: BackupFile.filename()) { _ in
                            exportFile = nil
                        }
                        Button(tr("从备份恢复")) {
                            isImporting = true
                        }
                        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { result in
                            readBackup(result)
                        }
                    } header: {
                        Text(tr("备份"))
                    } footer: {
                        Text(tr("记录只存在这台手机上。用系统的备份换手机，它会跟着过去；删掉 App 就没了。想自己留一份，就导出到「文件」里，以后在这里恢复。"))
                    }

                    if isTestBuild {
                        Section(tr("测试版")) {
                            NavigationLink {
                                OddityPickerView()
                            } label: {
                                LabeledContent(tr("下一根出哪样"),
                                               value: OddityPick(stored: nextOddity)?.title ?? tr("碰运气"))
                            }
                            NavigationLink(tr("读数")) {
                                ReadingsView()
                            }
                            if let error = store.saveError {
                                Text(tr("存盘出错：%@", error))
                                    .foregroundStyle(.red)
                            }
                        }
                    }

                    Section {
                        NavigationLink(tr("隐私说明")) {
                            PrivacyView()
                        }
                        LabeledContent(tr("版本"), value: appVersion)
                            .id(SettingsView.bottomRow)
                    }
                }
                .scrollDismissesKeyboard(.interactively)
                .navigationTitle(tr("设置"))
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
        }
    }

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

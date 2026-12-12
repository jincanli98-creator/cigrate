import SwiftUI

/// 「设置」：抽烟习惯（用来算省了多少钱）、语言、版本；测试版多一个调参面板。
struct SettingsView: View {
    @Environment(Store.self) private var store
    @AppStorage(AppSettings.language) private var language = ""
    @AppStorage(AppSettings.sound) private var soundOn = true
    @AppStorage(AppSettings.haptics) private var hapticsOn = true
    @State private var isTestBuild = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper(tr("以前一天抽 %@ 根", String(store.journal.profile.perDay)), value: perDay, in: 1...99)
                    Stepper(tr("一包 %@ 根", String(store.journal.profile.packSize)), value: packSize, in: 1...40)
                    HStack {
                        Text(tr("一包多少钱"))
                        Spacer()
                        TextField("", value: packPrice, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 100)
                    }
                } header: {
                    Text(tr("抽烟习惯"))
                } footer: {
                    Text(tr("省下的钱照以前的抽法算：本来会抽的烟，减去记下的真烟。"))
                }

                Section {
                    Toggle(tr("声音"), isOn: $soundOn)
                    Toggle(tr("震动"), isOn: $hapticsOn)
                } footer: {
                    Text(tr("手机开着静音的时候没有声音。"))
                }
                .tint(Theme.ember)

                Section {
                    Picker(tr("语言"), selection: chosenLanguage) {
                        ForEach(AppLanguage.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                }

                if isTestBuild {
                    Section(tr("测试版")) {
                        NavigationLink(tr("调参面板")) {
                            TuningView()
                        }
                        if let error = store.saveError {
                            Text(tr("存盘出错：%@", error))
                                .foregroundStyle(.red)
                        }
                    }
                }

                Section {
                    LabeledContent(tr("版本"), value: appVersion)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(tr("设置"))
            .task {
                isTestBuild = await BuildInfo.isTestBuild()
            }
        }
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

    private var chosenLanguage: Binding<AppLanguage> {
        Binding(get: { AppLanguage(rawValue: language) ?? .current },
                set: { newValue in
                    AppLanguage.choose(newValue)
                    language = newValue.rawValue
                })
    }
}

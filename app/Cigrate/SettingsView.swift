import SwiftUI
import UIKit

/// 「设置」：抽烟习惯（用来算省了多少钱）、声音和震动、用身体来抽的几样、语言、版本；测试版多一个调参面板。
struct SettingsView: View {
    @Environment(Store.self) private var store
    @AppStorage(AppSettings.language) private var language = ""
    @AppStorage(AppSettings.sound) private var soundOn = true
    @AppStorage(AppSettings.haptics) private var hapticsOn = true
    @AppStorage(AppSettings.blow) private var blowOn = true
    @AppStorage(AppSettings.lips) private var lipsOn = true
    @AppStorage(AppSettings.flick) private var flickOn = true
    @State private var micAccess = Breath.Access.unknown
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
                    TextField(tr("为什么想戒"), text: reason, axis: .vertical)
                        .lineLimit(1...3)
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
                } header: {
                    Text(tr("用身体来抽"))
                } footer: {
                    Text(tr("吹气要用麦克风：只听气流有多大，不录音，也不上传。开着吹气的时候，手机的静音开关管不住声音，要安静就把上面的声音关掉。贴近嘴边的时候屏幕会暗下来。"))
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
                micAccess = Breath.access
                isTestBuild = await BuildInfo.isTestBuild()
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
}

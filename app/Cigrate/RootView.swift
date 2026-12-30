import SwiftUI

/// 底下三个标签页。
enum RootTab: Hashable {
    case ritual, stats, settings
}

/// 最外面一层：三个标签页。「窗边」那一页铺满整个屏幕，抽着的时候标签栏收起来（RitualView.showsTabs）。
struct RootView: View {
    @State private var tab = RootView.initialTab
    /// 开头那一页还没看过（云端截图的时候不出来，除非点名要截它）。
    @State private var showsWelcome = PreviewScreen.requested == nil
        ? !UserDefaults.standard.bool(forKey: AppSettings.welcomed) : PreviewScreen.requested == .welcome
    @AppStorage(AppSettings.language) private var language = ""

    var body: some View {
        TabView(selection: $tab) {
            RitualView(isCovered: showsWelcome)
                // 标签上写「窗边」，不写「抽一根」：苹果不许鼓励吸烟（审核 1.4.3），故事里这一页也本来就是窗边。
                // 代码和说明里还把这一页叫「抽一根」（RitualView），用户看不到，不用改
                .tabItem { Label(tr("窗边"), systemImage: "flame") }
                .tag(RootTab.ritual)
            StatsView()
                .tabItem { Label(tr("记录"), systemImage: "chart.bar") }
                .tag(RootTab.stats)
            SettingsView()
                .tabItem { Label(tr("设置"), systemImage: "gearshape") }
                .tag(RootTab.settings)
        }
        .tint(Theme.ember)
        // 窗边只剩画面：钟点、电量也收起来
        .statusBarHidden(tab == .ritual && !showsWelcome)
        .fullScreenCover(isPresented: $showsWelcome) {
            WelcomeView {
                UserDefaults.standard.set(true, forKey: AppSettings.welcomed)
                showsWelcome = false
            }
            .environment(\.locale, AppLanguage.locale)
        }
        // 设置里换了语言：整个界面重建一遍，tr() 重新查
        .id(language)
        .environment(\.locale, AppLanguage.locale)
        #if DEBUG
        .task { await tour() }
        #endif
    }

    #if DEBUG
    /// 云端截图：「-tour YES」自己在三页之间来回切，隔三秒换一页，看真的切过去的时候每一页出不出得来
    /// （-previewScreen 是跳过淡入直接摆好的，走不到这条路）。配「-welcomed YES」用，不然开头那一页盖在上面。
    private func tour() async {
        guard UserDefaults.standard.bool(forKey: "tour") else { return }
        for next in [RootTab.stats, .settings, .ritual, .settings, .stats, .ritual] {
            try? await Task.sleep(for: .seconds(3))
            tab = next
        }
    }
    #endif

    private static var initialTab: RootTab {
        switch PreviewScreen.requested {
        case .stats, .statsMiddle, .statsMore, .statsWindow: .stats
        case .settings, .settingsMore: .settings
        default: .ritual
        }
    }
}

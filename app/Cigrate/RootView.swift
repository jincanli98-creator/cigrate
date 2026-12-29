import SwiftUI

/// 底下三个标签页。
enum RootTab: Hashable {
    case ritual, stats, settings
}

/// 最外面一层：三页。哪一页都不露标签栏（2026-12-29：「窗边」先收的，另外两页跟着收了）：
/// 「窗边」靠角上的小字去另外两页，另外两页顶上一行小字回来、互相去（PageBar）。
/// 底下还是系统的 TabView，只是把栏藏了：这样换页的时候「窗边」照常收到看得见、看不见
/// （麦克风、画面、声音跟着停、跟着开），它里面的东西也都留着。
struct RootView: View {
    @State private var tab = RootView.initialTab
    /// 开头那一页还没看过（云端截图的时候不出来，除非点名要截它）。
    @State private var showsWelcome = PreviewScreen.requested == nil
        ? !UserDefaults.standard.bool(forKey: AppSettings.welcomed) : PreviewScreen.requested == .welcome
    @AppStorage(AppSettings.language) private var language = ""

    var body: some View {
        TabView(selection: $tab) {
            RitualView(isCovered: showsWelcome) { tab = $0 }
                // 标签上写「窗边」，不写「抽一根」：苹果不许鼓励吸烟（审核 1.4.3），故事里这一页也本来就是窗边。
                // 代码和说明里还把这一页叫「抽一根」（RitualView），用户看不到，不用改
                .tabItem { Label(tr("窗边"), systemImage: "flame") }
                .tag(RootTab.ritual)
            StatsView { tab = $0 }
                .tabItem { Label(tr("记录"), systemImage: "chart.bar") }
                .tag(RootTab.stats)
            SettingsView { tab = $0 }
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
    }

    private static var initialTab: RootTab {
        switch PreviewScreen.requested {
        case .stats, .statsMiddle, .statsMore, .statsWindow: .stats
        case .settings, .settingsMore: .settings
        default: .ritual
        }
    }
}

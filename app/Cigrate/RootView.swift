import SwiftUI

/// 最外面一层：底下三个标签页。
struct RootView: View {
    private enum Tab: Hashable {
        case ritual, stats, settings
    }

    @State private var tab = RootView.initialTab
    /// 开头那一页还没看过（云端截图的时候不出来，除非点名要截它）。
    @State private var showsWelcome = PreviewScreen.requested == nil
        ? !UserDefaults.standard.bool(forKey: AppSettings.welcomed) : PreviewScreen.requested == .welcome
    @AppStorage(AppSettings.language) private var language = ""

    var body: some View {
        TabView(selection: $tab) {
            RitualView()
                // 标签上写「窗边」，不写「抽一根」：苹果不许鼓励吸烟（审核 1.4.3），故事里这一页也本来就是窗边。
                // 代码和说明里还把这一页叫「抽一根」（RitualView），用户看不到，不用改
                .tabItem { Label(tr("窗边"), systemImage: "flame") }
                .tag(Tab.ritual)
            StatsView()
                .tabItem { Label(tr("记录"), systemImage: "chart.bar") }
                .tag(Tab.stats)
            SettingsView()
                .tabItem { Label(tr("设置"), systemImage: "gearshape") }
                .tag(Tab.settings)
        }
        .tint(Theme.ember)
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

    private static var initialTab: Tab {
        switch PreviewScreen.requested {
        case .stats, .statsMiddle, .statsMore, .statsWindow: .stats
        case .settings, .settingsMore: .settings
        default: .ritual
        }
    }
}

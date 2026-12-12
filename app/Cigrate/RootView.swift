import SwiftUI

/// 最外面一层：底下三个标签页。
struct RootView: View {
    private enum Tab: Hashable {
        case ritual, stats, settings
    }

    @State private var tab = RootView.initialTab
    @AppStorage(AppSettings.language) private var language = ""

    var body: some View {
        TabView(selection: $tab) {
            RitualView()
                .tabItem { Label(tr("抽一根"), systemImage: "flame") }
                .tag(Tab.ritual)
            StatsView()
                .tabItem { Label(tr("记录"), systemImage: "chart.bar") }
                .tag(Tab.stats)
            SettingsView()
                .tabItem { Label(tr("设置"), systemImage: "gearshape") }
                .tag(Tab.settings)
        }
        .tint(Theme.ember)
        // 设置里换了语言：整个界面重建一遍，tr() 重新查
        .id(language)
        .environment(\.locale, AppLanguage.locale)
    }

    private static var initialTab: Tab {
        switch PreviewScreen.requested {
        case .stats, .statsMore: .stats
        case .settings: .settings
        default: .ritual
        }
    }
}

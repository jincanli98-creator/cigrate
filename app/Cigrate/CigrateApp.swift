import SwiftUI
import UIKit

@main
struct CigrateApp: App {
    private let store: Store
    /// 「全套」买没买、怎么买。
    private let shop: Shop

    init() {
        // 云端截图时用示例数据，不读也不写手机上的存档（见 AppInfo.swift 的 PreviewScreen）
        store = PreviewScreen.requested == nil ? Store() : Store.sample()
        shop = PreviewScreen.requested == nil ? Shop() : Shop.sample()
        shop.start()
        // 每一页顶上的大标题用衬线字（跟记录页的数字一样）
        let large = UIFont.preferredFont(forTextStyle: .largeTitle)
        if let serif = large.fontDescriptor.withDesign(.serif)?.withSymbolicTraits(.traitBold) {
            UINavigationBar.appearance().largeTitleTextAttributes = [.font: UIFont(descriptor: serif, size: 0)]
        }
    }

    var body: some Scene {
        WindowGroup {
            if PreviewScreen.requested == .widgets {
                // 云端截图：小组件的几种样子（见 WidgetGallery）
                WidgetGallery()
                    .environment(store)
            } else if PreviewScreen.requested == .oddityPicker {
                // 云端截图：测试版里挑「下一根出哪样」的那一页
                NavigationStack {
                    OddityPickerView()
                }
                .environment(store)
            } else if PreviewScreen.requested == .logStyle {
                // 云端截图：真烟怎么记（第一次打开的第二页）
                LogStyleView(style: store.journal.logStyle) {}
                    .environment(store)
            } else if PreviewScreen.requested == .readings {
                NavigationStack {
                    ReadingsView()
                }
                .environment(store)
            } else if PreviewScreen.requested == .sources {
                NavigationStack {
                    SourcesView()
                }
            } else if PreviewScreen.requested == .fullSet {
                // 云端截图：设置里点进去的「全套」那一页
                NavigationStack {
                    FullSetPage()
                }
                .environment(store)
                .environment(shop)
            } else {
                RootView()
                    .environment(store)
                    .environment(shop)
            }
        }
    }
}

import SwiftUI

@main
struct CigrateApp: App {
    private let store: Store

    init() {
        // 云端截图时用示例数据，不读也不写手机上的存档（见 AppInfo.swift 的 PreviewScreen）
        store = PreviewScreen.requested == nil ? Store() : Store.sample()
    }

    var body: some Scene {
        WindowGroup {
            if PreviewScreen.requested == .widgets {
                // 云端截图：小组件的几种样子（见 WidgetGallery）
                WidgetGallery()
                    .environment(store)
            } else {
                RootView()
                    .environment(store)
            }
        }
    }
}

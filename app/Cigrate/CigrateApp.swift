import SwiftUI
import UIKit

@main
struct CigrateApp: App {
    private let store: Store

    init() {
        // 云端截图时用示例数据，不读也不写手机上的存档（见 AppInfo.swift 的 PreviewScreen）
        store = PreviewScreen.requested == nil ? Store() : Store.sample()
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
            } else if PreviewScreen.requested == .lighters {
                // 云端截图：一类打火机的几种外壳、几种火的颜色
                LighterGallery()
                    .environment(store)
            } else if PreviewScreen.requested == .cigarettes {
                // 云端截图：几种烟没点着、抽了一会儿的样子
                CigaretteGallery()
                    .environment(store)
            } else if PreviewScreen.requested == .smokes {
                // 云端截图：六种烟雾的颜色
                SmokeGallery()
                    .environment(store)
            } else if PreviewScreen.requested == .oddityPicker {
                // 云端截图：测试版里挑「下一根出哪样」的那一页
                NavigationStack {
                    OddityPickerView()
                }
                .environment(store)
            } else {
                RootView()
                    .environment(store)
            }
        }
    }
}

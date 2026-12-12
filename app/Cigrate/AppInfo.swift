import Foundation
import StoreKit

/// UserDefaults 里的键。
enum AppSettings {
    /// 界面语言（AppLanguage 的 rawValue），空的是还没选过、跟着手机。
    static let language = "appLanguage"
    /// 调参面板改过的手感参数（Tuning 的 JSON）。没改过就没有这个键。
    static let tuning = "tuning"
}

/// 比如「0.1 (12)」。
var appVersion: String {
    let info = Bundle.main.infoDictionary
    let short = info?["CFBundleShortVersionString"] as? String ?? "?"
    let build = info?["CFBundleVersion"] as? String ?? "?"
    return "\(short) (\(build))"
}

enum BuildInfo {
    /// 是不是测试版：调试编译的，或者 TestFlight 装的（StoreKit 的环境不是正式）。测试版才有调参面板。
    static func isTestBuild() async -> Bool {
        #if DEBUG
        return true
        #else
        guard let transaction = try? await AppTransaction.shared,
              case .verified(let app) = transaction else { return false }
        return app.environment != .production
        #endif
    }
}

/// 只给云端编译机截图、录视频用（.github/workflows/app-preview.yml）。
/// 没有 Mac 看不到界面，所以在模拟器里带「-previewScreen 名字」启动：直接打开那个画面，用示例数据。
/// 只在调试编译里认这个参数，正式版里永远是 nil。
enum PreviewScreen: String {
    /// 「抽一根」，还没点着。
    case ritual
    /// 「抽一根」，自己演示一遍：用打火机点着，再一口一口吸。云端隔一秒截一张图、录视频，看动起来的样子。
    case smoking
    /// 「抽一根」，停在「现在还想抽吗」。
    case asking
    /// 「记录」。
    case stats
    /// 「设置」。
    case settings

    static let requested: PreviewScreen? = {
        #if DEBUG
        return PreviewScreen(rawValue: UserDefaults.standard.string(forKey: "previewScreen") ?? "")
        #else
        return nil
        #endif
    }()
}

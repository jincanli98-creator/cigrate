import Foundation

/// 界面语言：简体中文、English。设置里选，马上生效。
/// 没选过就跟着手机：系统挑的是哪个就用哪个，这两种以外的都显示英文。选过以后一直用选的那个。
/// 写法跟「一滑长图」一样：选了语言以后 tr() 直接查那个语言的 .lproj，不经过 Bundle.main。
/// 要加语言：这里加一个 case，Localizable.xcstrings 和 InfoPlist.xcstrings 补上译文，
/// gen_project.py 和 check_strings.py 的 LANGUAGES 各加一项。
enum AppLanguage: String, CaseIterable, Identifiable {
    case simplifiedChinese = "zh-Hans"
    case english = "en"

    var id: String { rawValue }

    /// 设置里显示的名字。用它自己的文字写，选错了也认得出来。
    var title: String {
        switch self {
        case .simplifiedChinese: "简体中文"  // 原样显示
        case .english: "English"
        }
    }

    /// 选过的语言；没选过是 nil。
    static var chosen: AppLanguage? {
        AppLanguage(rawValue: UserDefaults.standard.string(forKey: AppSettings.language) ?? "")
    }

    /// 现在用的语言。没选过就看系统给 App 挑的是哪个（就是 .lproj 的名字）。
    static var current: AppLanguage {
        if let chosen { return chosen }
        let system = Bundle.main.preferredLocalizations.first ?? "en"
        return system.hasPrefix("zh") ? .simplifiedChinese : .english
    }

    /// 存下选择。AppleLanguages 就是系统「设置 → App → 语言」写的那个键，两边保持一致。
    static func choose(_ language: AppLanguage) {
        UserDefaults.standard.set(language.rawValue, forKey: AppSettings.language)
        UserDefaults.standard.set([language.rawValue], forKey: "AppleLanguages")
        // 小组件在另一个进程里，读不到上面这两个：单独告诉它
        WidgetShare.publish(journal: nil, language: language.rawValue)
    }

    /// SwiftUI 自带的文字（比如弹窗里的「取消」）、数字和金额的格式也尽量跟着变。
    static var locale: Locale {
        chosen.map { Locale(identifier: $0.rawValue) } ?? .autoupdatingCurrent
    }

    fileprivate static var bundle: Bundle {
        guard let chosen,
              let path = Bundle.main.path(forResource: chosen.rawValue, ofType: "lproj"),
              let bundle = Bundle(path: path)
        else { return .main }
        return bundle
    }
}

/// 界面文字。key 是中文原文，也是 Localizable.xcstrings 的键；%@ 的地方依次填 arguments。
/// 加新文字后在 catalog 里补上每种语言，跑 app/check_strings.py。
func tr(_ key: String, _ arguments: String...) -> String {
    let format = AppLanguage.bundle.localizedString(forKey: key, value: key, table: nil)
    return arguments.isEmpty ? format : String(format: format, arguments: arguments)
}

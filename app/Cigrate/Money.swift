import Foundation

/// 钱照手机所在地区的货币算，不照界面语言：在美国用中文界面的人，烟也是拿美元买的。
/// 「一包多少钱」旁边把货币符号写出来，免得填的是一种钱、算出来显示的是另一种
/// （早先输入框旁边什么都没有：地区是美国的手机上填了 25，记录页里就成了省下几百美元）。
enum Money {
    /// 货币代码；查不到按人民币。
    static var code: String {
        Locale.current.currency?.identifier ?? "CNY"
    }

    /// 货币符号（¥、$、€……）。
    static var symbol: String {
        Locale.current.currencySymbol ?? "¥"
    }

    /// 一笔钱写出来的样子。
    static func text(_ amount: Double) -> String {
        amount.formatted(.currency(code: code))
    }

    /// 第一次打开时先填上的一包的价钱：各地差得多，按货币给一个大致的数，用户自己再改。没列出来的按 25。
    static var usualPackPrice: Double {
        switch code {
        case "USD": 9
        case "EUR": 9
        case "GBP": 15
        case "JPY": 580
        case "HKD": 90
        case "TWD": 125
        default: Profile().packPrice
        }
    }
}

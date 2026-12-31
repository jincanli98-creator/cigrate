import Foundation

/// 钱算哪一种、怎么写。choice 是设置里选的（AppSettings.currency）：空的是没选过，跟着手机所在的地区
/// （不跟界面语言：在美国用中文界面的人，烟也是拿美元买的）；三个字母的是货币代码；等号开头的是自己写的（「元」「块」……）。
/// 2026-12-29 以前只跟着手机，手机地区是瑞士的就只能写 CHF，用户要能自己定。
///
/// App 和小组件都编这个文件（gen_project.py 的 SHARED_FILES）：这里不碰 UserDefaults，选的是哪种由外面传进来
/// （App 读设置，小组件读 WidgetShare.currency）。
enum Money {
    /// 能选的几种。手机本来那一种不在里头也不要紧：「跟着手机」就是它。
    static let listed = ["CNY", "HKD", "TWD", "USD", "EUR", "GBP", "JPY", "KRW", "SGD", "MYR", "THB", "CAD", "AUD",
                         "NZD", "CHF"]
    /// 自己写的那一种，存的时候前头加这个，跟货币代码分得开。
    static let own = "="

    /// 是哪种货币；自己写的没有代码。
    static func code(_ choice: String) -> String? {
        if choice.hasPrefix(own) { return nil }
        return choice.isEmpty ? Locale.current.currency?.identifier ?? "CNY" : choice
    }

    /// 写在「一包多少钱」旁边的那个符号（¥、$、€……）。旁边写着，免得填的是一种钱、算出来显示的是另一种。
    static func symbol(_ choice: String) -> String {
        guard let format = style(choice) else { return String(choice.dropFirst(own.count)) }
        let nothing = 0.0
        return nothing.formatted(format.precision(.fractionLength(0)))
            .trimmingCharacters(in: CharacterSet.decimalDigits.union(.whitespaces))
    }

    /// 一笔钱写出来的样子。isWhole 是不带小数（小组件上地方小）。
    static func text(_ amount: Double, _ choice: String, isWhole: Bool = false) -> String {
        if let format = style(choice) {
            return amount.formatted(isWhole ? format.precision(.fractionLength(0)) : format)
        }
        let number = amount.formatted(.number.precision(.fractionLength(0...(isWhole ? 0 : 2)))), mark = symbol(choice)
        if mark.isEmpty { return number }
        // 「€」「₿」这样的符号写在前头，「元」「块」写在后头
        let isSign = mark.unicodeScalars.allSatisfy { $0.properties.generalCategory == .currencySymbol }
        return isSign ? mark + number : number + " " + mark
    }

    /// 一笔整钱拆成三截：前头的符号、数字、后头的单位。写成大字的时候用：符号、单位比数字小一号。
    static func parts(_ amount: Double, _ choice: String) -> (head: String, number: String, tail: String) {
        let whole = text(amount, choice, isWhole: true)
        guard let first = whole.firstIndex(where: { $0.isNumber }), let last = whole.lastIndex(where: { $0.isNumber }) else {
            return ("", whole, "")
        }
        return (whole[..<first].trimmingCharacters(in: .whitespaces), String(whole[first...last]),
                whole[whole.index(after: last)...].trimmingCharacters(in: .whitespaces))
    }

    /// 符号写在数字前头，还是后头。
    static func leads(_ choice: String) -> Bool {
        !parts(1, choice).head.isEmpty
    }

    /// 几笔钱摆在一起，要不要带小数：全是整的就不带；到了上千，零头也不写了（地方小）。
    static func isWhole(_ amounts: [Double]) -> Bool {
        amounts.allSatisfy { abs($0 - $0.rounded()) < 0.005 } || amounts.contains { abs($0) >= 1000 }
    }

    /// 「一包多少钱」的加减号按一下，到哪个数。走多大一格跟着那种钱：25 块的一块一块走，九美元的半块半块走，日元十块十块走。
    static func pricier(_ price: Double, _ choice: String, up: Bool) -> Double {
        let step: Double = switch usualPackPrice(choice) {
        case ..<20: 0.5
        case ..<100: 1
        case ..<200: 5
        case ..<1000: 10
        default: 100
        }
        let place = price / step
        // 自己填过零头的，先走到最近的那一格上
        return max(0, (up ? (place + 1e-6).rounded(.down) + 1 : (place - 1e-6).rounded(.up) - 1) * step)
    }

    private static func style(_ choice: String) -> FloatingPointFormatStyle<Double>.Currency? {
        guard let name = code(choice) else { return nil }
        let usual = FloatingPointFormatStyle<Double>.Currency(code: name)
        // 自己选的那一种写短的（人民币就写「¥」，不写「CN¥」）
        return choice.isEmpty ? usual : usual.presentation(.narrow)
    }

    /// 一包大致的价钱：各地差得多，按货币先填一个数，用户自己再改。没列出来的、自己写的按 25。
    static func usualPackPrice(_ choice: String) -> Double {
        switch code(choice) {
        case "USD", "EUR", "CHF": 9
        case "GBP", "SGD": 15
        case "JPY": 580
        case "HKD": 90
        case "TWD": 125
        case "KRW": 4500
        case "MYR", "CAD": 18
        case "THB": 100
        case "AUD", "NZD": 40
        default: Profile().packPrice
        }
    }
}

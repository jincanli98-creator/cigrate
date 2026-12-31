import Security
import SwiftUI
import WidgetKit

// 这个文件同时编进 App 和小组件扩展（见 gen_project.py 的 SHARED_FILES）：
// 小组件长什么样只写一遍，App 里也能照原样摆出来给云端截图（桌面上的小组件云端截不到）。

/// App 把记录交给小组件的地方：两边共用的钥匙串。
/// 小组件在另一个进程里，读不到 App 的存档。通常的做法是 App Group（两边共用一个文件夹），但它要在苹果的开发者网站上
/// 登记，云端的自动签名不会代办（2026-12-16 试过，打包那一步报错）。钥匙串的共用不用登记：两边的 .entitlements 里
/// 写同一个 keychain-access-groups 就行。放进去的只是一小份摘要（WidgetDigest，几千字节）和界面语言，不是密码。
/// 记录本身还在 App 自己的 Application Support 里（Store）。都只在这台手机上，不上传。
/// 删掉 App 的时候系统不清钥匙串，这份摘要会留着；重装以后 App 一启动就拿新的盖掉它。
enum WidgetShare {
    private static let digestKey = "digest"
    private static let languageKey = "language"
    private static let currencyKey = "currency"

    /// App 这边：记录存盘的时候把摘要交过去，界面语言、钱算哪一种也带上，再让小组件重画。
    /// language 是 AppLanguage 的 rawValue，没选过是 nil（小组件跟着手机）；currency 见 Money。
    static func publish(journal: Journal, language: String?, currency: String) {
        write(try? JSONEncoder().encode(WidgetDigest(journal)), to: digestKey)
        write(language.map { Data($0.utf8) }, to: languageKey)
        write(Data(currency.utf8), to: currencyKey)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// App 这边：只换了钱算哪一种。
    static func publish(currency: String) {
        write(Data(currency.utf8), to: currencyKey)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// App 这边：只换了界面语言。
    static func publish(language: String?) {
        write(language.map { Data($0.utf8) }, to: languageKey)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// 小组件这边：照摘要还原出来的记录。还没有（装了以后 App 还没打开过），或者这会儿读不了
    /// （手机重启以后还没解过锁）是 nil。
    static func journal() -> Journal? {
        guard let data = read(digestKey) else { return nil }
        return (try? JSONDecoder().decode(WidgetDigest.self, from: data))?.journal
    }

    /// 小组件这边：App 设置里选的界面语言；没选过是 nil。
    static var language: String? {
        read(languageKey).map { String(decoding: $0, as: UTF8.self) }
    }

    /// 小组件这边：App 里选的钱是哪一种；没选过是空的，跟着手机。
    static var currency: String {
        read(currencyKey).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    /// 添加小组件时的预览里用的示例：买烟的时候记，用了九十天，以前一天一包，现在两天半一包；点了三十几根空的。
    static func sample(now: Date) -> Journal {
        let day: TimeInterval = 86_400
        var journal = Journal(startDate: now - 90 * day)
        journal.logging = [LogChoice(.packs, since: journal.startDate)]
        journal.profile.packPrice = Money.usualPackPrice(currency)
        for index in 0..<36 {
            let ago: TimeInterval = index < 3 ? Double(index) * 1800 : Double(index) / 36 * 12 * day
            journal.virtualSmokes.append(VirtualSmoke(date: now - ago, craving: nil))
        }
        let price = journal.profile.packPrice
        journal.packs = (0..<36).map { PackPurchase(date: now - (90 - Double($0) * 2.5) * day, price: price) }
        return journal
    }

    // MARK: - 钥匙串

    /// 钥匙串里的一项。不写放在哪个组：App 存的时候落在它的头一个组，小组件找的时候在它够得着的组里都找，
    /// 两边的 .entitlements 里写的是同一个组，所以对得上（代码里不用出现 Team ID）。
    private static func item(_ key: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword,
         kSecAttrService: "com.notacig.app.widget",
         kSecAttrAccount: key]
    }

    /// data 是 nil 就删掉这一项。存不进去不要紧（比如云端没签名的版本）：小组件显示成刚开始的样子。
    private static func write(_ data: Data?, to key: String) {
        guard let data else {
            _ = SecItemDelete(item(key) as CFDictionary)
            return
        }
        let status = SecItemUpdate(item(key) as CFDictionary, [kSecValueData: data] as CFDictionary)
        guard status == errSecItemNotFound else { return }
        var query = item(key)
        query[kSecValueData] = data
        // 锁着屏小组件也要能读：解过一次锁以后就一直读得到
        query[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlock
        _ = SecItemAdd(query as CFDictionary, nil)
    }

    private static func read(_ key: String) -> Data? {
        var query = item(key)
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        var data: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &data) == errSecSuccess else { return nil }
        return data as? Data
    }
}

/// 小组件的四种样子：桌面上的小号、中号，锁屏上的圆形、长方形。
enum WidgetShape: Sendable {
    case small, medium, circular, rectangular

    /// 是不是桌面上的（有那片城市做底）。
    var isOnHomeScreen: Bool {
        self == .small || self == .medium
    }
}

/// 小组件上的内容，跟记录页顶上写的一样，看真烟是怎么记的（2026-12-31）：
/// - 买烟的时候记的：一共省下多少钱、比以前少了百分之几；中号多两个数（手上这一包是第几天、今天点的空烟）；
/// - 抽一根记一根的：今天抽了几根真烟、比以前少了百分之几；中号多两个数（今天点的空烟、省下的钱）。
/// 桌面上的拿窗外那座城做底（CityPicture.swift，跟记录页顶上是同一幅，天色跟着比以前少了多少走）。
/// backdrop 和 content 分开：在小组件里底要交给系统去铺满（containerBackground），在 App 里就叠在一起。
struct WidgetFace: View {
    let journal: Journal
    let shape: WidgetShape
    /// 这一格是哪一刻的（小组件会提前把后面几天零点的样子排好）。
    let now: Date
    /// 钱算哪一种（见 Money）。
    var currency = ""

    /// 是不是买烟的时候记的。
    private var isPacks: Bool {
        journal.logStyle == .packs
    }

    /// 最大的那个数：一共省下多少钱（没省下来的写 0，不写负的），或者今天抽了几根真烟（过了零点的那几格是 0）。
    private var main: String {
        isPacks ? money : String(journal.realCount(on: now))
    }

    private var mainTitle: String {
        isPacks ? tr("省下的钱") : tr("今天抽的真烟")
    }

    /// 比以前少了几成，0...1（看今天以前的那几天，Journal.lately）。
    private var gone: Double {
        journal.reduction(now: now)
    }

    private var percent: String {
        String(Int((gone * 100).rounded())) + "%"
    }

    /// App 里照原样摆出来的时候用：底和字叠在一起，四边留出小组件里系统给的那一圈空。
    var body: some View {
        ZStack {
            backdrop
            content
                .padding(shape.isOnHomeScreen ? 16 : 0)
        }
    }

    /// 铺满整个小组件的底：桌面上是那片城市，锁屏上没有。
    @ViewBuilder var backdrop: some View {
        if shape.isOnHomeScreen {
            ZStack {
                WidgetSkyline(scenery: journal.skyline(now: now))
                // 字压在楼上：下半截垫一层暗的，天亮了以后也看得清
                LinearGradient(colors: [Color.black.opacity(0), Color.black.opacity(0.5)],
                               startPoint: .center, endPoint: .bottom)
            }
        } else {
            Color.clear
        }
    }

    /// 上面的字。
    @ViewBuilder var content: some View {
        switch shape {
        case .small: small
        case .medium: medium
        case .circular: circular
        case .rectangular: rectangular
        }
    }

    // MARK: - 四种样子

    /// 小号：左上角是比以前少了百分之几，左下角是最大的那个数。
    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            skyBadge
            Spacer(minLength: 0)
            Text(main)
                .font(Theme.serif(isPacks ? 40 : 46))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(mainTitle)
                .font(.caption)
                .lineLimit(2)
                .opacity(0.9)
        }
        .foregroundStyle(Theme.text)
        .shadow(color: .black.opacity(0.7), radius: 6, y: 1)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// 中号：左边跟小号一样，右下角多两个数。
    private var medium: some View {
        HStack(alignment: .bottom, spacing: 12) {
            small
            VStack(alignment: .trailing, spacing: 8) {
                if !isPacks {
                    stat(String(journal.resistedCount(on: now)), tr("今天点的空烟"))
                    stat(money, tr("省下的钱"))
                } else {
                    if let span = journal.packSpan() {
                        stat(tr("第 %@ 天", String(day(since: span.since))),
                             span.count == 1 ? tr("这一包") : tr("这 %@ 包", String(span.count)))
                    }
                    stat(String(journal.resistedCount(on: now)), tr("今天点的空烟"))
                }
            }
        }
    }

    /// 手上这一包是第几天：买的那天是第 1 天。写第几天，不写过了几个钟头：小组件一天只换一格，钟点会过时。
    private func day(since date: Date) -> Int {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        return max(0, days) + 1
    }

    /// 锁屏上的圆形：一圈是比以前少了几成（一根不抽走满），中间写着百分之几（省下的钱太长，放不下），或者今天抽了几根真烟。
    private var circular: some View {
        Gauge(value: min(max(gone, 0), 1), in: 0...1) {
            Image(systemName: "sunrise.fill")
        } currentValueLabel: {
            Text(isPacks ? percent : main)
                .monospacedDigit()
        }
        .gaugeStyle(.accessoryCircular)
        .accessibilityLabel(isPacks ? tr("少了 %@", percent) : mainTitle)
        .accessibilityValue(isPacks ? "" : main)
    }

    /// 锁屏上的长方形：一行说明，一个大数字，底下是比以前少了百分之几。
    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(mainTitle)
                .font(.caption)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(main)
                .font(Theme.serif(26))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            skyBadge
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: - 小部件

    /// 比以前少了百分之几：前面的小图标是天色走到哪了（下雨、多云、月亮出来、天边变白、日出）。
    /// 一点没少的时候只留图标，不写「少 0%」。桌面上的垫一小块暗的：天亮了以后顶上那片天是白的，字压不住。
    private var skyBadge: some View {
        HStack(spacing: 4) {
            Image(systemName: skyIcon)
                .foregroundStyle(shape.isOnHomeScreen ? Theme.amber : Color.primary)
            if gone >= 0.005 {
                Text(tr("少 %@", percent))
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, shape.isOnHomeScreen ? 7 : 0)
        .padding(.vertical, shape.isOnHomeScreen ? 3 : 0)
        .background {
            if shape.isOnHomeScreen {
                Capsule().fill(Color.black.opacity(0.3))
            }
        }
        .padding(.leading, shape.isOnHomeScreen ? -4 : 0)
        .accessibilityElement(children: .combine)
    }

    private var skyIcon: String {
        if Scenery.skyDay(reduction: gone) < Scenery.rainDays {
            return "cloud.rain.fill"
        }
        if gone < Scenery.moonAt {
            return "cloud.fill"
        }
        if gone < Scenery.glowAt {
            return "moon.fill"
        }
        return gone < 1 ? "sunrise.fill" : "sun.max.fill"
    }

    /// 中号右边的一个数：上面是数字，下面一行说明。
    private func stat(_ value: String, _ caption: String) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(value)
                .font(Theme.serif(20))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(caption)
                .font(.caption2)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .opacity(0.88)
        }
        .foregroundStyle(Theme.text)
        .shadow(color: .black.opacity(0.7), radius: 6, y: 1)
        .accessibilityElement(children: .combine)
    }

    /// 从开始用到现在一共省下的钱：不带小数（地方小）。
    private var money: String {
        Money.text(max(0, journal.bill(.all, now: now).savedCost), currency, isWhole: true)
    }
}

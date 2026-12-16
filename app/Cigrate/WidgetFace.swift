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

    /// App 这边：记录存盘的时候把摘要交过去，界面语言也带上，再让小组件重画。
    /// language 是 AppLanguage 的 rawValue，没选过是 nil（小组件跟着手机）。
    static func publish(journal: Journal, language: String?) {
        write(try? JSONEncoder().encode(WidgetDigest(journal)), to: digestKey)
        write(language.map { Data($0.utf8) }, to: languageKey)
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

    /// 添加小组件时的预览里用的示例：戒了 12 天，忍住了三十几次。
    static func sample(now: Date) -> Journal {
        let day: TimeInterval = 86_400
        var journal = Journal(startDate: now - 12 * day)
        for index in 0..<36 {
            let ago: TimeInterval = index < 3 ? Double(index) * 1800 : Double(index) / 36 * 12 * day
            journal.virtualSmokes.append(VirtualSmoke(date: now - ago, craving: nil))
        }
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

/// 小组件上的内容：没抽真烟的日子有多少天、离天亮还有几天；中号多两个数（今天忍住的次数、省下的钱）。
/// 桌面上的拿天台那片城市做底（跟记录页顶上是同一幅，天色跟着日子走）。
/// backdrop 和 content 分开：在小组件里底要交给系统去铺满（containerBackground），在 App 里就叠在一起。
struct WidgetFace: View {
    let journal: Journal
    let shape: WidgetShape
    /// 这一格是哪一刻的（小组件会提前把后面几天零点的样子排好）。
    let now: Date

    private var days: Int {
        journal.cleanDays(now: now)
    }

    private var toDawn: Int {
        journal.daysToDawn(now: now)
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
                StillSkyline(scenery: journal.scenery(place: .rooftop, now: now))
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

    /// 小号：左上角是离天亮还有几天，左下角是大大的天数。
    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            dawnBadge
            Spacer(minLength: 0)
            Text(String(days))
                .font(.system(size: 46, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(tr("没抽真烟的日子"))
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
                stat(String(journal.resistedCount(on: now)), tr("今天忍住的次数"))
                stat(money, tr("省下的钱"))
            }
        }
    }

    /// 锁屏上的圆形：一圈是离天亮走了多少（三十天走满），中间是天数。
    private var circular: some View {
        Gauge(value: min(Double(days), Scenery.dawnDays), in: 0...Scenery.dawnDays) {
            Image(systemName: "sunrise.fill")
        } currentValueLabel: {
            Text(String(days))
                .monospacedDigit()
        }
        .gaugeStyle(.accessoryCircular)
        .accessibilityLabel(tr("没抽真烟的日子"))
        .accessibilityValue(String(days))
    }

    /// 锁屏上的长方形：一行说明，一个大数字，底下是离天亮还有几天。
    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tr("没抽真烟的日子"))
                .font(.caption)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(String(days))
                .font(.system(size: 26, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
            dawnBadge
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: - 小部件

    /// 离天亮还有几天：一个日出的小图标加数字；亮了以后只剩一个太阳。
    private var dawnBadge: some View {
        HStack(spacing: 4) {
            Image(systemName: toDawn > 0 ? "sunrise.fill" : "sun.max.fill")
                .foregroundStyle(shape.isOnHomeScreen ? Theme.amber : Color.primary)
            if toDawn > 0 {
                Text(String(toDawn))
                    .monospacedDigit()
            }
        }
        .font(.caption.weight(.semibold))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(toDawn > 0 ? tr("离天亮的天数") : tr("天亮了"))
        .accessibilityValue(toDawn > 0 ? String(toDawn) : "")
    }

    /// 中号右边的一个数：上面是数字，下面一行说明。
    private func stat(_ value: String, _ caption: String) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(value)
                .font(.system(size: 20, weight: .semibold, design: .rounded))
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

    /// 省下的钱：按手机所在地区的货币，不带小数（地方小）。
    private var money: String {
        let code = Locale.current.currency?.identifier ?? "CNY"
        return journal.moneySaved(now: now).formatted(.currency(code: code).precision(.fractionLength(0)))
    }
}

/// 不动的城市全景：天台上看出去的那片城市停在一帧上（小组件里不能一直重画）。画法是 BackdropPainter。
struct StillSkyline: View {
    /// 窗外是什么样。在哪不管它填的是什么，这里总是画天台。
    let scenery: Scenery

    var body: some View {
        Canvas(opaque: true) { context, size in
            let unit = Double(size.width) / Stage.width
            guard unit > 0 else { return }
            context.scaleBy(x: unit, y: unit)
            var view = scenery
            view.place = .rooftop
            // 画面的高矮照这一格的高矮来：女儿墙刚好落在最底下一条（跟 SkylineView 一样）
            let height: Double = Double(size.height) / unit / 0.9
            BackdropPainter(scenery: view, height: height, time: 0).draw(context)
        }
        .accessibilityHidden(true)
    }
}

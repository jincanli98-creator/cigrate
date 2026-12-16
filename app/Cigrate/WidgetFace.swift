import SwiftUI
import WidgetKit

// 这个文件同时编进 App 和小组件扩展（见 gen_project.py 的 SHARED_FILES）：
// 小组件长什么样只写一遍，App 里也能照原样摆出来给云端截图（桌面上的小组件云端截不到）。

/// App 和小组件共用的那个文件夹（App Group）：App 把记录抄一份放进去，小组件从里面读。
/// 记录本身还在 App 自己的 Application Support 里（Store），这里只是给小组件看的副本，丢了也不要紧。
/// 都只在这台手机上，不上传。
enum WidgetShare {
    /// App Group 的名字，跟两边的 .entitlements 里写的一样。
    static let group = "group.com.notacig.app"
    private static let languageKey = "language"

    private static var journalURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appending(path: "journal.json")
    }

    /// App 这边：记录存盘的时候把同一份 JSON 抄过去，界面语言也写过去，再让小组件重画。
    /// data 是 nil 的时候只更新语言。language 是 AppLanguage 的 rawValue，没选过是 nil（小组件跟着手机）。
    static func publish(journal data: Data?, language: String?) {
        if let data, let url = journalURL {
            try? data.write(to: url, options: .atomic)
        }
        UserDefaults(suiteName: group)?.set(language, forKey: languageKey)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// 小组件这边：读那份记录。还没有（装了以后 App 还没打开过）是 nil。
    static func journal() -> Journal? {
        guard let url = journalURL, let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(Journal.self, from: data)
    }

    /// 小组件这边：App 设置里选的界面语言；没选过是 nil。
    static var language: String? {
        UserDefaults(suiteName: group)?.string(forKey: languageKey)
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

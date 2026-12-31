import AppIntents
import SwiftUI
import WidgetKit

// 桌面和锁屏上的小组件：省下的钱（或者今天抽了几根真烟）、比以前少了百分之几，底是窗外那座城。
// 长什么样写在 App 那边的 WidgetFace.swift（两边都编进去），这里只管什么时候刷新、从哪读数据。
// 数据是 App 交过来的那份摘要（WidgetShare，放在两边共用的钥匙串里）；点小组件就是打开 App。

@main
struct CigrateWidgets: WidgetBundle {
    var body: some Widget {
        NightWidget()
    }
}

/// 小组件没有可以调的选项。用带 Intent 的这一套只是因为它的接口是 async 的，写起来省事。
struct NightIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "NotACig"
}

struct NightEntry: TimelineEntry {
    let date: Date
    let journal: Journal
}

struct NightProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> NightEntry {
        NightEntry(date: .now, journal: WidgetShare.sample(now: .now))
    }

    func snapshot(for configuration: NightIntent, in context: Context) async -> NightEntry {
        NightEntry(date: .now, journal: WidgetShare.journal() ?? fallback(isPreview: context.isPreview))
    }

    /// 现在一格，往后三天每天零点各一格：过了零点今天的数从 0 算起、天色会变，不用等 App 打开。用完了系统自己会再来要；
    /// 每一格都带着一张图，排得太多小组件的内存不够（一共 30 MB）。
    /// App 里记录一变也会叫小组件重画（WidgetShare.publish）。
    func timeline(for configuration: NightIntent, in context: Context) async -> Timeline<NightEntry> {
        let now = Date.now
        guard let journal = WidgetShare.journal() else {
            // 读不到：App 还没打开过，或者手机重启以后还没解过锁。先摆刚开始的样子，过一个钟头再来看
            let entry = NightEntry(date: now, journal: fallback(isPreview: context.isPreview))
            return Timeline(entries: [entry], policy: .after(now.addingTimeInterval(3600)))
        }
        let calendar = Calendar.current
        var entries = [NightEntry(date: now, journal: journal)]
        var day = calendar.startOfDay(for: now)
        for _ in 0..<3 {
            day = calendar.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86_400)
            entries.append(NightEntry(date: day, journal: journal))
        }
        return Timeline(entries: entries, policy: .atEnd)
    }

    /// 读不到 App 交过来的摘要时摆什么：添加小组件时的预览里放示例，桌面上就是刚开始的样子（0 根，下着雨）。
    private func fallback(isPreview: Bool) -> Journal {
        isPreview ? WidgetShare.sample(now: .now) : Journal(startDate: .now)
    }
}

struct NightWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "com.notacig.app.night", intent: NightIntent.self,
                               provider: NightProvider()) { entry in
            NightWidgetView(entry: entry)
        }
        .configurationDisplayName(tr("记录"))
        .description(tr("窗外的那座城：天亮到哪了，一眼看得见。"))
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

struct NightWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NightEntry

    var body: some View {
        let face = WidgetFace(journal: entry.journal, shape: shape, now: entry.date, currency: WidgetShare.currency)
        face.content
            .containerBackground(for: .widget) {
                face.backdrop
            }
    }

    private var shape: WidgetShape {
        switch family {
        case .systemMedium: .medium
        case .accessoryCircular: .circular
        case .accessoryRectangular: .rectangular
        default: .small
        }
    }
}

/// 小组件里的界面文字：用的是 App 的那份 Localizable.xcstrings（也打包进了扩展）。
/// App 设置里选过语言就照那个来（App 把它写在共用的文件夹里），没选过跟着手机。
func tr(_ key: String, _ arguments: String...) -> String {
    var bundle = Bundle.main
    if let code = WidgetShare.language, let path = Bundle.main.path(forResource: code, ofType: "lproj"),
       let chosen = Bundle(path: path) {
        bundle = chosen
    }
    let format = bundle.localizedString(forKey: key, value: key, table: nil)
    return arguments.isEmpty ? format : String(format: format, arguments: arguments)
}

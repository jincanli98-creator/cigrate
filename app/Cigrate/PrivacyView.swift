import SwiftUI

/// 隐私说明：设置页最底下点进来。苹果要求在 App 里就能看到隐私政策（审核 5.1.1），商店页上还要另填一个网址：
/// 网页的那一份是仓库里的 docs/privacy.html。两处说的要一样，改一边要改另一边，改了把 revised 的日期也换掉。
/// 这里写的每一句都要跟 App 真的做的事对得上：加了联网、统计、新的权限，先来改这一页。
struct PrivacyView: View {
    /// 最后一次改这份说明是哪天。
    private static let revised = DateComponents(calendar: Calendar(identifier: .gregorian),
                                                year: 2026, month: 12, day: 31).date ?? .now

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text(tr("空燃自己不收集你的任何数据：没有账号，没有我们的服务器，没有广告，也没有第三方的统计代码。"))
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.text)
                ForEach(parts.indices, id: \.self) { index in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(parts[index].title)
                            .font(.headline)
                            .foregroundStyle(Theme.amber)
                        Text(parts[index].body)
                            .font(.subheadline)
                            .foregroundStyle(Theme.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                Text(tr("最后改于 %@", PrivacyView.day(PrivacyView.revised)))
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary.opacity(0.7))
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.background)
        .navigationTitle(tr("隐私说明"))
        .navigationBarTitleDisplayMode(.inline)
    }

    /// 一段一段的：小标题、正文。每次画的时候现取，设置里换了语言马上跟着换。
    private var parts: [(title: String, body: String)] {
        [
            (tr("记录存在哪"),
             tr("你的记录（忍住的次数、每一根空的抽完留下的那几行、记下的真烟、买烟的记录、走过的一程、碰上的见闻、你填的以前一个星期买几包和一包多少钱、为什么想少抽的那句话、你自己做的烟和打火机）和设置只存在这台手机上，不会发给我们，也不会发给任何第三方。用系统的备份时它们会进你自己的备份里，那照你在系统里的设置来。")),
            (tr("导出的文件"),
             tr("你可以在设置里把记录导出成一个文件，印在烟和打火机上的照片也在里面。存到哪里、给不给别人，由你决定。")),
            (tr("照片"),
             tr("自己做烟、打火机的时候可以印一张照片。挑照片用的是系统的界面，App 只拿得到你选中的那一张，看不到相册里别的。它缩小以后存在这台手机上，不上传；不用了就删掉。")),
            (tr("传感器和闪光灯"),
             tr("甩手机、把手机拿歪、贴近嘴边，用的是动作和距离传感器的读数，当场用掉，不保存。点着时闪一下的是背面的闪光灯，不开相机，不拍照。")),
            (tr("小组件"),
             tr("桌面和锁屏上的小组件要显示省下的钱、抽了几根，所以 App 把一份很小的摘要放在这台手机的钥匙串里给它读。这份摘要不同步到 iCloud 钥匙串，别的 App 读不到；删掉 App 以后系统可能还留着它，重装后会被新的盖掉。")),
            (tr("购买"),
             tr("「全套」是通过苹果的 App Store 买的。付款的信息在苹果那里，我们看不到；App 只从这台手机上知道你买没买。")),
            (tr("苹果那边"),
             tr("如果你在系统设置里同意了跟 App 开发者共享分析数据，苹果会给我们不带身份的崩溃和使用统计，里面没有你的记录。")),
            (tr("给谁用"),
             tr("空燃是给已经在抽烟、想少抽或者戒掉的成年人用的，不面向未成年人。")),
            (tr("改动和联系"),
             tr("这份说明要是改了，会跟着新版本一起更新，日期写在下面。有问题可以写信到 %@，也可以从 App Store 页面上的「App 支持」找到我们。", Contact.email)),
        ]
    }

    /// 哪年哪月哪日，照现在的界面语言写。
    private static func day(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .long, time: .omitted, locale: AppLanguage.locale))
    }
}

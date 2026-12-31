import SwiftUI

/// 云端截图用：把小组件的四种样子照桌面上差不多的大小各摆一个。
/// 真的小组件要在桌面上自己加，云端截不到；长什么样是同一份代码（WidgetFace），看这里就知道。
/// 只有带「-previewScreen widgets」启动才出来；平常是买烟的时候记的样子，「-smoke 4」是抽一根记一根的、也能换天色（见 Store.sample）。
struct WidgetGallery: View {
    @Environment(Store.self) private var store

    var body: some View {
        let journal = store.journal
        let now = Date.now
        let currency = AppSettings.chosenCurrency
        ZStack {
            // 当作桌面的壁纸：一块不深不浅的渐变，看小组件的边和字在壁纸上清不清楚
            LinearGradient(colors: [Color(hex: 0x2B3A55), Color(hex: 0x6B4A3A)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 24) {
                // 锁屏上的两种：系统会把它们画成单色，这里用白色当个大概
                HStack(spacing: 18) {
                    WidgetFace(journal: journal, shape: .circular, now: now, currency: currency)
                        .frame(width: 72, height: 72)
                    WidgetFace(journal: journal, shape: .rectangular, now: now, currency: currency)
                        .frame(width: 160, height: 72)
                }
                .foregroundStyle(.white)
                .tint(.white)
                WidgetFace(journal: journal, shape: .small, now: now, currency: currency)
                    .frame(width: 158, height: 158)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                WidgetFace(journal: journal, shape: .medium, now: now, currency: currency)
                    .frame(width: 338, height: 158)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
        }
    }
}

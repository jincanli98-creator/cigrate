import SwiftUI

/// 云端截图用：把小组件的四种样子照桌面上差不多的大小各摆一个。
/// 真的小组件要在桌面上自己加，云端截不到；长什么样是同一份代码（WidgetFace），看这里就知道。
/// 只有带「-previewScreen widgets」启动才出来；「-days」能换天色。
struct WidgetGallery: View {
    @Environment(Store.self) private var store

    var body: some View {
        let journal = store.journal
        let now = Date.now
        ZStack {
            // 当作桌面的壁纸：一块不深不浅的渐变，看小组件的边和字在壁纸上清不清楚
            LinearGradient(colors: [Color(hex: 0x2B3A55), Color(hex: 0x6B4A3A)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 24) {
                // 锁屏上的两种：系统会把它们画成单色，这里用白色当个大概
                HStack(spacing: 18) {
                    WidgetFace(journal: journal, shape: .circular, now: now)
                        .frame(width: 72, height: 72)
                    WidgetFace(journal: journal, shape: .rectangular, now: now)
                        .frame(width: 160, height: 72)
                }
                .foregroundStyle(.white)
                .tint(.white)
                WidgetFace(journal: journal, shape: .small, now: now)
                    .frame(width: 158, height: 158)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                WidgetFace(journal: journal, shape: .medium, now: now)
                    .frame(width: 338, height: 158)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
        }
    }
}

/// 云端截图用：一类打火机的几种外壳点着了一字排开，或者同一个打火机换几种火的颜色。
/// 画法跟「抽一根」、选款面板里的小样是同一份（LighterThumb、LighterPainter）。
/// 只有带「-previewScreen lighters」启动才出来；「-lighterSkin」挑哪一类，「-galleryLit NO」是合着的样子，
/// 「-galleryTints YES」是换火的颜色。
struct LighterGallery: View {
    @Environment(Store.self) private var store

    var body: some View {
        let defaults = UserDefaults.standard
        let showsTints = defaults.bool(forKey: "galleryTints")
        let lit = showsTints || defaults.object(forKey: "galleryLit") == nil || defaults.bool(forKey: "galleryLit")
        let kind = store.loadout.skin.kind
        let items = showsTints ? tintItems : skinItems(of: kind)
        let columns = items.count > 6 ? 4 : 3
        ZStack {
            Color(hex: 0x0B0908)
                .ignoresSafeArea()
            VStack(spacing: 20) {
                Text(showsTints ? tr("火苗") : kind.title)
                    .font(Theme.serif(28))
                    .foregroundStyle(Color(hex: 0xF1E8D8))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), spacing: 22) {
                    ForEach(items.indices, id: \.self) { index in
                        VStack(spacing: 8) {
                            LighterThumb(tuning: items[index].tuning, lit: lit)
                                .frame(height: columns == 4 ? 200 : 240)
                            Text(items[index].title)
                                .font(.footnote)
                                .foregroundStyle(Color(hex: 0xCDBFA9))
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
        }
    }

    /// 这一类的每一种外壳。
    private func skinItems(of kind: LighterKind) -> [(title: String, tuning: Tuning)] {
        kind.skins.map { skin in
            var loadout = store.loadout
            loadout.skin = skin
            return (skin.title, loadout.recipe(from: store.tuning))
        }
    }

    /// 选的这个打火机，每一种火的颜色。
    private var tintItems: [(title: String, tuning: Tuning)] {
        FlameTint.allCases.map { tint in
            var loadout = store.loadout
            loadout.flameTint = tint
            return (tint.title, loadout.recipe(from: store.tuning))
        }
    }
}

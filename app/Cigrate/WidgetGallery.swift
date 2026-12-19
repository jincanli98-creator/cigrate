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

/// 云端截图用：几种烟一字排开，上面一排没点着，下面一排抽了一会儿（火星、烧着的那一圈、烟灰快攒到自己掉的长度，
/// 根上那道缝也看得见）。画法跟「抽一根」、选款面板里的小样是同一份（CigaretteThumb、ScenePainter）。
/// 只有带「-previewScreen cigarettes」启动才出来。
struct CigaretteGallery: View {
    @Environment(Store.self) private var store

    var body: some View {
        let kinds = CigaretteKind.allCases
        let recipes = kinds.map { kind in
            var loadout = store.loadout
            loadout.kind = kind
            return loadout.recipe(from: store.tuning)
        }
        let smoked = recipes.map(Self.smoked)
        ZStack {
            Color(hex: 0x0B0908)
                .ignoresSafeArea()
            VStack(spacing: 10) {
                Text(tr("烟"))
                    .font(Theme.serif(28))
                    .foregroundStyle(Color(hex: 0xF1E8D8))
                row(kinds: kinds, recipes: recipes, scenes: recipes.map { RitualScene(tuning: $0, seed: 1) })
                row(kinds: kinds, recipes: recipes, scenes: smoked)
            }
            .padding(.horizontal, 6)
        }
    }

    private func row(kinds: [CigaretteKind], recipes: [Tuning], scenes: [RitualScene]) -> some View {
        HStack(spacing: 0) {
            ForEach(kinds.indices, id: \.self) { index in
                VStack(spacing: 6) {
                    Canvas { context, size in
                        CigaretteThumb.draw(scenes[index], tuning: recipes[index], in: context, size: size,
                                            scale: Double(size.height) / CigaretteThumb.reach)
                    }
                    .frame(height: 320)
                    Text(kinds[index].title)
                        .font(.system(size: 11))
                        .foregroundStyle(Color(hex: 0xCDBFA9))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    /// 点着、一口一口抽，抽到烟灰快攒到自己掉的长度（ashMax 的八成五）为止。
    /// 烧得慢的那几种（雪茄）照比例快进，几种烟算的步数差不多。
    /// 一步走 0.2 秒：这一页只画烟、不画烟雾，用不着一帧一帧地算（一帧一帧算八根，模拟器里
    /// 七秒还没画出来，截图是黑的）。
    static func smoked(_ tuning: Tuning) -> RitualScene {
        var fast = tuning
        fast.timeScale = max(1, tuning.burnIdleSec / 100)
        var scene = RitualScene(tuning: fast, seed: 3)
        scene.ignite(tuning: fast)
        let frame = 0.2
        let goal: Double = tuning.ashMax * 0.85
        var inhaling = false
        var since = 0.0
        for _ in 0..<1200 {
            if scene.cigarette.ashLength >= goal { break }
            if !inhaling, since > 1 {
                scene.startInhale()
                inhaling = true
                since = 0
            } else if inhaling, since > 1.5 {
                scene.endInhale(tuning: fast)
                inhaling = false
                since = 0
            }
            scene.update(seconds: frame, tuning: fast)
            since += frame
        }
        return scene
    }
}

/// 云端截图用：六种烟雾的颜色，各点一根普通的烟、抽一口吐出来，排成两排（每一格就是缩小了的「抽一根」，背景是暗处）。
/// 只有带「-previewScreen smokes」启动才出来。
struct SmokeGallery: View {
    @Environment(Store.self) private var store

    var body: some View {
        let items = SmokeTint.allCases.map { tint in
            var loadout = store.loadout
            loadout.kind = .regular
            loadout.smokeTint = tint
            loadout.backdrop = .dark
            let recipe = loadout.recipe(from: store.tuning)
            return (tint: tint, recipe: recipe, scene: Self.puffed(recipe))
        }
        ZStack {
            Color(hex: 0x0B0908)
                .ignoresSafeArea()
            VStack(spacing: 10) {
                Text(tr("烟雾"))
                    .font(Theme.serif(28))
                    .foregroundStyle(Color(hex: 0xF1E8D8))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 10) {
                    ForEach(items.indices, id: \.self) { index in
                        let item = items[index]
                        VStack(spacing: 4) {
                            cell(scene: item.scene, recipe: item.recipe)
                            Text(item.tint.title)
                                .font(.footnote)
                                .foregroundStyle(Color(hex: 0xCDBFA9))
                        }
                    }
                }
            }
            .padding(.horizontal, 8)
        }
    }

    /// 一格：缩小了的「抽一根」，跟那边一样分两层画（烟雾那一层淡一点）。
    private func cell(scene: RitualScene, recipe: Tuning) -> some View {
        let painter = ScenePainter(scene: scene, tuning: recipe)
        return GeometryReader { proxy in
            let unit = Double(proxy.size.width) / Stage.width
            ZStack {
                Canvas(opaque: true) { context, _ in
                    var c = context
                    c.scaleBy(x: unit, y: unit)
                    painter.drawBackground(c)
                    painter.drawEmberLight(c)
                    painter.drawCigarette(c)
                    painter.drawEmberHalo(c)
                }
                Canvas { context, _ in
                    painter.drawSmoke(context, unit: unit, pixelsPerUnit: unit * 3)
                }
                .opacity(0.86)
            }
        }
        .aspectRatio(Stage.width / scene.stage.height, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    /// 点着，等烟冒起来，吸两秒、吐出来，吐出来的那一团还在半空的时候停下。
    static func puffed(_ tuning: Tuning) -> RitualScene {
        var scene = RitualScene(tuning: tuning, seed: 5)
        scene.ignite(tuning: tuning)
        let frame = 1.0 / 30
        func run(_ seconds: Double) {
            for _ in 0..<Int(seconds / frame) {
                scene.update(seconds: frame, tuning: tuning)
            }
        }
        run(2.5)
        scene.startInhale()
        run(2)
        scene.endInhale(tuning: tuning)
        run(1.3)
        return scene
    }
}

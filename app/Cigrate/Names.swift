import SwiftUI

// 各样东西在界面上叫什么、用哪个图标。core 里只有名字的代号，不放给人看的文字。

extension Oddity {
    /// 叫什么。出来的时候不说，抽完的卡片上、记录页里才说。
    var title: String {
        switch self {
        case .hangingAsh: tr("不肯掉的灰")
        case .returningSmoke: tr("收回去的一口烟")
        case .restlessLighter: tr("自己动的打火机")
        case .otherBreath: tr("对面的一口烟")
        case .borrowedWindow: tr("跟着你亮的窗")
        case .phantomPuff: tr("没人吸的那一口")
        case .lateFlame: tr("迟到的火")
        case .strangeFlame: tr("变了颜色的火")
        }
    }

    /// 系统图标的名字。
    var icon: String {
        switch self {
        case .hangingAsh: "pause.fill"
        case .returningSmoke: "arrow.uturn.backward"
        case .restlessLighter: "flame"
        case .otherBreath: "wind"
        case .borrowedWindow: "lightbulb.fill"
        case .phantomPuff: "person.fill.questionmark"
        case .lateFlame: "hourglass"
        case .strangeFlame: "paintpalette.fill"
        }
    }
}

extension Sighting {
    /// 见闻里的名字。
    var title: String {
        switch self {
        case .shootingStar: tr("流星")
        case .cat: tr("一只猫")
        case .nightFlight: tr("夜航的飞机")
        case .lantern: tr("孔明灯")
        case .fireworks: tr("远处的烟花")
        case .birds: tr("一群鸟")
        case .boat: tr("海上的船")
        case .lightning: tr("闪电")
        case .passingTrain: tr("对面来的车")
        case .tunnel: tr("隧道")
        case .bridge: tr("过江")
        case .storm: tr("远处的雷暴")
        case .aurora: tr("极光")
        case .sleigh: tr("雪橇")
        }
    }

    /// 见闻里的小图标。
    var icon: String {
        switch self {
        case .shootingStar: "sparkle"
        case .cat: "cat.fill"
        case .nightFlight: "airplane"
        case .lantern: "flame.fill"
        case .fireworks: "sparkles"
        case .birds: "bird.fill"
        case .boat: "sailboat.fill"
        case .lightning: "cloud.bolt.fill"
        case .passingTrain: "tram.fill"
        case .tunnel: "tram.fill.tunnel"
        case .bridge: "water.waves"
        case .storm: "cloud.bolt.rain.fill"
        case .aurora: "rainbow"
        case .sleigh: "gift.fill"
        }
    }

    /// 正碰上的时候，按钮上面那一行。
    var line: String {
        switch self {
        case .shootingStar: tr("流星——点一下，许个愿")
        case .cat: tr("一只猫从窗台上走过")
        case .nightFlight: tr("一架夜航的飞机")
        case .lantern: tr("谁放了一盏孔明灯")
        case .fireworks: tr("远处在放烟花")
        case .birds: tr("一群鸟飞过去")
        case .boat: tr("海上有一条船")
        case .lightning: tr("打下来一道闪电")
        case .passingTrain: tr("对面来车了")
        case .tunnel: tr("进隧道了，玻璃上映着你的火星")
        case .bridge: tr("过江了")
        case .storm: tr("远处的云里在打闪")
        case .aurora: tr("窗外有极光")
        case .sleigh: tr("天上飞过一架雪橇——点一下")
        }
    }

    /// 坐在别的位子上看出去，有几样要换个说法：坐在最前头的是先远远看见，往下看的都在脚底下。
    func line(from seat: Seat) -> String {
        switch (self, seat) {
        case (.tunnel, .front): tr("前面是一条隧道")
        case (.tunnel, .back): tr("进隧道了，洞口越来越小")
        case (.bridge, .front): tr("前面是一座桥")
        case (.storm, .below): tr("底下的云里在打闪")
        case (.nightFlight, .below): tr("底下有一架夜航的飞机")
        default: line
        }
    }

    /// 点中了以后那一行（点不着的那几样用不上，跟上面一样）。
    var reactionLine: String {
        switch self {
        case .shootingStar: tr("愿望收下了")
        case .cat: tr("它回头看了你一眼")
        case .nightFlight: tr("飞机闪了闪灯")
        case .lantern: tr("灯飞得更高了")
        case .fireworks: tr("又放了一朵")
        case .birds: tr("鸟群散开了")
        case .boat: tr("船上的灯回了你一下")
        case .lightning: line
        case .passingTrain, .tunnel, .bridge: line
        case .storm: tr("它又亮了一下")
        case .aurora: tr("极光亮了起来")
        case .sleigh: tr("铃铛响了，撒下来一把亮光")
        }
    }
}

extension Craving {
    /// 「现在还想抽吗」的三个回答。
    var title: String {
        switch self {
        case .gone: tr("不想了")
        case .less: tr("好一点了")
        case .same: tr("还是想")
        }
    }
}

extension Backdrop {
    var title: String {
        switch self {
        case .dark: tr("暗处")
        case .rooftop: tr("窗边")
        case .rain: tr("雨夜")
        case .sea: tr("海边")
        case .train: tr("高铁上")
        case .plane: tr("飞机上")
        }
    }

    /// 在哪、坐在哪个位子，比如「飞机上 · 驾驶舱」；靠窗的不用说。
    func title(from seat: Seat) -> String {
        seat == .window ? title : title + " · " + seat.title(in: self)
    }
}

extension Seat {
    func title(in place: Backdrop) -> String {
        switch self {
        case .window: tr("靠窗")
        case .front: place == .plane ? tr("驾驶舱") : tr("司机位")
        case .back: tr("车尾")
        case .below: tr("往下看")
        }
    }
}

extension CigaretteKind {
    var title: String {
        switch self {
        case .regular: tr("普通")
        case .slim: tr("细支")
        case .superslim: tr("极细")
        case .wide: tr("粗支")
        case .black: tr("黑纸")
        case .rolled: tr("手卷")
        case .cigarillo: tr("小雪茄")
        case .cigar: tr("雪茄")
        }
    }
}

extension SmokeTint {
    var title: String {
        switch self {
        case .natural: tr("本色")
        case .ice: tr("冰蓝")
        case .violet: tr("紫")
        case .rose: tr("粉")
        case .gold: tr("金")
        case .rainbow: tr("彩虹")
        }
    }
}

extension LighterSkin {
    var title: String {
        switch self {
        case .chrome: tr("拉丝银")
        case .brass: tr("黄铜")
        case .black: tr("哑光黑")
        case .burgundy: tr("酒红")
        case .midnight: tr("午夜蓝")
        case .chromeFlame: tr("银色火焰")
        case .blackDiamonds: tr("黑色菱格")
        case .brassStripes: tr("黄铜条纹")
        case .plasticRed: tr("透红")
        case .plasticBlue: tr("透蓝")
        case .plasticSmoke: tr("烟灰")
        case .torchGunmetal: tr("枪灰")
        case .torchBlackGold: tr("黑金")
        case .torchTitanium: tr("钛色")
        case .arcBlack: tr("曜黑")
        case .arcWhite: tr("瓷白")
        case .arcRose: tr("玫瑰金")
        case .matchRed: tr("红盒")
        case .matchBlack: tr("黑盒")
        case .matchKraft: tr("牛皮纸")
        }
    }
}

extension LighterKind {
    var title: String {
        switch self {
        case .flip: tr("翻盖")
        case .plastic: tr("塑料")
        case .torch: tr("防风")
        case .arc: tr("电弧")
        case .match: tr("火柴")
        }
    }
}

extension FlameTint {
    var title: String {
        switch self {
        case .natural: tr("本色")
        case .ice: tr("冰蓝")
        case .emerald: tr("翠绿")
        case .violet: tr("紫")
        case .crimson: tr("绯红")
        case .rainbow: tr("彩虹")
        }
    }
}

extension Motif {
    /// 自己做的那一页里，花纹叫什么。
    var title: String {
        switch self {
        case .plain: tr("素面")
        case .fade: tr("渐变")
        case .stripes: tr("条纹")
        case .diamonds: tr("菱格")
        case .dots: tr("圆点")
        case .waves: tr("水波")
        case .stars: tr("星星")
        case .marble: tr("大理石")
        case .titanium, .pins, .flame: ""
        }
    }
}

extension Money {
    /// 选货币的时候那一行，比如「人民币 ¥」。
    static func title(_ code: String) -> String {
        let name = AppLanguage.locale.localizedString(forCurrencyCode: code) ?? code
        return name + " " + symbol(code)
    }
}

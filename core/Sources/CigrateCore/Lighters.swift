import Foundation

/// 一类打火机怎么打着、出什么样的火：声音、震动、闪光灯看它挑，「不对劲」看它挑得出哪一样。
/// 长什么样在 LighterShape，拿在手里怎么动在 LighterKind.moves（都在 Kit.swift）。
struct LighterSpec: Equatable, Sendable {
    enum Body: Sendable {
        /// 翻盖的金属打火机。
        case flip
        /// 塑料的一次性打火机：半透明的壳，看得见里面的液体，顶上一个金属罩。
        case plastic
        /// 防风打火机：方头方脑的金属机身，侧面一个大按钮，顶上是喷嘴。
        case torch
        /// 电弧打火机：细长的机身，翻开顶盖是四根电极。
        case arc
        /// 火柴：手上一盒，捏着一根。
        case matchbox
    }

    /// 怎么打着。
    enum Ignition: Sendable {
        /// 开盖，搓火轮，打着了火一直着，合上盖子才灭（翻盖）。
        case wheel
        /// 搓着了要一直按着，一松手就灭（塑料的）。
        case wheelHold
        /// 按一下就着（防风）。
        case button
        /// 开盖，按一下按钮，电弧着几秒自己灭（电弧）。
        case arc
        /// 在盒子侧面划着，烧一会儿就完了（火柴）。
        case strike
    }

    /// 火是什么样的。
    enum Flame: Sendable {
        /// 软软的一团，会晃、会被吹歪、吹灭。
        case soft
        /// 喷出来的一道直火，细、硬、几乎不晃，吹不灭。
        case jet
        /// 没有火苗，两根电极之间交叉的两道电弧，也吹不灭。
        case arc
    }

    var body = Body.flip
    var ignition = Ignition.wheel
    var flame = Flame.soft
    /// 有没有盖子。
    var hasLid = true
}

/// 能选的几类打火机。
enum LighterKind: String, CaseIterable, Codable, Sendable {
    /// 翻盖的金属打火机。
    case flip
    /// 塑料的一次性打火机：搓着了要按住，一松手就灭。
    case plastic
    /// 防风打火机：按一下就是一道蓝色的直火，吹不灭。
    case torch
    /// 电弧打火机：没有火，两道紫色的电弧，着几秒自己停。
    case arc
    /// 火柴：在盒子侧面划着，一根烧十几秒。
    case match

    /// 这一类怎么打着、出什么火。
    var spec: LighterSpec {
        switch self {
        case .flip: LighterSpec()
        case .plastic: LighterSpec(body: .plastic, ignition: .wheelHold, hasLid: false)
        case .torch: LighterSpec(body: .torch, ignition: .button, flame: .jet, hasLid: false)
        case .arc: LighterSpec(body: .arc, ignition: .arc, flame: .arc)
        case .match: LighterSpec(body: .matchbox, ignition: .strike, hasLid: false)
        }
    }

    /// 这一类能选的外壳（第一个是默认的）。
    var skins: [LighterSkin] {
        LighterSkin.allCases.filter { $0.kind == self }
    }
}

/// 火的颜色：在选款的面板里能换，颜色到底是多少在 Kit.swift（fire）。自然是每一类打火机本来的颜色（火苗是橙黄的，防风的是蓝的，电弧是紫的）。
enum FlameTint: String, CaseIterable, Codable, Sendable {
    case natural
    /// 冰蓝。
    case ice
    /// 翠绿（像烧铜）。
    case emerald
    /// 紫。
    case violet
    /// 赤红。
    case crimson
    /// 彩虹：颜色一直在慢慢转。
    case rainbow

    /// 「变了颜色的火」（Oddity.strangeFlame）变成哪一种：跟本来的差得远的，一眼看得出变了。
    /// 彩虹的本来就一直在变，变不出来，是 nil。
    var stranger: FlameTint? {
        switch self {
        case .natural, .violet: .emerald
        case .emerald: .violet
        case .ice: .crimson
        case .crimson: .ice
        case .rainbow: nil
        }
    }
}

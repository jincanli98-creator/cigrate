/// 第一次用的时候，那一行字要教的几步（CloseScene.hint）：做成过一次就不再说，界面记着做成过哪几步（Guide）。
/// 打火机分三种点法，换了一种还要再教一次。
enum Lesson: String, CaseIterable, Sendable {
    /// 翻盖的：翻开盖子，打着，移到烟头上。
    case flip
    /// 塑料的、防风的、电弧的：按住才有火，按着移到烟头上。
    case hold
    /// 火柴：捏住，顺着盒边一划，再移到烟头上。
    case scrape
    /// 按住吸，松手吐。
    case draw
    /// 点一下，弹灰。
    case ash
    /// 对着手机吹气，把含着的烟吐出来（开着麦克风才有这一步）。
    case blow
    /// 点一下滤嘴，捏破爆珠。
    case capsule
}

extension LighterKind {
    /// 这一类打火机要教的是哪一种点法。
    var lesson: Lesson {
        switch self {
        case .flip: .flip
        case .plastic, .torch, .arc: .hold
        case .match: .scrape
        }
    }
}

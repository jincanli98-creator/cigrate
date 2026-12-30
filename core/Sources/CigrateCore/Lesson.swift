/// 第一次用的时候，那一行字要教的几步（CloseScene.hint）：做成过一次就不再说，界面记着做成过哪几步（Guide）。
/// 打火机一类一种点法，换了一类还要再教一次。
/// 点火那几步 2026-12-30 换了手势（换回原版的），名字也跟着换了：早先记着的 flip、hold、scrape 教的是另一种点法，不算数。
enum Lesson: String, CaseIterable, Sendable {
    /// 翻盖的：翻开盖子，在火轮上往下搓，把火拖到烟头下面。
    case wheel
    /// 塑料的：在火轮上往下搓，搓着了按住别松。
    case wheelHold
    /// 防风的：点一下就着，再点一下灭。
    case button
    /// 电弧的：翻开盖子，按正面的按钮，着几秒自己停。
    case arc
    /// 火柴：捏住，在火柴盒边上划一下。
    case strike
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
        case .flip: .wheel
        case .plastic: .wheelHold
        case .torch: .button
        case .arc: .arc
        case .match: .strike
        }
    }
}

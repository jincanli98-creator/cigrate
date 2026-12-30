/// 第一次用的时候，那一行字要教的几步（CloseScene.hint）：做成过一次就不再说，界面记着做成过哪几步（Guide）。
/// 点火那几步 2026-12-30 换了手势（换回原版的），名字也跟着换了：早先记着的 flip、hold、scrape 教的是另一种点法，不算数。
/// 塑料、防风、电弧、火柴各教各的那几步，跟着那几类打火机一起拿掉了（2026-12-30）。
enum Lesson: String, CaseIterable, Sendable {
    /// 翻开盖子，在火轮上往下搓，把火拖到烟头下面。
    case wheel
    /// 按住吸，松手吐。
    case draw
    /// 点一下，弹灰。
    case ash
    /// 对着手机吹气，把含着的烟吐出来（开着麦克风才有这一步）。
    case blow
    /// 点一下滤嘴，捏破爆珠。
    case capsule
}

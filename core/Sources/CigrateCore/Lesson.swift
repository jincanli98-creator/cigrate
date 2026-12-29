/// 第一次用的时候，那一行字要教的几步（CloseScene.hint）：做成过一次就不再说，界面记着做成过哪几步（Guide）。
enum Lesson: String, CaseIterable, Sendable {
    /// 按住，点上。
    case light
    /// 按住吸，松手吐。
    case draw
    /// 点一下，弹灰。
    case ash
    /// 对着手机吹气，把含着的烟吐出来（开着麦克风才有这一步）。
    case blow
    /// 点一下滤嘴，捏破爆珠。
    case capsule
}

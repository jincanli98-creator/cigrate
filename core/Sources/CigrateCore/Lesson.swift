import Foundation

/// 第一次用的时候，画面上指给人看的那一步：界面在该碰的地方画一个示意的手势（GuidePainter），
/// 这一步做成过一次就不再画（界面记着）。按钮上面那一行文字提示是另一回事，一直都有。
/// 这是 Swift 这边先做的，原型里还没有。
enum Lesson: String, CaseIterable, Sendable {
    /// 轻点打火机，打开盖子（没有盖子的打火机没有这一步）。
    case lid
    /// 打着火：在火轮上往下搓（按一下按钮、捏住火柴在盒子侧面划）。
    case wheel
    /// 把火苗拖到烟头下面。
    case flame
    /// 按住屏幕吸气。
    case inhale
    /// 对着手机吹气，把含着的烟吐出来（开着麦克风才有这一步）。
    case blow
}

extension RitualScene {
    /// 现在该指给人看的是哪一步；没什么要指的是 nil。只看画面的状态，不管做没做过。
    var lesson: Lesson? {
        switch phase {
        case .ready:
            if lighter.hasLid, !lighter.wantsOpen { return .lid }
            if lighter.isLit { return .flame }
            // 盖子还在翻开的路上：等开够了再指火轮。用过的火柴还没换新的：等一下
            return lighter.canStrike ? .wheel : nil
        case .smoking:
            if isHolding { return .blow }
            return isInhaling || isExhaling ? nil : .inhale
        case .ending, .done:
            return nil
        }
    }
}

import UIKit

/// 震动。什么时候震由 RitualScene 定（它的 Event，跟原型的震动点位同名），这里只管每一种怎么震。
/// 现在先用系统现成的几种；点火、搓火轮这些要专门设计的手感，等真机上试的时候换成 Core Haptics，只改这个文件。
@MainActor
enum Haptics {
    static func play(_ event: RitualScene.Event) {
        switch event {
        case .lidOpen: impact(.rigid)           // 开盖
        case .lidClose: impact(.heavy)          // 合盖
        case .wheel: impact(.light, 0.7)        // 搓火轮
        case .ignite: impact(.medium)           // 打着火
        case .cigLit: impact(.heavy)            // 烟点着
        case .inhale: impact(.soft, 0.6)        // 开始吸
        case .full: impact(.medium)             // 吸满
        case .exhale: impact(.soft, 0.8)        // 吐气
        case .ash: impact(.light)               // 弹烟灰
        case .ashFall: impact(.soft)            // 烟灰自己掉
        case .ring: impact(.light)              // 吐烟圈
        case .stub: impact(.rigid)              // 掐灭，或者烧到头了
        case .capsule: impact(.rigid)           // 捏破爆珠：清脆的一下
        }
    }

    /// 选款面板里换了一样东西。
    static func select() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle, _ intensity: CGFloat = 1) {
        UIImpactFeedbackGenerator(style: style).impactOccurred(intensity: intensity)
    }
}

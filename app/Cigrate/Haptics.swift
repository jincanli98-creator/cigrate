import UIKit

/// 震动。现在先用系统现成的几种，把「什么时候震」定下来；
/// 点火、搓火轮这些要专门设计的手感，等真机上试的时候换成 Core Haptics，只改这个文件。
@MainActor
enum Haptics {
    /// 点着了。
    static func ignite() {
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
    }

    /// 弹了一下烟灰。
    static func flick() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    /// 烟灰太长自己掉了。
    static func ashFell() {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    /// 掐灭，或者烧到头了。
    static func stubOut() {
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    }
}

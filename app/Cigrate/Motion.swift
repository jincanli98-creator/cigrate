import CoreMotion
import UIKit

/// 甩手机、把手机贴到嘴边：用身体做的两个动作，都只能在真机上试。
///
/// 甩一下：抽着的时候是弹烟灰，没点着的时候是甩开（或者甩上）打火机的盖子（RitualScene.flick）。
/// 「抽一根」每一帧来问一次 takeFlick。读的是手机自己的加速度（去掉了重力），不用问权限。
///
/// 贴到嘴边：手机顶上的距离传感器被挡住（就是打电话时让屏幕变暗的那个），当成把烟送到了嘴边，开始吸；
/// 拿开就是松口（RitualScene.lips）。传感器开着的时候，一挡住屏幕就会自己暗下去，这是系统做的。
/// 所以只在抽着的时候开；设置里各有一个开关。云端截图时都不开。
@MainActor
enum Motion {
    private static let manager = CMMotionManager()
    /// 上一次算数的那一甩是什么时候。两下之间至少隔一会儿：一甩有来有回，不然会算成两下。
    private static var lastFlick = 0.0

    /// 设置里开着「甩一下」没有。没设过算开着。
    /// 在路上（高铁、飞机）：旁边坐着人，只用手指，不甩手机、不贴到嘴边。RitualView 定。
    static var isQuiet = false

    static var wantsFlick: Bool {
        guard PreviewScreen.requested == nil, !isQuiet else { return false }
        return UserDefaults.standard.object(forKey: AppSettings.flick) as? Bool ?? true
    }

    /// 设置里开着「贴到嘴边吸」没有。没设过算开着。
    static var wantsLips: Bool {
        guard PreviewScreen.requested == nil, !isQuiet else { return false }
        return UserDefaults.standard.object(forKey: AppSettings.lips) as? Bool ?? true
    }

    // MARK: - 甩

    /// 开始留意手机有没有被甩。
    static func start() {
        guard wantsFlick, manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 60
        manager.startDeviceMotionUpdates()
    }

    static func stop() {
        if manager.isDeviceMotionActive {
            manager.stopDeviceMotionUpdates()
        }
        watchLips(false)
    }

    /// 刚才是不是甩了一下：手机自己的加速度超过 force（重力加速度的倍数）就算。每一帧问一次。
    static func takeFlick(force: Double) -> Bool {
        guard wantsFlick, let motion = manager.deviceMotion else { return false }
        let push = motion.userAcceleration
        let strength: Double = (push.x * push.x + push.y * push.y + push.z * push.z).squareRoot()
        guard strength > force else { return false }
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastFlick > 0.5 else { return false }
        lastFlick = now
        return true
    }

    /// 最近甩得最猛的那一下有多猛（重力加速度的倍数），慢慢落回去。调参面板里隔一小会儿读一次，好对着调门槛。
    static func recentPush() -> Double? {
        guard let motion = manager.deviceMotion else { return nil }
        let force = motion.userAcceleration
        let strength: Double = (force.x * force.x + force.y * force.y + force.z * force.z).squareRoot()
        lingering = max(lingering * 0.96, strength)
        return lingering
    }

    private static var lingering = 0.0

    // MARK: - 贴到嘴边

    /// 开、关距离传感器。只在抽着的时候开。
    static func watchLips(_ on: Bool) {
        let wanted = on && wantsLips
        let device = UIDevice.current
        if device.isProximityMonitoringEnabled != wanted {
            device.isProximityMonitoringEnabled = wanted
        }
    }

    /// 手机现在是不是贴着嘴（传感器被挡住了）。
    static var isAtLips: Bool {
        let device = UIDevice.current
        return device.isProximityMonitoringEnabled && device.proximityState
    }
}

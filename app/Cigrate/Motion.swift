import CoreMotion
import UIKit

/// 甩手机、把手机贴到嘴边、把手机拿歪：用身体做的几个动作，都只能在真机上试。
///
/// 甩一下：抽着的时候是弹烟灰，没点着的时候是甩开（或者甩上）打火机的盖子（RitualScene.flick）。
/// 「抽一根」每一帧来问一次 takeFlick。读的是手机自己的加速度（去掉了重力），不用问权限。
///
/// 拿歪：画面里的东西还照真的重力走，火苗和烟朝上，烟灰往下掉，塑料打火机里的液体找平（RitualScene.tiltTarget）。
/// 读的是重力落在屏幕上的方向，跟甩一下用的是同一份读数。不是手势，在路上也照常。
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

    /// 设置里开着「跟着重力走」没有。没设过算开着。旁边坐着人也不碍事，在路上照常。
    static var wantsTilt: Bool {
        guard PreviewScreen.requested == nil else { return false }
        return UserDefaults.standard.object(forKey: AppSettings.tilt) as? Bool ?? true
    }

    // MARK: - 甩、拿歪

    /// 开始留意手机有没有被甩、歪了多少。
    static func start() {
        guard wantsFlick || wantsTilt, manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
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

    /// 上一次算出来歪了多少（手机快倒过来的时候，左右分不清，照上一次的那一边算）。
    private static var lastTilt = 0.0

    /// 手机歪了多少（弧度）：0 是竖直拿着，正的是右边低，负的是左边低。
    /// 平放在桌上的时候重力不落在屏幕上，分不出哪边是下，算 0（越平越往 0 靠）。没开、读不到也是 0。
    /// 「抽一根」每一帧来问一次；RitualScene 自己会慢一点点跟过去，这里不用再平滑。
    static func tilt() -> Double {
        guard wantsTilt, let motion = manager.deviceMotion else {
            lastTilt = 0
            return 0
        }
        let pull = motion.gravity
        // 重力落在屏幕上的那一份：往右是 x，往下是 -y（竖直拿着的时候是 (0, 1)）
        let across: Double = pull.x, down: Double = -pull.y
        let onScreen: Double = (across * across + down * down).squareRoot()
        var angle: Double = atan2(across, down)
        // 快倒过来了（离正着超过一百五十度）：左右来回跳，照上一次的那一边
        if abs(angle) > 2.6, lastTilt != 0 {
            angle = lastTilt > 0 ? abs(angle) : -abs(angle)
        }
        let steep: Double = min(max(angle, -1.45), 1.45)
        // 平着放：重力几乎不落在屏幕上，方向是乱的，慢慢收回 0
        let share: Double = min(1, max(0, (onScreen - 0.25) / 0.35))
        let leaning: Double = steep * share * share * (3 - 2 * share)
        lastTilt = leaning
        return leaning
    }

    /// 手机现在歪了多少度（调参面板里看读数用）；读不到是 nil。
    static func tiltDegrees() -> Double? {
        guard manager.deviceMotion != nil else { return nil }
        return tilt() * 180 / .pi
    }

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

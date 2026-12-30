import CoreMotion
import UIKit

/// 甩手机、把手机贴到嘴边、把手机拿歪：用身体做的几个动作，都只能在真机上试。
///
/// 甩一下：抽着的时候是弹烟灰，没点着的时候是甩开（或者甩上）打火机的盖子（CloseScene.shake）。
/// 「抽一根」每一帧来问一次 takeFlick。读的是手机自己的加速度（去掉了重力），不用问权限。
///
/// 拿歪：画面里的东西还照真的重力走，火苗和烟朝上，烟灰往下掉（CloseScene.tiltTarget）。
/// 读的是重力落在屏幕上的方向，跟甩一下用的是同一份读数。
///
/// 贴到嘴边：手机顶上的距离传感器被挡住（就是打电话时让屏幕变暗的那个），当成把烟送到了嘴边，开始吸；
/// 拿开就是松口（CloseScene.lips）。传感器开着的时候，一挡住屏幕就会自己暗下去，这是系统做的。
/// 所以只在抽着的时候开；设置里各有一个开关。云端截图时都不开。
@MainActor
enum Motion {
    private static let manager = CMMotionManager()
    /// 上一次算数的那一甩是什么时候。两下之间至少隔一会儿：一甩有来有回，不然会算成两下。
    private static var lastFlick = 0.0

    /// 设置里开着「甩一下」没有。没设过算开着。
    static var wantsFlick: Bool {
        guard PreviewScreen.requested == nil else { return false }
        return UserDefaults.standard.object(forKey: AppSettings.flick) as? Bool ?? true
    }

    /// 设置里开着「贴到嘴边吸」没有。没设过算开着。
    static var wantsLips: Bool {
        guard PreviewScreen.requested == nil else { return false }
        return UserDefaults.standard.object(forKey: AppSettings.lips) as? Bool ?? true
    }

    /// 设置里开着「跟着重力走」没有。没设过算开着。
    static var wantsTilt: Bool {
        guard PreviewScreen.requested == nil else { return false }
        return UserDefaults.standard.object(forKey: AppSettings.tilt) as? Bool ?? true
    }

    // MARK: - 甩、拿歪

    /// 开始留意手机有没有被甩、歪了多少。always 是设置里都关了也开（「读数」那一页要看）。
    static func start(always: Bool = false) {
        guard always || wantsFlick || wantsTilt, manager.isDeviceMotionAvailable,
              !manager.isDeviceMotionActive else { return }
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
        guard wantsFlick, let motion = manager.deviceMotion, length(motion.userAcceleration) > force else {
            return false
        }
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastFlick > 0.5 else { return false }
        lastFlick = now
        return true
    }

    private static func length(_ a: CMAcceleration) -> Double {
        (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
    }

    /// 上一次算出来歪了多少（手机快倒过来的时候，左右分不清，照上一次的那一边算）。
    private static var lastTilt = 0.0

    /// 手机歪了多少（弧度）：0 是竖直拿着，正的是右边低，负的是左边低。
    /// 平放在桌上的时候重力不落在屏幕上，分不出哪边是下，算 0（越平越往 0 靠）。没开、读不到也是 0。
    /// 「抽一根」每一帧来问一次；CloseScene 自己会慢一点点跟过去，这里不用再平滑。
    static func tilt() -> Double {
        guard wantsTilt, let motion = manager.deviceMotion else {
            lastTilt = 0
            return 0
        }
        return tilt(of: motion.gravity)
    }

    private static func tilt(of pull: CMAcceleration) -> Double {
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

    /// 手机这一刻受的力、歪了多少（「读数」那一页看）。
    struct Reading {
        /// 受的力，重力的倍数：重力加上手给的。放着不动正好是 1。
        var force: Double
        /// 手给的那一份（去掉了重力）：认「甩了一下」看的是它。
        var push: Double
        /// 左右歪、前后仰（度）：竖直拿着都是 0；右边低、往后躺是正的（平放在桌上是 90）。
        var tilt: Double
        var lean: Double
        /// 这股力落在屏幕上：往右几成、往下几成。
        var pull: CGPoint
    }

    /// 没开、读不到是 nil。
    static func reading() -> Reading? {
        guard let motion = manager.deviceMotion else { return nil }
        let g = motion.gravity, a = motion.userAcceleration
        let both = CMAcceleration(x: g.x + a.x, y: g.y + a.y, z: g.z + a.z)
        let lean: Double = atan2(-g.z, (g.x * g.x + g.y * g.y).squareRoot())
        return Reading(force: length(both), push: length(a), tilt: tilt(of: g) * 180 / .pi, lean: lean * 180 / .pi,
                       pull: CGPoint(x: both.x, y: -both.y))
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

import Foundation
import StoreKit

/// UserDefaults 里的键。
enum AppSettings {
    /// 界面语言（AppLanguage 的 rawValue），空的是还没选过、跟着手机。
    static let language = "appLanguage"
    /// 调参面板改过的手感参数（Tuning 的 JSON）。没改过就没有这个键。
    static let tuning = "tuning"
    /// 选的哪种烟（CigaretteKind 的 rawValue）、要不要爆珠、打火机的外壳（LighterSkin 的 rawValue）。
    /// 没选过就没有这些键，用默认的那一套。云端截图时也可以当启动参数传，比如「-cigaretteKind cigar」。
    static let cigaretteKind = "cigaretteKind"
    static let capsule = "capsule"
    static let lighterSkin = "lighterSkin"
    /// 火苗的颜色（FlameTint 的 rawValue）、大小（Double，Loadout.flameSizes 里）。
    /// 云端截图时也可以当启动参数传，比如「-flameTint rainbow -flameSize 1.4」。
    static let flameTint = "flameTint"
    static let flameSize = "flameSize"
    /// 烟雾的颜色（SmokeTint 的 rawValue）。云端截图时也可以当启动参数传，比如「-smokeTint rainbow」。
    static let smokeTint = "smokeTint"
    /// 在哪抽（Backdrop 的 rawValue）。云端截图时也可以当启动参数传，比如「-backdrop rain」。
    static let backdrop = "backdrop"
    /// 用身体来抽的三样开没开（Bool）：对着手机吹气把烟吐出来（要麦克风）、手机贴近嘴边就吸、甩一下弹烟灰。
    /// 没设过算开着。
    static let blow = "blow"
    static let lips = "lips"
    static let flick = "flick"
    /// 手机拿歪了，火苗、烟、烟灰还照真的重力走（Bool）。没设过算开着。
    static let tilt = "tilt"
    /// 偶尔有一根烟有点不对劲（Oddity，Bool）。没设过算开着。
    static let oddities = "oddities"
    /// 只有测试版里会设：点名要下一根出的那一样（OddityPick 存的名字），出过就清掉。平时没有这个键。
    static let nextOddity = "nextOddity"
    /// 只给云端截图用：假装手机右边低了这么多度（Double），比如「-previewTilt 35」；启动参数里写不了负号，
    /// 过了 180 算往左（「-previewTilt 325」是左边低 35 度）。真机上读的是传感器。
    static let previewTilt = "previewTilt"
    // 「-christmas NO」「-christmas YES」「-christmas eve」「-christmas day」也只给云端截图用：不管今天几号，
    // 照平常日子、圣诞那几天、平安夜、圣诞节当天的样子来（在 core 的 Christmas 里读，只有调试编译认）。
    /// 看过开头那一页没有（Bool）。
    static let welcomed = "welcomed"
    /// 第一次用的引导里，哪几步的手势已经做成过了（Lesson 的 rawValue，逗号隔开），做成过的不再演示。
    /// 云端截图时也可以当启动参数传，比如「-learned lid,wheel,flame,blow」是一步都不演示。
    static let learned = "learned"
    /// 声音、震动开没开（Bool）。没设过算开着。
    static let sound = "sound"
    static let haptics = "haptics"
    /// 点着火的那一下闪不闪背面的闪光灯（Bool）。没设过算开着。
    static let flashlight = "flashlight"
    /// 烟被拖到哪了：离原来的位置差多少（原型画面的单位）。
    static let cigarettePlaceX = "cigarettePlaceX"
    static let cigarettePlaceY = "cigarettePlaceY"
}

/// 比如「0.1 (12)」。
var appVersion: String {
    let info = Bundle.main.infoDictionary
    let short = info?["CFBundleShortVersionString"] as? String ?? "?"
    let build = info?["CFBundleVersion"] as? String ?? "?"
    return "\(short) (\(build))"
}

enum BuildInfo {
    /// 是不是测试版：调试编译的，或者 TestFlight 装的（StoreKit 的环境不是正式）。测试版才有调参面板。
    static func isTestBuild() async -> Bool {
        #if DEBUG
        return true
        #else
        guard let transaction = try? await AppTransaction.shared,
              case .verified(let app) = transaction else { return false }
        return app.environment != .production
        #endif
    }
}

/// 只给云端编译机截图、录视频用（.github/workflows/app-preview.yml）。
/// 没有 Mac 看不到界面，所以在模拟器里带「-previewScreen 名字」启动：直接打开那个画面，用示例数据。
/// 只在调试编译里认这个参数，正式版里永远是 nil。
enum PreviewScreen: String {
    /// 「抽一根」，还没点着。
    case ritual
    /// 「抽一根」，自己演示一遍：用打火机点着，再一口一口吸。云端隔一秒截一张图、录视频，看动起来的样子。
    case smoking
    /// 「抽一根」，还没点着，选款的面板开着。
    case picker
    /// 「抽一根」，停在「现在还想抽吗」。
    case asking
    /// 「记录」。
    case stats
    /// 「记录」，滚到中间：身体恢复的时间线在这一段。
    case statsMiddle
    /// 「记录」，滚到最底下：这一页比屏幕长，下半截要另截一张。
    case statsMore
    /// 「设置」。
    case settings
    /// 「设置」，滚到最底下：备份那一组在下半截。
    case settingsMore
    /// 第一次打开的那一页。
    case welcome
    /// 「抽一根」，出发的面板开着（选高铁还是飞机、多久到）。
    case trip
    /// 「抽一根」，这一程到站了的那张卡片。配合「-trip train」用。
    case arrival
    /// 桌面和锁屏上的小组件，在 App 里照差不多的大小各摆一个（真的小组件云端截不到）。「-days」能看不同的天色。
    case widgets
    /// 「抽一根」，抽着，窗外正碰上一件小事（停在半路上不动）。哪一件当启动参数传：「-sighting cat」；
    /// 再加「-sightingTap YES」是被点中了以后的样子。
    case sighting
    /// 「记录」，顶上那片城里点开了最新亮的那扇窗。
    case statsWindow
    /// 「抽一根」，还没点烟，打火机打着了火摆在那（「-lighterSkin」挑哪一个，「-flameTint」「-flameSize」调火）。
    case lighter
    /// 一类打火机的几种外壳，点着了一字排开（「-lighterSkin」挑哪一类）；「-galleryLit NO」是合着的样子，
    /// 「-galleryTints YES」是同一个打火机换六种火的颜色。看打火机本身画得怎么样用这个。
    case lighters
    /// 几种烟一字排开：上面一排没点着，下面一排抽了一会儿（火星、烧着的那一圈、烟灰）。看烟本身画得怎么样用这个。
    case cigarettes
    /// 六种烟雾的颜色，各点一根抽一口，排成两排（要先算几秒烟雾，打开以后多等一会儿再截）。
    case smokes
    /// 「抽一根」，抽着，正出着一样「不对劲」，停在看得最清楚的那一下不动。哪一样当启动参数传：「-oddity hangingAsh」。
    /// （「-previewScreen asking -oddity otherBreath」是抽完的卡片上说它叫什么的样子。）
    case oddity
    /// 「抽一根」，对着手机把一口烟吹出来，停在吹完那一下不动。吹得多使劲当启动参数传：「-blow 0.15」轻轻吹、
    /// 「-blow 1」使劲吹（烟灰也吹掉）；「-swipe YES」是没开麦克风、松手时往上一划的那一口。
    case blow
    /// 「设置」里只有测试版有的那一页「下一根出哪样」。再加「-nextOddity lateFlame」是挑好了一样的样子。
    /// （「-previewScreen smoking -nextOddity strangeFlame」是自己演示的那一根里真的出这一样。）
    case oddityPicker

    static let requested: PreviewScreen? = {
        #if DEBUG
        return PreviewScreen(rawValue: UserDefaults.standard.string(forKey: "previewScreen") ?? "")
        #else
        return nil
        #endif
    }()
}

import Foundation
import StoreKit

/// UserDefaults 里的键。
enum AppSettings {
    /// 界面语言（AppLanguage 的 rawValue），空的是还没选过、跟着手机。
    static let language = "appLanguage"
    /// 钱算哪一种（见 Money）：没有这个键就是没选过，跟着手机。
    /// 云端截图时也可以当启动参数传，比如「-currency CNY」「-currency =元」。
    static let currency = "currency"
    /// 选的是自己做的哪一根烟、哪一个打火机（OwnCigarette、OwnLighter 的 id）。选的是现成的，就没有这两个键。
    static let ownCigarette = "ownCigarette"
    static let ownLighter = "ownLighter"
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
    /// 高铁、飞机上坐在哪个位子看出去（Seat 的 rawValue）。没选过是靠窗。
    /// 云端截图时也可以当启动参数传，比如「-trainSeat front」「-planeSeat below」。
    static let trainSeat = "trainSeat"
    static let planeSeat = "planeSeat"
    /// 用身体来抽的两样开没开（Bool）：手机贴近嘴边就吸、甩一下弹烟灰。没设过算开着。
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
    /// 第一次用的引导里，哪几步已经做成过了（Lesson 的 rawValue，逗号隔开），做成过的不再说。
    /// 云端截图时也可以当启动参数传，比如「-learned wheel,draw,ash,capsule」是一步都不说。
    static let learned = "learned"
    /// 还能怎么玩（Tip），说过哪几样了（rawValue，逗号隔开）。
    static let tips = "tips"
    /// 「窗边」画多少个点这台手机跟得上，一处记一处的（[String: Double]）。一直跟得上的就没有这个键（见 CloseCanvas）。
    static let dots = "dots"
    /// 点着以后窗外虚不虚（Bool）。没设过算不虚：窗外一直看得清。云端截图时也可以当启动参数传（「-soften YES」）。
    static let soften = "soften"
    /// 声音、震动开没开（Bool）。没设过算开着。
    static let sound = "sound"
    static let haptics = "haptics"
    /// 点着火的那一下闪不闪背面的闪光灯（Bool）。没设过算开着。
    static let flashlight = "flashlight"
    /// 上次问苹果的时候手上有没有全套（Shop：「year」「forever」，没有就没有这个键）。下次一打开先照它摆着。
    /// 云端截图时也可以当启动参数传（「-fullSet year」）。
    static let fullSet = "fullSet"
    /// 只有测试版认：当作买了全套（Bool，设置 → 测试版里的开关）。
    static let pretendFullSet = "pretendFullSet"
}

extension AppSettings {
    /// 钱算哪一种：没选过是空的。
    static var chosenCurrency: String {
        UserDefaults.standard.string(forKey: currency) ?? ""
    }
}

/// 比如「0.1 (12)」。
var appVersion: String {
    let info = Bundle.main.infoDictionary
    let short = info?["CFBundleShortVersionString"] as? String ?? "?"
    let build = info?["CFBundleVersion"] as? String ?? "?"
    return "\(short) (\(build))"
}

/// 怎么找到我们：设置最底下的「联系我们」。给所有人看的公开邮箱，不是私人的；空着的时候没有那一行。
/// **交给苹果审核以前要填上**（审核 1.5 要求 App 里有联系开发者的地方），商店页的支持网址、隐私说明里也用同一个。
enum Contact {
    static let email = "onescroll.help@gmail.com"
}

enum BuildInfo {
    /// 是不是测试版：调试编译的，或者 TestFlight 装的（StoreKit 的环境不是正式）。测试版才有「测试版」那一组，
    /// 「当作买了全套」、没建商品的时候先演一遍（Shop）也只有测试版有。
    /// 正式包（编译的时候带 STORE，app-testflight.yml 的「store」）里永远不是：苹果的审核员用的也是测试的环境，
    /// 不这样他会看见「测试版」那一组，而苹果不收测试版（审核 2.2）。
    static func isTestBuild() async -> Bool {
        #if STORE
        return false
        #elseif DEBUG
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
    /// 「窗边」，还没点着。
    case ritual
    /// 「窗边」，自己演示一遍（CloseModel.script）：点着、吸两口、吐一个烟圈、弹灰、掐灭，看动起来的样子。
    case smoking
    /// 「窗边」，还没点着，选款的面板开着（「-loadoutPage lighter」挑哪一页）。
    case picker
    /// 「窗边」，正在自己做一根烟（「-loadoutPage lighter」是做打火机）。
    case own
    /// 「窗边」，抽完了，停在「现在还想抽吗」。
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
    /// 「窗边」，出发的面板开着（选高铁还是飞机、多久到）。
    case trip
    /// 「窗边」，这一程到站了的那张卡片。配合「-trip train」用。
    case arrival
    /// 桌面和锁屏上的小组件，在 App 里照差不多的大小各摆一个（真的小组件云端截不到）。「-smoke 4」能看不同的天色（见 Store.sample）。
    case widgets
    /// 「窗边」，抽着，窗外正碰上一件小事（停在半路上不动）。哪一件当启动参数传：「-sighting cat」；
    /// 再加「-sightingTap YES」是被点中了以后的样子。
    case sighting
    /// 「记录」，顶上那片城里点开了最新亮的那扇窗。
    case statsWindow
    /// 真烟怎么记：第一次打开的第二页，设置里点进去的也是它。「-logStyle sticks」是选着抽一根记一根。
    case logStyle
    /// 「设置」里只有测试版有的那一页「下一根出哪样」。再加「-nextOddity lateFlame」是挑好了一样的样子。
    /// （「-previewScreen smoking -nextOddity strangeFlame」是自己演示的那一根里真的出这一样。）
    case oddityPicker
    /// 「设置」里只有测试版有的那一页「读数」（模拟器里没有传感器，照样摆几个示例的数）。
    case readings
    /// 「设置」里点进去的「全套」那一页：两种买法。「-fullSetPlan year」是选着一年的；「-fullSet year」（forever）是已经买了的样子。
    case fullSet
    /// 「设置」最底下点进去的「这些说法的来源」。
    case sources

    static let requested: PreviewScreen? = {
        #if DEBUG
        return PreviewScreen(rawValue: UserDefaults.standard.string(forKey: "previewScreen") ?? "")
        #else
        return nil
        #endif
    }()
}

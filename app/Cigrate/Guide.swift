import Foundation

/// 第一次用的引导记到哪了：哪几步已经做成过（做成过的不再说）。存在 UserDefaults 里。
enum Guide {
    /// 做成过的那几步。云端截图时启动参数也能给（见 AppSettings.learned）。
    static func learned() -> Set<Lesson> {
        Set(names(AppSettings.learned).compactMap { Lesson(rawValue: $0) })
    }

    /// 记下来。云端截图时不记：每次启动都当成第一次用。
    static func save(_ learned: Set<Lesson>) {
        write(Lesson.allCases.filter { learned.contains($0) }.map(\.rawValue), AppSettings.learned)
    }

    /// 从头再来：每一步都再说一遍（设置里的「再说一遍怎么抽」）。
    static func reset() {
        UserDefaults.standard.removeObject(forKey: AppSettings.learned)
        UserDefaults.standard.removeObject(forKey: AppSettings.tips)
    }

    /// 下一样要告诉人的玩法：没说过的里头头一样，现在用得上的；都说过了是 nil。
    @MainActor
    static func nextTip(isCalm: Bool) -> Tip? {
        let told = Set(names(AppSettings.tips))
        return Tip.allCases.first { !told.contains($0.rawValue) && $0.isUseful(isCalm: isCalm) }
    }

    static func tell(_ tip: Tip) {
        write(names(AppSettings.tips) + [tip.rawValue], AppSettings.tips)
    }

    private static func names(_ key: String) -> [String] {
        (UserDefaults.standard.string(forKey: key) ?? "").split(separator: ",").map(String.init)
    }

    private static func write(_ names: [String], _ key: String) {
        guard PreviewScreen.requested == nil else { return }
        UserDefaults.standard.set(names.joined(separator: ","), forKey: key)
    }
}

/// 还能怎么玩：抽着的时候闲下来，用那一行字说一样。一根烟最多说一样，说过的不再说。
enum Tip: String, CaseIterable {
    /// 松手的时候往上一划，吐得更远（没开麦克风的）。
    case push
    /// 轻轻吹、使劲吹，烟不一样（开着麦克风的）。
    case gentle
    case stir
    case lips
    case shake
    case tilt

    var title: String {
        switch self {
        case .push: tr("松手时往上一划，烟吐得更远")
        case .gentle: tr("轻轻吹、使劲吹，烟不一样")
        case .stir: tr("用手指划过去，把烟搅开")
        case .lips: tr("也可以把手机顶部贴到嘴边吸")
        case .shake: tr("甩一下手机，弹掉烟灰")
        case .tilt: tr("把手机歪一歪，烟还是往上飘")
        }
    }

    /// 这会儿用得上：设置里关了的、在路上不听不看的，先不说。
    @MainActor
    func isUseful(isCalm: Bool) -> Bool {
        switch self {
        case .push: !Breath.isListening
        case .gentle: Breath.isListening
        case .stir: true
        case .lips: Motion.wantsLips
        case .shake: Motion.wantsFlick
        case .tilt: Motion.wantsTilt && !isCalm
        }
    }
}

import Foundation

/// 戒烟以后身体恢复的几个节点，照世界卫生组织公布的那一份
/// （Tobacco: Health benefits of smoking cessation，2020-02-25）。时间从上一根真烟算起。
/// 原文有的写的是一段时间（比如 2 到 12 周）：到了那一段的开头就算走到这一步。
/// 只是照抄公开的说法，App 自己不下任何医疗上的结论；界面上写明来源，写明不是医疗建议。
enum Recovery: String, CaseIterable, Sendable {
    /// 20 分钟：心率和血压降下来。
    case pulse
    /// 12 小时：血液里的一氧化碳降到正常水平。
    case monoxide
    /// 2 到 12 周：血液循环改善，肺功能增强。
    case circulation
    /// 1 到 9 个月：咳嗽和气短减轻。
    case breathing
    /// 1 年：得冠心病的风险降到吸烟者的一半左右。
    case heart
    /// 5 到 15 年：中风的风险降到和不吸烟的人一样。
    case stroke
    /// 10 年：得肺癌的风险降到吸烟者的一半左右。
    case lung
    /// 15 年：得冠心病的风险和不吸烟的人一样。
    case heartFull

    /// 离上一根真烟过了多久走到这一步（秒）。一个月按 30 天、一年按 365 天算。
    var after: TimeInterval {
        let hour = 3600.0, day = 86_400.0
        switch self {
        case .pulse: return 20 * 60
        case .monoxide: return 12 * hour
        case .circulation: return 14 * day
        case .breathing: return 30 * day
        case .heart: return 365 * day
        case .stroke: return 5 * 365 * day
        case .lung: return 10 * 365 * day
        case .heartFull: return 15 * 365 * day
        }
    }

    /// 过了 elapsed 秒，这一步走了几成（0...1）：从上一步到的时候算起，第一步从 0 算起。
    func progress(elapsed: TimeInterval) -> Double {
        let all = Recovery.allCases
        let index = all.firstIndex(of: self) ?? 0
        let from: TimeInterval = index > 0 ? all[index - 1].after : 0
        let span: TimeInterval = max(1, after - from)
        return Noise.clamp((elapsed - from) / span, 0, 1)
    }

    /// 过了 elapsed 秒，正在走的是哪一步（还没到的第一步）；都到了是 nil。
    static func next(elapsed: TimeInterval) -> Recovery? {
        allCases.first { elapsed < $0.after }
    }
}

extension Journal {
    /// 离上一根真烟过了多久（秒）。身体恢复的时间线看这个：身体是照实算的，抽了真烟就从那一根重新算起。
    func sinceLastSmoke(now: Date) -> TimeInterval {
        max(0, now.timeIntervalSince(lastSmoke.date))
    }

    /// 「离上一根真烟」从哪一刻数起；isReal 是那一刻真的记过一根。
    /// 一根都没记过的，从开始记的时候算（loggedSince）。买烟的时候记过一阵、又换成一根一根记的，从换过来的那一刻算：
    /// 买着烟的那一阵什么时候抽的不知道，不能当成没抽（不然一换过来，身体已经「恢复」了几个月）。
    var lastSmoke: (date: Date, isReal: Bool) {
        let changed = (logging ?? []).dropFirst().last?.date
        if let last = lastRealSmoke, last >= changed ?? .distantPast {
            return (last, true)
        }
        return (changed ?? loggedSince, false)
    }
}

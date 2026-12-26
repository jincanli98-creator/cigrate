import SwiftUI

/// 测试版里点名要看的那一样：几样「不对劲」之一，或者隧道里灭灯（它算在见闻里，可是一样要碰运气）。
/// 存在 UserDefaults 里（AppSettings.nextOddity），出过一次就清掉，回到平常碰运气的样子。
/// 只有下面那一页会设它，那一页只有测试版有，所以正式版里永远是空的。
enum OddityPick: Hashable {
    case oddity(Oddity)
    case darkTunnel

    /// 隧道灭灯存成这个名字；别的存 Oddity 的 rawValue。
    private static let tunnelName = "darkTunnel"

    /// 从存着的名字读出来；空的、认不出来的是 nil。
    init?(stored: String) {
        if stored == Self.tunnelName {
            self = .darkTunnel
        } else if let oddity = Oddity(rawValue: stored) {
            self = .oddity(oddity)
        } else {
            return nil
        }
    }

    var stored: String {
        switch self {
        case .oddity(let oddity): oddity.rawValue
        case .darkTunnel: Self.tunnelName
        }
    }

    /// 是「不对劲」里的哪一样；隧道灭灯不在里面，是 nil。
    var oddity: Oddity? {
        if case .oddity(let oddity) = self {
            return oddity
        }
        return nil
    }

    /// 现在点名要的是哪一样。没点过、已经出过了是 nil。
    static var current: OddityPick? {
        OddityPick(stored: UserDefaults.standard.string(forKey: AppSettings.nextOddity) ?? "")
    }

    /// 这一样出来了：点名要的就是它的话，算看过了，回到碰运气。
    static func happened(_ pick: OddityPick) {
        if current == pick {
            UserDefaults.standard.removeObject(forKey: AppSettings.nextOddity)
        }
    }

    // MARK: - 写给试的人看的

    var title: String {
        switch self {
        case .oddity(let oddity): oddity.title
        case .darkTunnel: tr("隧道里灭灯")
        }
    }

    var icon: String {
        switch self {
        case .oddity(let oddity): oddity.icon
        case .darkTunnel: "lightbulb.slash.fill"
        }
    }

    /// 怎么让它出来：手上做什么、眼睛看哪。平时是不说的，试的时候不说就不知道看哪。
    var howTo: String {
        switch self {
        case .oddity(.hangingAsh): tr("攒一截烟灰，点「弹灰」，看它往下掉")
        case .oddity(.returningSmoke): tr("吸一大口，吐完先别动，看那团烟")
        case .oddity(.restlessLighter): tr("先吸一口，手拿开，看那个打火机")
        case .oddity(.otherBreath): tr("手拿开，等几秒，看屏幕顶上")
        case .oddity(.borrowedWindow): tr("在天台上吸一口，看对面那片城")
        case .oddity(.phantomPuff): tr("手拿开，等几秒，看烟头")
        case .oddity(.lateFlame): tr("搓一下火轮就松手，等它自己着")
        case .oddity(.strangeFlame): tr("打着火，先别点烟，看火苗")
        case .darkTunnel: tr("坐着高铁点一根，过几秒就进隧道")
        }
    }
}

/// 「下一根出哪样」：只有测试版有（设置 → 测试版）。「不对劲」平时大约五根里才出一根，出哪样也看运气，
/// 想挨个看一遍得抽几十根；在这里点一样，下一根就出它（怎么排的见 RitualView.plannedOddity、planSightings）。
struct OddityPickerView: View {
    @Environment(Store.self) private var store
    @AppStorage(AppSettings.nextOddity) private var stored = ""

    /// 后加的排在前头：先要试的多半是它们。隧道灭灯跟最后加的那三样是一起做的，排在它们后面。
    private static let picks: [OddityPick] = {
        var picks: [OddityPick] = Oddity.allCases.reversed().map { OddityPick.oddity($0) }
        picks.insert(.darkTunnel, at: 3)
        return picks
    }()

    var body: some View {
        let picked = OddityPick(stored: stored)
        Form {
            Section {
                row(icon: "dice.fill", title: tr("碰运气"), line: tr("平时就是这样，大约五根里出一根"),
                    isPicked: picked == nil) {
                    stored = ""
                }
            } footer: {
                Text(tr("挑一样，回「窗边」点一根，它就会出来。出过一次，又变回碰运气。"))
            }

            Section {
                ForEach(Self.picks, id: \.self) { pick in
                    let missing = blocker(pick)
                    row(icon: pick.icon, title: pick.title, line: missing ?? pick.howTo, isBlocked: missing != nil,
                        isSeen: pick.oddity.map { store.journal.timesMet($0) > 0 } ?? false,
                        isPicked: picked == pick) {
                        // 再点一下是不要了
                        stored = picked == pick ? "" : pick.stored
                    }
                }
            }
        }
        .navigationTitle(tr("下一根出哪样"))
        .navigationBarTitleDisplayMode(.inline)
    }

    /// 照现在这一套（在哪、什么打火机、什么颜色的火）出不来的话，要先换什么；出得来是 nil。
    private func blocker(_ pick: OddityPick) -> String? {
        guard let oddity = pick.oddity else {
            return store.place == .train ? nil : tr("先坐上高铁：「窗边」右上角的车厢按钮")
        }
        let recipe = store.recipe
        let windowIsFree = store.journal.resistedCount < Skyline.mine.count
        if oddity.canHappen(place: store.place, lighter: recipe.lighter, tint: recipe.flameTint,
                            windowIsFree: windowIsFree) {
            return nil
        }
        switch oddity {
        case .restlessLighter: return tr("现在的打火机没有盖子，先换一个")
        case .lateFlame: return tr("先换成翻盖的打火机")
        case .strangeFlame: return tr("彩虹的火变不出来，先换个颜色")
        case .borrowedWindow where store.place != .rooftop: return tr("先换到天台")
        default: return tr("现在出不来")
        }
    }

    private func row(icon: String, title: String, line: String, isBlocked: Bool = false, isSeen: Bool = false,
                     isPicked: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(isPicked ? Theme.ember : Theme.amber)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .foregroundStyle(Theme.text)
                    Text(line)
                        .font(.footnote)
                        .foregroundStyle(isBlocked ? Theme.ember : Theme.secondary)
                }
                Spacer(minLength: 8)
                if isPicked {
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.ember)
                } else if isSeen {
                    Text(tr("碰上过"))
                        .font(.footnote)
                        .foregroundStyle(Theme.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }
}

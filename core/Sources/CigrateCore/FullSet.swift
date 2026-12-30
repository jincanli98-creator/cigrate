/// 「全套」：哪些款式不花钱，哪些要买了全套才能带着去抽（2026-12-30 用户定的收法：一年、永久两种买法并排放）。
///
/// 没买的照样能在「换一款」里拿起来看、打着火；这里只管「能不能带着去抽」。
/// 记录、小组件、备份、走一程、见闻、你的窗都不在这里：那些一直免费。
///
/// **免费的东西上线以后收不回去**：下面几个名单只能往里加，不能往外拿；新做的款式默认在全套里。
enum FullSet {
    /// 不花钱的烟：三种普通的。爆珠是玩法，不算款式，谁都能捏。
    static let cigarettes: Set<CigaretteKind> = [.regular, .slim, .wide]
    /// 不花钱的打火机：雾面钢（没选过就是它），还有火柴。
    static let lighters: Set<LighterSkin> = [.chrome, .match]
    /// 不花钱的火、烟雾：本色。火的大小谁都能调。
    static let flames: Set<FlameTint> = [.natural]
    static let smokes: Set<SmokeTint> = [.natural]
    /// 不花钱的地方：窗边、暗处；高铁、飞机只有靠窗的位子（「出发」走一程用的就是它们，那是故事的一半）。
    static let places: Set<Backdrop> = [.rooftop, .dark, .train, .plane]
    static let seats: Set<Seat> = [.window]

    /// 最普通的一套，样样不花钱：没买全套的人，要钱的那几样换回它上面的。
    static var plain: Loadout {
        var plain = Loadout()
        plain.backdrop = .rooftop
        return plain
    }
}

extension CigaretteKind {
    var isFree: Bool { FullSet.cigarettes.contains(self) }
}

extension LighterSkin {
    var isFree: Bool { FullSet.lighters.contains(self) }
}

extension FlameTint {
    var isFree: Bool { FullSet.flames.contains(self) }
}

extension SmokeTint {
    var isFree: Bool { FullSet.smokes.contains(self) }
}

extension Backdrop {
    /// 坐在这儿的这个位子上，花不花钱。
    func isFree(seat: Seat) -> Bool {
        FullSet.places.contains(self) && (seats.count == 1 || FullSet.seats.contains(seat))
    }
}

extension Loadout {
    /// 这一套里有没有要全套才能带着去抽的（自己做的也算）。
    var needsFullSet: Bool {
        self != withoutFullSet
    }

    /// 没有全套的人手上是什么：要钱的那几样换回不花钱的，别的不动。
    /// 订阅到期了、换了手机还没恢复购买，都走这里；自己做的那些留在记录里，只是不拿在手上。
    var withoutFullSet: Loadout {
        falling(to: FullSet.plain)
    }

    /// 在「换一款」里挑了没买的、又不买：要钱的那几样换回打开面板以前手上的那一样
    /// （那时候手上的也要钱的话，换成不花钱的），不花钱的那几样照新挑的留着。
    func withoutFullSet(backTo before: Loadout) -> Loadout {
        falling(to: before.withoutFullSet)
    }

    /// 要钱的那几样照 old 的换；old 得是不花钱的一套。
    private func falling(to old: Loadout) -> Loadout {
        var free = self
        if !kind.isFree {
            free.kind = old.kind
        }
        if !skin.isFree {
            free.skin = old.skin
        }
        if !flameTint.isFree {
            free.flameTint = old.flameTint
        }
        if !smokeTint.isFree {
            free.smokeTint = old.smokeTint
        }
        free.ownCigarette = nil
        free.ownLighter = nil
        if !FullSet.places.contains(backdrop) {
            free.backdrop = old.backdrop
        }
        if !Backdrop.train.isFree(seat: trainSeat) {
            free.trainSeat = old.trainSeat
        }
        if !Backdrop.plane.isFree(seat: planeSeat) {
            free.planeSeat = old.planeSeat
        }
        return free
    }
}

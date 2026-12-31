import Foundation
import Observation

/// 全部记录和设置。只存在这台手机上（Application Support 里的一个 JSON 文件），不上传。
@MainActor
@Observable
final class Store {
    private(set) var journal: Journal
    /// 选的这一套：哪种烟、要不要爆珠、打火机的外壳、在哪抽。存在 UserDefaults 里。
    private(set) var loadout: Loadout
    /// 上一次存盘出的错（没出错是 nil），测试版的设置里会显示。
    private(set) var saveError: String?

    /// nil 的话只放在内存里，不读也不写文件（截图用的示例数据）。
    private let fileURL: URL?

    convenience init() {
        self.init(fileURL: URL.applicationSupportDirectory.appending(path: "journal.json"))
    }

    init(fileURL: URL?) {
        self.fileURL = fileURL
        loadout = Store.savedLoadout()
        let loaded = Store.load(fileURL)
        journal = loaded
        if fileURL != nil {
            // 桌面上的小组件看的是交过去的那份摘要：启动的时候先交一次
            // （装了新版、换了语言以后对得上；重装以后把钥匙串里留下的旧摘要盖掉）
            WidgetShare.publish(journal: loaded, language: AppLanguage.chosen?.rawValue,
                                currency: AppSettings.chosenCurrency)
            if let trip = loaded.activeTrip, trip.isStale(at: .now) {
                // 上次那一程到站好几个小时了才又打开：悄悄记完，不再摆着车窗、弹「到站了」
                endTrip()
            }
        }
    }

    /// 读存档。没有（第一次打开）就从现在开始记。
    private static func load(_ fileURL: URL?) -> Journal {
        guard let fileURL, let data = try? Data(contentsOf: fileURL) else {
            return Journal(startDate: .now)
        }
        if let saved = try? decoder().decode(Journal.self, from: data) {
            return saved
        }
        // 存档读不懂（比如装过更新的版本又退回来）：改个名字留着，不覆盖，以后还能救回来
        let stamp = Int(Date.now.timeIntervalSince1970)
        let aside = fileURL.deletingLastPathComponent().appending(path: "journal-unreadable-\(stamp).json")
        try? FileManager.default.moveItem(at: fileURL, to: aside)
        return Journal(startDate: .now)
    }

    // MARK: - 记录

    /// 抽完一根虚拟烟：马上记一次「忍住了」，不等回答（卡片还没出来就锁了屏、退了 App，这一次也不丢）；
    /// 「现在还想抽吗」回答了再用 answer 补上，跳过就一直空着。
    /// oddity 是这一根里出过的那一样「不对劲」，大多数时候没有；note 是抽完的卡片上写的那几行；date 是抽完的那一刻。
    func addVirtualSmoke(oddity: Oddity?, note: SmokeNote, date: Date) -> UUID {
        let smoke = VirtualSmoke(date: date, oddity: oddity?.rawValue, note: note)
        journal.virtualSmokes.append(smoke)
        save()
        return smoke.id
    }

    /// 「现在还想抽吗」的回答，记到刚抽完的那一根上。
    func answer(_ craving: Craving, for id: UUID) {
        guard let place = journal.virtualSmokes.lastIndex(where: { $0.id == id }) else { return }
        journal.virtualSmokes[place].craving = craving
        save()
    }

    /// 这一根里出了一样「不对劲」：记下来（记录页里攒着）。
    func addOddity(_ oddity: Oddity) {
        journal.oddities = (journal.oddities ?? []) + [OddityRecord(oddity, date: .now)]
        save()
    }

    /// 抽一根的时候窗外碰上了一件小事：记进见闻。
    func addSighting(_ sighting: Sighting) {
        journal.sightings = (journal.sightings ?? []) + [SightingRecord(sighting, date: .now)]
        save()
    }

    /// 抽了一根真烟：只记一笔。
    func addRealSmoke() {
        journal.realSmokes.append(RealSmoke(date: .now))
        save()
    }

    /// 刚记的那根真烟记错了：撤销。只有刚记下的那一会儿能撤（Journal.undoWindow）。
    func undoRealSmoke() {
        guard let last = journal.undoableRealSmoke(now: .now) else { return }
        journal.realSmokes.removeAll { $0.id == last.id }
        save()
    }

    // MARK: - 买烟

    /// 买了几包：记一笔，一包先当是上回的那个价（Profile.nextPrice），不对的话记完能改。
    func buy(_ count: Int) {
        journal.packs = (journal.packs ?? []) + [PackPurchase(date: .now, count: count, price: journal.profile.nextPrice)]
        save()
    }

    /// 刚记的那一笔记错了：撤销。只有刚记下的那一会儿能撤（Journal.undoWindow）。
    func undoPurchase() {
        guard let last = journal.undoablePurchase(now: .now) else { return }
        dropPurchase(last.id)
    }

    /// 补记的一笔、改好的一笔存下来。面板上只挑哪一天，不问几点：今天的算现在，别的日子算那天中午；没换日子的还是原来的钟点。
    func keepPurchase(_ draft: PurchaseDraft) {
        let calendar = Calendar.current, now = Date.now
        var packs = journal.packs ?? []
        let place = packs.firstIndex { $0.id == draft.id }
        var purchase = PackPurchase(id: draft.id, date: now, count: max(1, draft.count), price: max(0, draft.price))
        if let place, calendar.isDate(packs[place].date, inSameDayAs: draft.date) {
            purchase.date = packs[place].date
        } else if !calendar.isDate(draft.date, inSameDayAs: now) {
            let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: draft.date) ?? draft.date
            purchase.date = min(now, max(noon, journal.startDate))
        }
        if let place {
            packs[place] = purchase
        } else {
            packs.append(purchase)
        }
        journal.packs = packs
        // 最近买的那一包是什么价，下一次就先照那个价填
        if let last = packs.max(by: { $0.date < $1.date }), last.id == purchase.id {
            journal.profile.buyPrice = purchase.price == journal.profile.packPrice ? nil : purchase.price
        }
        save()
    }

    func dropPurchase(_ id: UUID) {
        journal.packs?.removeAll { $0.id == id }
        save()
    }

    /// 真烟怎么记，挑好了：换成这一种，以前怎么买的也一起存下。
    func chooseLogStyle(_ style: LogStyle, profile: Profile) {
        journal.chooseLogStyle(style, now: .now)
        journal.profile = profile
        save()
    }

    /// 为什么想戒：用户自己写的一句话。空的就是没写。
    func setReason(_ reason: String) {
        let trimmed = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        let value: String? = trimmed.isEmpty ? nil : String(trimmed.prefix(80))
        guard value != journal.reason else { return }
        journal.reason = value
        save()
    }

    // MARK: - 一程

    /// 现在在哪：正在走一程的话是车窗、舷窗，不然是选的地方。
    var place: Backdrop {
        journal.activeTrip?.backdrop ?? loadout.backdrop
    }

    /// 真的在路上（走着一程）：旁边坐着人，要安静地玩。只是选了高铁、飞机的窗不算。
    var isOnTrip: Bool {
        journal.activeTrip != nil
    }

    /// 高铁、飞机上坐在哪个位子看出去；别处只有窗边这一个。
    var seat: Seat {
        loadout.seat(at: place)
    }

    /// 换个视角：这个地方的几个位子轮着来。
    func moveOver() {
        var next = loadout
        next.moveOver(at: place)
        setLoadout(next)
    }

    /// 从窗边看出去现在是什么样：在哪、坐在哪个位子、城里亮了几扇你的窗、这一程走了多远。天色总是有月亮的夜里。
    func scenery(now: Date = .now) -> Scenery {
        var scenery = journal.scenery(place: loadout.backdrop, now: now)
        scenery.seat = loadout.seat(at: scenery.place)
        return scenery
    }

    /// 出发：走一程高铁或者飞机，minutes 分钟以后到。
    func startTrip(_ kind: Trip.Kind, minutes: Int) {
        let now = Date.now
        journal.activeTrip = Trip(kind: kind, start: now, arrival: now.addingTimeInterval(Double(minutes) * 60))
        save()
    }

    /// 在路上改了还有多久到（填错了、晚点了）。
    func moveArrival(minutes: Int) {
        guard journal.activeTrip != nil else { return }
        journal.activeTrip?.arrival = Date.now.addingTimeInterval(Double(minutes) * 60)
        save()
    }

    /// 这一程结束了：到站了，或者提前说到了。到站以后过了很久才回来看的，算到站的时候结束。
    func endTrip() {
        guard var trip = journal.activeTrip else { return }
        trip.end = min(Date.now, trip.arrival)
        journal.trips = (journal.trips ?? []) + [trip]
        journal.activeTrip = nil
        save()
    }

    // MARK: - 习惯

    func updateProfile(_ profile: Profile) {
        guard profile != journal.profile else { return }
        journal.profile = profile
        save()
    }

    /// 换一种钱：一包的价钱还是先填上的那个数的话，跟着换成那边大致的价钱；自己填过的不动。
    func setCurrency(_ choice: String) {
        let before = AppSettings.chosenCurrency
        guard choice != before else { return }
        UserDefaults.standard.set(choice, forKey: AppSettings.currency)
        WidgetShare.publish(currency: choice)
        var profile = journal.profile
        if profile.packPrice == Money.usualPackPrice(before), Money.code(choice) != nil {
            profile.packPrice = Money.usualPackPrice(choice)
            profile.buyPrice = nil
            updateProfile(profile)
        }
    }

    // MARK: - 备份

    /// 全部记录编成的 JSON：导出备份用，内容跟存在手机上的那一份一样，自己做的烟和打火机上的照片也带着。
    var backupData: Data {
        var photos: [String: Data] = [:]
        for name in own.photos {
            photos[name] = Photos.data(name)
        }
        return (try? Store.encoder().encode(Backup(journal: journal, photos: photos))) ?? Data()
    }

    /// 读一份导出的备份。读不懂（不是这里导出的文件）是 nil。
    static func readBackup(_ data: Data) -> Backup? {
        try? decoder().decode(Backup.self, from: data)
    }

    /// 用备份换掉现在的记录。现在的这一份先另存一个名字留着（只留最近的一份），万一换错了还能救回来。
    func restore(_ backup: Backup) {
        if let fileURL, FileManager.default.fileExists(atPath: fileURL.path) {
            let aside = fileURL.deletingLastPathComponent().appending(path: "journal-before-restore.json")
            try? FileManager.default.removeItem(at: aside)
            try? FileManager.default.copyItem(at: fileURL, to: aside)
        }
        for (name, photo) in backup.photos {
            Photos.put(name, photo)
        }
        journal = backup.journal
        if let trip = journal.activeTrip, trip.hasArrived(at: .now) {
            // 备份的时候正在路上的那一程早就到站了：算它走完了
            endTrip()
        } else {
            save()
        }
    }

    private func save() {
        guard let fileURL else { return }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try Store.encoder().encode(journal).write(to: fileURL, options: .atomic)
            saveError = nil
            // 摘要交给小组件，让它重画
            WidgetShare.publish(journal: journal, language: AppLanguage.chosen?.rawValue,
                                currency: AppSettings.chosenCurrency)
        } catch {
            saveError = error.localizedDescription
        }
    }

    // MARK: - 选的款式

    /// 现在手上这一套到底长什么样：选的是自己做的，照自己做的来。「窗边」用的是这一份。
    var kit: Kit {
        loadout.kit(own: own)
    }

    /// 自己做的烟和打火机。
    var own: OwnThings {
        journal.own ?? OwnThings()
    }

    /// 存一根自己做的烟，换上它：以前做过的换成新的样子，头一回的加在最后。
    func keep(_ made: OwnCigarette) {
        var own = self.own
        if let index = own.cigarettes.firstIndex(where: { $0.id == made.id }) {
            own.cigarettes[index] = made
        } else {
            own.cigarettes.append(made)
        }
        setOwn(own)
        var next = loadout
        next.ownCigarette = made.id
        setLoadout(next)
    }

    /// 存一个自己做的打火机，换上它。
    func keep(_ made: OwnLighter) {
        var own = self.own
        if let index = own.lighters.firstIndex(where: { $0.id == made.id }) {
            own.lighters[index] = made
        } else {
            own.lighters.append(made)
        }
        setOwn(own)
        var next = loadout
        next.ownLighter = made.id
        setLoadout(next)
    }

    /// 删掉一根自己做的烟、一个自己做的打火机；正用着的就换回上次选的现成的。
    func drop(_ id: UUID) {
        var own = self.own
        own.cigarettes.removeAll { $0.id == id }
        own.lighters.removeAll { $0.id == id }
        setOwn(own)
        var next = loadout
        if next.ownCigarette == id {
            next.ownCigarette = nil
        }
        if next.ownLighter == id {
            next.ownLighter = nil
        }
        setLoadout(next)
    }

    private func setOwn(_ own: OwnThings) {
        journal.own = own.isEmpty ? nil : own
        save()
        cleanPhotos()
    }

    /// 没人用的照片清掉（换了照片、删了那一样、挑了一张又没存）。
    func cleanPhotos() {
        guard fileURL != nil else { return }
        Photos.clean(keeping: own.photos)
    }

    func setLoadout(_ loadout: Loadout) {
        guard loadout != self.loadout else { return }
        self.loadout = loadout
        let defaults = UserDefaults.standard
        defaults.set(loadout.kind.rawValue, forKey: AppSettings.cigaretteKind)
        defaults.set(loadout.capsule, forKey: AppSettings.capsule)
        defaults.set(loadout.skin.rawValue, forKey: AppSettings.lighterSkin)
        defaults.set(loadout.flameTint.rawValue, forKey: AppSettings.flameTint)
        defaults.set(loadout.flameSize, forKey: AppSettings.flameSize)
        defaults.set(loadout.smokeTint.rawValue, forKey: AppSettings.smokeTint)
        defaults.set(loadout.backdrop.rawValue, forKey: AppSettings.backdrop)
        defaults.set(loadout.trainSeat.rawValue, forKey: AppSettings.trainSeat)
        defaults.set(loadout.planeSeat.rawValue, forKey: AppSettings.planeSeat)
        // 没有自己做的就是 nil：键也跟着没有
        defaults.set(loadout.ownCigarette?.uuidString, forKey: AppSettings.ownCigarette)
        defaults.set(loadout.ownLighter?.uuidString, forKey: AppSettings.ownLighter)
    }

    private static func savedLoadout() -> Loadout {
        let defaults = UserDefaults.standard
        var loadout = Loadout()
        if let kind = CigaretteKind(rawValue: defaults.string(forKey: AppSettings.cigaretteKind) ?? "") {
            loadout.kind = kind
        }
        if defaults.object(forKey: AppSettings.capsule) != nil {
            loadout.capsule = defaults.bool(forKey: AppSettings.capsule)
        }
        if let skin = LighterSkin(saved: defaults.string(forKey: AppSettings.lighterSkin) ?? "") {
            loadout.skin = skin
        }
        if let tint = FlameTint(rawValue: defaults.string(forKey: AppSettings.flameTint) ?? "") {
            loadout.flameTint = tint
        }
        if let tint = SmokeTint(rawValue: defaults.string(forKey: AppSettings.smokeTint) ?? "") {
            loadout.smokeTint = tint
        }
        if defaults.object(forKey: AppSettings.flameSize) != nil {
            let size = defaults.double(forKey: AppSettings.flameSize)
            let range = Loadout.flameSizes
            loadout.flameSize = min(range.upperBound, max(range.lowerBound, size))
        }
        if let backdrop = Backdrop(rawValue: defaults.string(forKey: AppSettings.backdrop) ?? ""),
           Backdrop.places.contains(backdrop) {
            loadout.backdrop = backdrop
        } else {
            // 没选过：在窗边
            loadout.backdrop = .rooftop
        }
        if let seat = Seat(rawValue: defaults.string(forKey: AppSettings.trainSeat) ?? "") {
            loadout.sit(seat, at: .train)
        }
        if let seat = Seat(rawValue: defaults.string(forKey: AppSettings.planeSeat) ?? "") {
            loadout.sit(seat, at: .plane)
        }
        loadout.ownCigarette = UUID(uuidString: defaults.string(forKey: AppSettings.ownCigarette) ?? "")
        loadout.ownLighter = UUID(uuidString: defaults.string(forKey: AppSettings.ownLighter) ?? "")
        return loadout
    }

    // MARK: - JSON

    private static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

// MARK: - 示例数据

extension Store {
    /// 云端截图用的示例数据，只在内存里。跟效果图（prototype/pages/packs.html）上的账一样：买烟的时候记，以前一天一包，
    /// 六个月以前的 1 号开始用，一个月比一个月买得少，最近三十天买了 12 包，手上这一包撑了 2 天 13 个钟头；点了一百多根空的。
    /// 启动参数能改：「-days 5」是只用了这么多天（0 是刚开始、还没买过），「-justBought 1」是一分钟前刚买了一包
    /// （10 是一条，看「改一下」「撤销」）；「-justChosen YES」是用了十八天、只零星记过三根真烟，刚刚才挑好怎么记（从旧版更新上来的样子）；
    /// 「-switched YES」是头十天一根一根记、后八天换成了买烟的时候记（两种掺着，单子上带一位小数）；再加「-logStyle sticks」
    /// 是反过来的：一直是买烟的时候记，三天前才换成一根一根记（「这七天」里前头几天不知道抽了几根）。
    /// 「-logStyle sticks」（或者给了下面两样）是抽一根记一根：用了 18 天，真烟从一天十八根慢慢减到七根，今天三根。
    /// 「-smoke 4」是这些天每天都抽这么多根真烟（看记录页、小组件的天色，窗边的不变：以前一天 20 根，20 是下雨、10 是月亮出来、
    /// 4 是天边变白；0 是一根都没抽过，用满七天日出），「-justSmoked YES」是一分钟前刚记了一根真烟（看「撤销」）。
    /// 「-trip train」是正在走一程，「-tripProgress 0.9」是这一程走了几成。
    static func sample() -> Store {
        let store = Store(fileURL: nil)
        let now = Date.now
        let day: TimeInterval = 24 * 3600
        let defaults = UserDefaults.standard
        let asked: Int? = defaults.object(forKey: "days") != nil ? max(0, defaults.integer(forKey: "days")) : nil
        let steady: Int? = defaults.object(forKey: "smoke") != nil ? max(0, defaults.integer(forKey: "smoke")) : nil
        let style: LogStyle = LogStyle(rawValue: defaults.string(forKey: "logStyle") ?? "")
            ?? (steady != nil || defaults.bool(forKey: "justSmoked") ? .sticks : .packs)
        // 买烟的那份从六个月以前的 1 号开始：楼正好从那个月排起
        let calendar = Calendar.current
        let month = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        let justChosen = defaults.bool(forKey: "justChosen")
        let switched = defaults.bool(forKey: "switched")
        let whole = style == .packs && asked == nil && !justChosen && !switched
        let start = whole ? calendar.date(byAdding: .month, value: -6, to: month) ?? now : now - Double(asked ?? 18) * day
        let days = Int(now.timeIntervalSince(start) / day)
        var journal = Journal(startDate: start)
        journal.logging = [LogChoice(style, since: start)]
        journal.profile.packsPerWeek = 7
        journal.profile.packPrice = Money.usualPackPrice(AppSettings.chosenCurrency)
        journal.reason = tr("想陪孩子长大")
        let answers: [Craving?] = [.gone, .less, .gone, .same, nil, .less, .gone]
        // 点的空烟：一天三四根，最多往前数三十天
        let count: Int = max(3, whole ? 118 : days * 3)
        let spread = whole ? 30.5 : Double(days)
        for index in 0..<count {
            // 最近的三次落在今天，其余的往前排
            let ago = index < 3 ? TimeInterval(index) * 1800 : Double(index) / Double(count) * spread * day
            // 最近的那一根出过一样「不对劲」，也有抽完留下的那几行（记录页点开它那扇窗看得到）
            var smoke = VirtualSmoke(date: now - ago, craving: answers[index % answers.count])
            if index == 0 {
                smoke.oddity = Oddity.otherBreath.rawValue
                smoke.note = SmokeNote(place: .rooftop, windFromLeft: true,
                                       stats: CloseScene.Stats(puffs: 7, seconds: 272, blown: 3),
                                       seen: [.shootingStar, .cat], oddPuff: 4)
            }
            journal.virtualSmokes.append(smoke)
        }
        if justChosen {
            journal.logging = nil
            journal.realSmokes = [12.0, 11.9, 4].map { RealSmoke(date: now - $0 * day) }
            journal.chooseLogStyle(style, now: now - 60)
        } else if switched {
            let toPacks = style == .packs, price = journal.profile.packPrice
            let change = toPacks ? start + 10 * day : now - 3 * day
            journal.logging = [LogChoice(toPacks ? .sticks : .packs, since: start), LogChoice(style, since: change)]
            journal.realSmokes = sampleSmokes(days: days, steady: nil, now: now)
                .filter { $0.date >= start && ($0.date < change) == toPacks }
            journal.packs = samplePurchases(from: start, to: now)
                .filter { ($0 >= change) == toPacks }.map { PackPurchase(date: $0, price: price) }
        } else if style == .packs {
            let price = journal.profile.packPrice
            journal.packs = samplePurchases(from: start, to: now).map { PackPurchase(date: $0, price: price) }
            let fresh = defaults.integer(forKey: "justBought")
            if fresh > 0 {
                journal.packs?.append(PackPurchase(date: now - 60, count: fresh, price: price))
            }
        } else {
            journal.realSmokes = sampleSmokes(days: days, steady: steady, now: now)
            if defaults.bool(forKey: "justSmoked") {
                journal.realSmokes.append(RealSmoke(date: now - 60))
            }
        }
        // 碰上过的几样见闻
        let seen: [Sighting] = [.shootingStar, .cat, .shootingStar, .nightFlight, .fireworks, .cat, .shootingStar]
        journal.sightings = seen.enumerated().map { index, sighting in
            SightingRecord(sighting, date: now - Double(index + 1) * 0.6 * day)
        }
        // 碰上过的两样「不对劲」
        journal.oddities = [OddityRecord(.hangingAsh, date: now - 3 * day), OddityRecord(.otherBreath, date: now - day),
                            OddityRecord(.hangingAsh, date: now - 0.4 * day)]
        journal.own = sampleThings(now: now)
        if let kind = Trip.Kind(rawValue: defaults.string(forKey: "trip") ?? "") {
            // 一程四小时
            let whole: TimeInterval = 4 * 3600
            let done: Double = defaults.object(forKey: "tripProgress") != nil ? defaults.double(forKey: "tripProgress") : 0.3
            journal.activeTrip = Trip(kind: kind, start: now - whole * done, arrival: now + whole * (1 - done))
        }
        store.journal = journal
        // 「-own YES」：手上拿的就是自己做的那两样
        if defaults.bool(forKey: "own"), let own = journal.own {
            store.loadout.ownCigarette = own.cigarettes.first?.id
            store.loadout.ownLighter = own.lighters.first?.id
        }
        return store
    }

    /// 示例里买烟的时刻，一次一包。最近三十天的十二次照效果图上那几个日子往前推；再往前六个月，一个月比一个月少。
    /// 用得没那么久的，只留开始用以后的，开始用的那一刻算头一次。
    private static func samplePurchases(from start: Date, to now: Date) -> [Date] {
        let day: TimeInterval = 24 * 3600
        // 上一次是两天零十三个钟头以前；最久的那一包撑了七十六个钟头（倒数第五次晚了四个钟头）
        let recent = [1.0, 4, 6, 9, 11, 13, 16, 18, 21 + 1.0 / 6, 23, 26, 28].map { now - 61 * 3600 - (28 - $0) * day }
        let months: [(days: Double, count: Int)] = [(30, 28), (31, 27), (31, 25), (30, 21), (31, 18), (30, 14)]
        // 前六个月照 183 天排的，摊到真的那么长
        let stretch = max(0, recent[0].timeIntervalSince(start) - 1.5 * day) / (183 * day)
        var dates: [Date] = []
        if stretch > 0.7 {
            var from = 0.0
            for month in months {
                for index in 0..<month.count {
                    // 头一次就在开始用的那一刻
                    let place = from == 0 ? Double(index) : Double(index) + 0.5
                    dates.append(start + (from + place * month.days / Double(month.count)) * stretch * day)
                }
                from += month.days
            }
        } else if now.timeIntervalSince(start) > day {
            dates = [start]
        }
        return dates + recent.filter { $0 > start + day / 2 }
    }

    /// 示例里抽过的真烟：开始的时候跟以前差不多，一天比一天少；steady 是每天都抽这么多。
    private static func sampleSmokes(days: Int, steady: Int?, now: Date) -> [RealSmoke] {
        let day: TimeInterval = 24 * 3600
        let today = Calendar.current.startOfDay(for: now)
        var smokes: [RealSmoke] = []
        if days > 0 {
            for ago in 1...days {
                let count: Int = steady ?? (7 + 11 * (ago - 1) / max(1, days - 1))
                for index in 0..<count {
                    // 从早上八点起，隔四十五分钟一根
                    let time: TimeInterval = 8 * 3600 + Double(index) * 2700
                    smokes.append(RealSmoke(date: today - Double(ago) * day + time))
                }
            }
        }
        if steady != 0 {
            // 今天三根，上一根是两小时十三分以前（刚过零点的话，都挤在零点以后）
            for (index, minutes) in [133.0, 290, 470].enumerated() {
                smokes.append(RealSmoke(date: max(now - minutes * 60, today + Double(2 - index) * 60)))
            }
        }
        return smokes
    }

    /// 自己做的两根烟、两个打火机，看选款面板上怎么摆。
    private static func sampleThings(now: Date) -> OwnThings {
        var night = OwnCigarette(name: tr("星空"), date: now)
        night.shape = CigaretteShape(radius: 0.36, length: 8.8, paper: 0x1D2A4C, filter: .paper, filterColor: 0x14192C,
                                     trim: 0xD9B45F, isPerforated: false,
                                     print: Print(motif: .stars, color: 0xE9D9A6, isFoil: true))
        var mint = OwnCigarette(name: "", date: now)
        mint.shape = CigaretteShape(radius: 0.27, length: 9.2, paper: 0xE8F3EC, filter: .paper, filterColor: 0x9CCFB4,
                                    print: Print(motif: .waves, color: 0x6FB794, text: "LAST ONE", ink: 0x2F5C46))
        mint.shape.hasCapsule = true
        night.shape.feelLikeItsSize()
        mint.shape.feelLikeItsSize()
        var marble = OwnLighter(name: tr("大理石"), date: now)
        marble.shape = LighterShape(base: 0xE7E3DC, metal: 0,
                                    print: Print(motif: .marble, color: 0x8D8A86, text: "SEE YOU", ink: 0x3A3A3E))
        // 换了颜色的龙鳞，烫一行金字
        var jade = OwnLighter(name: "", date: now)
        jade.shape = LighterSkin.dragon.shape
        jade.shape.base = 0x1F4D3A
        jade.shape.second = 0xE8C46A
        jade.shape.print = Print(isFoil: true, text: tr("不抽了"), ink: 0xD9B45F)
        return OwnThings(cigarettes: [night, mint], lighters: [marble, jade])
    }
}

import Foundation
import Observation

/// 全部记录和设置。只存在这台手机上（Application Support 里的一个 JSON 文件），不上传。
@MainActor
@Observable
final class Store {
    private(set) var journal: Journal
    /// 手感参数。只有测试版的调参面板会改；没改过就是 Tuning 的默认值。
    private(set) var tuning: Tuning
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
        tuning = Store.savedTuning() ?? Tuning()
        loadout = Store.savedLoadout()
        let loaded = Store.load(fileURL)
        journal = loaded
        if fileURL != nil {
            // 桌面上的小组件看的是交过去的那份摘要：启动的时候先交一次
            // （装了新版、换了语言以后对得上；重装以后把钥匙串里留下的旧摘要盖掉）
            WidgetShare.publish(journal: loaded, language: AppLanguage.chosen?.rawValue)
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

    /// 抽完一根虚拟烟：记一次「忍住了」。craving 是「现在还想抽吗」的回答，跳过是 nil；
    /// oddity 是这一根里出过的那一样「不对劲」，大多数时候没有；note 是抽完的卡片上写的那几行。
    /// date 是抽完的那一刻：卡片摆着过一会儿才回答的，也算在抽完的时候（跟卡片上写的一样）。
    func addVirtualSmoke(craving: Craving?, oddity: Oddity? = nil, note: SmokeNote? = nil, date: Date = .now) {
        journal.virtualSmokes.append(VirtualSmoke(date: date, craving: craving, oddity: oddity?.rawValue, note: note))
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

    /// 窗外现在是什么样：天亮到哪了、城里的窗亮了几成、这一程走了多远。
    func scenery(now: Date = .now) -> Scenery {
        journal.scenery(place: loadout.backdrop, now: now)
    }

    /// 出发：走一程高铁或者飞机，minutes 分钟以后到。
    func startTrip(_ kind: Trip.Kind, minutes: Int) {
        let now = Date.now
        journal.activeTrip = Trip(kind: kind, start: now, arrival: now.addingTimeInterval(Double(minutes) * 60))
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

    // MARK: - 备份

    /// 全部记录编成的 JSON：导出备份用，内容跟存在手机上的那一份一样。
    var backupData: Data {
        (try? Store.encoder().encode(journal)) ?? Data()
    }

    /// 读一份导出的备份。读不懂（不是这里导出的文件）是 nil。
    static func readBackup(_ data: Data) -> Journal? {
        try? decoder().decode(Journal.self, from: data)
    }

    /// 用备份换掉现在的记录。现在的这一份先另存一个名字留着（只留最近的一份），万一换错了还能救回来。
    func restore(_ backup: Journal) {
        if let fileURL, FileManager.default.fileExists(atPath: fileURL.path) {
            let aside = fileURL.deletingLastPathComponent().appending(path: "journal-before-restore.json")
            try? FileManager.default.removeItem(at: aside)
            try? FileManager.default.copyItem(at: fileURL, to: aside)
        }
        journal = backup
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
            WidgetShare.publish(journal: journal, language: AppLanguage.chosen?.rawValue)
        } catch {
            saveError = error.localizedDescription
        }
    }

    // MARK: - 手感参数

    func setTuning(_ tuning: Tuning) {
        self.tuning = tuning
        if tuning == Tuning() {
            UserDefaults.standard.removeObject(forKey: AppSettings.tuning)
        } else if let data = try? Store.encoder().encode(tuning) {
            UserDefaults.standard.set(data, forKey: AppSettings.tuning)
        }
    }

    /// 现在的手感参数，JSON 文字。调参面板的「复制数值」用。
    var tuningJSON: String {
        let data = (try? Store.encoder().encode(tuning)) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    private static func savedTuning() -> Tuning? {
        guard let data = UserDefaults.standard.data(forKey: AppSettings.tuning) else { return nil }
        // 参数加过、删过以后旧的那份读不出来，就当没改过
        return try? decoder().decode(Tuning.self, from: data)
    }

    // MARK: - 选的款式

    /// 现在这一套的配方：调参面板的那份数值套上选的款式。「抽一根」用的是这一份。
    /// 在路上的时候，场景是那一程的车窗、舷窗。
    var recipe: Tuning {
        var recipe = loadout.recipe(from: tuning)
        recipe.backdrop = place
        return recipe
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
        if let skin = LighterSkin(rawValue: defaults.string(forKey: AppSettings.lighterSkin) ?? "") {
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
            // 没选过：在天台，那是这一个月的主场（天色跟着日子走）
            loadout.backdrop = .rooftop
        }
        return loadout
    }

    /// 烟被拖到哪了（离原来的位置差多少），下次打开还在那。没拖过是 (0, 0)。
    static func savedCigarettePlace() -> Vec {
        let defaults = UserDefaults.standard
        return Vec(x: defaults.double(forKey: AppSettings.cigarettePlaceX),
                   y: defaults.double(forKey: AppSettings.cigarettePlaceY))
    }

    static func saveCigarettePlace(_ place: Vec) {
        let defaults = UserDefaults.standard
        defaults.set(place.x, forKey: AppSettings.cigarettePlaceX)
        defaults.set(place.y, forKey: AppSettings.cigarettePlaceY)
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
    /// 云端截图用的示例数据：戒了 12 天，中间抽过一根真烟，忍住了几十次。只在内存里。
    /// 启动参数能改：「-days 30」是戒了多少天（看天色），「-trip train」是正在走一程，
    /// 「-tripProgress 0.9」是这一程走了几成，「-justSmoked YES」是一分钟前刚记了一根真烟（看撤销那一行）。
    static func sample() -> Store {
        let store = Store(fileURL: nil)
        let now = Date.now
        let day: TimeInterval = 24 * 3600
        let defaults = UserDefaults.standard
        let days: Int = defaults.object(forKey: "days") != nil ? max(0, defaults.integer(forKey: "days")) : 12
        var journal = Journal(startDate: now - Double(days) * day)
        journal.reason = tr("想陪孩子长大")
        let answers: [Craving?] = [.gone, .less, .gone, .same, nil, .less, .gone]
        let count: Int = max(3, days * 3)
        for index in 0..<count {
            // 最近的三次落在今天，其余的往前排
            let ago = index < 3 ? TimeInterval(index) * 1800 : Double(index) / Double(count) * Double(days) * day
            // 最近的那一根出过一样「不对劲」，也有抽完留下的那几行（记录页点开它那扇窗看得到）
            var smoke = VirtualSmoke(date: now - ago, craving: answers[index % answers.count])
            if index == 0 {
                smoke.oddity = Oddity.otherBreath.rawValue
                smoke.note = SmokeNote(place: .rooftop, windFromLeft: true,
                                       stats: RitualScene.Stats(puffs: 7, seconds: 272, blown: 3),
                                       seen: [.shootingStar, .cat], oddPuff: 4)
            }
            journal.virtualSmokes.append(smoke)
        }
        if days > 5 {
            journal.realSmokes = [RealSmoke(date: now - 5 * day)]
        }
        if defaults.bool(forKey: "justSmoked") {
            journal.realSmokes.append(RealSmoke(date: now - 60))
        }
        // 碰上过的几样见闻
        let seen: [Sighting] = [.shootingStar, .cat, .shootingStar, .nightFlight, .fireworks, .cat, .shootingStar]
        journal.sightings = seen.enumerated().map { index, sighting in
            SightingRecord(sighting, date: now - Double(index + 1) * 0.6 * day)
        }
        // 碰上过的两样「不对劲」
        journal.oddities = [OddityRecord(.hangingAsh, date: now - 3 * day), OddityRecord(.otherBreath, date: now - day),
                            OddityRecord(.hangingAsh, date: now - 0.4 * day)]
        if let kind = Trip.Kind(rawValue: defaults.string(forKey: "trip") ?? "") {
            // 一程四小时
            let whole: TimeInterval = 4 * 3600
            let done: Double = defaults.object(forKey: "tripProgress") != nil ? defaults.double(forKey: "tripProgress") : 0.3
            journal.activeTrip = Trip(kind: kind, start: now - whole * done, arrival: now + whole * (1 - done))
        }
        store.journal = journal
        return store
    }
}

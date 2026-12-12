import Foundation
import Observation

/// 全部记录和设置。只存在这台手机上（Application Support 里的一个 JSON 文件），不上传。
@MainActor
@Observable
final class Store {
    private(set) var journal: Journal
    /// 手感参数。只有测试版的调参面板会改；没改过就是 Tuning 的默认值。
    private(set) var tuning: Tuning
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
        guard let fileURL, let data = try? Data(contentsOf: fileURL) else {
            journal = Journal(startDate: .now)
            return
        }
        if let saved = try? Store.decoder().decode(Journal.self, from: data) {
            journal = saved
        } else {
            // 存档读不懂（比如装过更新的版本又退回来）：改个名字留着，不覆盖，以后还能救回来
            let stamp = Int(Date.now.timeIntervalSince1970)
            let aside = fileURL.deletingLastPathComponent().appending(path: "journal-unreadable-\(stamp).json")
            try? FileManager.default.moveItem(at: fileURL, to: aside)
            journal = Journal(startDate: .now)
        }
    }

    // MARK: - 记录

    /// 抽完一根虚拟烟：记一次「忍住了」。craving 是「现在还想抽吗」的回答，跳过是 nil。
    func addVirtualSmoke(craving: Craving?) {
        journal.virtualSmokes.append(VirtualSmoke(date: .now, craving: craving))
        save()
    }

    /// 抽了一根真烟：只记一笔。
    func addRealSmoke() {
        journal.realSmokes.append(RealSmoke(date: .now))
        save()
    }

    func updateProfile(_ profile: Profile) {
        guard profile != journal.profile else { return }
        journal.profile = profile
        save()
    }

    private func save() {
        guard let fileURL else { return }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try Store.encoder().encode(journal).write(to: fileURL, options: .atomic)
            saveError = nil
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
    static func sample() -> Store {
        let store = Store(fileURL: nil)
        let now = Date.now
        let day: TimeInterval = 24 * 3600
        var journal = Journal(startDate: now - 12 * day)
        let answers: [Craving?] = [.gone, .less, .gone, .same, nil, .less, .gone]
        for index in 0..<37 {
            // 最近的三次落在今天，其余的往前排
            let ago = index < 3 ? TimeInterval(index) * 1800 : TimeInterval(index) * 0.3 * day
            journal.virtualSmokes.append(VirtualSmoke(date: now - ago, craving: answers[index % answers.count]))
        }
        journal.realSmokes = [RealSmoke(date: now - 5 * day)]
        store.journal = journal
        return store
    }
}

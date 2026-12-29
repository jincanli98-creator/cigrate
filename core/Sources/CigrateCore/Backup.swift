import Foundation

/// 导出的备份：全部记录，加上自己做的烟和打火机用到的照片（文件名和内容）。
/// 记录的那些键跟手机上存的那一份一模一样，照片是旁边多出来的一个键：以前导出的备份照样读得出来，
/// 新导出的拿给旧版本的 App 也读得出来（它不认识照片，跳过）。
struct Backup: Codable, Equatable, Sendable {
    var journal: Journal
    var photos: [String: Data]

    private enum Extra: String, CodingKey {
        case photos
    }

    init(journal: Journal, photos: [String: Data] = [:]) {
        self.journal = journal
        self.photos = photos
    }

    init(from decoder: Decoder) throws {
        journal = try Journal(from: decoder)
        photos = try decoder.container(keyedBy: Extra.self).decodeIfPresent([String: Data].self, forKey: .photos) ?? [:]
    }

    func encode(to encoder: Encoder) throws {
        try journal.encode(to: encoder)
        if !photos.isEmpty {
            var extra = encoder.container(keyedBy: Extra.self)
            try extra.encode(photos, forKey: .photos)
        }
    }
}

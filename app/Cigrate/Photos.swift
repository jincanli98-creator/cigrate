import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// 自己做的烟和打火机上印的照片。用系统的选照片界面挑的（不用相册权限，App 只拿得到挑中的那一张），
/// 缩小了重新存一份在 App 自己的文件夹里：拍照的地点、时间这些都不带。只在手机上，不上传；备份里带着。
enum Photos {
    /// 存下来最长的边多少个点：印在一小片外皮上，够清楚了。
    private static let longest = 1024

    private nonisolated static var folder: URL {
        URL.applicationSupportDirectory.appending(path: "Photos")
    }

    /// 存一张，回它的文件名；认不出是照片的是 nil。
    nonisolated static func save(_ data: Data) -> String? {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: longest]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let made = NSMutableData()
        guard let target = CGImageDestinationCreateWithData(made, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(target, image, [kCGImageDestinationLossyCompressionQuality: 0.86] as CFDictionary)
        guard CGImageDestinationFinalize(target) else { return nil }
        let name = UUID().uuidString + ".jpg"
        return put(name, made as Data) ? name : nil
    }

    /// 读出来；没有这一张（或者没印照片）是 nil。
    nonisolated static func load(_ name: String?) -> CGImage? {
        guard let name, let data = data(name), let source = CGImageSourceCreateWithData(data as CFData, nil)
        else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    nonisolated static func data(_ name: String) -> Data? {
        guard isOurs(name) else { return nil }
        return try? Data(contentsOf: folder.appending(path: name))
    }

    /// 照原来的名字放回去（从备份恢复的时候）。
    @discardableResult
    nonisolated static func put(_ name: String, _ data: Data) -> Bool {
        guard isOurs(name) else { return false }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: folder.appending(path: name), options: .atomic)
            return true
        } catch {
            return false
        }
    }

    /// 没人用的都删掉，只留 names 里的。
    nonisolated static func clean(keeping names: Set<String>) {
        let all = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in all where !names.contains(name) {
            try? FileManager.default.removeItem(at: folder.appending(path: name))
        }
    }

    /// 文件名是从备份里读来的也说不定：只认这里存的那种，不让它跑到别的文件夹里去。
    private nonisolated static func isOurs(_ name: String) -> Bool {
        !name.contains("/") && !name.contains("..") && name.hasSuffix(".jpg")
    }
}

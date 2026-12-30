import CoreGraphics
import Observation
import SwiftUI
import UIKit

/// 选款面板上的小样：每一样都用画「窗边」的那一套真的画一遍（CloseRenderer.picture），存成静止的图。
/// 一张一张地画，画一张歇一下，底下的画面不跟着卡；画过的留着，下次打开面板马上就有。
@MainActor
@Observable
final class Thumbs {
    /// 要画的是哪一样。
    enum Item: Equatable, Sendable {
        case cigarette(CigaretteShape)
        case lighter(LighterShape)

        /// 在格子里多大（点）。同一类用一样的大小、一样的远近，长短粗细比得出来。
        var size: CGSize {
            switch self {
            case .cigarette: CGSize(width: 40, height: 112)
            case .lighter: CGSize(width: 84, height: 140)
            }
        }
    }

    /// 几倍的图。
    static let scale: CGFloat = 3

    private(set) var images: [String: CGImage] = [:]
    /// 每一张画的是什么样：自己做的改过以后要重画。
    @ObservationIgnored private var drawn: [String: Item] = [:]
    /// 排在最后的那一张：下一张等它画完。
    @ObservationIgnored private var last: Task<Void, Never>?

    /// 画一张。画过一样的就不画了。
    func draw(_ key: String, _ item: Item, with renderer: CloseRenderer?) async {
        guard let renderer, drawn[key] != item else { return }
        let before = last
        let mine = Task {
            await before?.value
            // 画到一半退到后台的，系统不让用显卡，画不成：等回来了再画一次
            for _ in 0..<3 where drawn[key] != item {
                while UIApplication.shared.applicationState == .background {
                    try? await Task.sleep(for: .seconds(0.3))
                }
                if let image = await Self.picture(item, with: renderer) {
                    images[key] = image
                    drawn[key] = item
                }
            }
        }
        last = mine
        await mine.value
    }

    /// 外皮在后台画，贴到东西上在显卡上画。
    private static func picture(_ item: Item, with renderer: CloseRenderer) async -> CGImage? {
        let pair = await Task.detached(priority: .utility) { () -> CloseArt.Pair in
            switch item {
            case .cigarette(let shape): CloseArt.cigarette(shape, photo: Photos.load(shape.print.photo))
            case .lighter(let shape): CloseArt.lighter(shape, photo: Photos.load(shape.print.photo))
            }
        }.value
        let width = Int(item.size.width * scale), height = Int(item.size.height * scale)
        switch item {
        case .cigarette(let shape):
            // 最长的那种正好占满格子的高
            let look = CloseRenderer.Look(z: 10.9, yaw: 0.5)
            return await renderer.picture(cigarette: shape, renderer.skins(pair), look, width: width, height: height)
        case .lighter(let shape):
            // 机身差不多占满格子
            return await renderer.picture(lighter: renderer.shell(shape, pair, wide: 640), CloseRenderer.Look(zoom: 1.7),
                                          width: width, height: height)
        }
    }
}

/// 格子里的一张小样：没画好的时候空着，画好了淡进来。
struct Thumb: View {
    let model: CloseModel
    let key: String
    let item: Thumbs.Item

    var body: some View {
        ZStack {
            if let image = model.thumbs.images[key] {
                Image(decorative: image, scale: Thumbs.scale)
                    .transition(.opacity)
            }
        }
        .frame(width: item.size.width, height: item.size.height)
        .animation(.easeOut(duration: 0.3), value: model.thumbs.images[key] != nil)
        .task(id: item) {
            await model.thumbs.draw(key, item, with: model.renderer)
        }
    }
}

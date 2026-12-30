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
        /// 一盒火柴。
        case match

        /// 画多大（界面上的点，照效果图 390 宽的那么大算）。同一类用一样的大小、一样的远近，长短粗细比得出来。
        fileprivate var canvas: CGSize {
            switch self {
            case .cigarette: CGSize(width: 38, height: 250)
            case .lighter, .match: CGSize(width: 112, height: 161)
            }
        }
    }

    /// 几倍的图：比三倍多一点，大一号的手机上放大一成多也还清楚。
    private static let scale: CGFloat = 3.4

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
            case .match: CloseArt.box()
            }
        }.value
        let width = Int((item.canvas.width * scale).rounded()), height = Int((item.canvas.height * scale).rounded())
        switch item {
        case .cigarette(let shape):
            // 竖着一根，火头朝上；最长的也装得下
            let look = CloseRenderer.Look(z: 10.69, yaw: 0.16)
            let image = await renderer.picture(cigarette: shape, renderer.skins(pair), look, width: width, height: height)
            return image.flatMap { trim($0) }
        case .lighter(let shape):
            // 机身差不多占满格子
            return await renderer.picture(lighter: renderer.shell(shape, pair, wide: 640), CloseRenderer.Look(zoom: 1.7),
                                          width: width, height: height)
        case .match:
            // 抽屉推开一截，看得见一排红头；侧着一点，看得见盒边的擦皮
            let look = CloseRenderer.Look(z: 13, yaw: 0.40, pitch: 0.12, lid: 0.55, zoom: 1.45)
            return await renderer.picture(box: renderer.skins(pair), look, width: width, height: height)
        }
    }

    /// 裁掉上下空着的：长短不一的，裁完底边都正好是滤嘴那头，摆出来站在同一条线上。
    private static func trim(_ image: CGImage) -> CGImage? {
        guard let bytes = image.dataProvider?.data as Data? else { return image }
        let row = image.bytesPerRow, wide = image.width
        // 一个点四个字节，最后一个是透明不透明
        func isBlank(_ y: Int) -> Bool {
            !stride(from: y * row + 3, to: y * row + wide * 4, by: 4).contains { bytes[$0] > 24 }
        }
        let rows = 0..<image.height
        guard let top = rows.first(where: { !isBlank($0) }), let foot = rows.last(where: { !isBlank($0) }) else { return image }
        return image.cropping(to: CGRect(x: 0, y: top, width: wide, height: foot - top + 1))
    }
}

/// 一张小样：没画好的时候空着，画好了淡进来。只给宽，高照图来，站在格子的底边上。
struct Thumb: View {
    let model: CloseModel
    let key: String
    let item: Thumbs.Item
    let width: CGFloat
    /// 站在架子上的：脚底下有一截倒影。
    var reflects = false
    /// 上一张：换了一张（爆珠要了、不要了），新的还没画好以前先摆着旧的，不闪一下。
    @State private var last: CGImage?

    var body: some View {
        let drawn = model.thumbs.images[key]
        ZStack(alignment: .bottom) {
            Color.clear
            if let image = drawn ?? last {
                let tall: CGFloat = width * CGFloat(image.height) / CGFloat(max(image.width, 1))
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: width, height: tall)
                    .overlay(alignment: .bottom) {
                        if reflects {
                            mirror(image, tall: tall)
                        }
                    }
                    .transition(.opacity)
            }
        }
        .frame(width: width)
        .animation(.easeOut(duration: 0.3), value: drawn != nil)
        .onChange(of: drawn != nil, initial: true) { _, isDrawn in
            if isDrawn {
                last = model.thumbs.images[key]
            }
        }
        .task(id: item) {
            await model.thumbs.draw(key, item, with: model.renderer)
        }
    }

    /// 倒影：最底下那一截翻过来，淡淡的，往下就没了。
    @ViewBuilder private func mirror(_ image: CGImage, tall: CGFloat) -> some View {
        let night = LoadoutPanel.night
        let rows: CGFloat = (CGFloat(image.height) * 0.12).rounded(.up)
        let height: CGFloat = tall * rows / CGFloat(max(image.height, 1))
        let foot = CGRect(x: 0, y: CGFloat(image.height) - rows, width: CGFloat(image.width), height: rows)
        if let part = image.cropping(to: foot) {
            Image(decorative: part, scale: 1)
                .resizable()
                .frame(width: width, height: height)
                .scaleEffect(x: 1, y: -1)
                .opacity(0.17)
                .overlay {
                    LinearGradient(colors: [night.opacity(0), night], startPoint: .top, endPoint: .bottom)
                }
                .offset(y: height + 1)
                .transition(.opacity)
        }
    }
}

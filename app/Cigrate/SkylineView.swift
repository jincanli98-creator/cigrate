import SwiftUI

/// 一幅城市的全景：天台上看出去的那片城市，画法和「抽一根」的天台是同一个（BackdropPainter）。
/// 记录页顶上、开头那一页、抽完一根的那张卡片用：天亮到哪了、亮了多少窗，一眼看得见。
/// 可以圈出一扇「你的窗」（highlight）；给了 onPick 的话还能点：点中的是第几扇你的窗（没点中是 nil）。
struct SkylineView: View {
    /// 窗外是什么样。在哪不管它填的是什么，这里总是画天台。
    var scenery: Scenery
    /// 要圈出来的那扇你的窗是第几扇；没有是 nil。
    var highlight: Int?
    var onPick: ((Int?) -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 圈是什么时候开始的：它先亮起来、一圈光散开。
    @State private var since = Date.now

    init(scenery: Scenery, highlight: Int? = nil, onPick: ((Int?) -> Void)? = nil) {
        self.scenery = scenery
        self.highlight = highlight
        self.onPick = onPick
    }

    var body: some View {
        GeometryReader { proxy in
            // 星星闪、雨往下落：一秒二十帧就够了。开了「减弱动态效果」就停在一帧上
            TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduceMotion)) { timeline in
                let time: Double = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
                // 减弱动态效果的时候圈不动，直接是亮好了的样子
                let seconds: Double = reduceMotion ? 4 : timeline.date.timeIntervalSince(since)
                Canvas(opaque: true) { context, size in
                    let unit = Double(size.width) / Stage.width
                    guard unit > 0 else { return }
                    context.scaleBy(x: unit, y: unit)
                    var view = scenery
                    view.place = .rooftop
                    var painter = BackdropPainter(scenery: view, height: SkylineView.height(size), time: time)
                    if let highlight {
                        painter.highlight = (highlight, seconds)
                    }
                    painter.draw(context)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { location in
                guard let onPick else { return }
                let unit = Double(proxy.size.width) / Stage.width
                guard unit > 0 else { return }
                let horizon: Double = SkylineView.height(proxy.size) * Skyline.horizonShare
                onPick(Skyline.nearestMine(x: Double(location.x) / unit, y: Double(location.y) / unit - horizon,
                                           resisted: scenery.resisted, reach: 14))
            }
        }
        .onChange(of: highlight) { _, _ in
            since = .now
        }
        .accessibilityHidden(true)
    }

    /// 画面的高矮照这一格的高矮来（原型画面的单位）：女儿墙刚好落在最底下一条。
    static func height(_ size: CGSize) -> Double {
        let unit = Double(size.width) / Stage.width
        guard unit > 0 else { return 0 }
        return Double(size.height) / unit / 0.9
    }
}

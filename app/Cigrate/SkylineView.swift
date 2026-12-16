import SwiftUI

/// 一幅城市的全景：天台上看出去的那片城市，画法和「抽一根」的天台是同一个（BackdropPainter）。
/// 记录页顶上、开头那一页用：天亮到哪了、亮了多少窗，一眼看得见。
struct SkylineView: View {
    /// 窗外是什么样。在哪不管它填的是什么，这里总是画天台。
    var scenery: Scenery
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // 星星闪、雨往下落：一秒二十帧就够了。开了「减弱动态效果」就停在一帧上
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduceMotion)) { timeline in
            let time: Double = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
            Canvas(opaque: true) { context, size in
                let unit = Double(size.width) / Stage.width
                guard unit > 0 else { return }
                context.scaleBy(x: unit, y: unit)
                var view = scenery
                view.place = .rooftop
                // 画面的高矮照这一格的高矮来：女儿墙刚好落在最底下一条
                let height: Double = Double(size.height) / unit / 0.9
                BackdropPainter(scenery: view, height: height, time: time).draw(context)
            }
        }
        .accessibilityHidden(true)
    }
}

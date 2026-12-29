import SwiftUI

/// 城市的全景，会动的：底下是停着的那座城（StillSkyline），上面一层是落着的雨、雪，和圈出来的那扇窗。
/// 记录页顶上、开头那一页用：天亮到哪了、亮了多少窗，一眼看得见。
/// 可以圈出一扇「你的窗」（highlight）；给了 onPick 的话还能点：点中的是第几扇你的窗（没点中是 nil）。
struct SkylineView: View {
    /// 窗外是什么样。在哪不管它填的是什么，这里总是那座城。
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
        let picture = CityPicture(scenery: scenery)
        GeometryReader { proxy in
            ZStack {
                StillSkyline(scenery: scenery, hasWeather: false)
                if picture.hasWeather || highlight != nil {
                    // 开了「减弱动态效果」就停在一帧上
                    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
                        let time: Double = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
                        // 减弱动态效果的时候圈不动，直接是圈好了的样子
                        let seconds: Double = reduceMotion ? 2 : timeline.date.timeIntervalSince(since)
                        Canvas { context, size in
                            picture.drawWeather(context, size, time: time)
                            if let highlight {
                                picture.drawRing(context, size, highlight, seconds: seconds)
                            }
                        }
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { location in
                onPick?(picture.nearest(to: location, in: proxy.size, reach: 14))
            }
        }
        .onChange(of: highlight) { _, _ in
            since = .now
        }
        .accessibilityHidden(true)
    }
}

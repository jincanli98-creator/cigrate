import Foundation
import Testing
@testable import CigrateCore

struct BlowGaugeTests {
    private let floor = -34.0
    private let ceiling = -12.0

    /// 低频一直是 low 这么响，听 seconds 秒，回最后那一帧的力度。
    private func listen(_ gauge: inout BlowGauge, low: Double, seconds: Double, deaf: Bool = false) -> Double {
        var last = 0.0
        for _ in 0..<Int((seconds * 60).rounded()) {
            last = gauge.hear(low: low, all: low + 2, fresh: true, deaf: deaf, floor: floor, ceiling: ceiling,
                              seconds: 1.0 / 60)
        }
        return last
    }

    @Test func aQuietRoomHearsABlow() {
        var gauge = BlowGauge()
        #expect(listen(&gauge, low: -60, seconds: 1) == 0)
        // 吹：很快就算上；吹足两秒也一直算着，不会被当成「周围变吵了」
        #expect(listen(&gauge, low: -16, seconds: 0.2) > 0.5)
        #expect(listen(&gauge, low: -16, seconds: 2) > 0.5)
        // 停了：落回去
        #expect(listen(&gauge, low: -60, seconds: 1) == 0)
    }

    @Test func steadyNoiseStopsCountingAsABlow() {
        var gauge = BlowGauge()
        _ = listen(&gauge, low: -60, seconds: 1)
        // 走到风里：低频一直比门槛响。头几秒会当成在吹，过一阵就认出来是周围的声音
        #expect(listen(&gauge, low: -28, seconds: 0.5) > 0)
        #expect(listen(&gauge, low: -28, seconds: 30) == 0)
        // 在风里对着手机吹，比风声响得多：照算
        #expect(listen(&gauge, low: -12, seconds: 0.3) > 0.2)
        // 回到安静的地方马上跟回来：轻轻吹一口也算
        _ = listen(&gauge, low: -60, seconds: 2)
        #expect(listen(&gauge, low: -26, seconds: 0.3) > 0.2)
    }

    @Test func deafMeansNothingIsHeardOrRemembered() {
        var gauge = BlowGauge()
        _ = listen(&gauge, low: -60, seconds: 1)
        let before = gauge.ambient
        // 吸着的时候手机在震，麦克风里很响：不算吹，也不算进「周围有多响」
        #expect(listen(&gauge, low: -15, seconds: 2, deaf: true) == 0)
        #expect(gauge.ambient == before)
        #expect(gauge.strength == 0)
        // 一松口就吹：从零听起，照样很快算上
        #expect(listen(&gauge, low: -16, seconds: 0.2) > 0.5)
    }

    @Test func otherSoundsAndStaleReadingsDoNotCount() {
        // 说话、音乐：响，但低频占不到多少
        var talking = BlowGauge()
        var last = 1.0
        for _ in 0..<60 {
            last = talking.hear(low: -30, all: -10, fresh: true, deaf: false, floor: floor, ceiling: ceiling,
                                seconds: 1.0 / 60)
        }
        #expect(last == 0)
        // 读数是老的（麦克风卡住了）：不算，也不拿它当「周围有多响」
        var stuck = BlowGauge()
        for _ in 0..<60 {
            last = stuck.hear(low: -12, all: -10, fresh: false, deaf: false, floor: floor, ceiling: ceiling,
                              seconds: 1.0 / 60)
        }
        #expect(last == 0)
        #expect(stuck.ambient == nil)
    }
}

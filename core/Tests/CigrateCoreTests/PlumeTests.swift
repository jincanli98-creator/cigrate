import Foundation
import Testing
@testable import CigrateCore

/// 吐烟的轻重：轻轻吹、使劲吹出来的不是同一口烟；没开麦克风的，松手时往上一划就是使劲吐。
struct PlumeTests {
    private let tuning = Tuning()
    private let frame = 1.0 / 60

    private func run(_ scene: inout RitualScene, seconds: Double) {
        for _ in 0..<Int((seconds / frame).rounded()) {
            scene.update(seconds: frame, tuning: tuning)
        }
    }

    /// 点着了、等了 wait 秒（攒烟灰）、吸了 inhale 秒、正含着的一口。
    private func held(seed: UInt64, wait: Double = 3, inhale: Double = 1.5) -> RitualScene {
        var scene = RitualScene(tuning: tuning, seed: seed)
        scene.listensForBlow = true
        scene.ignite(tuning: tuning)
        run(&scene, seconds: wait)
        scene.startInhale()
        run(&scene, seconds: inhale)
        scene.endInhale(tuning: tuning)
        run(&scene, seconds: 0.3)
        _ = scene.takeEvents()
        return scene
    }

    /// 屏幕上这口烟平均有多高（离屏幕底多远）、左右散得多开。
    private func shape(_ scene: RitualScene) -> (height: Double, width: Double) {
        let puffs = scene.smoke.puffs
        guard !puffs.isEmpty else { return (0, 0) }
        let count = Double(puffs.count)
        var x = 0.0, y = 0.0, spread = 0.0
        for puff in puffs {
            x += puff.x / count
            y += puff.y / count
        }
        for puff in puffs {
            spread += (puff.x - x) * (puff.x - x) / count
        }
        return (scene.stage.height - y, spread.squareRoot())
    }

    /// 照 strength 这么使劲把含着的那口吹完，吹完以后再过一会儿（一共 2.6 秒）。
    private func blownOut(_ strength: Double, seed: UInt64) -> RitualScene {
        var scene = held(seed: seed)
        scene.blow = strength
        run(&scene, seconds: 1.9)
        scene.blow = 0
        run(&scene, seconds: 0.7)
        return scene
    }

    @Test func softAndHardAreDifferentSmokes() {
        let soft = blownOut(0.15, seed: 71), middle = blownOut(0.45, seed: 71), hard = blownOut(1, seed: 71)
        let low = shape(soft), mid = shape(middle), high = shape(hard)
        // 轻轻吹的停在下面、散得开；使劲吹的一道冲上去、窄
        #expect(low.height < mid.height - 60)
        #expect(high.height > mid.height + 60)
        #expect(low.width > high.width)
        // 使劲吹的散得也快：再过两秒，轻轻吹的还都在，使劲吹的没剩几团
        var lingering = soft, gone = hard
        run(&lingering, seconds: 2)
        run(&gone, seconds: 2)
        #expect(lingering.smoke.puffs.count > 50)
        #expect(gone.smoke.puffs.count < lingering.smoke.puffs.count / 2)
        // 轻重都算「吹出去的」一口
        #expect(soft.blown == 1)
        #expect(hard.blown == 1)
    }

    /// 使劲吹的是连着的一道，不是断断续续的几截：冲得快，就得出得密，刚出来就又大又浓。
    @Test func aHardBlowIsOneThickStream() {
        var middle = held(seed: 79), hard = held(seed: 79)
        middle.blow = 0.45
        hard.blow = 1
        run(&middle, seconds: 0.5)
        run(&hard, seconds: 0.5)
        let some = middle.smoke.puffs, many = hard.smoke.puffs
        #expect(Double(many.count) > Double(some.count) * 1.8)
        let faint: Double = some.map(\.a).reduce(0, +) / Double(max(some.count, 1))
        let thick: Double = many.map(\.a).reduce(0, +) / Double(max(many.count, 1))
        #expect(thick > faint * 1.4)
        let small: Double = some.map(\.s0).reduce(0, +) / Double(max(some.count, 1))
        let large: Double = many.map(\.s0).reduce(0, +) / Double(max(many.count, 1))
        #expect(large > small * 1.2)
    }

    @Test func aHardBlowTakesTheAshOff() {
        var scene = held(seed: 72, wait: 14)
        #expect(scene.cigarette.ashLength > RitualScene.looseAsh)
        // 轻轻吹：烟灰还在
        var gentle = scene
        gentle.blow = 0.4
        run(&gentle, seconds: 1)
        #expect(gentle.cigarette.ashLength > RitualScene.looseAsh)
        #expect(!gentle.takeEvents().contains(.ashBlown))

        // 使劲吹：烟灰散了，碎片是往上飞的，不是一整截往下掉
        scene.blow = 0.9
        run(&scene, seconds: RitualScene.ashHolds + 0.1)
        let events = scene.takeEvents()
        #expect(events.contains(.ashBlown))
        #expect(!events.contains(.ash))
        #expect(scene.cigarette.ashLength < 2)
        #expect(scene.smoke.debris.count > 8)
        #expect(scene.smoke.debris.allSatisfy { $0.kind == .flake })
        let rising = scene.smoke.debris.filter { $0.vy < 0 }.count
        #expect(rising > scene.smoke.debris.count / 2)
        // 接着吹，不会一直有东西掉
        let left = scene.smoke.debris.count
        run(&scene, seconds: 0.3)
        #expect(scene.smoke.debris.count <= left)
        #expect(!scene.takeEvents().contains(.ashBlown))
    }

    @Test func aLittleAshStaysOn() {
        // 刚弹过：剩下的一点贴在火星上，吹不掉
        var scene = held(seed: 73, wait: 1, inhale: 0.8)
        #expect(scene.cigarette.ashLength < RitualScene.looseAsh)
        scene.blow = 0.95
        run(&scene, seconds: 0.8)
        #expect(!scene.takeEvents().contains(.ashBlown))
        #expect(scene.smoke.debris.isEmpty)
    }

    @Test func blowingOnTheEmberMakesItGlow() {
        var still = RitualScene(tuning: tuning, seed: 74)
        still.ignite(tuning: tuning)
        run(&still, seconds: 4)
        var blown = still
        blown.blow = 0.6
        run(&still, seconds: 0.6)
        run(&blown, seconds: 0.6)
        #expect(blown.cigarette.glow > still.cigarette.glow + 0.12)
        // 不吹了，慢慢暗回去
        blown.blow = 0
        run(&blown, seconds: 6)
        #expect(blown.cigarette.glow < 0.45)
    }

    /// 按住吸一秒半，松手前手指往上（下）划 distance 那么远，用 seconds 秒。
    private func swipedOff(_ distance: Double, seconds: Double, seed: UInt64, listening: Bool = false) -> RitualScene {
        var scene = RitualScene(tuning: tuning, seed: seed)
        scene.listensForBlow = listening
        scene.ignite(tuning: tuning)
        run(&scene, seconds: 14)
        let finger = Vec(x: 60, y: 420)
        scene.touchBegan(at: finger)
        run(&scene, seconds: 1.5)
        let steps = max(1, Int((seconds / frame).rounded()))
        for step in 1...steps {
            let share = Double(step) / Double(steps)
            scene.touchMoved(to: Vec(x: finger.x, y: finger.y - distance * share), tuning: tuning)
            scene.update(seconds: frame, tuning: tuning)
        }
        _ = scene.takeEvents()
        scene.touchEnded(tuning: tuning)
        return scene
    }

    @Test func swipingUpOnReleaseBreathesOutHard() {
        var plain = swipedOff(0, seconds: 0.15, seed: 75)
        var pushed = swipedOff(240, seconds: 0.15, seed: 75)
        #expect(plain.exhaleForce == 0)
        #expect(pushed.exhaleForce > 0.8)
        #expect(plain.puffs == 1)
        #expect(pushed.puffs == 1)
        #expect(plain.blown == 0)
        #expect(pushed.blown == 1)
        #expect(pushed.exhaleDuration < plain.exhaleDuration)
        #expect(pushed.takeEvents() == [.exhale])
        run(&plain, seconds: 1.8)
        run(&pushed, seconds: 1.8)
        // 冲得远、窄，烟灰也一起吹散了；平常那样松手，烟灰还在
        #expect(shape(pushed).height > shape(plain).height + 60)
        #expect(pushed.takeEvents().contains(.ashBlown))
        #expect(pushed.cigarette.ashLength < 3)
        #expect(plain.cigarette.ashLength > RitualScene.looseAsh)
    }

    @Test func slowOrDownwardFingersAreJustAnOrdinaryBreath() {
        // 慢慢往上挪、往下划：都是平常那样松手
        #expect(swipedOff(24, seconds: 0.3, seed: 76).exhaleForce == 0)
        #expect(swipedOff(-240, seconds: 0.15, seed: 76).exhaleForce == 0)
        // 划完停住了再松手：也不算
        var stopped = swipedOff(0, seconds: 0.1, seed: 76)
        #expect(stopped.exhaleForce == 0)
        run(&stopped, seconds: 0.1)
        #expect(stopped.isExhaling)
    }

    @Test func swipingDoesNothingWhileListeningForABlow() {
        // 在听吹气的时候，怎么松手都先含着
        let scene = swipedOff(240, seconds: 0.15, seed: 77, listening: true)
        #expect(scene.isHolding)
        #expect(scene.exhaleForce == 0)
        #expect(scene.blown == 0)
    }

    @Test func theCountOfBlownPuffsGoesIntoTheStatsAndStartsOver() {
        var scene = blownOut(0.6, seed: 78)
        scene.finish(.stub, tuning: tuning)
        #expect(scene.endStats?.puffs == 1)
        #expect(scene.endStats?.blown == 1)
        scene.reset(tuning: tuning)
        #expect(scene.blown == 0)
    }
}

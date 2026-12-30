import Foundation

/// 从嘴里吐出来的烟：一团一团的软烟，跟着气流走，越散越大、越淡；还有烟圈。
/// 照小样写（prototype/close/smoke.js 的 makeMouth）。
struct MouthSmoke: Sendable {
    /// 一团烟。
    private struct Puff {
        var x: Double
        var y: Double
        var vx: Double
        var vy: Double
        var age = 0.0
        var life: Double
        /// 刚出来多大，后来再长多少。
        var small: Double
        var grow: Double
        var turn: Double
        var spin: Double
        /// 贴图从哪取：每一团都不一样。
        var u: Double
        var v: Double
        /// 有多浓。
        var dense: Double
        /// 冲劲掉得多快。
        var drag: Double
    }

    /// 烟圈上的一颗。
    private struct Bead {
        var angle: Double
        var ox = 0.0
        var oy = 0.0
        var x = 0.0
        var y = 0.0
        var turn: Double
        var u: Double
        var v: Double
        var k: Double
    }

    /// 一个烟圈：离嘴越来越远、越来越大，慢慢扭起来，散掉。
    private struct Ring {
        static let life = 5.2

        var age = 0.0
        var much: Double
        var side: Double
        var waves: V3
        var core = 0.0
        var beads: [Bead]
    }

    private var puffs: [Puff] = []
    private var rings: [Ring] = []
    private var due = 0.0
    private var r = Mulberry(41)

    /// 飘着几团、几个圈。
    var puffCount: Int {
        puffs.count
    }

    var ringCount: Int {
        rings.count
    }

    mutating func clear() {
        puffs.removeAll()
        rings.removeAll()
        due = 0
    }

    /// 吐一个烟圈。much 是多浓，side 往哪边偏一点（厘米）。
    mutating func ring(much: Double = 1, side: Double = 0) {
        if rings.count > 4 {
            rings.removeFirst()
        }
        let n = 84
        let waves = V3(r() * K.tau, r() * K.tau, r() * K.tau)
        var beads: [Bead] = []
        beads.reserveCapacity(n)
        for i in 0..<n {
            let angle: Double = (Double(i) + r() * 0.7) / Double(n) * K.tau
            let turn: Double = r() * K.tau, u = r(), v = r(), k: Double = 0.7 + 0.6 * r()
            beads.append(Bead(angle: angle, turn: turn, u: u, v: v, k: k))
        }
        rings.append(Ring(much: much, side: side, waves: waves, beads: beads))
    }

    /// 一小团：火柴着起来、灭掉的时候冒的。
    mutating func whiff(at p: V2, much: Double = 1) {
        let way: Double = (r() - 0.5) * 1.4, power: Double = 14 + 26 * r()
        let x: Double = p.x + (r() - 0.5) * 6, y: Double = p.y + (r() - 0.5) * 4
        let life: Double = 0.9 + 0.9 * r(), small: Double = 5 + 3 * r(), grow: Double = 14 + 16 * r()
        let turn: Double = r() * K.tau, spin: Double = (r() - 0.5) * 0.7, u = r(), v = r()
        let dense: Double = 1.3 * much * (0.6 + 0.8 * r())
        puffs.append(Puff(x: x, y: y, vx: sin(way) * power, vy: -cos(way) * power - 20, life: life, small: small,
                          grow: grow, turn: turn, spin: spin, u: u, v: v, dense: dense, drag: 1.2))
    }

    /// 这一口是怎么吐的。
    struct Breath: Sendable {
        /// 这一刻吐得多浓，0...1 上下。
        var dense = 0.0
        /// 冲得多快。
        var hard = 0.35
        /// 散得多开：1 是平常，轻轻吹的宽，使劲吹的窄。
        var wide = 1.0
        /// 活得久不久。
        var life = 1.0
        /// 从对面来的（屏幕顶上，「对面的一口烟」），不是自己吐的。
        var isFromAcross = false
    }

    /// 走一步。back 是正在往回收（「收回去的一口烟」），0 是没有；lean 是真的上面在哪边；
    /// drift 是风（点每秒）；stir 是翻卷得厉害几倍。
    mutating func step(_ dt: Double, breath: Breath, back: Double = 0, lean: V2 = V2(0, -1), drift: V2 = .zero,
                       stir: Double = 1, air: AirGrid) {
        if breath.dense > 0.02 {
            due += dt * (26 + 60 * breath.dense)
            while due >= 1 {
                due -= 1
                puffs.append(spit(breath))
            }
        }
        let h = K.height
        air.sampling { air in
            for i in puffs.indices {
                var p = puffs[i]
                if back > 0 {
                    let dx: Double = -p.x, dy: Double = h + 40 - p.y
                    let l: Double = K.hypot(dx, dy) + 1
                    p.vx += dx / l * 2100 * back * dt
                    p.vy += dy / l * 2100 * back * dt
                    p.age = max(0.12, p.age - dt * 0.8)
                    if p.y > h + 20 {
                        p.age = p.life + 1
                    }
                } else {
                    p.age += dt
                }
                let k: Double = exp(-dt * p.drag)
                p.vx *= k
                p.vy *= k
                p.turn += p.spin * stir * dt * exp(-p.age * 0.5)
                let g = air.wind(p.x, p.y)
                p.x += (p.vx + g.x * 0.62 + 7 + lean.x * 17 + drift.x) * dt
                p.y += (p.vy + g.y * 0.62 + lean.y * 17 + drift.y) * dt
                puffs[i] = p
            }
        }
        puffs.removeAll { $0.age > $0.life }
        moveRings(dt, lean: lean, drift: drift, air: air)
    }

    private mutating func spit(_ breath: Breath) -> Puff {
        let h = K.height, wide = breath.wide
        let a: Double = (r() + r() + r() - 1.5) * 0.62 * wide
        let speed: Double = (330 + 520 * breath.hard) * (0.55 + 0.75 * r()) * (breath.isFromAcross ? -1 : 1)
        let x: Double = (r() - 0.5) * 46
        let y: Double = breath.isFromAcross ? -26 : h + 26
        let life: Double = (1.9 + 2.1 * r()) * breath.life
        let small: Double = (34 + 18 * r()) * (0.7 + 0.3 * wide)
        let grow: Double = (74 + 82 * r()) * wide
        let turn: Double = r() * K.tau
        let spin: Double = (r() - 0.5) * 0.7
        let u = r(), v = r()
        let dense: Double = (0.45 + 0.8 * r()) * (0.10 + 0.85 * breath.dense)
        let drag: Double = 1.7 + 0.9 * r()
        return Puff(x: x, y: y, vx: sin(a) * speed, vy: -cos(a) * speed, life: life, small: small, grow: grow,
                    turn: turn, spin: spin, u: u, v: v, dense: dense, drag: drag)
    }

    private mutating func moveRings(_ dt: Double, lean: V2, drift: V2, air: AirGrid) {
        guard !rings.isEmpty else { return }
        let f = K.focal
        air.sampling { air in
            for i in rings.indices {
                var q = rings[i]
                q.age += dt
                let t = q.age
                let far: Double = 1 - exp(-t * 1.05)
                let z: Double = 8.5 + 27 * far + 2.2 * t
                let radius: Double = (1.6 + 4.3 * (1 - exp(-t * 0.55))) * f / z
                q.side += 0.35 * dt
                let cx: Double = q.side * f / z
                let cy: Double = 422 + (5.6 - 7.6 * far - 0.32 * t) / z * f
                q.core = (0.25 + 0.20 * t) * f / z
                let wild: Double = 0.012 + 0.075 * K.ss(1.4, 5, t)
                let caught: Double = 0.25 + 0.55 * K.ss(0.6, 3, t)
                let lift: Double = 5 * K.ss(1, 4, t)
                let spin: Double = dt * 2.6 * exp(-t * 0.35)
                for j in q.beads.indices {
                    var d = q.beads[j]
                    d.turn += spin
                    let w1: Double = sin(d.angle * 2 + q.waves.x + t * 0.5)
                    let w2: Double = 0.7 * sin(d.angle * 5 + q.waves.y - t * 0.7)
                    let w3: Double = 0.5 * sin(d.angle * 9 + q.waves.z)
                    let k: Double = 1 + wild * (w1 + w2 + w3)
                    d.x = cx + cos(d.angle) * radius * k + d.ox
                    d.y = cy + sin(d.angle) * radius * 0.94 * k + d.oy
                    let g = air.wind(d.x, d.y)
                    d.ox += (g.x * caught + lean.x * lift + drift.x * caught) * dt
                    d.oy += (g.y * caught + lean.y * lift + drift.y * caught) * dt
                    q.beads[j] = d
                }
                rings[i] = q
            }
        }
        rings.removeAll { $0.age > Ring.life }
    }

    // MARK: - 交给显卡

    /// 每一团、烟圈上的每一颗是一片（着色器 puff）。
    func fill(_ out: inout Sprites) {
        for p in puffs {
            let size: Double = p.small + p.grow * (1 - exp(-p.age * 1.15))
            let k: Double = K.clamp(p.age / p.life)
            let thin: Double = pow(p.small / size, 1.5) * pow(1 - k, 1.2)
            let a: Double = p.dense * 0.66 * K.ss(0, 0.12, p.age) * thin
            out.put(Sprites.four(p.x, p.y, size, p.turn), Sprites.four(a, p.u, p.v, p.age))
        }
        for o in rings {
            let fade: Double = K.ss(0, 0.22, o.age) * (1 - K.ss(Ring.life * 0.42, Ring.life, o.age))
            let a: Double = 0.42 * o.much * fade
            for d in o.beads {
                out.put(Sprites.four(d.x, d.y, o.core * (1.25 + 0.3 * d.k), d.turn),
                        Sprites.four(a * d.k, d.u, d.v, o.age * 1.6))
            }
        }
    }
}

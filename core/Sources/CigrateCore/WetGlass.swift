import Foundation

/// 湿了的玻璃：外面的水珠自己走、自己并到一起，雨刷刮、手指擦。多湿、起了多少雾是显卡上一直留着的一张图，
/// 这里只管水珠在哪、这一帧擦了哪儿。照小样写（prototype/close/scenes.js 的 pane）。
struct WetGlass: Sendable {
    struct Drop: Sendable {
        var x: Double
        var y: Double
        var r: Double
        var speed = 0.0
        var goal = 0.0
        var wait: Double
        /// 走了多远没留下尾巴了。
        var trail = 0.0
        var phase: Double
        var shape: Double
        /// 拉长多少。
        var long = 1.0
    }

    /// 两根雨刷的轴在哪、多长、平时躺在哪、刮到哪、一趟几秒。
    static let pivots = [V2(-196, 742), V2(30, 756)]
    static let reach = 388.0
    static let rest = 1.50
    static let end = -0.62
    static let stroke = 0.74

    private(set) var drops: [Drop] = []
    /// 这一帧擦过的地方（着色器 wipe）：画完就清掉。
    private(set) var wipes = Sprites(limit: 120)
    /// 雨刷这会儿在哪、上一步在哪。
    private(set) var angle = WetGlass.rest
    private(set) var before = WetGlass.rest
    /// 刮了多久了；没在刮是 nil。
    private var sweeping: Double?
    private var isAgain = false
    /// 这一帧雨刷刚动起来（声音照它响一趟）。
    private(set) var hasSetOff = false
    /// 雨刷前面推着多少水。
    private var load = 0.0
    private var due = 0.0
    private var r = Mulberry(77)

    var isSweeping: Bool {
        sweeping != nil
    }

    mutating func clear() {
        drops.removeAll()
        wipes.reset()
        sweeping = nil
        isAgain = false
        hasSetOff = false
        angle = Self.rest
        before = Self.rest
        due = 0
    }

    /// 新的一帧：上一帧擦过的已经画了。
    mutating func beginFrame() {
        wipes.reset()
        before = angle
        hasSetOff = false
    }

    /// 雨刷刮一趟；正刮着的话，刮完再来一趟。
    mutating func sweep() {
        if sweeping == nil {
            sweeping = 0
            load = 0
        } else {
            isAgain = true
        }
    }

    /// 手指在玻璃上擦了一下。
    mutating func rub(from a: V2, to b: V2) {
        wipe(a.x, a.y, b.x, b.y, 17, wet: 0.15, fog: 1)
        drops.removeAll { $0.r < 2.6 && K.hypot($0.x - b.x, $0.y - b.y) < 12 }
    }

    private mutating func wipe(_ ax: Double, _ ay: Double, _ bx: Double, _ by: Double, _ w: Double, wet: Double,
                               fog: Double) {
        wipes.put(Sprites.four(ax, ay, bx, by), Sprites.four(w, wet, fog, 1))
    }

    private mutating func add(_ x: Double, _ y: Double, _ size: Double) {
        guard drops.count < 330 else { return }
        let wait: Double = 0.2 + 2.4 * r()
        let phase: Double = r() * K.tau
        drops.append(Drop(x: x, y: y, r: size, wait: wait, phase: phase, shape: r()))
    }

    /// 走一步。busy 是一秒落多少滴，width 是画面多宽。
    mutating func step(_ dt: Double, busy: Double, width: Double) {
        due += busy * dt
        while due >= 1 {
            due -= 1
            let b = r()
            let x: Double = (r() - 0.5) * (width + 8)
            let y: Double = r() * 760
            let size: Double
            if b > 0.955 {
                size = 4.3 + 1.7 * r()
            } else if b > 0.62 {
                size = 2.0 + 1.6 * r()
            } else {
                size = 0.9 + 0.9 * r()
            }
            add(x, y, size)
        }
        run(dt)
        drops.removeAll { $0.y > K.height + 12 }
        while drops.count > 300 {
            let k = r.pick(drops.count)
            guard drops[k].r < 2 else { break }
            drops.remove(at: k)
        }
        if sweeping != nil {
            sweepOn(dt)
        }
    }

    /// 大的水珠挂不住，走走停停地往下淌，一路把小的吃掉、留下几颗更小的。
    private mutating func run(_ dt: Double) {
        var i = 0
        while i < drops.count {
            var d = drops[i]
            if d.r <= 4.2 {
                d.long += (1.05 - d.long) * dt * 3
                drops[i] = d
                i += 1
                continue
            }
            d.wait -= dt
            if d.wait < 0 {
                d.goal = r() < 0.3 ? 0 : (22 + 44 * r()) * (d.r - 3)
                d.wait = 0.25 + 0.85 * r()
            }
            d.speed += (d.goal - d.speed) * (1 - exp(-5 * dt))
            let stretch: Double = 1 + K.clamp(d.speed / 130, 0, 0.55)
            d.long += (stretch - d.long) * dt * 6
            let x0 = d.x, y0 = d.y
            d.y += d.speed * dt
            d.x += sin(d.y * 0.05 + d.phase) * d.speed * dt * 0.09
            if d.speed > 4 {
                wipe(x0, y0, d.x, d.y, d.r * 1.25, wet: 0.8, fog: 0)
                d.trail += d.y - y0
                if d.trail > 9 + d.r * 2 {
                    d.trail = 0
                    let dx: Double = r() * 2 - 1, size: Double = 0.7 + 0.7 * r()
                    add(d.x + dx, d.y - d.r * 2.2, size)
                    d.r -= 0.035
                }
                var j = drops.count - 1
                while j >= 0 {
                    let o = drops[j]
                    let room: Double = d.r + o.r * 0.6
                    if j != i, o.r < d.r, abs(o.x - d.x) < room, abs(o.y - d.y - d.r * 0.5) < room {
                        d.r = min(7.8, cbrt(d.r * d.r * d.r + o.r * o.r * o.r))
                        drops.remove(at: j)
                        if j < i {
                            i -= 1
                        }
                    }
                    j -= 1
                }
            }
            drops[i] = d
            i += 1
        }
    }

    private mutating func sweepOn(_ dt: Double) {
        if sweeping == 0 {
            hasSetOff = true
        }
        let t: Double = (sweeping ?? 0) + dt
        let last = angle
        let u: Double = min(t / Self.stroke, 2)
        let q: Double = u <= 1 ? u : 2 - u
        angle = K.mix(Self.rest, Self.end, q * q * (3 - 2 * q))
        let lo: Double = min(last, angle) - 0.03, hi: Double = max(last, angle) + 0.03
        let count = drops.count
        drops.removeAll { d in
            Self.pivots.contains { p in
                let dx: Double = d.x - p.x, dy: Double = p.y - d.y
                let far = K.hypot(dx, dy), a = atan2(dx, dy)
                return far > 40 && far < Self.reach + 2 && a > lo && a < hi
            }
        }
        load = min(1, load + 0.02 * Double(count - drops.count))
        if r() < 0.5 {
            let p = Self.pivots[r() < 0.5 ? 0 : 1]
            let far: Double = Self.reach + 3 + 5 * r()
            add(p.x + sin(angle) * far, p.y - cos(angle) * far, 1 + 2 * r())
        }
        if u >= 2 {
            sweeping = isAgain ? 0 : nil
            isAgain = false
            angle = Self.rest
        } else {
            sweeping = t
        }
    }

    // MARK: - 交给显卡

    /// 每颗水珠一片（着色器 drop）。
    func fill(_ out: inout Sprites) {
        for d in drops {
            out.put(Sprites.four(d.x, d.y, d.r, d.long), Sprites.four(d.shape, 0, 0, 0))
        }
    }

    /// 两根雨刷：臂、胶条，边上勾着一点光，前面推着一道水。
    func arms(_ out: inout Outside.Ink) {
        let along = V2(sin(angle), -cos(angle))
        for p in Self.pivots {
            func at(_ far: Double, _ off: Double) -> V2 {
                V2(p.x + along.x * far - along.y * off, p.y + along.y * far + along.x * off)
            }
            let rubber = V3(0.0028, 0.0026, 0.0030), arm = V3(0.0030, 0.0028, 0.0032)
            out.line(at(40, 0), at(Self.reach, 0), rubber, 0.96, 2.6, 2.2)
            out.line(at(40, -2.2), at(Self.reach, -2.0), V3(0.050, 0.037, 0.030), 0, 0.5, 0.4, 0.4)
            out.line(at(-20, 9), at(214, 1), arm, 0.97, 4.6, 3.0)
            out.line(at(0, 6), at(210, -1.6), V3(0.034, 0.026, 0.022), 0, 0.6, 0.4, 0.4)
            if sweeping != nil, load > 0.03 {
                out.line(at(46, 5), at(Self.reach - 4, 5), K.mul(V3(0.030, 0.032, 0.040), load), 0, 2.2, 2.2, 3)
            }
        }
    }
}

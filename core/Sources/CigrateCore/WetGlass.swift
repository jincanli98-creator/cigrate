import Foundation

/// 湿了的玻璃：外面的水珠自己走、自己并到一起；里面起的雾手指擦得开，能写能画。多湿、起了多少雾是显卡上一直留着的一张图，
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
        /// 在玻璃里头：手指从雾上擦下来的那一颗，往下淌的时候把雾也带走一道。
        var isInside = false
    }

    private(set) var drops: [Drop] = []
    /// 这一帧擦过的地方（着色器 wipe）：画完就清掉。
    private(set) var wipes = Sprites(limit: 120)
    /// 刚打开、刚换到这儿：雨已经下了一阵了，玻璃上先有水珠。
    private var isNew = true
    /// 手指擦了多长了，还没攒成一颗。
    private var rubbed = 0.0
    private var due = 0.0
    private var r = Mulberry(77)

    mutating func clear() {
        drops.removeAll()
        wipes.reset()
        isNew = true
        rubbed = 0
        due = 0
    }

    /// 新的一帧：上一帧擦过的已经画了。
    mutating func beginFrame() {
        wipes.reset()
    }

    /// 手指在玻璃上擦了一下：雾没了，擦下来的水偶尔攒成一颗，自己往下淌出一道。
    mutating func rub(from a: V2, to b: V2) {
        wipe(a.x, a.y, b.x, b.y, 17, wet: 0.15, fog: 1)
        rubbed += K.hypot(b.x - a.x, b.y - a.y)
        if rubbed > 60 {
            rubbed = 0
            if r() < 0.55 {
                let x: Double = b.x + r() * 8 - 4, size: Double = 4.3 + 0.7 * r()
                add(x, b.y + 13, size, isInside: true)
            }
        }
        drops.removeAll { $0.r < 2.6 && K.hypot($0.x - b.x, $0.y - b.y) < 12 }
    }

    private mutating func wipe(_ ax: Double, _ ay: Double, _ bx: Double, _ by: Double, _ w: Double, wet: Double,
                               fog: Double) {
        wipes.put(Sprites.four(ax, ay, bx, by), Sprites.four(w, wet, fog, 1))
    }

    private mutating func add(_ x: Double, _ y: Double, _ size: Double, isInside: Bool = false) {
        guard drops.count < 330 else { return }
        let wait: Double = 0.2 + 2.4 * r()
        let phase: Double = r() * K.tau
        drops.append(Drop(x: x, y: y, r: size, wait: wait, phase: phase, shape: r(), isInside: isInside))
    }

    /// 走一步。busy 是一秒落多少滴，width 是画面多宽。
    mutating func step(_ dt: Double, busy: Double, width: Double) {
        if isNew {
            isNew = false
            for _ in 0..<(90 + Int(busy * 5)) {
                let x: Double = (r() - 0.5) * (width + 8), y: Double = r() * K.height
                let size: Double = r() > 0.8 ? 1.8 + 1.6 * r() : 0.8 + 0.9 * r()
                add(x, y, size)
            }
        }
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
                if d.isInside {
                    wipe(x0, y0, d.x, d.y, d.r * 0.85, wet: 0, fog: 0.9)
                } else {
                    wipe(x0, y0, d.x, d.y, d.r * 1.25, wet: 0.8, fog: 0)
                }
                d.trail += d.y - y0
                if d.trail > 9 + d.r * 2 {
                    d.trail = 0
                    if !d.isInside {
                        let dx: Double = r() * 2 - 1, size: Double = 0.7 + 0.7 * r()
                        add(d.x + dx, d.y - d.r * 2.2, size)
                    }
                    d.r -= d.isInside ? 0.10 : 0.035
                }
                var j = drops.count - 1
                while j >= 0 {
                    let o = drops[j]
                    let room: Double = d.r + o.r * 0.6
                    if j != i, !d.isInside, o.r < d.r, abs(o.x - d.x) < room, abs(o.y - d.y - d.r * 0.5) < room {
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

    // MARK: - 交给显卡

    /// 每颗水珠一片（着色器 drop）。
    func fill(_ out: inout Sprites) {
        for d in drops {
            out.put(Sprites.four(d.x, d.y, d.r, d.long), Sprites.four(d.shape, 0, 0, 0))
        }
    }
}

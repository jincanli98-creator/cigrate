import Foundation

/// 画面上的气流：一张粗格子，每一格记着那里的空气正往哪边流、有多快。
/// 手指划过、对着手机吹气、吐烟都会推它一把；烟（细烟、烟团、烟圈）跟着它走，所以烟是能搅的。
///
/// 算法是 Jos Stam 的 Stable Fluids（《Real-Time Fluid Dynamics for Games》）里管流速的那一半：
/// 每一步先让流速跟着自己走（平流），再把「往一处挤」的那一部分去掉（投影）。去掉以后气流只能绕着走，
/// 手指划过去两边就会卷起来，而不是直直地推出一条道。烟本身还是原来的粒子，只是多了这一股风带着它们。
/// 原型里还没有，是这边先做的。
struct Wind: Sendable {
    /// 横着、竖着各分多少格。画面宽 390，一格 16.25；58 格高够最长的手机再多出底下一截（烟是从屏幕底下喷上来的）。
    static let columns = 24
    static let rows = 58
    static let cell = Stage.width / Double(columns)
    /// 风速小到这个数就算停了（一秒挪不到两个点，看不出来）。
    static let calm = 2.0
    /// 风速的上限：手指甩得再快，带起来的风也就这么快。
    static let fastest = 1600.0

    /// 每一格的流速（点每秒），x 往右、y 往下。
    private var u: [Double]
    private var v: [Double]
    /// 最快的那一格有多快。全都停了就不用算了。
    private(set) var peak = 0.0

    init() {
        let count = Self.columns * Self.rows
        u = [Double](repeating: 0, count: count)
        v = [Double](repeating: 0, count: count)
    }

    /// 一点风都没有：不用算，烟也不用来问。
    var isCalm: Bool {
        peak < Self.calm
    }

    // MARK: - 推一把

    /// 手指（或者别的什么）在 seconds 秒里从 a 划到 b：路过的地方的空气被带着走。
    /// radius 是手指周围多远的空气跟着动，grip 是带得多紧（0...1，1 是完全跟上手指的速度）。
    mutating func sweep(from a: Vec, to b: Vec, seconds: Double, radius: Double, grip: Double) {
        guard seconds > 0, radius > 0, grip > 0 else { return }
        var speedX: Double = (b.x - a.x) / seconds, speedY: Double = (b.y - a.y) / seconds
        let speed: Double = (speedX * speedX + speedY * speedY).squareRoot()
        // 没怎么动：不算搅
        guard speed > 12 else { return }
        if speed > Self.fastest {
            speedX *= Self.fastest / speed
            speedY *= Self.fastest / speed
        }
        let lowX: Double = min(a.x, b.x) - radius, highX: Double = max(a.x, b.x) + radius
        let lowY: Double = min(a.y, b.y) - radius, highY: Double = max(a.y, b.y) + radius
        let spanX: Double = b.x - a.x, spanY: Double = b.y - a.y
        let lengthSquared: Double = spanX * spanX + spanY * spanY
        for row in Self.span(lowY, highY, limit: Self.rows) {
            let y: Double = (Double(row) + 0.5) * Self.cell
            for column in Self.span(lowX, highX, limit: Self.columns) {
                let x: Double = (Double(column) + 0.5) * Self.cell
                // 这一格离手指划过的那条线有多远
                var along = 0.0
                if lengthSquared > 0 {
                    along = Noise.clamp(((x - a.x) * spanX + (y - a.y) * spanY) / lengthSquared, 0, 1)
                }
                let offX: Double = x - (a.x + spanX * along), offY: Double = y - (a.y + spanY * along)
                let distance: Double = (offX * offX + offY * offY).squareRoot()
                guard distance < radius else { continue }
                let near: Double = 1 - Noise.smooth(0, radius, distance)
                let pull: Double = min(1, grip * near)
                let index = row * Self.columns + column
                u[index] += (speedX - u[index]) * pull
                v[index] += (speedY - v[index]) * pull
            }
        }
        peak = max(peak, min(speed, Self.fastest) * min(1, grip))
    }

    /// 一股气从 origin 朝 direction（长度是 1）喷出去 seconds 秒：喷口那里风速是 speed，越远越慢，
    /// 到 reach 那么远就没劲了；喷出去的气越走越散（spread 是每走一个点往两边散多少）。吹气、吐烟用。
    mutating func jet(from origin: Vec, direction: Vec, speed: Double, reach: Double, width: Double,
                      spread: Double, seconds: Double) {
        guard seconds > 0, speed > 0, reach > 0 else { return }
        let far = Vec(x: origin.x + direction.x * reach, y: origin.y + direction.y * reach)
        let widest: Double = width + reach * spread
        let lowX: Double = min(origin.x, far.x) - widest, highX: Double = max(origin.x, far.x) + widest
        let lowY: Double = min(origin.y, far.y) - widest, highY: Double = max(origin.y, far.y) + widest
        // 风不是一下子就有的：一秒里大概追上八成
        let catchUp: Double = 1 - exp(-8 * seconds)
        for row in Self.span(lowY, highY, limit: Self.rows) {
            let y: Double = (Double(row) + 0.5) * Self.cell
            for column in Self.span(lowX, highX, limit: Self.columns) {
                let x: Double = (Double(column) + 0.5) * Self.cell
                let along: Double = (x - origin.x) * direction.x + (y - origin.y) * direction.y
                guard along > 0, along < reach else { continue }
                let across: Double = abs((x - origin.x) * direction.y - (y - origin.y) * direction.x)
                let half: Double = width + along * spread
                guard across < half else { continue }
                let middle: Double = 1 - Noise.smooth(0, half, across)
                let fresh: Double = 1 - along / reach
                let wanted: Double = speed * fresh * middle
                let index = row * Self.columns + column
                // 只往快里推：已经比这股气快的地方不拖慢它
                let now: Double = u[index] * direction.x + v[index] * direction.y
                guard wanted > now else { continue }
                let push: Double = (wanted - now) * catchUp
                u[index] += direction.x * push
                v[index] += direction.y * push
            }
        }
        peak = max(peak, min(speed, Self.fastest))
    }

    /// 从 low 到 high 盖住哪几格（出了画面的不算）。
    private static func span(_ low: Double, _ high: Double, limit: Int) -> Range<Int> {
        let first = max(0, Int((low / cell).rounded(.down)))
        let last = min(limit - 1, Int((high / cell).rounded(.down)))
        return first <= last ? first..<(last + 1) : 0..<0
    }

    // MARK: - 问风

    /// p 这个地方的风速（点每秒）。出了格子的按最边上那一格算。
    func velocity(at p: Vec) -> Vec {
        guard !isCalm else { return Vec(x: 0, y: 0) }
        let gx: Double = Noise.clamp(p.x / Self.cell - 0.5, 0, Double(Self.columns - 1))
        let gy: Double = Noise.clamp(p.y / Self.cell - 0.5, 0, Double(Self.rows - 1))
        let column = min(Self.columns - 2, Int(gx)), row = min(Self.rows - 2, Int(gy))
        let fx: Double = gx - Double(column), fy: Double = gy - Double(row)
        let index = row * Self.columns + column
        let below = index + Self.columns
        let topX: Double = Noise.lerp(u[index], u[index + 1], fx)
        let bottomX: Double = Noise.lerp(u[below], u[below + 1], fx)
        let topY: Double = Noise.lerp(v[index], v[index + 1], fx)
        let bottomY: Double = Noise.lerp(v[below], v[below + 1], fx)
        return Vec(x: Noise.lerp(topX, bottomX, fy), y: Noise.lerp(topY, bottomY, fy))
    }

    // MARK: - 每帧更新

    /// 过了 dt 秒：风带着自己往前走、慢慢平息（settle 秒大概剩三成多），再把往一处挤的那部分去掉。
    mutating func update(seconds dt: Double, settle: Double) {
        guard dt > 0, !isCalm else {
            if peak > 0, isCalm {
                clear()
            }
            return
        }
        advect(seconds: dt)
        let keep: Double = exp(-dt / max(settle, 0.05))
        for index in u.indices {
            u[index] *= keep
            v[index] *= keep
        }
        project()
        var fastest = 0.0
        for index in u.indices {
            let speed: Double = u[index] * u[index] + v[index] * v[index]
            if speed > fastest {
                fastest = speed
            }
        }
        peak = fastest.squareRoot()
        // 算飞了（不该发生）：清掉重来，别让烟飞得满屏都是
        if !peak.isFinite || peak > Self.fastest * 4 {
            clear()
        }
    }

    private mutating func clear() {
        for index in u.indices {
            u[index] = 0
            v[index] = 0
        }
        peak = 0
    }

    /// 平流：每一格现在的流速，是从它上游那个地方带过来的。
    private mutating func advect(seconds dt: Double) {
        let columns = Self.columns, rows = Self.rows
        let oldU = u, oldV = v
        let scale: Double = dt / Self.cell
        for row in 0..<rows {
            for column in 0..<columns {
                let index = row * columns + column
                // 往回找：dt 秒以前这团空气在哪（按格子算）
                let fromX: Double = Noise.clamp(Double(column) - oldU[index] * scale, 0, Double(columns - 1))
                let fromY: Double = Noise.clamp(Double(row) - oldV[index] * scale, 0, Double(rows - 1))
                let left = min(columns - 2, Int(fromX)), top = min(rows - 2, Int(fromY))
                let fx: Double = fromX - Double(left), fy: Double = fromY - Double(top)
                let a = top * columns + left
                let b = a + columns
                let upperU: Double = Noise.lerp(oldU[a], oldU[a + 1], fx)
                let lowerU: Double = Noise.lerp(oldU[b], oldU[b + 1], fx)
                let upperV: Double = Noise.lerp(oldV[a], oldV[a + 1], fx)
                let lowerV: Double = Noise.lerp(oldV[b], oldV[b + 1], fx)
                u[index] = Noise.lerp(upperU, lowerU, fy)
                v[index] = Noise.lerp(upperV, lowerV, fy)
            }
        }
    }

    /// 投影：算出哪里的空气在往一处挤（或者往外散），反着推回去。画面四边是敞开的，风可以吹出去。
    private mutating func project() {
        let columns = Self.columns, rows = Self.rows
        let count = columns * rows
        var squeeze = [Double](repeating: 0, count: count)
        var pressure = [Double](repeating: 0, count: count)
        for row in 0..<rows {
            for column in 0..<columns {
                let index = row * columns + column
                let right: Double = column + 1 < columns ? u[index + 1] : u[index]
                let left: Double = column > 0 ? u[index - 1] : u[index]
                let down: Double = row + 1 < rows ? v[index + columns] : v[index]
                let up: Double = row > 0 ? v[index - columns] : v[index]
                squeeze[index] = -0.5 * (right - left + down - up)
            }
        }
        // 一遍一遍地把每格的压力凑成四邻的平均（画面外面的压力当 0）。二十遍够用了，不用解得很准
        for _ in 0..<20 {
            for row in 0..<rows {
                for column in 0..<columns {
                    let index = row * columns + column
                    let right: Double = column + 1 < columns ? pressure[index + 1] : 0
                    let left: Double = column > 0 ? pressure[index - 1] : 0
                    let down: Double = row + 1 < rows ? pressure[index + columns] : 0
                    let up: Double = row > 0 ? pressure[index - columns] : 0
                    pressure[index] = (squeeze[index] + right + left + down + up) / 4
                }
            }
        }
        for row in 0..<rows {
            for column in 0..<columns {
                let index = row * columns + column
                let right: Double = column + 1 < columns ? pressure[index + 1] : 0
                let left: Double = column > 0 ? pressure[index - 1] : 0
                let down: Double = row + 1 < rows ? pressure[index + columns] : 0
                let up: Double = row > 0 ? pressure[index - columns] : 0
                u[index] -= 0.5 * (right - left)
                v[index] -= 0.5 * (down - up)
            }
        }
    }

    /// 整张格子里，空气往一处挤（或者往外散）得有多厉害：每格的进出差的平方加起来。测试用。
    var squeezing: Double {
        let columns = Self.columns, rows = Self.rows
        var total = 0.0
        for row in 1..<(rows - 1) {
            for column in 1..<(columns - 1) {
                let index = row * columns + column
                let across: Double = u[index + 1] - u[index - 1]
                let along: Double = v[index + columns] - v[index - columns]
                total += (across + along) * (across + along)
            }
        }
        return total
    }
}

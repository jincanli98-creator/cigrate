// 把「你的窗」在城里的位置写成 App 里的一张表：core/Sources/CigrateCore/MyWindows.swift。
// 记录页、小组件不用把整座城长出来，照这张表就知道第几扇在哪。用法（在仓库根上）：
//   node prototype/close/windows.js          写表
//   node prototype/close/windows.js numbers  打印一串数，给 core 的 TownTests 对
'use strict';
const fs = require('fs'), path = require('path'), here = __dirname;
globalThis.window = globalThis;
for (const f of ['smoke.js', 'town.js']) (0, eval)(fs.readFileSync(path.join(here, f), 'utf8'));
const t = window.makeTown(), sum = (a, f) => a.reduce((s, q) => s + f(q), 0), fix = (v, n = 3) => +v.toFixed(n);
if (process.argv[2] === 'numbers') {
  const r = window.K.rng(7);
  console.log(JSON.stringify({ dice: [r(), r(), r()], tris: t.tris.length / 8, trisSum: sum([...t.tris], (v) => v), vis: t.vis.length, visX: sum(t.vis, (s) => s.x), visE: sum(t.vis, (s) => s.e), streaks: t.streaks.length, streakY: sum(t.streaks, (s) => s[1]), wet: t.wet.length, points: t.points.length, pointsF: sum(t.points, (p) => p.f), pointsK: sum(t.points, (p) => p.k), beacons: t.beacons.length, beaconsX: sum(t.beacons, (b) => b.x), mine: t.mine.length, mineX: sum(t.mine, (m) => m.x), mineY: sum(t.mine, (m) => m.y), star: t.star, depth: sum([...t.depth].filter((v) => v < 1e8), (v) => v) }, null, 1));
} else {
  const rows = t.mine.map((m) => '        ' + [m.x, m.y, m.w, m.h].map((v) => fix(v)).join(', ') + ',').join('\n');
  fs.writeFileSync(path.join(here, '../../core/Sources/CigrateCore/MyWindows.swift'), `import Foundation

/// 「你的窗」：每忍住一次，窗外那座城里就有一扇窗专门为这一次亮起来。第 n 次忍住（从 0 数）亮第 n 扇。
/// 这张表是从小样里长出来的（node prototype/close/windows.js 生成，别手改）：跟 Town.mine 是同一批窗，
/// 记录页、小组件不用把整座城长出来，照它就知道第几扇在哪。TownTests 对着看两边一不一样。
/// 动了城的长法，以前点亮的窗会换地方；要动先想清楚。
enum MyWindows {
    static let count = ${t.mine.length}

    /// 一扇窗：正中在画面上哪儿（x 从画面正中算起，y 从上往下，画面高 844）、多宽、多高。
    struct Spot: Equatable, Sendable {
        let x: Double
        let y: Double
        let w: Double
        let h: Double
    }

    static let all: [Spot] = (0..<count).map { i in
        Spot(x: table[i * 4], y: table[i * 4 + 1], w: table[i * 4 + 2], h: table[i * 4 + 3])
    }

    private static let table: [Double] = [
${rows}
    ]
}
`);
  console.log('写好了', t.mine.length, '扇');
}

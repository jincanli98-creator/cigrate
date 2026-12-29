// 一座夜里的城：一条江从中间流过去，楼照真的透视摆，灯各有各的亮。只算出「画什么」，画在显卡上做。
// 掷的随机数一个都不能多、不能少：同一颗种子，网页和 App 里长出来的是同一座城，「你的窗」才对得上。
'use strict';
window.makeTown = () => {
  const { clamp, mix, rng, TAU, F, H } = window.K;
  const CW = 620, HOR = 392, CAM = 132;                       // 这幅画多宽、地平线在哪、我们在多高的地方（米）
  const px = (x, z) => x / z * F, py = (y, z) => HOR + (CAM - y) / z * F;
  const BANK = 44, river = (z) => (1250 - z) * .022 - Math.max(0, z - 1250) ** 2 * .00016;   // 江有多宽（一半）、江心在哪：近处偏右，远处往左拐
  const WARM = [[1, .42, .11], [1, .50, .17], [1, .58, .25], [1, .70, .40]], COOL = [[.95, .93, .86], [.74, .90, 1], [.42, .62, 1]];
  const SIGN = [[.06, .62, .72], [1, .34, .05], [.26, .40, 1], [1, .44, .10], [.95, .88, .74]];
  const r = rng(20261229), bell = () => Math.sqrt(-2 * Math.log(1 - r())) * Math.cos(TAU * r());
  const add = (a, b) => [a[0] + b[0], a[1] + b[1], a[2] + b[2]], mul = (a, k) => a.map((v) => v * k);
  const depth = new Float32Array(CW * H).fill(1e9), small = [], streaks = [], wet = [], points = [], beacons = [], boxes = [], tris = [];
  const HUBS = [[-128, 880, 46, 210, 1], [178, 1240, 62, 250, 1.12], [-560, 2500, 190, 420, .95], [430, 2900, 260, 500, .85]];
  const hub = (x, z) => HUBS.reduce((m, [a, b, s, t, k]) => Math.max(m, k * Math.exp(-((x - a) ** 2) / (2 * s * s) - ((z - b) ** 2) / (2 * t * t))), 0);
  // 一块四边形：四个角 [x, y, 多远, 颜色]，kind 0 墙、1 楼顶、2 江（挖空）、3 地面
  const quad = (kind, a, b, c, d) => { for (const p of [a, b, c, a, c, d]) tris.push(p[0], p[1], p[2], kind, p[3][0], p[3][1], p[3][2], 0); };
  const sg = (v) => (v <= .0031308 ? v * 12.92 : 1.055 * v ** (1 / 2.4) - .055), lg = (v) => (v <= .04045 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4), half = (a, b) => a.map((v, i) => lg((sg(v) + sg(b[i])) / 2));
  // 地面：天边亮一点，越近越黑
  const G0 = [.030, .025, .033], G1 = [.022, .016, .015], G2 = [.007, .0055, .005], yg = HOR + (H - HOR) * .12, X = CW / 2;
  quad(3, [-X, HOR, 0, G0], [X, HOR, 0, G0], [X, yg, 60, G1], [-X, yg, 60, G1]); quad(3, [-X, yg, 60, G1], [X, yg, 60, G1], [X, H, 400, G2], [-X, H, 400, G2]);
  const zs = []; for (let z = 225; z < 7000; z *= 1.03) zs.push(z);
  for (let i = 0; i + 1 < zs.length; i++) { const z = zs[i], y = zs[i + 1], o = [0, 0, 0]; quad(2, [px(river(z) - BANK, z), py(0, z), z, o], [px(river(z) + BANK, z), py(0, z), z, o], [px(river(y) + BANK, y), py(0, y), y, o], [px(river(y) - BANK, y), py(0, y), y, o]); }
  const rows = [];
  for (let z = 204; z < 6400;) {
    const st = z < 1700 ? 58 : 58 + (z - 1700) * .035, road = z < 1700 ? 17 : 14, n = Math.ceil((.36 * z + 60) / st); rows.push([z, st]);
    for (const s of [-1, 1]) for (let i = 0; i <= n; i++) {
      if (r() < .06) continue;
      const parts = z < 1700 && r() < .5 ? 2 : 1, x0 = river(z + st / 2) + s * (BANK + 20 + i * st), w = st - road;
      for (let k = 0; k < parts; k++) {
        const e0 = x0 + s * (w * k / parts + 1 + r() * 2), e1 = x0 + s * (w * (k + 1) / parts - 1 - r() * 2), a = Math.min(e0, e1), b = Math.max(e0, e1), t = hub((a + b) / 2, z);
        const h = 9 + 34 * r() * r() + t * (34 + 185 * r() ** 1.25) + (r() < .05 && z > 700 ? 45 * r() : 0), dz = w * (.6 + .4 * r()), k3 = r();
        boxes.push({ a, b, z0: z + (w - dz) * r(), dz, h, tone: .5 + .8 * r(), kind: t > .35 ? (k3 < .5 ? 1 : k3 < .85 ? 0 : 2) : (k3 < .12 ? 1 : k3 < .8 ? 0 : 2) });
      }
    }
    z += st;
  }
  const BZ = 840, BH = 14; boxes.push({ bridge: true, z0: BZ, a: 0, b: 0 });
  boxes.forEach((b, i) => { b.i = i; }); boxes.sort((p, q) => q.z0 - p.z0 || Math.abs(q.a + q.b) - Math.abs(p.a + p.b) || p.i - q.i);
  const plot = (x, y, z) => { const i = Math.floor(x + CW / 2), j = Math.floor(y); if (i >= 0 && i < CW && j >= 0 && j < H) depth[j * CW + i] = z; };
  const seen = (x, y, z) => { const i = Math.floor(x + CW / 2), j = Math.floor(y); return i >= 0 && i < CW && j >= 0 && j < H && depth[j * CW + i] > z - 4; };
  // 一面墙：顶上是夜色，底下被街上的灯照着，暖的
  const wall = (k, x0, zA, x1, zB, h) => {
    const top = [.0036 * k, .0044 * k, .0074 * k], mid = add(top, [.0026, .0015, .0007]), low = add(top, [.024, .0125, .0045]), m2 = half(mid, low), up = clamp(24 / h);
    let last = 0; for (const [u, ca, cb] of [[1 - up, top, mid], [1 - up / 2, mid, m2], [1, m2, low]]) { if (u - last < 1e-3) continue; const y0 = h * (1 - last), y1 = h * (1 - u); quad(0, [px(x0, zA), py(y0, zA), zA, ca], [px(x1, zB), py(y0, zB), zB, ca], [px(x1, zB), py(y1, zB), zB, cb], [px(x0, zA), py(y1, zA), zA, cb]); last = u; }
  };
  for (const b of boxes) {
    if (b.bridge) {
      const a = river(BZ) - BANK - 12, e = river(BZ) + BANK + 12, pr = [.010, .009, .010], dk = [.050, .030, .014], sd = [.013, .010, .010], q = (x, y, z, c) => [px(x, z), py(y, z), z, c];
      for (const D of [-24, 24]) quad(0, q(river(BZ) + D - 1.6, BH, BZ, pr), q(river(BZ) + D + 1.6, BH, BZ, pr), q(river(BZ) + D + 1.6, 0, BZ, pr), q(river(BZ) + D - 1.6, 0, BZ, pr));
      quad(0, q(a, BH, BZ, dk), q(e, BH, BZ, dk), q(e, BH, BZ + 16, dk), q(a, BH, BZ + 16, dk)); quad(0, q(a, BH, BZ, sd), q(e, BH, BZ, sd), q(e, BH - 3, BZ, sd), q(a, BH - 3, BZ, sd));
      continue;
    }
    const { a, z0, h } = b, z1 = z0 + b.dz, L = px(a, z0), Rr = px(b.b, z0), Tt = py(h, z0), B = py(0, z0), xs = a > 0 ? a : b.b < 0 ? b.b : null, q = (x, y, z, c) => [px(x, z), py(y, z), z, c];
    if (h < CAM) {
      const t1 = py(h, z1), c = [.0021 * b.tone, .0025 * b.tone, .0040 * b.tone]; quad(1, q(a, h, z0, c), q(b.b, h, z0, c), q(b.b, h, z1, c), q(a, h, z1, c));
      if (z0 < 1100) for (let i = 0; i < 3; i++) { const x = mix(a, b.b, .15 + .6 * r()), Z = mix(z0, z1, .2 + .5 * r()), w = 2 + 4 * r(), u = 1.5 + 2.5 * r(), k = [.0040 * b.tone, .0044 * b.tone, .0064 * b.tone]; quad(0, q(x, h + u, Z, k), q(x + w, h + u, Z, k), q(x + w, h, Z, k), q(x, h, Z, k)); }
      for (let y = t1; y <= Tt; y++) { const z = (CAM - h) * F / (y - HOR); for (let x = px(a, z); x <= px(b.b, z); x++) plot(x, y, z); }
    }
    if (xs !== null) {
      const X0 = px(xs, z0), X1 = px(xs, z1); wall(b.tone * 1.6, xs, z0, xs, z1, h);
      for (let x = Math.min(X0, X1); x <= Math.max(X0, X1); x++) { const z = clamp(xs * F / (x || 1e-3), z0, z1); for (let y = py(h, z); y <= py(0, z); y++) plot(x, y, z); }
    }
    wall(b.tone, a, z0, b.b, z0, h);
    for (let y = Tt; y <= B; y++) for (let x = L; x <= Rr; x++) plot(x, y, z0);
    if (h > 160 && z0 < 3200) beacons.push({ x: px((a + b.b) / 2, z0), y: Tt - 2, z: z0, t: r() * 3 });
    // 窗：住家是一扇一扇散着的暖色，写字楼整层整层亮；近处的楼连没亮的窗也看得见
    const nf = Math.floor((h - 5) / 3.5), few = z0 > 2600 ? 3 : 1, p = (b.kind === 2 ? .035 : b.kind === 1 ? .03 : .08 + .2 * r()) / few * (z0 < 620 ? 1.5 : 1);
    const faces = [{ n: Math.floor((b.b - a - 1.6) / 3.1), at: (i, m) => [mix(a + .8, b.b - .8, (i + .5) / m), z0], w: 1.5 / z0 * F }];
    if (xs !== null) faces.push({ n: Math.floor((b.dz - 1.6) / 3.1), at: (i, m) => [xs, mix(z0 + .8, z1 - .8, (i + .5) / m)], w: Math.abs(xs) * 1.5 / (z0 * z0) * F });
    const oc = COOL[r() < .55 ? 0 : 1], ow = WARM[3];
    for (const f of faces) for (let j = 0; j < nf; j++) {
      const office = b.kind === 1 && r() < .32, tint = r() < .6 ? oc : ow, dim = .30 + .45 * r();
      for (let i = 0; i < f.n; i++) {
        const [x, Z] = f.at(i, f.n), y = py(5 + j * 3.5 + 1.4, Z), hh = 1.75 / Z * F;
        if (!(office ? r() < .82 / few : r() < p)) { if (Z < 950 && f.w > .5) { const v = .02 + .07 * r() * r(); small.push({ x: px(x, Z), y, z: Z, w: f.w, h: hh, c: [.045, .055, .150], e: v, soft: 0, dark: true }); } continue; }
        const e = office ? dim * (.8 + .4 * r()) : .42 * Math.exp(.75 * bell());
        const c = office ? tint : r() < .92 ? WARM[Math.floor(r() * 4)] : COOL[Math.floor(r() * 3)];
        small.push({ x: px(x, Z), y, z: Z, w: f.w, h: hh, c, e: e * few, soft: 0, win: Z < 1500, home: !office, X: x, Y: 5 + j * 3.5 });
      }
    }
    // 沿江的店面：一楼一格一格亮着；矮楼顶上有的拉着几串灯
    if (xs !== null && Math.abs(xs - river(z0)) < BANK + 27 && z0 < 2400) for (let Z = z0 + 3; Z < z1 - 2; Z += 6.5) if (r() < .66) { const c = r() < .72 ? WARM[1 + Math.floor(r() * 3)] : r() < .6 ? COOL[0] : SIGN[Math.floor(r() * 3)]; small.push({ x: px(xs, Z), y: py(2.4, Z), z: Z - 3, w: Math.abs(xs) * 5.2 / (Z * Z) * F, h: 3.4 / Z * F, c, e: .5 + 1.1 * r(), soft: 0 }); }
    if (h < 62 && z0 < 900 && r() < .24) for (let i = 0, n = 5 + Math.floor(r() * 5), Z = mix(z0, z1, .15 + .6 * r()); i < n; i++) small.push({ x: px(mix(a + 1.5, b.b - 1.5, i / (n - 1)), Z), y: py(h + 2.6 - 1.1 * Math.sin(i / (n - 1) * Math.PI), Z), z: Z - 6, w: .6 / Z * F, h: .6 / Z * F, c: WARM[2], e: 5, soft: 1 });
    // 高楼顶上一道灯
    if (h > 105 && z0 < 2200 && r() < .62) { const c = SIGN[Math.floor(r() * SIGN.length)], n = Math.floor((b.b - a) / 3.4); for (let i = 0; i <= n; i++) small.push({ x: px(mix(a, b.b, i / n), z0), y: py(h - 2, z0), z: z0, w: 1.3 / z0 * F, h: 2.4 / z0 * F, c, e: 2.6, soft: 0, crown: true, X: mix(a, b.b, i / n), Y: h - 2 }); }
  }
  // 路灯：沿江两排、桥上两排、横街和背街上一盏一盏，地上还有一摊光
  const lamp = [];
  for (let z = 250; z < 5200; z += z < 1700 ? 25 : 60) for (const s of [-1, 1]) lamp.push([river(z) + s * (BANK + 3), 8, z, 'q' + s, 1.15]);
  for (let x = -BANK; x <= BANK; x += 14.6) for (const d of [1, 15]) lamp.push([river(BZ) + x, BH + 7, BZ + d, 'b', 1]);
  for (const [z, st] of rows) { const n = Math.ceil((.36 * z + 60) / 36); for (const s of [-1, 1]) for (let i = 1; i <= n; i++) lamp.push([river(z) + s * (BANK + 6 + i * 36), 9, z - 8, 'x' + Math.round(z), .8]); for (const s of [-1, 1]) for (let i = 1; i * st < .36 * z + 60; i++) lamp.push([river(z) + s * (BANK + 12 + i * st), 9, z + st * .4, 'z' + s * i, .8]); }
  const hue = { 'q-1': [1, .52, .17], q1: [1, .46, .12], b: [1, .60, .26] };
  for (const [x, y, z, k, m] of lamp) {
    const c = hue[k] || (hue[k] = r() < .5 ? [1, .40, .08] : r() < .75 ? [1, .60, .28] : [.95, .93, .86]), x1 = px(x, z), e = m * (.7 + .6 * r());
    small.push({ x: x1, y: py(y, z), z, w: .75 / z * F, h: .75 / z * F, c, e: 8.5 * e, soft: 1, lamp: z < 2600, quay: k[0] === 'q' || k === 'b', X: x, Y: y });
    if (z < 2400 && k !== 'b') { small.push({ x: x1, y: py(0, z), z: z - 3, w: 22 / z * F, h: 22 * CAM / (z * z) * F, c, e: .036 * e, soft: 1, pool: true }); if (z < 1700 && k[0] !== 'q' && seen(x1, py(0, z), z - 3)) wet.push([x1, py(0, z) - 1, Math.max(4.6 / z * F, 1.4), CAM / z * F * .34, ...c.map((v) => v * .30 * e), 1]); }
  }
  for (let i = 0; i < 2200; i++) { const z = 5600 * (1 + 2.2 * r()), x = (r() - .5) * .72 * z; small.push({ x: px(x, z), y: py(14 * r(), z), z: 5000, w: .5, h: .5, c: r() < .8 ? WARM[Math.floor(r() * 4)] : COOL[Math.floor(r() * 2)], e: .8 * Math.exp(.8 * bell()), soft: 0 }); }
  const vis = small.filter((s) => s.x > -CW / 2 && s.x < CW / 2 && s.y > 0 && s.y < H && seen(s.x, s.y, s.z));
  // 江面上的倒影：一盏灯在水里拖成一道，往我们这边淌过来
  for (const s of vis) {
    if (!(s.quay || s.crown || (s.win && s.e > .8 && s.Y > 40)) || s.z > 3600) continue;
    const k = CAM / (CAM + s.Y), zw = s.z * k, xw = s.X * k; if (Math.abs(xw - river(zw)) > BANK - 1) continue;
    const top = HOR + CAM / zw * F, L = CAM / zw * F * (s.quay ? .95 : 1.3), w = Math.max((s.quay ? 5.5 : 5) / zw * F, 1.6);
    streaks.push([s.x, top, w, L, ...s.c.map((v) => v * (s.quay ? .25 : .16) * Math.min(s.e / 8, 1.4) * Math.min(1, .25 + s.z / 1100)), 0]);
    if (s.quay && s.z < 2300) for (let i = 0; i < 2; i++) { const y = top + L * (.05 + .5 * r() * r()); if (points.every((p) => Math.hypot(p.x - s.x, p.y - y) > 9)) points.push({ x: s.x + (r() - .5) * w * .7, y, c: s.c, f: 22 * Math.exp(.5 * bell()), t: r() * 60, k: r(), wet: true }); }
  }
  // 挑一两百盏单独画：虚了以后是一个个光斑。彼此隔开，不然糊成一片
  const pick = (list, n, gap, f) => {
    for (let i = 0, end = n * 14; i < end && n > 0 && list.length; i++) {
      const s = list.splice(Math.floor(r() * list.length), 1)[0], mid = Math.abs(s.x) < 40 && s.y > 405 && s.y < 520 ? 1.7 : 1;
      if (points.some((q) => !q.wet && Math.hypot(q.x - s.x, q.y - s.y) < gap * mid * (.75 + .5 * r()))) continue;
      s.big = true; n--; points.push({ x: s.x, y: s.y, c: s.c, f: f * Math.exp(.55 * bell()) / (mid > 1 ? 1.8 : 1) * clamp((760 / s.z) ** .7, .35, 1.25), t: r() * 50, k: r() });
    }
  };
  pick(vis.filter((s) => s.crown), 11, 17, 74); pick(vis.filter((s) => s.quay && s.z > 520), 26, 16, 64); pick(vis.filter((s) => s.quay && s.z <= 520), 9, 46, 78); pick(vis.filter((s) => s.lamp && !s.quay), 46, 21, 66); pick(vis.filter((s) => s.win && s.e > .5), 60, 19, 48);
  for (const q of points) if (!q.wet && r() < .06) q.c = SIGN[Math.floor(r() * 4)];
  // 你的窗：都是住家。头几扇在左岸半高处，抽完镜头推过去就看得清；往后的散在全城，彼此先隔得远、再慢慢补密
  const home = vis.filter((s) => s.win && s.home && !s.big && s.z > 300 && s.z < 1250 && Math.abs(s.x) < 178 && s.y > 400 && s.y < 590), mine = [], take = (s) => { s.big = true; mine.push({ x: s.x, y: s.y, w: s.w, h: s.h, z: s.z }); };
  home.filter((s) => s.z > 380 && s.z < 900 && s.y > 420 && s.y < 560 && Math.abs(s.x + 118) < 46).sort((p, q) => Math.hypot(p.x + 112, p.y - 480) - Math.hypot(q.x + 112, q.y - 480) || p.z - q.z).slice(0, 9).forEach(take);
  const rest = home.filter((s) => !s.big); for (let i = rest.length - 1; i > 0; i--) { const j = Math.floor(r() * (i + 1)); [rest[i], rest[j]] = [rest[j], rest[i]]; }
  for (const gap of [17, 12, 8, 5.5, 3.6, 2.4]) for (const s of rest) { if (mine.length >= 324) break; if (!s.big && mine.every((m) => Math.hypot(m.x - s.x, m.y - s.y) > gap)) take(s); }
  // 圣诞那几天立在左岸的一棵树
  const tree = [], tz = 560, tx = river(tz) - BANK - 27;
  for (let i = 0; i < 74; i++) { const u = (i + .5) / 74, a = i * 2.39996, w = 8.5 * (1 - u) + .4; tree.push({ x: px(tx + Math.cos(a) * w, tz), y: py(3 + 31 * u, tz) + Math.sin(a) * w * .25, c: [[1, .16, .06], [1, .62, .14], [.10, .75, .22], [.22, .42, 1], [1, .55, .20]][i % 5], t: i * 1.7, front: Math.sin(a) > -.3 }); }
  return { tris: new Float32Array(tris), vis: vis.filter((s) => !s.big), streaks, wet, points, beacons, seen, depth, mine, tree, star: [px(tx, tz), py(36, tz)], BZ, BH, BANK, CAM, HOR, CW, river, px, py, count: [boxes.length, small.length, vis.length, home.length] };
};

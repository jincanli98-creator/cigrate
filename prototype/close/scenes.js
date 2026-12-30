// 窗外：每个地方画什么。灯一盏一盏放进 lamps，黑影和光线一笔一笔放进 ink，天、地、水、云在着色器里。
// 哪一盏在哪，只看现在几点、走了多远，自己不存东西（玻璃上的水和雾除外）。
'use strict';
window.makeScenes = (G, noi) => {
  const { clamp, mix, ss, hash, lerp3, TAU, F, H } = window.K;
  const town = window.makeTown(), { CW, BANK, river, px, py, mine } = town;
  const lamps = G.batch(2400), flakes = G.batch(700), far = G.batch(700), near = G.batch(300), tmp = G.batch(Math.max(town.vis.length, 400));
  const L = (x, y, size, c, f, drag = 0) => { if (f > .05 && Math.abs(x) < G.W / 2 + 60 + drag) lamps.put(x, y, size, drag, c[0], c[1], c[2], f); };
  const pen = (q) => (ax, ay, bx, by, c, a, r0, r1 = r0, soft = 0) => q.put(ax, ay, bx, by, c[0], c[1], c[2], a, r0, r1, soft), I = pen(far), N = pen(near);
  const wave = (x, s = 0) => { const i = Math.floor(x), f = x - i; return mix(hash(i + s * 57.3), hash(i + 1 + s * 57.3), f * f * (3 - 2 * f)); };
  const mul = (c, k) => [c[0] * k, c[1] * k, c[2] * k], wrap = (x, n) => x - Math.floor(x / n) * n;
  const WARM = [[1, .42, .11], [1, .52, .19], [1, .62, .28], [1, .72, .42]], WHITE = [.95, .93, .86], BLUE = [.70, .86, 1], RED = [1, .06, .03], GREEN = [.10, 1, .42];
  const GIFT = [[1, .16, .06], [1, .66, .16], [.10, .85, .26], [.22, .46, 1], [1, .30, .55]];   // 圣诞那几天亮起来的窗
  // ---------- 天色 ----------
  const skyOf = (sc, place) => {
    const wet = place === 'rain' || (sc.raining && !sc.christmas), grey = wet || sc.raining, day = place === 'rain' ? 0 : sc.days, dawn = grey ? 0 : ss(14, 30, day);
    return { dawn, wet, sun: grey ? 0 : ss(27, 30, day), moon: grey ? 0 : ss(5, 7, day) * (1 - .9 * ss(18, 27, day)), cloud: grey ? 1 : day < 7 ? .5 : 0, snow: sc.christmas && place !== 'rain' ? (sc.raining ? 1 : .4) : 0, hz: lerp3([.030, .025, .033], [.40, .19, .135], dawn ** 1.4) };
  };
  // ---------- 城：先照天色画好一幅，再虚三档备着 ----------
  let city = null, pic = null, baked = ''; const wall = G.mesh(town.tris.length);
  function bake(w) {
    const key = [w.dawn, w.sun, w.moon, w.cloud, w.snow, w.wet].join(); if (key === baked) return; baked = key;
    const keep = G.W; G.W = CW;
    if (!city) { pic = G.target(CW * 2, H * 2, 4); city = [G.target(CW * 2, H * 2), G.target(CW, H), G.target(CW, H), G.target(CW, H)]; }
    G.clear(pic); wall.draw('wall', pic, { uDawn: w.dawn, uSnow: w.snow, uHz: w.hz }, '', town.tris); pic.resolve();
    G.pass('base', city[0], { pic, noi, uDawn: w.dawn, uMoon: w.moon, uCloud: w.cloud, uSun: w.sun, uHz: w.hz });
    const lit = 1 - .72 * w.dawn; tmp.reset();
    for (const s of town.vis) { const a = Math.max(s.w, .5), b = Math.max(s.h, .5), e = s.e * (s.w / a) * (s.h / b) * (s.dark ? 1 - w.dawn : lit); tmp.put(s.x, s.y, a, b, s.c[0] * e, s.c[1] * e, s.c[2] * e, s.soft); }
    tmp.draw('small', city[0], {}, 'add');
    tmp.reset(); for (const s of town.streaks) tmp.put(s[0], s[1], s[2], s[3], s[4] * lit, s[5] * lit, s[6] * lit, 0); if (w.wet) for (const s of town.wet) tmp.put(...s);
    tmp.draw('streak', city[0], { pic, noi }, 'add');
    G.pass('disc', city[1], { src: city[0], uR: 4.5, uN: 90 }); G.pass('disc', city[2], { src: city[1], uR: 10, uN: 140 }); G.pass('disc', city[3], { src: city[2], uR: 20, uN: 200 });
    G.W = keep;
  }
  // 会动的灯：沿江路上的车（去的红、来的白）、桥上的车、江里一条慢慢开的船
  const cars = (() => { const r = window.K.rng(5), out = []; for (let i = 0; i < 46; i++) { const s = r() < .5 ? -1 : 1, away = r() < .5; out.push({ s, off: BANK + 9 + (away ? 3 : -3), z: r() * 2338, v: (away ? 1 : -1) * (9 + 8 * r()), away }); } for (let i = 0; i < 7; i++) out.push({ bridge: true, x: r() * 2 * (BANK + 10), v: (r() < .5 ? 1 : -1) * (7 + 5 * r()) }); return out; })();
  function drawTown(v, dst) {
    const w = v.sky, T = v.T, lit = 1 - .80 * w.dawn, W2 = G.W / 2;
    G.pass('bgTown', dst, { b0: city[0], b1: city[1], b2: city[2], b3: city[3], noi, uC: v.coc, uS: v.shift, uT: T, uZ: v.zoom, uG: v.dim, uFlash: v.flash, uBolt: v.bolt, uMine: v.mine });
    for (const p of town.points) {
      const k = p.wet ? 1.7 * Math.max(0, Math.sin(T * (1.6 + p.k * 1.9) + p.t) * Math.sin(T * (2.7 + p.k) + p.t * 2)) : 1 - .18 * (p.k > .7 ? .5 + .5 * Math.sin(T * (1 + p.k * 3) + p.t) : 0);
      if (k > .02) L(p.x, p.y, 1.2, mul(p.c, k), p.f * lit);
    }
    for (const c of cars) {
      const u = c.bridge ? wrap(c.x + c.v * T, 2 * (BANK + 10)) - BANK - 10 : 0, z = c.bridge ? town.BZ + 5 : 262 + wrap(c.z + c.v * T, 2338), X = c.bridge ? river(z) + u : river(z) + c.s * c.off, x = px(X, z), y = py(c.bridge ? town.BH + 1 : .8, z); if (Math.abs(x) > W2 + 30 || !town.seen(x, y, z)) continue;
      const red = c.bridge ? c.v > 0 : c.away; L(x, y, 1, red ? [1, .05, .025] : [1, .74, .46], (red ? 62 : 84) * clamp(620 / z, .16, 1.2) * lit);
    }
    const bz = 300 + wrap(390 - T * 5, 880); for (const [dx, h, c, f] of [[0, 4, [1, .62, .28], 120], [-3, 3, [1, .10, .05], 40], [1, 9, [.9, .95, 1], 60], [0, -5, [1, .58, .24], 34 + 20 * Math.sin(T * 3.1)]]) L(px(river(bz) + 9 + dx, bz), py(h, bz), 1.3, c, f);
    for (const b of town.beacons) { const q = wrap(T + b.t, 2.6), k = ss(0, .2, q) * ss(1.1, .5, q); if (k > .01) L(b.x, b.y, 1.1, [k, .04 * k, .02 * k], 58); }
    // 你的窗：越早亮的越安静，不然几百扇一起亮成一片
    for (let i = 0; i < Math.min(v.lit, mine.length); i++) { const m = mine[i], fresh = i === v.lit - 1, a = 45 * (.40 + .60 * Math.exp(-(v.lit - 1 - i) / 14)), k = fresh ? v.fresh : 0; L(m.x, m.y, -2.6, v.festive && v.festive(i) ? GIFT[i % 5] : [1, .60, .25], a * (fresh ? clamp(v.fresh * 2 + v.shown) : 1) + 290 * k); }
    if (v.sc.christmas) { for (const b of town.tree) L(b.x, b.y, .9, b.c, (b.front ? 34 : 16) * (.6 + .4 * Math.sin(T * 1.6 + b.t))); L(town.star[0], town.star[1], 1.5, [1, .86, .55], 150); }
  }
  // ---------- 高铁：窗外的灯照离得多远一层一层往后退 ----------
  /// 一排按里程摆的灯：第 n 盏在哪由 n 定，车开过去它就过去了。each 收到 (编号的骰子, 画面上的 x, 多远, 里程)
  const line = (D, id, step, z0, z1, each) => {
    const half = (G.W / 2 + 60) * z1 / F; for (let k = Math.floor((D - half) / step), e = Math.ceil((D + half) / step); k <= e; k++) { const n = k * 1.37 + id * 91.7, z = mix(z0, z1, hash(n)), X = (k + hash(n + 5.1)) * step, x = (X - D) * F / z; if (Math.abs(x) < G.W / 2 + 60) each(n, x, z, X); }
  };
  function drawTrain(v, dst) {
    const { T, dist: D, speed: sp } = v, s = v.sight, p = v.sc.progress, hz = 446, eye = 15, city = ss(.74, .97, p), much = .45 + .55 * ss(.0, .8, p);
    const tun = s && s.kind === 'tunnel' ? ss(0, .10, s.t) * ss(s.dur, s.dur - .10, s.t) : 0, water = s && s.kind === 'bridge' ? ss(0, .12, s.t) * ss(s.dur, s.dur - .12, s.t) : 0, day = 1 - tun, y = (h, z) => hz + (eye - h) * F / z;
    G.pass('bgTrain', dst, { noi, uC: v.coc, uT: T, uG: v.dim * day, uD: D, uGlow: .15 + .85 * ss(.15, 1, p), uSnow: v.sc.christmas ? 1 : 0, uWater: water, uS: v.shift }); v.pass = [0, 0, 0];
    const flash = (c, k) => { v.pass = v.pass.map((q, i) => q + c[i] * k); };
    if (day > .02) {
      const g = v.dim * day;
      line(D, 1, 15, 1500, 5200, (n, x, z, X) => { const c = ss(.46, .80, wave(X / 540, 3)) * much + .10 * much; if (hash(n + 2.3) > c * (1 - water * .6)) return; const q = hash(n + 3.7); L(x, y(3 + 7 * hash(n + 8.1), z), 1.1, q < .82 ? WARM[Math.floor(q * 4.8)] : q < .95 ? WHITE : RED, (22 + 46 * hash(n + 4.4) ** 2) * g); });   // 远处的村子
      if (water < .5) {
        line(D, 2, 38, 560, 600, (n, x, z, X) => { const u = wave(X / 860, 7); if (u < .60 - .18 * much) return; L(x, y(9, 575), 1.2, wave(X / 2600, 2) < .5 ? [1, .46, .12] : [.98, .88, .70], (52 + 26 * hash(n + 4.4)) * ss(.60 - .18 * much, .72, u) * g, sp / 575 * F / 110); });   // 一条顺着铁路的公路
        for (const d of [1, -1]) line(D - d * 27 * T, 3 + d, 96, 566, 584, (n, x, z, X) => { if (wave((X + d * 27 * T) / 860, 7) < .64 - .18 * much || hash(n + 2.3) > .7) return; L(x, y(.9, 575), 1, d > 0 ? RED : [1, .90, .74], (d > 0 ? 34 : 62) * g, .8); });
        line(D, 6, 120, 95, 260, (n, x, z, X) => { if (hash(n + 2.3) > .20 + .5 * ss(.45, .7, wave(X / 900, 11))) return; const drag = sp / z * F / 100; L(x, y(4 + 4 * hash(n + 6.6), z), 1.6, hash(n + 3.7) < .75 ? WARM[1] : WHITE, 150 * g, drag); });   // 近一点的院子
        line(D, 7, 520, 38, 60, (n, x, z) => { if (hash(n + 2.3) > .6) return; const c = hash(n + 3.7) < .6 ? [1, .58, .24] : [.86, .93, 1]; L(x, y(7, z), 2.4, c, 420 * g, sp / z * F / 90); flash(c, .85 * Math.exp(-((x / 150) ** 2)) * g); });   // 贴着线路的灯，掠过去照进来一下
      } else {
        line(D, 8, 26, 1050, 1150, (n, x, z) => { if (hash(n + 2.3) > .72) return; const c = hash(n + 3.7) < .7 ? WARM[1] : hash(n + 9.1) < .6 ? WHITE : [.3, .85, .8], f = 60 + 60 * hash(n + 4.4), y0 = y(7, 1100); L(x, y0, 1.2, c, f * g); I(x, y0 + 9, x + 2 * Math.sin(T * 2 + n), y0 + 46 + 40 * hash(n + 6.6), mul(c, .055 * g * f / 90 / (1 + v.coc * .12)), 0, 1.6 + v.coc * .5, 2.6 + v.coc * .5, 2); });
        for (let i = 0; i < 90; i++) { const q = hash(i * 3.3), yy = 456 + 250 * hash(i * 1.9) ** 1.7, z = 15 * F / (yy - hz), x = (wrap(hash(i * 7.7) * 900 - D, 900) - 450) * F / z, k = Math.max(0, Math.sin(T * (2 + 3 * q) + i)) ** 3; L(x, yy, 1, WARM[2], 24 * k * g); }
      }
      if (city > .01) line(D, 9, 13, 2300, 4600, (n, x, z, X) => { const q = Math.floor(X / 74), top = 16 + 120 * hash(q * 3.1 + 4) ** 2 * city; if (hash(n + 2.3) > city * .8) return; L(x, y(4 + (top - 4) * hash(n + 8.1), z), 1.1, hash(n + 3.7) < .7 ? WARM[Math.floor(hash(n + 4.9) * 4)] : hash(n + 4.9) < .8 ? WHITE : BLUE, (26 + 40 * hash(n + 6.1) ** 2) * g); });
    } else for (const k of [0, 1]) { const q = wrap(D + k * 25, 50) / 50, x = G.W / 2 + 120 - q * 1600; if (x > -G.W) { L(x, 212, 3, [1, .82, .56], 300 * v.dim * (1 - v.black * .6), 90); flash([1, .82, .56], .30 * Math.exp(-((x / 190) ** 2))); } }   // 隧道壁上一盏一盏的灯
    if (water > .5) for (let k = 0; k < 3; k++) { const x = (wrap(D * .86 + k * 15, 45) / 45 - .5) * -(G.W + 460), c = [.0016, .0016, .0021]; I(x, -20, x + 120 * (k % 2 ? 1 : -1), 760, c, .62, 11, 11, 26); }   // 桥上的钢梁，一格一格掠过去
    if (s && s.kind === 'passingTrain') {   // 对面来车：一整条亮着的窗，快得连成一片
      const a = ss(.10, .16, s.t) * ss(s.dur - .55, s.dur - .62, s.t); if (a > .01) { const q = wrap(s.t * 6.4 + s.seed, 1), k = a * (q < .10 ? .12 : 1) * (.82 + .18 * Math.sin(s.t * 71)), W = G.W; I(-W, 452, W, 452, [.0060, .0058, .0065], .97 * a, 214, 214, 6); I(-W, 384, W, 384, mul([.20, .165, .12], k * v.dim), 0, 41, 41, 9); for (let i = 0; i < 9; i++) { const yy = 352 + 64 * hash(i * 3.7 + s.seed), w2 = 1.5 + 9 * hash(i * 5.1), b = .10 + .55 * hash(i * 7.9 + Math.floor(s.t * 9) * .7); I(-W, yy, W, yy, mul(hash(i * 2.3) < .75 ? [.92, .76, .54] : [.72, .84, .95], b * k * v.dim), 0, w2, w2, 3 + w2 * .6); } I(-W, 440, W, 440, mul([.10, .085, .06], k), 0, 3, 3, 14); I(-W, 560, W, 560, mul([.030, .034, .045], a), 0, 5, 5, 10); flash([1, .86, .64], .95 * k); }
    }
  }
  // ---------- 高铁的司机位、车尾 ----------
  // 线路正对着眼睛，汇到 (RX, RY) 那一点；眼睛离钢轨三米高。车尾往回看，方向反过来，旁边那条线路在左手边
  const RX = -66, RY = 436, RE = 3.1, at = (X, h, z) => [RX + X * F / z, RY + (RE - h) * F / z];
  /// 按里程摆的东西，从远到近：each 收到 (编号的骰子, 多远, 里程, 第几个)。jit 是在自己那一格里挪开多少
  const along = (D, dir, id, step, z0, z1, jit, each) => { const a = dir > 0 ? D + z0 : D - z1, b = dir > 0 ? D + z1 : D - z0, k0 = Math.floor(a / step) - 1, k1 = Math.ceil(b / step); for (let i = 0; i <= k1 - k0; i++) { const k = dir > 0 ? k1 - i : k0 + i, n = k * 1.37 + id * 91.7, M = (k + jit * hash(n + 5.1)) * step, z = dir * (M - D); if (z >= z0 && z <= z1) each(n, z, M, k); } };
  function drawRails(v, dst) {
    const { T, dist: D, speed: sp } = v, s = v.sight, p = v.sc.progress, lead = v.seat === 'front', dir = lead ? 1 : -1, g = v.dim;
    const own = lead ? -.9 : .35, by = own + 5 * dir, wl = lead ? own - 3.8 : by - 3.7, wr = lead ? by + 3.7 : own + 3.8, mid = (own + by) / 2;
    const city = lead ? ss(.72, .99, p) : 1 - ss(.02, .34, p), much = .45 + .55 * ss(0, .8, p), glow = Math.max(.12 + .5 * ss(.15, 1, p), city);
    const span = (a, b) => lead ? [sp * (a - s.t), sp * (b - s.t)] : [sp * (s.t - b), sp * (s.t - a)];   // 从第 a 秒到第 b 秒经过的那一段，现在在多远
    const tu = s && s.kind === 'tunnel' ? (lead ? span(3.2, s.dur - .5) : span(.1, s.dur - 2.8)) : [0, 0], br = s && s.kind === 'bridge' ? (lead ? span(2.6, s.dur - .4) : span(.3, s.dur - 2.6)) : [0, 0];
    const within = (q, z) => z > q[0] && z < q[1], inside = within(tu, 0), hill = s && s.kind === 'tunnel' ? ss(0, 1.2, s.t) * ss(s.dur, s.dur - .8, s.t) : 0, water = s && s.kind === 'bridge' ? ss(0, 1.6, s.t) * ss(s.dur, s.dur - 1.6, s.t) : 0;
    G.pass('bgRails', dst, { noi, uC: v.coc, uT: T, uG: g, uD: D * dir, uGlow: glow, uSnow: v.sc.christmas ? 1 : 0, uWater: water, uLead: lead ? 1 : 0, uHill: hill, uS: v.shift, uTu: tu, uTr: [own, by, wl, wr] }); v.pass = [0, 0, 0];
    const flash = (c, k) => { v.pass = v.pass.map((q, i) => q + c[i] * k); };
    /// 外头的一盏灯看不看得见：在洞里只看得见洞口那一圈，前面的山挡着后面的
    const seen = (x, y, z) => { const e = inside ? tu[1] : tu[0]; if (!(tu[1] > 0) || z < tu[0]) return true; const [cx, cy] = at(mid, 2.1, e), r = 6.9 * F / e, far = z > tu[1] && Math.hypot(x - cx, y - cy) < 6.9 * F / tu[1]; return inside ? far : far || (RY - y) * e / F + RE > 34 * hill; };
    const lamp = (X, h, z, size, c, f, drag = 0) => { const [x, y] = at(X, h, z); if (seen(x, y, z)) L(x, y, size, c, f * g, drag); };
    along(D, dir, 11, 8, 70, 2900, 1, (n, z, M) => {   // 桥底下的村子
      const side = hash(n + 2.2) < .5 ? -1 : 1, X = side * (18 + 980 * hash(n + 3.3) ** 2), c = ss(.40, .78, wave(M / 420 + side * 9, 3)) * much + .12 * much; if (hash(n + 2.3) > c * (1 - .8 * water)) return;
      const q = hash(n + 3.7); lamp(X, -8 + 5 * hash(n + 8.1), z, 1 + 50 / z, q < .80 ? WARM[Math.floor(q * 4.9)] : q < .95 ? WHITE : RED, 24 + 40 * hash(n + 4.4) ** 2 + 5200 / z, sp * Math.abs(X) * F / (z * z) / 90);
    });
    const RD = dir * -34;   // 一条顺着铁路的公路：路灯一盏一盏排到天边，车一红一白
    if (water < .5) {
      along(D, dir, 12, 40, 60, 1700, 0, (n, z, M) => { const u = wave(M / 900, 7); if (u < .52 - .18 * much) return; lamp(RD, -4, z, 1.1 + 40 / z, wave(M / 2600, 2) < .5 ? [1, .46, .12] : [.98, .88, .70], (40 + 7000 / z) * ss(.52 - .18 * much, .66, u), sp * 34 * F / (z * z) / 90); });
      for (const d of [1, -1]) along(D - dir * d * 27 * T, dir, 13 + d, 70, 60, 1500, .8, (n, z, M) => { if (wave((M + dir * d * 27 * T) / 900, 7) < .56 - .18 * much || hash(n + 2.3) > .6) return; const c = (d > 0) === lead ? RED : [1, .90, .74]; for (const w of [-.8, .8]) lamp(RD + d * 3 * dir + w, -11, z, 1 + 20 / z, c, ((d > 0) === lead ? 22 : 44) + 3000 / z, .8); });
    }
    if (city > .01) for (let i = 0; i < 380; i++) {   // 前面（或者背后）那座城，一栋一栋
      const q = Math.floor(i / 7), z = mix(5600, 1500, city) * (.75 + .6 * hash(q * 1.7)), X = (hash(q * 3.3 + 1) - .5) * 2300, near = Math.exp(-((X / 520) ** 2)), top = 14 + (40 + 190 * near) * hash(q * 3.1 + 4) ** 1.6, h = -8 + top * hash(i * 2.9);
      lamp(X + (hash(i * 7.7) - .5) * 46, h, z, 1.05, hash(i * 3.7) < .7 ? WARM[Math.floor(hash(i * 4.9) * 4)] : hash(i * 4.9) < .8 ? WHITE : BLUE, (24 + 46 * hash(i * 6.1) ** 2) * ss(0, .35, city));
    }
    along(D, dir, 15, 900, 40, 1500, 0, (n, z) => lamp(lead ? wl + 1 : wr - 1, 3.4, z, 1.3 + 20 / z, lead ? GREEN : RED, 90 + 9000 / z));   // 信号灯
    along(D, dir, 16, 25, 7, 520, 0, (n, z) => { if (!within(tu, z)) return; for (const w of [-1, 1]) { const [x, y] = at(mid + w * 6.3, 3.5, z); L(x, y, 1 + 30 / z, [1, .80, .52], Math.min(60 + 5200 / z, 900) * g, sp * 6.3 * F / (z * z) / 110); } flash([1, .80, .52], .20 * Math.exp(-(((z - 9) / 8) ** 2))); });   // 洞壁上的灯
    // 立柱和电线：一根一根过去
    const lit = (z) => lead ? .060 * Math.exp(-z / 62) * ss(8, 26, z) : 0, steel = (z) => [.0018 + lit(z), .0020 + lit(z) * .94, .0027 + lit(z) * .80], put = (a, b, z0, z1, r, soft = 0, k = .97) => { const p0 = at(a[0], a[1], z0), p1 = at(b[0], b[1], z1); if (seen(p0[0], p0[1], z0) && seen(p1[0], p1[1], z1)) I(p0[0], p0[1], p1[0], p1[1], steel((z0 + z1) / 2), k, Math.max(.3, r * F / z0), Math.max(.3, r * F / z1), soft); };
    along(D, dir, 17, 25, 11, 560, 0, (n, z, M, k) => {
      const blur = sp * 5 * F / (z * z) / 130, pole = k % 2 === 0;
      if (within(br, z)) { const hi = 9.2, a = wl - .7, b = wr + .7; put([a, -2], [a, hi], z, z, .26, blur); put([b, -2], [b, hi], z, z, .26, blur); put([a, hi], [b, hi], z, z, .24, blur * .4); put([a, hi - 2.4], [mid, hi], z, z, .12, blur * .4); put([b, hi - 2.4], [mid, hi], z, z, .12, blur * .4); return; }   // 钢桥的门架
      if (!pole || within(tu, z)) return; for (const [X, to] of [[lead ? wl + .5 : wr - .5, own], [lead ? wr - .5 : wl + .5, by]]) { put([X, -.4], [X, 7.7], z, z, .13, blur); put([X, 7.3], [to, 6.75], z, z, .045, blur * .5); put([X, 5.6], [to, 6.5], z, z, .045, blur * .5); put([to - .3, 5.6], [to + .3, 5.6], z, z, .035, blur * .5); }
    });
    for (const [a, h] of [[wl - .7, -1], [wr + .7, -1], [wl - .7, 9.2], [wr + .7, 9.2]]) if (br[1] > 9) { const z0 = Math.max(6, br[0]), z1 = br[1]; put([a, h], [a, h], z0, z1, .24, 1.5); }   // 门架上下两道长梁
    for (const X of [own, by]) {
      const wire = (h0, z0, h1, z1, r) => { const p0 = at(X, h0, z0), p1 = at(X, h1, z1); I(p0[0], p0[1], p1[0], p1[1], [.0022, .0024, .0032], .75, Math.max(.32, r * F / z0), .28); };
      const end = inside ? tu[1] : 700; wire(5.35, 4, 5.35, end, .006);
      along(D, dir, 18, 50, -50, 260, 0, (n, z) => { for (let j = 0; j < 6; j++) { const u = (q) => q / 6, z0 = z + dir * 0 + 50 * u(j), z1 = z + 50 * u(j + 1), sag = (q) => 6.75 - 3.2 * q * (1 - q) * .55; if (z0 > 4) wire(sag(u(j)), z0, sag(u(j + 1)), z1, .005); } });
    }
    if (s && s.kind === 'passingTrain') {   // 对面来车：车头先是远远两盏灯，到跟前一整排窗贴着过去
      const len = 200, nose = lead ? 2 * sp * (1.9 - s.t) : 2 * sp * (s.t - .12), z0 = lead ? nose : nose - len, z1 = lead ? nose + len : nose, X = by - dir * 1.7, a = Math.max(z0, 5), front = lead ? z0 : z1;
      if (z1 > 5) {
        const body = (h, r, c, k, soft = 0, za = a, zb = z1) => { if (zb <= za) return; const p0 = at(X, h, za), p1 = at(X, h, zb); I(p0[0], p0[1], p1[0], p1[1], c, k, r * F / za, r * F / zb, soft); };
        if (a < 400) { body(1.9, 2.0, [.0050, .0051, .0060], .97 * ss(420, 300, a)); body(1.0, .10, [.05, .012, .010], .5); }
        body(2.25, .40, mul([1.05, .88, .62], .55 * g), .6, 1.2, Math.max(z0 + 5, a), z1 - 5);   // 一整排窗
        for (let j = 1; j < 8; j++) { const z = z0 + j * 25; if (z > a && z < 260) { const p0 = at(X, 1.6, z), p1 = at(X, 2.9, z); I(p0[0], p0[1], p1[0], p1[1], [.0050, .0051, .0060], .97, .16 * F / z, .16 * F / z, 1 + 260 / z); } }   // 两节车之间的缝
        if (z0 > 5) {   // 车头（或者车尾）的脸和灯
          const [x, y0] = at(by, 1.3, z0), y1 = at(by, 2.5, z0)[1], r = 1.45 * F / z0; if (z0 < 400) I(x, y0, x, y1, lead ? [.0105, .0108, .0122] : [.0046, .0047, .0056], .97, r, r * .9, .5);
          const eye = (w, h, c, k, q) => { const [ex, ey] = at(by + w, h, z0); I(ex, ey, ex + .1, ey, mul(c, k * g), 0, q * F / z0 + .9, q * F / z0 + .9, .5); const R = 7 + q * 4.5 * F / z0; I(ex, ey, ex + .1, ey, mul(c, .22 * k * g), 0, R * .3, R * .3, R); };
          for (const w of [-.95, .95]) eye(w, 1.05, lead ? [1, .95, .84] : RED, lead ? 3.4 : 1.5, .11); if (lead) eye(0, 3.05, [1, .95, .84], 2.4, .09);
        }
        if (z0 < 9 && z1 > 9) flash([1, .86, .64], .55 * (.72 + .28 * Math.sin(s.t * 41))); else if (lead && z0 > 9) flash([1, .95, .84], .5 * Math.exp(-z0 / 60));
      }
    }
    if (v.sc.christmas && !inside) for (let i = 0; i < 240; i++) { const z = wrap(hash(i * 1.7) * 60 - D * dir, 60) + 3, X = (hash(i * 3.1) - .5) * 26, h = -1 + 12 * hash(i * 5.3), [x, y] = at(X, h, z), [x2, y2] = at(X, h, z + sp / 45); I(x, y, x2, y2, mul([.075, .078, .088], lead ? 2.0 * Math.exp(-z / 26) + .2 : .22), .1, .5 + 9 / z, .4 + 4 / z, .4); }   // 雪迎着车灯扑过来
  }
  // ---------- 飞机 ----------
  /// 雷暴云、极光这一刻多亮：x 在哪，on 有没有，k 闪得多亮，au 极光
  function stormy(v) {
    const s = v.sight, on = s && s.kind === 'storm' ? ss(0, 2.5, s.t) * ss(s.dur, s.dur - 2.5, s.t) : 0, a = s && s.kind === 'aurora' ? ss(0, 5, s.t) * ss(s.dur, s.dur - 5, s.t) : 0; let k = 0, x = 0;
    if (on) { x = -58 + 44 * hash(s.seed) - 24 * s.t / s.dur; const q = Math.floor(s.t * 1.15 + s.seed), u = wrap(s.t * 1.15 + s.seed, 1), one = (c) => Math.exp(-(((u - c) / .035) ** 2)); k = hash(q * 3.3) < .75 ? (one(.2) + .7 * one(.31) + .5 * one(.38)) * (.4 + .6 * hash(q * 1.7)) : 0; if (s.tap >= 0) k = Math.max(k, 1.5 * Math.exp(-s.tap * 5) * (.6 + .4 * Math.sin(s.tap * 60))); }
    return { x, on, k, au: a * (s && s.tap >= 0 ? 1 + 1.3 * Math.exp(-s.tap * 1.5) : 1) };
  }
  function drawPlane(v, dst) {
    const { T, dist: D } = v, s = v.sight, p = v.sc.progress, open = ss(.70, .95, p), g = v.dim, st = stormy(v);
    G.pass('bgPlane', dst, { noi, uC: v.coc, uT: T, uG: g, uD: D, uK: open, uAu: st.au, uS: v.shift, uMo: [62, 215, 9], uSt: [st.x, 452, st.k, st.on] }); v.pass = [0, 0, 0]; if (st.on > .3) v.at = [st.x, 445, 70]; else if (st.au > .3) v.at = [0, 300, 150];
    if (st.on && s.tap >= 0 && s.tap < 1.2) bolt(s.seed * 2.3 + 1, st.x + 4, 414, st.x - 14 + 20 * hash(s.seed + 4), 474, s.tap, g, .62, () => true);
    if (open > .02) for (let i = 0; i < 420; i++) {   // 云开的地方，底下一座城
      const z = 9500 + 46000 * hash(i * 1.7 + .3) ** 1.35, X = wrap(hash(i * 3.1) * 34000 - D, 34000) - 17000, x = X * F / z, y = 452 + 4300 * F / z, road = hash(i * 5.7) < .5 ? Math.round(X / 900) * 900 * F / z : x; if (Math.abs(x) > 150) continue;
      L(road, y, .8, hash(i * 2.9) < .8 ? WARM[Math.floor(hash(i * 4.3) * 4)] : WHITE, 15 * open * g * (.25 + .75 * ss(.35, .7, wave((X + D) / 5200, 4))) * (.7 + .5 * hash(i * 9.1)) * ss(0, 14, y - 456));
    }
    // 机翼：贴着右下角伸出去的一片，翼尖翘着；红灯一直亮，白灯一下一下双闪
    const c = [.0105, .0135, .0215], q = wrap(T, 1.25), blink = Math.exp(-(((q - .1) / .028) ** 2)) + Math.exp(-(((q - .26) / .028) ** 2)), up = mul([.040, .050, .078], .9 + 1.6 * blink * .6), W2 = G.W / 2;
    I(28, 482, W2 + 60, 640, c, 1, 5, 96, .4); I(30, 480, 16, 412, c, 1, 8.5, 3.0, .3); I(40, 478, W2 + 50, 545, up, .45, 1.5, 11, 4); I(70, 500, W2 + 50, 596, [.0040, .0050, .0085], .8, .5, 1.8, .5); I(110, 540, W2 + 50, 672, [.0040, .0050, .0085], .8, .5, 1.8, .5); I(26, 474, 15, 414, mul([.05, .062, .095], 1 + blink), .5, 1.8, 1.0, .8);
    L(15.5, 411, 1.2, RED, 74 * g); L(17, 419, 1.6, [.92, .96, 1], 620 * blink * g); v.pass = mul([.75, .85, 1], blink * .10);
  }
  /// 驾驶舱：云头一排一排迎面过来；快到的时候云散了，底下是城，前面是跑道
  function drawAhead(v, dst) {
    const { T, dist: D } = v, s = v.sight, p = v.sc.progress, open = ss(.80, .92, p), g = v.dim, st = stormy(v);
    G.pass('bgAhead', dst, { noi, uC: v.coc, uT: T, uG: g, uD: D, uK: open, uAu: st.au, uS: v.shift, uMo: [-126, 190, 9], uSt: [st.x, 452, st.k, st.on] }); v.pass = [0, 0, 0]; if (st.on > .3) v.at = [st.x, 445, 70]; else if (st.au > .3) v.at = [0, 300, 150];
    if (st.on && s.tap >= 0 && s.tap < 1.2) bolt(s.seed * 2.3 + 1, st.x + 4, 414, st.x - 14 + 20 * hash(s.seed + 4), 474, s.tap, g, .62, () => true);
    if (open > .01) {
      const low = mix(1900, 430, ss(.86, 1, p)), here = (X, z, up = 0) => [-66 + X * F / z, 452 + (low - up) * F / z], zr = mix(16000, 2300, ss(.86, 1, p) ** .7);
      for (let i = 0; i < 760; i++) {   // 底下的城：一条街一条街迎面过来
        const by = i % 2 ? [4200, 1900] : [15000, 9000], z = wrap(hash(i * 1.7 + .3) * by[0] - D * .45, by[0]) + 900, X0 = (hash(i * 3.1) - .5) * by[1], road = hash(i * 5.7), X = road < .5 ? Math.round(X0 / 310) * 310 : X0, [x, y] = here(X, z); if (Math.abs(X) < 230 && z > zr - 1100 && z < zr + 3600) continue;
        if (y < 700) L(x, y, .9 + 500 / z, hash(i * 2.9) < .76 ? WARM[Math.floor(hash(i * 4.3) * 4)] : hash(i * 4.3) < .7 ? WHITE : BLUE, (18 + 50000 / z) * open * g * (.35 + .65 * hash(i * 9.1)) * ss(by[0] + 900, by[0] * .6, z) * (.35 + .65 * ss(.35, .65, wave((X + 9000) / 1500, 4))));
      }
      for (let i = 0; i < 150; i++) { const z = 14000 + 40000 * hash(i * 2.3) ** 1.6, [x, y] = here((hash(i * 4.7) - .5) * z * .5, z); L(x, y, .7, hash(i * 2.9) < .8 ? WARM[Math.floor(hash(i * 4.3) * 4)] : WHITE, (7 + 9 * hash(i * 9.1)) * open * g * (.3 + .7 * ss(.35, .65, wave(x / 40 + 9, 4)))); }   // 天边那一带
      const on = ss(.86, .92, p) * g; if (on > .01) {   // 跑道：两排白边灯，绿的是入口，进近灯一颗接一颗往前跑
        const k = (z) => Math.min(56 * (2600 / z) ** 1.7, 70); for (let i = 0; i <= 50; i++) for (const w of [-30, 30]) { const z = zr + i * 60, [x, y] = here(w, z); L(x, y, .8, i > 40 ? [1, .62, .22] : [1, .93, .78], k(z) * on); }
        for (let i = 0; i <= 8; i++) { const [x, y] = here(-30 + i * 7.5, zr); L(x, y, .8, GREEN, k(zr) * 1.2 * on); }
        const run = wrap(T * 2, 1); for (let i = 1; i <= 30; i++) { const z = zr - i * 30, bar = i % 5 === 0 ? 5 : 1; if (z < 500) break; for (let j = -bar; j <= bar; j++) { const [x, y] = here(j * 3.4 * (bar > 1 ? 1.5 : 1), z); L(x, y, .8, [1, .95, .84], k(z) * .8 * on); } const q = run - (1 - i / 30); if (q > 0 && q < .12) { const [x, y] = here(0, z); L(x, y, 1.6, [.95, .97, 1], 620 * on); } }
        for (let j = 0; j < 4; j++) { const [x, y] = here(-52 - j * 9, zr + 300); L(x, y, 1, j < 2 ? [1, .96, .90] : RED, k(zr) * 1.6 * on); }
      }
    }
  }
  /// 往下看：路上的车，几处亮的，云里的闪电
  function drawBelow(v, dst) {
    const { T, dist } = v, s = v.sight, p = v.sc.progress, g = v.dim, D = dist / 11.1, st = stormy(v), much = mix(.12, 1, ss(.05, .95, p)), sy = 130 + (s ? s.t * 26 : 0), sx = st.on ? -96 + 60 * hash(s.seed) : 0, thick = (x, y) => 1;
    G.pass('bgBelow', dst, { noi, uC: v.coc, uT: T, uG: g, uD: D, uK: much, uS: v.shift, uSt: [sx, sy, st.k, st.on] }); v.pass = [0, 0, 0]; if (st.on > .3) v.at = [sx, sy, 110];
    if (st.on && s.tap >= 0 && s.tap < 1.2) bolt(s.seed * 2.3 + 1, sx - 40, sy - 60, sx + 46, sy + 66, s.tap, g, .8, () => true);
    for (let r = 0; r < 4; r++) {   // 四条高速，白灯过来、红灯过去
      const cx = (y) => (r - 1.5) * 128 + 60 * Math.sin((y + r * 700) / 410) + 22 * Math.sin((y + r * 91) / 97); for (const d of [1, -1]) for (let i = 0; i < 46; i++) { const go = wrap(hash(i * 3.7 + r * 11 + d) * 960 + d * 2.6 * T + D, 960) - 58, Y = go - D, x = cx(Y) + d * 1.6, q = hash(i * 1.3 + r * 7 + d); if (q > .30 + .55 * much) continue; L(x, go, .7, d > 0 ? RED : [1, .92, .78], (d > 0 ? 9 : 17) * g); }
    }
    for (let i = 0; i < 90; i++) { const y = wrap(hash(i * 2.3) * 1500 + D, 1500) - 60, x = (hash(i * 4.1) - .5) * (G.W + 60), q = hash(i * 6.7); if (y > 860 || hash(i * 8.3) > .2 + .8 * much) continue; L(x, y, 1, q < .6 ? WARM[Math.floor(q * 6)] : q < .9 ? WHITE : [.35, .9, .8], (16 + 60 * hash(i * 9.9) ** 3) * g); }   // 零星几处亮的：油站、球场、工地
    const c = [.0105, .0135, .0215], st2 = wrap(T, 1.25), blink = Math.exp(-(((st2 - .1) / .028) ** 2)) + Math.exp(-(((st2 - .26) / .028) ** 2)), W2 = G.W / 2;   // 机翼的前沿从右上角探出来
    I(W2 + 96, -60, W2 - 92, 236, c, 1, 118, 5, .5); I(W2 - 9, -70, W2 - 97, 232, mul([.050, .062, .096], .8 + 1.1 * blink), .7, 2.6, 1.2, 1); I(W2 + 20, 20, W2 - 66, 188, [.0040, .0050, .0085], .8, .8, .5, .5); L(W2 - 94, 238, 1.3, GREEN, 70 * g); L(W2 - 91, 242, 1.8, [.92, .96, 1], 620 * blink * g); v.pass = mul([.75, .85, 1], blink * .10);
  }
  // ---------- 海边 ----------
  // 荧光海：水一搅就亮，手指划过水面、湿沙也一样，留下一道蓝光，一会儿就灭了。颜色跟着色器里的 lume 一样
  const glows = [], lume = (e) => [.012 * e * e + .13 * e ** 4, .028 * e + .215 * e * e + .40 * e ** 4, .100 * e + .430 * e * e + .36 * e ** 4];
  const stirSea = (x, y, dx, dy) => { if (y < 444) return; glows.push({ x, y, t: 0, w: Math.abs(dx) * .6, e: .55 + .45 * clamp(Math.hypot(dx, dy) / 16), s: hash(x * .37 + y * .11) }); if (glows.length > 48) glows.shift(); };
  function stirred(g, dt) {
    for (const q of glows) {
      q.t += dt; const k = (q.y - 430) / 2.8, e = q.e * ss(0, .06, q.t) * Math.exp(-q.t * 1.7), wide = q.w + k * (.07 + .12 * q.t), r = k * (.030 + .026 * q.t); I(q.x - wide, q.y, q.x + wide, q.y, mul(lume(e), g), 0, r, r, r);
      for (let i = 0; i < 3; i++) L(q.x + (hash(q.s * 91 + i) - .5) * k * (.7 + .3 * q.t), q.y + (hash(q.s * 57 + i) - .5) * k * .24, .6, [.30, .86, 1], 9 * hash(q.s * 33 + i) ** 2 * Math.sqrt(e) * g * (.3 + .7 * Math.sin(q.t * (5 + 4 * i) + i * 2) ** 2));
    }
    while (glows.length && glows[0].t > 3.2) glows.shift();
  }
  function drawSea(v, dst, dt) {
    const { T } = v, g = v.dim, s = v.sight, mo = [-112, 268, 11], grey = v.sky.cloud * .6, w = wrap(T, 11) / 11, wash = w < .42 ? ss(0, .42, w) : 1 - ss(.42, 1, w);
    G.pass('bgSea', dst, { noi, uC: v.coc, uT: T, uG: g, uWash: wash, uCloud: grey, uS: v.shift, uMo: mo, uLh: [-124, 379, TAU * (T - 2) / 6.5] }); v.pass = [0, 0, 0];
    const lh = wrap(T, 6.5) - 2, beam = Math.exp(-((lh / .11) ** 2)) + .5 * Math.exp(-(((lh - .55) / .10) ** 2)); L(-124, 379, 1.2, [1, .92, .74], (30 + 520 * beam) * g);   // 灯塔
    L(46 + 6 * Math.sin(T * .02), 428.5, 1, [1, .86, .60], 44 * g); L(52 + 6 * Math.sin(T * .02), 427.6, .9, RED, 20 * g); L(128, 428.8, 1, WARM[2], 26 * g); L(136, 429, .9, [.5, 1, .7], 14 * g);
    if (s && s.kind === 'boat') {   // 一条小渔船，挂着灯，慢慢开过去
      const x = -110 + 150 * hash(s.seed) + 60 * s.t / s.dur, y = 447 + 1.2 * Math.sin(T * 1.1), a = ss(0, 3, s.t) * ss(s.dur, s.dur - 3, s.t), hi = s.tap >= 0 && s.tap < 1.8 ? (Math.sin(s.tap * 12) > 0 ? 2.2 : .3) : 1, d = [.0030, .0036, .0055];
      I(x - 15, y, x + 14, y - .5, d, .96 * a, 2.6, 3.4); I(x + 12, y - 1, x + 21, y - 5, d, .96 * a, 3, 1); I(x - 7, y - 6, x - 1, y - 6, d, .96 * a, 3.4); I(x + 2, y, x + 2, y - 23, d, .9 * a, .6);
      L(x + 2, y - 23, 1.5, [1, .80, .50], 170 * a * g * hi); L(x - 4, y - 7, 1, WARM[2], 40 * a * g); I(x + 1, y + 6, x + 4 * Math.sin(T * 1.4), y + 48, mul([.11, .080, .045], a * g * hi), 0, 1.6 + v.coc * .4, 4 + v.coc * .5, 3); v.at = [x, y - 10, 40];
    }
    stirred(g, dt);
    // 浪碎开的时候，那片蓝光也照在烟、打火机和烟雾上
    const glow = [1, 2].reduce((a, j) => { const on = w + j - 1.62; return on > 0 ? a + ss(0, .30, on) * Math.exp(-on * .9) * ss(3.05, 2.75, w + j) : a; }, 0) * g; v.light.rim = v.light.rim.map((q, i) => q + [.01, .15, .24][i] * glow); v.light.sky = v.light.sky.map((q, i) => q + [0, .024, .040][i] * glow);
  }
  function drawDark(v, dst) { G.pass('bgDark', dst, { noi, uT: v.T, uG: 1, uFI: v.fire, uE: v.E, uFc: v.fc, uS: v.shift, uFp: v.fp }); v.pass = [0, 0, 0]; }
  // ---------- 窗外的小事 ----------
  // 闪电：先从云里往下探，碰着地了一下子全亮，再闪两下，慢慢暗下去。主干拐来拐去，边上岔出去几条，只有头一下看得清
  /// 一笔折线：两头定好，中间一层一层地往边上拐
  function crook(seed, ax, ay, bx, by, levels, rough) { let p = [[ax, ay], [bx, by]]; for (let n = 0; n < levels; n++) { const q = [p[0]]; for (let i = 1; i < p.length; i++) { const [x0, y0] = p[i - 1], [x1, y1] = p[i], k = (hash(seed + n * 17.3 + i * 5.1) - .5) * rough; q.push([(x0 + x1) / 2 - (y1 - y0) * k, (y0 + y1) / 2 + (x1 - x0) * k * .5], p[i]); } p = q; } return p; }
  /// 过了 t 秒：主干、岔出去的、它跟前的云各亮几成，往下探到几成
  const strokes = (t) => { const q = (a, w) => t < a ? 0 : Math.exp(-(t - a) / w), a = q(.10, .07), b = .85 * q(.24, .05) + .6 * q(.38, .13), lead = t < .10 ? .30 : 0; return { trunk: a + b + lead, limb: a + .22 * b + lead, sky: a + b + .30 * q(.10, .42) + lead * .4, reach: ss(-.02, .10, t) }; };
  /// 画一道：从 (x0,y0) 到 (x1,y1)，一层一层拐出来；open(x,y) 说那一处看不看得见（楼挡着的不画）
  function bolt(seed, x0, y0, x1, y1, t, k, wide, open) {
    const s = strokes(t); if (s.trunk < .02) return s; const all = y1 - y0, path = crook(seed, x0, y0, x1, y1, 5, .46), N = path.length - 1, c = [1.9, 2.0, 2.9];
    const run = (p, from, w0, w1, m) => { const n = p.length - 1; for (let i = 0; i < n; i++) { const [ax, ay] = p[i], [bx, by] = p[i + 1]; if (from + (1 - from) * i / n > s.reach || !open((ax + bx) / 2, (ay + by) / 2)) continue; I(ax, ay, bx, by, mul(c, m * k), clamp(m * k) * .8, mix(w0, w1, i / n) * wide, mix(w0, w1, (i + 1) / n) * wide); } };
    for (let j = 0; j < 5; j++) { const d = (i) => hash(seed * 1.3 + j * 11.7 + i * 3.9), i = Math.round((.10 + .16 * j + .10 * d(1)) * N), [ax, ay] = path[i], u = i / N, side = d(2) < .5 ? -1 : 1, a = side * (.45 + .55 * d(3)), len = all * (.20 + .28 * d(4)) * (1 - .55 * u), limb = crook(seed + j * 7 + 40, ax, ay, ax + Math.sin(a) * len, ay + Math.cos(a) * len, 3, .66); run(limb, u, .52, .16, s.limb * .55);
      if (d(5) < .7) { const h = 2 + Math.floor(d(6) * 4), [hx, hy] = limb[h], a2 = a + side * (.25 + .5 * d(7)), l2 = len * (.34 + .3 * d(8)); run(crook(seed + j * 7 + 60, hx, hy, hx + Math.sin(a2) * l2, hy + Math.cos(a2) * l2, 3, .66), Math.min(u + .1, .9), .32, .10, s.limb * .36); } }
    run(path, 0, 1.05, .62, s.trunk); return s;
  }
  /// 下雨的夜里，隔一阵自己打一道：远近不一，有时候只有云里头亮一下
  function storm(v) {
    v.bolt = [0, 0, 0, 0]; const near = v.sight && v.sight.kind === 'lightning', wild = v.place === 'rain'; let seed, t, far;
    if (near) { seed = v.sight.seed * 3.1 + 2; t = v.sight.t; far = 0; } else { const span = wild ? 11 : 26, n = Math.floor(v.T / span); seed = n * 2.7 + 5; t = v.T - (n + .1 + .7 * hash(seed)) * span; far = .25 + .75 * hash(seed + 9.1); if (t < 0 || t > 1.6 || hash(seed + 4.4) < .15) return; }
    const d = (i) => hash(seed + i * 6.7), x0 = (d(1) - .5) * (G.W - 60) * (near ? .55 : 1), y0 = mix(44, 236, far), x1 = clamp(x0 + (d(2) - .5) * 190 * (1 - .6 * far), 40 - G.W / 2, G.W / 2 - 40), inside = !near && d(3) < .3, k = 1 - .45 * far;
    const s = inside ? strokes(t) : bolt(seed, x0, y0, x1, 391, t, k * v.dim / (1 + v.coc * .10), 1.25 - .6 * far, (x, y) => town.seen(x, y, 2600));
    v.bolt = [x0, y0, x1, s.sky * k * v.dim * (inside ? .8 : 1)]; const c = s.sky * k * (1 - .8 * far); v.gleam = c; v.pass = mul([.55, .60, .95], c * .55);
  }
  /// 猫：从窗台上走过去的一团黑影，虚着，只有毛边上勾着一点光。眼睛映着烟头的亮
  function cat(v, s) {
    const u = s.t / s.dur, walk = u < .24 || u > .78, face = u < .78 ? 1 : -1, x = u < .24 ? mix(-300, -104, u / .24) : u > .78 ? mix(-104, -310, (u - .78) / .22) : -104, up = ss(.24, .29, u) * ss(.78, .74, u), bob = walk ? 2.2 * Math.abs(Math.sin(s.t * 5.2)) : .8 * Math.sin(s.t * 1.6), y = 812 - bob, k = [.0042, .0036, .0040], rim = [.075, .054, .045].map((q, i) => q * (.5 + .9 * v.light.rim[i] / .4)), tail = s.t * 1.3;
    const parts = [], P = (ax, ay, bx, by, r0, r1) => parts.push([x + ax * face, y + ay, x + bx * face, y + by, r0, r1]), hx = mix(100, 26, up), hy = mix(-62, -156, up);
    if (up < 1) P(-66, 0, 62, -12, 46, 40); P(mix(62, 0, up), mix(-12, -14, up), mix(66, 12, up), mix(-14, -86, up), mix(40, 56, up), mix(38, 34, up)); P(mix(70, 14, up), mix(-24, -92, up), hx, hy, 30, 27); P(hx - 5, hy, hx + 10, hy + 3, 28, 22);
    P(hx - 17, hy - 20, hx - 21, hy - 41, 11, 2.2); P(hx + 11, hy - 21, hx + 14, hy - 41, 11, 2.2);
    let tx = mix(-98, -48, up), ty = mix(-8, 26, up), ang = mix(-2.2, -2.9, up); for (let i = 0; i < 6; i++) { const nx = tx + Math.cos(ang) * 22, ny = ty + Math.sin(ang) * 22; P(tx, ty, nx, ny, 9.5 - i * .9, 8.6 - i * .9); tx = nx; ty = ny; ang += mix(.32, .20, up) + .16 * Math.sin(tail + i * .7); }
    for (const [a, b, c, d, r, q] of parts) N(a, b - 2.4, c, d - 2.4, rim, .9, r + .6, q + .6); for (const [a, b, c, d, r, q] of parts) N(a, b, c, d, k, 1, r, q);
    if (v.sc.christmas) { const tx2 = x + (hx - 4) * face, ty2 = y + hy - 26, w = [.075, .070, .066]; N(tx2, ty2, tx2 - 26 * face, ty2 - 30, [.10, .010, .008], 1, 20, 5); N(tx2 - 27 * face, ty2 - 31, tx2 - 27 * face + .1, ty2 - 31, w, 1, 7, 7); N(tx2 - 20 * face, ty2 + 7, tx2 + 20 * face, ty2 + 9, w, 1, 6, 6); }   // 圣诞那几天戴着一顶小红帽，虚着
    const look = s.tap >= 0 ? 1 : up * ss(.38, .42, u) * ss(.74, .70, u), blink = wrap(s.t, 3.7) < .13 ? 0 : 1; if (look * blink > .02) for (const e of [-8.5, 9.5]) N(x + (hx + e) * face, y + hy + 1, x + (hx + e) * face + .1, y + hy + 1, mul([.34, .50, .15], look * blink * (.32 + 1.5 * v.E[2] + v.fire)), 0, 3.0, 3.0, .6); v.at = [x + hx * face, y + hy, 90];
  }
  function sight(v) {
    const s = v.sight; if (!s) return; const { T } = v, u = s.t / s.dur, g = v.dim, tap = s.tap, W2 = G.W / 2;
    const plane = v.place === 'plane', d = (k) => hash(s.seed * 1.7 + k * 13.3);
    if (s.kind === 'shootingStar') {
      const x0 = plane ? -90 + 90 * d(1) : -120 + 190 * d(1), y0 = plane ? 196 + 50 * d(2) : 70 + 110 * d(2), dir = x0 > 0 ? -1 : 1, reach = plane ? 150 : 250, go = (t) => reach * (1 - (1 - clamp(t / 1.15)) ** 1.7), a = go(s.t - .4), b = go(s.t - .66), k = ss(.4, .55, s.t) * ss(2.0, 1.2, s.t) * g * (1 + (tap >= 0 ? 2 * Math.exp(-tap * 3) : 0)), at = (q) => [x0 + dir * q * .90, y0 + q * .43], h = at(a), e = at(b);
      if (k > .01) { I(h[0], h[1], e[0], e[1], mul([1.5, 1.45, 1.35], k / (1 + v.coc * .16)), 0, 1.2, .25, .2); L(h[0], h[1], 1.2, [1, .97, .90], 130 * k); } const tr = ss(.5, .9, s.t) * ss(s.dur, 1.2, s.t) * .06 * g; if (tr > .002) I(x0, y0, h[0], h[1], mul([.8, .9, 1.1], tr), 0, .8, 1.0, 1.4);
      if (tap >= 0) L(h[0], h[1], 1.5, [1, .92, .74], 260 * Math.exp(-tap * 2.4) * g); v.at = [h[0], h[1], 60];
    } else if (s.kind === 'nightFlight') {
      if (v.seat === 'below') { const x = mix(-150, 70, u) + 30 * d(2), y = mix(-30, 880, u), q = wrap(T, 1.3), b = Math.exp(-(((q - .1) / .03) ** 2)) + (tap >= 0 && tap < 1.4 ? 1.4 * Math.max(0, Math.sin(tap * 13)) : 0), c = [.0016, .0018, .0026]; I(x, y - 15, x, y + 15, c, .9, 2.0, 1.6); I(x, y + 1, x - 16, y - 7, c, .9, 1.9, .7); I(x, y + 1, x + 16, y - 7, c, .9, 1.9, .7); I(x, y - 14, x - 6, y - 17, c, .9, 1, .5); I(x, y - 14, x + 6, y - 17, c, .9, 1, .5); L(x + 16, y - 7, 1.2, RED, 80 * g); L(x - 16, y - 7, 1.2, GREEN, 60 * g); L(x, y + 2, 1.4, [1, .95, .88], (26 + 620 * b) * g); v.at = [x, y, 46]; return; }
      const x = plane ? mix(130, -140, u) : mix(W2 + 24, -W2 - 40, u), y = (plane ? 196 + 66 * d(1) : 92 + 96 * d(1)) + 14 * u, q = wrap(T, 1.3), b = Math.exp(-(((q - .1) / .03) ** 2)) + (tap >= 0 && tap < 1.4 ? 1.4 * Math.max(0, Math.sin(tap * 13)) : 0); L(x - 4, y, 1, RED, 42 * g); L(x + 4.5, y - .6, 1, GREEN, 30 * g); L(x, y - .3, 1.1, [1, .95, .88], (16 + 420 * b) * g); v.at = [x, y, 46];
    } else if (s.kind === 'lantern') {
      const x = -118 + 236 * d(1) + 15 * Math.sin(s.t * .35 + d(2) * 6), y = mix(388, 96, u), a = ss(0, 1.5, s.t) * ss(s.dur, s.dur - 3, s.t) * (.86 + .14 * Math.sin(T * 9) * Math.sin(T * 5.3)) * (tap >= 0 ? 1 + 1.6 * Math.exp(-tap * 1.6) : 1) * g; L(x, y, 3.4, [1, .46, .13], 330 * a); L(x, y + 2.6, 1.3, [1, .74, .34], 130 * a); v.at = [x, y, 46];
    } else if (s.kind === 'fireworks') {
      const one = (i, x, y, t0, big) => { const t = s.t - t0; if (t < 0 || t > 2.4) return; const c = GIFT[Math.floor(d(30 + i) * 5)], up2 = clamp(t / .55); if (up2 < 1) { L(x, mix(392, y, up2 ** .7), .9, [1, .8, .5], 40 * g); return; } const q = t - .55, R = big * (1 - Math.exp(-q * 3.1)), k = ss(1.85, .5, q) * g; v.flash = Math.max(v.flash, .22 * Math.exp(-q * 5)); for (let j = 0; j < 46; j++) { const a = j * 2.39996, m = Math.sqrt((j + .5) / 46), tw = q > .9 ? .5 + .5 * Math.sin(T * 24 + j * 9) : 1; L(x + Math.cos(a) * R * m, y + Math.sin(a) * R * m + 13 * q * q, .9, q < .12 ? [1, .95, .85] : lerp3(c, [1, .8, .5], hash(j + i) * .5), 46 * k * tw); } };
      for (let i = 0; i < 3; i++) one(i, -110 + 220 * d(10 + i), 262 + 82 * d(20 + i), i * 2.1, 46 + 22 * d(40 + i)); if (tap >= 0) one(7, s.tapAt[0], s.tapAt[1], s.t - tap, 60); v.at = [0, 310, 170];
    } else if (s.kind === 'birds') {
      const x = mix(-W2 - 50, W2 + 60, u) + (tap >= 0 ? 30 * ss(0, 1, tap) : 0), y = 322 - 44 * d(1) + 8 * Math.sin(u * 4) - (tap >= 0 ? 20 * ss(0, 1.2, tap) : 0), c = [.020, .014, .016]; for (let i = 0; i < 9; i++) { const a = i === 0 ? 0 : (i % 2 ? 1 : -1) * Math.ceil(i / 2), bx = x - Math.abs(a) * 13 - 5 * d(50 + i), by = y + a * 6 + 4 * d(60 + i), f = Math.sin(T * (tap >= 0 ? 14 : 8.5) + i * 1.3) * 4.6, w = 8.6 - .4 * Math.abs(a); I(bx, by, bx - w, by - 1.5 - f, c, .95, 1.3, .5); I(bx, by, bx + w, by - 1.5 - f, c, .95, 1.3, .5); } v.at = [x - 20, y, 60];
    } else if (s.kind === 'cat') cat(v, s);
    else if (s.kind === 'sleigh') {
      // 四头鹿拉着一架雪橇，从月亮前面过去；身后一路碎光，没有月亮的地方也看得见
      const m = plane ? [62, 215] : v.place === 'sea' ? [-112, 268] : v.place === 'train' ? [40, 150] : [112, 96], span = plane ? 170 : W2 + 90, x = mix(-span, span + 40, u), at = (q) => m[1] - (plane ? 52 : 26) * (q - m[0]) / 195 + 3 * Math.sin((q - m[0]) * .034), c = [.0042, .0042, .0056], z = plane ? .72 : 1, ink = (ax, ay, bx, by, r0, r1 = r0, a = .97) => I(ax, ay, bx, by, c, a, r0 * z, r1 * z);
      for (let i = 0; i < 4; i++) { const dx = x - i * 14 * z, y = at(dx), f = Math.sin(T * 9 + i * 1.7) * 2.6 * z; ink(dx - 4 * z, y, dx + 3 * z, y - .6 * z, 1.9, 1.6); ink(dx + 3 * z, y - 1 * z, dx + 6 * z, y - 4.6 * z, 1.1, .9); ink(dx + 6 * z, y - 5 * z, dx + 8.2 * z, y - 4.4 * z, 1.1, .7); ink(dx + 5.6 * z, y - 5.6 * z, dx + 4 * z, y - 10 * z, .5, .3); ink(dx + 5 * z, y - 7.6 * z, dx + 7 * z, y - 10 * z, .4, .25); ink(dx + 3 * z, y + 1 * z, dx + 5 * z + f, y + 6 * z, .7, .4); ink(dx - 3.6 * z, y + 1 * z, dx - 5 * z - f, y + 6 * z, .7, .4); }
      const bx = x - 66 * z, by = at(bx) + 1; ink(x - 46 * z, at(x - 46 * z) - 1, bx + 8 * z, by - 1, .35, .35, .8); ink(bx - 7 * z, by + 1, bx + 6 * z, by + 1, 3.0, 2.4); ink(bx - 8 * z, by - 1, bx - 9 * z, by - 8 * z, 1.6, 1.0); ink(bx - 8 * z, by + 6 * z, bx + 10 * z, by + 6 * z, .55, .5); ink(bx - 1 * z, by - 3 * z, bx - .5 * z, by - 7 * z, 2.6, 1.8); ink(bx - .5 * z, by - 9.5 * z, bx - 2 * z, by - 12.5 * z, 1.5, .6); ink(bx - 5 * z, by - 4 * z, bx - 5 * z, by - 6 * z, 3.2, 2.6);
      const burst = tap >= 0 ? Math.exp(-tap * 1.4) : 0; for (let i = 0; i < 40; i++) { const q = wrap(hash(i * 1.9) + T * .42, 1), sx = bx - 10 * z - q * 92 * z, k = (1 - q) ** 1.6 * (.4 + .6 * Math.abs(Math.sin(T * 7 + i * 4.1))); L(sx, at(sx) + (hash(i * 3.3) - .5) * 14 * q + 9 * q * q, .8, i % 3 ? [1, .78, .40] : [.9, .95, 1], (24 + 90 * burst) * k * g); } v.at = [x - 34 * z, at(x - 34 * z), 62];
    }
  }
  // ---------- 雨、雪 ----------
  function rain(v, n, lean, k) { for (let i = 0; i < n; i++) { const sp = 1150 + 800 * hash(i * 1.1), len = sp * .030, q = v.T * sp / (H + 200) + hash(i * 7.3), x = (hash(i * 13.1 + Math.floor(q) * 3.7) - .5) * (G.W + 160), y = wrap(q, 1) * (H + 200) - 100, a = k * (.35 + .65 * hash(i * 5.9)) / (1 + v.coc * .10); I(x, y, x + lean * len, y + len, mul([.115, .125, .150], a), 0, .35, .55, .1 + v.coc * .10); } }
  function snow(v, n, lean, side = 0) {
    flakes.reset(); const lit = v.light.rim.map((q, i) => (q * .42 + v.light.sky[i] * .55) * v.dim), put = pen(flakes); for (let i = 0; i < n; i++) { const z = hash(i * 2.7), near2 = z > .90, sp = (near2 ? 96 : 24 + 42 * z) * (1 + .3 * hash(i)), span = H + 80, q0 = v.T * sp / span + hash(i * 7.3); let x, y, drag = 0;
      if (side) { const q = v.T * side * (.35 + z) + hash(i * 7.3) * 1200; x = G.W / 2 + 60 - wrap(q, G.W + 120); y = wrap(hash(i * 3.1) * span + v.T * sp * .7, span) - 40; drag = side * (.35 + z) / 70; } else { const c = Math.floor(q0); x = (hash(i * 13.1 + c * 3.7) - .5) * (G.W + 80) + 15 * Math.sin(v.T * .7 + i) + lean * wrap(q0, 1) * 160; y = wrap(q0, 1) * span - 40; }
      const r = near2 ? 2.2 + 2.2 * hash(i * 5.1) : .45 + 1.0 * z * z, k = near2 ? .50 : .55 + .75 * hash(i * 9.7); put(x, y, x + drag + .01, y, mul(lit, k), .10 * k, r, r, near2 ? 2.6 : .25); }
  }
  // ---------- 湿玻璃：水珠自己走，手指擦得开里头的雾 ----------
  const pane = (() => {
    const { rng } = window.K, r = rng(77), drops = [], wipes = G.batch(120), sheet = G.batch(420); let hits = 0, film = null, drp = null, made = 0, isNew = true, rubbed = 0;
    const add = (x, y, s) => { if (drops.length < 330) drops.push({ x, y, r: s, v: 0, goal: 0, wait: .2 + 2.4 * r(), trail: 0, w: r() * TAU, s: r(), long: 1 }); };
    const wipe = (x0, y0, x1, y1, w, wet, fog, a = 1) => wipes.put(x0, y0, x1, y1, w, wet, fog, a);
    return {
      drops, size(R) { if (made === R.made) return; made = R.made; isNew = true; if (film) for (const t of [...film, drp]) t.free(); film = [G.target(G.W * .75, H * .75), G.target(G.W * .75, H * .75)]; drp = G.target(G.W * 1.5, H * 1.5); },
      clear() { drops.length = 0; isNew = true; },
      /// 手指在玻璃里头擦：雾没了，擦下来的水偶尔攒成一颗，自己往下淌出一道
      rub(x0, y0, x1, y1) { wipe(x0, y0, x1, y1, 17, .15, 1); rubbed += Math.hypot(x1 - x0, y1 - y0); if (rubbed > 60) { rubbed = 0; if (r() < .55) { add(x1 + r() * 8 - 4, y1 + 13, 4.3 + .7 * r()); drops[drops.length - 1].inside = true; } } for (let i = drops.length - 1; i >= 0; i--) if (drops[i].r < 2.6 && Math.hypot(drops[i].x - x1, drops[i].y - y1) < 12) drops.splice(i, 1); },
      /// busy：雨多大
      step(dt, busy) {
        if (isNew) for (let i = 0; i < 90 + busy * 5; i++) add((r() - .5) * (G.W + 8), r() * 844, r() > .8 ? 1.8 + 1.6 * r() : .8 + .9 * r());   // 刚打开：雨已经下了一阵了
        hits += busy * dt; for (; hits >= 1; hits--) { const b = r(); add((r() - .5) * (G.W + 8), r() * 760, b > .955 ? 4.3 + 1.7 * r() : b > .62 ? 2.0 + 1.6 * r() : .9 + .9 * r()); }
        for (let i = 0; i < drops.length; i++) { const d = drops[i]; if (d.r <= 4.2) { d.long += (1.05 - d.long) * dt * 3; continue; } d.wait -= dt; if (d.wait < 0) { d.goal = r() < .3 ? 0 : (22 + 44 * r()) * (d.r - 3); d.wait = .25 + .85 * r(); } d.v += (d.goal - d.v) * (1 - Math.exp(-5 * dt)); d.long += (1 + clamp(d.v / 130, 0, .55) - d.long) * dt * 6;
          const x0 = d.x, y0 = d.y; d.y += d.v * dt; d.x += Math.sin(d.y * .05 + d.w) * d.v * dt * .09; if (d.v > 4) { if (d.inside) wipe(x0, y0, d.x, d.y, d.r * .85, 0, .9); else wipe(x0, y0, d.x, d.y, d.r * 1.25, .8, 0); d.trail += d.y - y0; if (d.trail > 9 + d.r * 2) { d.trail = 0; if (!d.inside) add(d.x + r() * 2 - 1, d.y - d.r * 2.2, .7 + .7 * r()); d.r -= d.inside ? .10 : .035; }
            for (let j = drops.length - 1; j >= 0; j--) { const o = drops[j]; if (o !== d && !d.inside && o.r < d.r && Math.abs(o.x - d.x) < d.r + o.r * .6 && Math.abs(o.y - d.y - d.r * .5) < d.r + o.r * .6) { d.r = Math.min(7.8, Math.cbrt(d.r ** 3 + o.r ** 3)); drops.splice(j, 1); if (j < i) i--; } } } }
        for (let i = drops.length - 1; i >= 0; i--) if (drops[i].y > H + 12) drops.splice(i, 1); while (drops.length > 300) { const k = Math.floor(r() * drops.length); if (drops[k].r < 2) drops.splice(k, 1); else break; }
      },
      /// 把水膜往前推一步，水珠画一层
      soak(v, dt, busy, cap, fog) {
        if (isNew) { film.forEach(G.clear); isNew = false; dt = 60; }   // 刚打开：雾也已经起了
        G.pass('film', film[1], { wet: film[0], noi, uDt: dt, uT: v.T, uRain: busy, uCap: cap, uFog: fog, uPuff: dt > 1 ? 0 : v.puff, uPc: [Math.sin(v.T * 1.3) * 24, 318] }); film.reverse();
        wipes.draw('wipe', film[0], {}, 'erase'); wipes.reset(); G.clear(drp); sheet.reset(); for (const d of drops) sheet.put(d.x, d.y, d.r, d.long, d.s); sheet.draw('drop', drp, {}, 'over');
      },
      get wet() { return film[0]; }, get drp() { return drp; },
    };
  })();
  // ---------- 屋里的光：照在烟、打火机、烟雾上 ----------
  function lightOf(v) {
    const w = v.sky, one = { rooftop: [[.42, .29, .21], [.036, .046, .070], [1, 1, 1], [.092, .108, .148]], rain: [[.30, .23, .20], [.026, .033, .050], [.72, .74, .85], [.078, .092, .125]], sea: [[.17, .20, .28], [.062, .076, .108], [.42, .52, .82], [.085, .104, .150]], train: [[.21, .185, .175], [.040, .042, .050], [.50, .50, .55], [.078, .084, .104]], plane: [[.21, .25, .35], [.056, .068, .098], [.45, .56, .86], [.082, .100, .142]], dark: [[.034, .029, .030], [.013, .013, .017], [.13, .12, .14], [.030, .032, .042]] }[v.place];
    let [rim, key, env, sky] = one; if (v.place === 'rooftop') { rim = lerp3(rim, [1.05, .56, .36], w.dawn); key = lerp3(key, [.105, .085, .095], w.dawn); env = lerp3(env, [2.1, 1.35, 1.15], w.dawn); sky = lerp3(sky, [.26, .20, .20], w.dawn); }
    return { rim, key, env, sky, ref: { rooftop: 1, rain: .8, train: 1, plane: .55, sea: 0, dark: 0 }[v.place], gl: [0, 0, 0] };
  }
  /// 近处的框：先画的都算窗外
  const FRAME = { train: { window: 1, front: 3, back: 3 }, plane: { window: 2, front: 4, below: 5 } };
  /// 抽完的时候，远处为这一次亮起来的那盏灯在哪：城里就是你的窗；别处在天边、云底下、对岸
  const HOME = { train: { window: [34, 424], front: [-34, 398], back: [-96, 402] }, plane: { window: [-46, 494], front: [-42, 490], below: [-74, 318] }, sea: { window: [30, 427] }, dark: { window: [22, 372] } };
  const home = (place, seat) => HOME[place] && (HOME[place][seat] || HOME[place].window);
  /// k 亮起来几成。隔着云的那一盏是透上来的一团光（deep 是隔着几成），海上的那一盏拖着一道倒影
  function kindle(v, k) {
    const at = home(v.place, v.seat); if (!at || k < .003) return; const [x, y] = at, p = v.sc.progress, deep = v.place !== 'plane' || v.seat === 'below' ? 0 : 1 - (v.seat === 'front' ? ss(.80, .92, p) : ss(.70, .95, p));
    const c = mul([1, .58, .23], k * (1 + .06 * Math.sin(v.T * 1.9))), glow = (a, r, soft, dx = .1, dy = 0) => { if (a > .004) I(x, y + dy, x + dx, y + dy, mul(c, a), 0, r, r, soft); };
    glow(.20 * deep, 14, 62, 30, 6); glow(.42 * deep, 5, 24, 8, 3); glow(1.1 * deep, 1.5, 8); glow(.15 * (1 - deep), 10, 60); glow(.36 * (1 - deep), 3, 22);
    if (v.place === 'sea') I(x, y + 4, x + 1.5 * Math.sin(v.T * 1.3), y + 58, mul(c, .16), 0, 1.6, 3.4, 2.6);
    L(x, y, deep > .5 ? 2.0 : -2.7, [1, .62, .27], 680 * k);
  }
  const seatsOf = (place) => FRAME[place] ? Object.keys(FRAME[place]) : ['window'];
  function draw(v, dst, R, dt) {
    const W2 = G.W / 2; v.sky = skyOf(v.sc, v.place); v.light = lightOf(v); v.at = null; v.seat = seatsOf(v.place).includes(v.seat) ? v.seat : 'window'; v.pass = [0, 0, 0]; v.bolt = [0, 0, 0, 0]; v.gleam = 0; if (v.black === undefined) v.black = 0;
    if (HOME[v.place]) v.dim *= 1 - .5 * (v.home || 0);   // 远处那盏灯亮起来的时候，别的都暗下去一截，好让它显出来
    const wetGlass = v.sky.wet && (v.place === 'rain' || v.place === 'rooftop'), to = wetGlass ? R.sc : dst, t = v.sight && v.sight.kind === 'tunnel' ? ss(0, .1, v.sight.t) * ss(v.sight.dur, v.sight.dur - .1, v.sight.t) : 0;
    lamps.reset(); far.reset(); near.reset(); flakes.reset();
    if (wetGlass) storm(v); sight(v);   // 先看窗外出了什么：打闪、烟花照亮天的那一下，画天的时候要用
    if (v.place === 'rooftop' || v.place === 'rain') { bake(v.sky); drawTown(v, to); } else if (v.place === 'train') (v.seat === 'window' ? drawTrain : drawRails)(v, to); else if (v.place === 'plane') (v.seat === 'front' ? drawAhead : v.seat === 'below' ? drawBelow : drawPlane)(v, to); else if (v.place === 'sea') drawSea(v, to, dt); else drawDark(v, to);
    kindle(v, (v.home || 0) * (1 - t)); if (wetGlass) rain(v, 90, -.10, 1); if (v.sky.snow > 0 && (v.place === 'rooftop' || v.place === 'sea')) snow(v, v.sky.snow > .7 ? 420 : 150, -.25); if (v.sc.christmas && v.place === 'train' && v.seat === 'window' && t < .5) snow(v, 170, 0, 620);
    lamps.draw('lamp', to, { uC: v.coc, uS: v.shift, uZ: v.zoom, uG: v.dim < 1 && (v.place === 'rooftop' || v.place === 'rain') ? v.dim : 1 }, 'add');
    far.draw('ink', to, { uS: v.shift, uZ: v.zoom, uC: v.coc * .8 }, 'over');
    flakes.draw('ink', to, { uS: v.shift, uZ: [0, 422, 1], uC: .2 + v.focus * 3.2 }, 'over');
    if (wetGlass) {
      pane.size(R); const wild = v.place === 'rain'; if (dt > 0) { pane.step(dt, wild ? 26 : 13); pane.soak(v, dt, 1, wild ? .15 : .10, wild ? 1 : .6); }
      const [a, b, c, d, e, f] = R.g, down = (s, q) => G.pass('down', q, { src: s, uTx: [1 / s.w, 1 / s.h] }), up = (s, q) => G.pass('up', q, { src: s, uTx: [1 / s.w, 1 / s.h] }); down(to, a); down(a, b); down(b, c); down(c, d); up(d, e); up(e, f);
      G.pass('glass', dst, { src: to, bl1: b, bl2: f, wet: pane.wet, drp: pane.drp, noi, uC: v.coc, uFlash: v.gleam, uFog: v.light.sky.map((q) => q * .16) });
    }
    if (v.sky.snow > 0 && v.place === 'rooftop') { const s2 = G.W / 9; for (let i = 0; i < 10; i++) { const x = (i - 4.5) * s2, y = 26 + 13 * Math.sin((i % 3) * 1.9 + 1), c = GIFT[i % 5]; N(x, y, x + .1, y, mul(c, .20 * (.75 + .25 * Math.sin(v.T * 1.1 + i * 2)) * (1 + .7 * v.draw)), 0, 13, 13, 4); N(x - s2 / 2, 8, x, y - 8, [.0012, .0012, .0014], .6, .8, .8, 2); } }   // 圣诞那几天窗上挂着的一串灯，虚着
    const framed = FRAME[v.place] && FRAME[v.place][v.seat]; if (framed) {
      const k = v.place === 'train' ? v.light.gl = mul([.0105, .0100, .0092], (1 + 4.5 * t) * (1 - v.black)) : 0; void k;
      G.pass('frame', dst, { noi, uKd: framed, uB: 1.6 + 6.5 * v.focus, uLean: v.lean || [0, 0], uDash: v.seat === 'front' ? (1 - .9 * v.black) * (1 - .8 * (v.home || 0)) : 0, uSp: v.place === 'train' ? v.speed / 100 : .5, uIn: (v.place === 'plane' ? .85 : 1) * (1 - .9 * v.black), uFI: v.fire, uShut: 30, uPass: v.pass, uFc: v.fc, uFp: v.fp, uE: v.E }, 'over');
    }
    if (v.place === 'train') v.light.ref = v.seat === 'window' ? 1 + 2.2 * t : .30 + .5 * t; else if (v.place === 'plane' && v.seat !== 'window') v.light.ref = .25;   // 前面的大玻璃是斜的，映不出多少车厢里的灯
    v.light.rim = v.light.rim.map((q, i) => q + v.pass[i] * .5); v.light.env = v.light.env.map((q, i) => q + v.pass[i] * .7);
    near.draw('ink', dst, { uS: mul([...v.shift, 0], 1.6).slice(0, 2), uZ: [0, 422, 1], uC: 2.4 + 5.5 * v.focus }, 'over');
    return v;
  }
  const DUR = { shootingStar: 4.5, cat: 22, nightFlight: 16, lantern: 20, fireworks: 9, birds: 11, boat: 24, lightning: 1.6, passingTrain: 3.6, tunnel: 11, bridge: 12, storm: 15, aurora: 22, sleigh: 12 };
  /// 玻璃上有没有水和雾：手指能不能擦、能不能在上头写字
  const isWet = (place, sc) => (place === 'rain' || place === 'rooftop') && skyOf(sc, place).wet;
  return { draw, town, pane, DUR, skyOf, isWet, seatsOf, home, stirSea };
};

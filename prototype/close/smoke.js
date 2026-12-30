// 烟和气流：一张粗格子的气流、烟头那缕细烟、吐出来的那一口。都在处理器上算（App 里在 core/）。
'use strict';
window.K = (() => {
  const clamp = (x, a = 0, b = 1) => (x < a ? a : x > b ? b : x), mix = (a, b, t) => a + (b - a) * t;
  return {
    H: 844, F: 900, TAU: Math.PI * 2, clamp, mix, ss: (a, b, x) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); },
    rng: (s) => () => { s = (s + 0x6D2B79F5) | 0; let t = Math.imul(s ^ (s >>> 15), 1 | s); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; },
    hash: (n) => { const v = Math.sin(n * 127.1 + 311.7) * 43758.5453; return v - Math.floor(v); },
    add: (a, b, k = 1) => [a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k], dot: (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2],
    norm: (a) => { const l = Math.hypot(a[0], a[1], a[2]); return [a[0] / l, a[1] / l, a[2] / l]; },
    cross: (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]],
    lerp3: (a, b, t) => [mix(a[0], b[0], t), mix(a[1], b[1], t), mix(a[2], b[2], t)],
  };
})();
// ---------- 气流：一张粗格子 ----------
window.makeAir = (G) => {
  const { clamp, H } = window.K, C = 8, tex = G.gl.createTexture(); let nx, ny, u, v, a, b, p, q, w, ex, both, x0, y0 = -30;
  function size(W) { nx = Math.round((W + 60) / C); ny = Math.round((H + 70) / C); x0 = -nx * C / 2; const n = nx * ny; [u, v, a, b, p, q, w, ex] = Array.from({ length: 8 }, () => new Float32Array(n)); both = new Float32Array(n * 2); }
  function look(f, x, y) {
    x = clamp((x - x0) / C - .5, 0, nx - 1.001); y = clamp((y - y0) / C - .5, 0, ny - 1.001);
    const i = x | 0, j = y | 0, s = x - i, t = y - j, k = j * nx + i;
    return (f[k] * (1 - s) + f[k + 1] * s) * (1 - t) + (f[k + nx] * (1 - s) + f[k + nx + 1] * s) * t;
  }
  const near = (x, y, r, e) => [Math.max(e, Math.floor((x - r - x0) / C)), Math.min(nx - 1 - e, Math.ceil((x + r - x0) / C)), Math.max(e, Math.floor((y - r - y0) / C)), Math.min(ny - 1 - e, Math.ceil((y + r - y0) / C))];
  function push(x, y, r, fx, fy, set) {   // set：直接定成这个速度（嘴里吹出来的），不然是加一把力
    const [i0, i1, j0, j1] = near(x, y, r, 0);
    for (let j = j0; j <= j1; j++) for (let i = i0; i <= i1; i++) {
      const dx = (x0 + (i + .5) * C - x) / r, dy = (y0 + (j + .5) * C - y) / r, g = Math.exp(-(dx * dx + dy * dy) * 2.2), k = j * nx + i;
      if (set) { u[k] += (fx - u[k]) * g * set; v[k] += (fy - v[k]) * g * set; } else { u[k] += fx * g; v[k] += fy * g; }
    }
  }
  function swell(x, y, r, much) {
    const [i0, i1, j0, j1] = near(x, y, r, 1);
    for (let j = j0; j <= j1; j++) for (let i = i0; i <= i1; i++) { const dx = (x0 + (i + .5) * C - x) / r, dy = (y0 + (j + .5) * C - y) / r; ex[j * nx + i] += much * C * Math.exp(-(dx * dx + dy * dy) * 2.2); }
  }
  function blow(dt, fx, fy) { for (let k = 0; k < nx * ny; k++) { u[k] += fx * dt; v[k] += fy * dt; } }   // 整片的风
  function step(dt) {
    const h = 1 / (2 * C), U = u, V = v, A = a, B = b, P2 = p, Q = q, O = w, E = ex, NX = nx, NY = ny, k0 = dt / C;
    for (let j = 1; j < NY - 1; j++) for (let k = j * NX + 1, e = k + NX - 2; k < e; k++) O[k] = (V[k + 1] - V[k - 1] - U[k + NX] + U[k - NX]) * h;
    for (let j = 2; j < NY - 2; j++) for (let k = j * NX + 2, z = k + NX - 4; k < z; k++) {
      const gx = Math.abs(O[k + 1]) - Math.abs(O[k - 1]), gy = Math.abs(O[k + NX]) - Math.abs(O[k - NX]), e = .9 * C * dt * O[k] / (Math.sqrt(gx * gx + gy * gy) + 1e-3);
      U[k] += e * gy; V[k] -= e * gx;
    }
    const keep = Math.exp(-dt * .55), mx = NX - 1.001, my = NY - 1.001;
    for (let j = 0, k = 0; j < NY; j++) for (let i = 0; i < NX; i++, k++) {
      let x = i - U[k] * k0, y = j - V[k] * k0; x = x < 0 ? 0 : x > mx ? mx : x; y = y < 0 ? 0 : y > my ? my : y;
      const I = x | 0, J = y | 0, m = J * NX + I; x -= I; y -= J; const s0 = (1 - x) * (1 - y) * keep, s1 = x * (1 - y) * keep, s2 = (1 - x) * y * keep, s3 = x * y * keep;
      A[k] = U[m] * s0 + U[m + 1] * s1 + U[m + NX] * s2 + U[m + NX + 1] * s3; B[k] = V[m] * s0 + V[m + 1] * s1 + V[m + NX] * s2 + V[m + NX + 1] * s3;
    }
    for (let j = 1; j < NY - 1; j++) for (let k = j * NX + 1, e = k + NX - 2; k < e; k++) { Q[k] = ((A[k + 1] - A[k - 1] + B[k + NX] - B[k - NX]) * .5 - E[k]) * .25; P2[k] *= .85; }
    E.fill(0);
    for (let n = 0; n < 14; n++) for (let j = 1; j < NY - 1; j++) for (let k = j * NX + 1, e = k + NX - 2; k < e; k++) P2[k] += 1.62 * ((P2[k - 1] + P2[k + 1] + P2[k - NX] + P2[k + NX]) * .25 - Q[k] - P2[k]);
    for (let j = 1; j < NY - 1; j++) for (let k = j * NX + 1, e = k + NX - 2; k < e; k++) { A[k] -= (P2[k + 1] - P2[k - 1]) * .5; B[k] -= (P2[k + NX] - P2[k - NX]) * .5; }
    u = A; a = U; v = B; b = V;
  }
  return {
    size, push, swell, blow, step, u: (x, y) => look(u, x, y), v: (x, y) => look(v, x, y), get g() { return [nx, ny, x0, y0]; }, still() { u.fill(0); v.fill(0); p.fill(0); },
    send() { for (let k = 0; k < nx * ny; k++) { both[k * 2] = u[k]; both[k * 2 + 1] = v[k]; } return G.grid(tex, nx, ny, both); },
  };
};
// ---------- 细烟：从烟头冒出来的一圈一圈，连成一张薄片 ----------
window.makeWisp = (G, air) => {
  const { clamp, mix, ss, rng, TAU, cross } = window.K;
  const curl = (() => {   // 一块能平铺的、只打转不聚不散的乱流
    const N = 32, r = rng(99), f = new Float32Array(N * N * N * 3), modes = [];
    for (let i = 0; i < 26; i++) {
      const k = [0, 0, 0].map(() => Math.round((r() - .5) * 7)); if (!k.some(Boolean)) k[0] = 1;
      const A = [0, 0, 0].map(() => r() - .5), l = Math.hypot(...k), c = cross(k, A).map((v) => v / l ** 1.9); modes.push([k, c, r() * TAU]);
    }
    let e = 0;
    for (let z = 0, o = 0; z < N; z++) for (let y = 0; y < N; y++) for (let x = 0; x < N; x++, o += 3) for (const [k, c, h] of modes) {
      const s = Math.cos((k[0] * x + k[1] * y + k[2] * z) / N * TAU + h); f[o] += c[0] * s; f[o + 1] += c[1] * s; f[o + 2] += c[2] * s;
    }
    for (const v of f) e += v * v; e = Math.sqrt(e / (N * N * N)); for (let i = 0; i < f.length; i++) f[i] /= e;
    const t = [0, 0, 0], M = N - 1, NN = N * N;
    return (x, y, z) => {
      const X = Math.floor(x), Y = Math.floor(y), Z = Math.floor(z), a = x - X, b = y - Y, c = z - Z;
      const i0 = (X & M) * 3, i1 = ((X + 1) & M) * 3, j0 = (Y & M) * N * 3, j1 = ((Y + 1) & M) * N * 3, k0 = (Z & M) * NN * 3, k1 = ((Z + 1) & M) * NN * 3;
      const A = 1 - a, B = 1 - b, C = 1 - c, w0 = A * B * C, w1 = a * B * C, w2 = A * b * C, w3 = a * b * C, w4 = A * B * c, w5 = a * B * c, w6 = A * b * c, w7 = a * b * c;
      const p0 = i0 + j0 + k0, p1 = i1 + j0 + k0, p2 = i0 + j1 + k0, p3 = i1 + j1 + k0, p4 = i0 + j0 + k1, p5 = i1 + j0 + k1, p6 = i0 + j1 + k1, p7 = i1 + j1 + k1;
      for (let i = 0; i < 3; i++) t[i] = f[p0 + i] * w0 + f[p1 + i] * w1 + f[p2 + i] * w2 + f[p3 + i] * w3 + f[p4 + i] * w4 + f[p5 + i] * w5 + f[p6 + i] * w6 + f[p7 + i] * w7;
      return t;
    };
  })();
  const N = 28, LIFE = 4.4, RATE = 45, sheets = [{ dx: -3, w: 1, rows: [], due: 0, z: 0 }, { dx: 4, w: .62, rows: [], due: 0, z: 9 }, { dx: 9, w: .34, rows: [], due: 0, z: 40 }];
  const MAX = (Math.ceil(LIFE * RATE) + 6) * sheets.length * N, vert = new Float32Array(MAX * 8), idx = new Uint32Array(MAX * 2 + N * 3), mesh = G.mesh(vert.length, 4, idx.length);
  let clock = 0, was = null;
  /// lean：往真的上面走的方向（手机拿歪了的时候），平常是 [0, -1]；thick 是这一款烟的细烟粗细
  function step(dt, at, on, strength, lean = [0, -1], thick = 1) {
    clock += dt; if (!on || !was) was = at;
    for (const s of sheets) {
      s.due += dt * RATE;
      while (s.due >= 1) {
        s.due -= 1; const last = s.rows[s.rows.length - 1];
        if (!on) {   // 断了源，底下那一截慢慢化开，不是一刀切断的平口
          if (last) { for (let i = s.rows.length - 1; i >= 0 && s.rows[i] && s.rows[i].t < .9; i--) s.rows[i].q = 1 - ss(0, .9, s.rows[i].t); s.rows.push(null); }
          continue;
        }
        const late = s.due / RATE, h = clamp(late / dt), ax = mix(at[0], was[0], h) + lean[0] * 46 * late, ay = mix(at[1], was[1], h) + lean[1] * 46 * late, wide = 9.5 * s.w * thick;
        const r = { t: late, m: strength * s.w * (.8 + .4 * Math.sin(clock * 1.7 + s.z)), x: new Float32Array(N), y: new Float32Array(N), z: new Float32Array(N) };
        for (let k = 0; k < N; k++) { const a = k / N * TAU, j = 1 + .25 * Math.sin(a * 3 + clock * 2.1 + s.z); r.x[k] = ax + s.dx * thick + Math.cos(a) * wide * j; r.y[k] = ay + Math.sin(a) * 2.5; r.z[k] = s.z + Math.sin(a) * wide * j; }
        s.rows.push(r);
      }
      for (let i = 1; i < s.rows.length - 1; i++) { const a = s.rows[i - 1], r = s.rows[i], b = s.rows[i + 1]; if (!a || !r || !b || r.t < .22) continue; const q = Math.min(.26, .06 + .06 * r.t); for (let k = 0; k < N; k++) { r.x[k] += ((a.x[k] + b.x[k]) * .5 - r.x[k]) * q; r.y[k] += ((a.y[k] + b.y[k]) * .5 - r.y[k]) * q; } }
      while (s.rows.length && (!s.rows[0] || s.rows[0].t > LIFE)) s.rows.shift(); if (s === sheets[2]) was = at;
      for (const r of s.rows) {
        if (!r) continue; if (r.q) r.m *= Math.exp(-r.q * 6 * dt); r.t += dt * (1 + Math.min(Math.hypot(air.u(r.x[0], r.y[0]), air.v(r.x[0], r.y[0])) / 150, 2)); const t = r.t, rise = 46 + 118 * ss(0, .75, t) - 18 * ss(2, 4.5, t), wild = ss(.5, 2.6, t), n1 = 7 + 38 * wild, n2 = 1.2 + 17 * wild * wild, pull = 2.4 * Math.exp(-t * 2.6);
        let cx = 0; for (let k = 0; k < N; k++) cx += r.x[k]; cx /= N;
        for (let k = 0; k < N; k++) {
          const x = r.x[k], y = r.y[k], z = r.z[k];
          const c = curl(x * .062, y * .046 + clock * 3.9, z * .062 + clock * .9), a = c[0] * n1, b = c[1] * n1 * .55, d = c[2] * n1;
          const e = curl(x * .155 + 7, y * .125 + clock * 10.5, z * .155 + 3 - clock * 1.7), gx = air.u(x, y), gy = air.v(x, y), slow = rise * (1 - .5 * clamp(Math.hypot(gx, gy) / 220));
          r.x[k] = x + (a + e[0] * n2 - (x - cx) * pull + gx * 1.05 + lean[0] * slow) * dt; r.y[k] = y + (lean[1] * slow + b + e[1] * n2 * .6 + gy) * dt; r.z[k] = z + (d + e[2] * n2 - (z - s.z) * pull) * dt;
        }
      }
    }
  }
  function draw(dst) {
    let v = 0, n = 0, id = 0;
    for (const s of sheets) {
      const L = s.rows, M = L.length;
      for (const r of L) if (r) { r.h = 1.9 + 1.5 * r.t + .55 * r.t * r.t; r.e = r.m * .17 * (2.2 / r.h) * ss(0, .16, r.t) * (1 - ss(LIFE * .35, LIFE, r.t)); r.old = ss(.5, 1.3, r.t); }   // 老了以后被顶着挤在一起、折回来的地方压暗：不然是一道起毛的白线
      for (let k = 0; k < N; k++) {
        for (let i = 0; i < M; i++) {
          const r = L[i]; if (!r) { idx[n++] = 0xFFFFFFFF; continue; }
          const a = L[i - 1] || r, b = L[i + 1] || r; let tx = b.x[k] - a.x[k], ty = b.y[k] - a.y[k]; const x = r.x[k], y = r.y[k], l = Math.hypot(tx, ty) + 1e-3, bend = l / (Math.hypot(x - a.x[k], y - a.y[k]) + Math.hypot(b.x[k] - x, b.y[k] - y) + 1e-3);
          const e = r.e * Math.min(1.5, 6.2 / l) * mix(1, ss(1, 5.6, l) * ss(.35, .9, bend), r.old); tx *= r.h / l; ty *= r.h / l;
          vert[v] = x - ty; vert[v + 1] = y + tx; vert[v + 2] = -1; vert[v + 3] = e; vert[v + 4] = x + ty; vert[v + 5] = y - tx; vert[v + 6] = 1; vert[v + 7] = e; v += 8; idx[n++] = id++; idx[n++] = id++;
        }
        idx[n++] = 0xFFFFFFFF;
      }
    }
    if (id) mesh.draw('wisp', dst, {}, 'add', vert.subarray(0, v), idx.subarray(0, n));
  }
  return { step, draw, clear() { for (const s of sheets) s.rows.length = 0; } };
};
// ---------- 吐出来的那一口：一团一团的软烟，跟着气流走 ----------
window.makeMouth = (air) => {
  const { ss, rng, TAU, H, F } = window.K, r = rng(41), list = [], rings = []; let due = 0;
  return {
    list, rings, clear() { list.length = 0; rings.length = 0; },
    /// 吐一个烟圈：much 有多浓，side 往哪边偏一点
    ring(much = 1, side = 0) { if (rings.length > 4) rings.shift(); const n = 84, w = [r() * TAU, r() * TAU, r() * TAU]; rings.push({ t: 0, much, x: side, w, life: 5.2, dots: Array.from({ length: n }, (_, i) => ({ a: (i + r() * .7) / n * TAU, ox: 0, oy: 0, rot: r() * TAU, u: r(), v: r(), k: .7 + .6 * r() })) }); },
    /// 一小团：火柴着起来、灭掉的时候冒的
    whiff(x, y, much = 1) { const a = (r() - .5) * 1.4, v = 14 + 26 * r(); list.push({ x: x + (r() - .5) * 6, y: y + (r() - .5) * 4, vx: Math.sin(a) * v, vy: -Math.cos(a) * v - 20, t: 0, life: .9 + .9 * r(), r0: 5 + 3 * r(), grow: 14 + 16 * r(), rot: r() * TAU, w: (r() - .5) * .7, u: r(), v: r(), m: 1.3 * much * (.6 + .8 * r()), drag: 1.2 }); },
    /// puff：这一刻吐得多浓；hard：吹得多使劲；from：从哪来（1 底下的嘴，-1 对面）；back：正往回收
    step(dt, puff, hard, wide = 1, from = 1, back = 0, long = 1) {
      if (puff > .02) for (due += dt * (26 + 60 * puff); due >= 1; due--) {
        const a = (r() + r() + r() - 1.5) * .62 * wide, v = (330 + 520 * hard) * (.55 + .75 * r()) * from;
        list.push({ x: (r() - .5) * 46, y: from > 0 ? H + 26 : -26, vx: Math.sin(a) * v, vy: -Math.cos(a) * v, t: 0, life: (1.9 + 2.1 * r()) * long, r0: (34 + 18 * r()) * (.7 + .3 * wide), grow: (74 + 82 * r()) * wide, rot: r() * TAU, w: (r() - .5) * .7, u: r(), v: r(), m: (.45 + .8 * r()) * (.10 + .85 * puff), drag: 1.7 + .9 * r() });
      }
      for (const p of list) {
        if (back > 0) { const dx = -p.x, dy = H + 40 - p.y, l = Math.hypot(dx, dy) + 1; p.vx += dx / l * 2100 * back * dt; p.vy += dy / l * 2100 * back * dt; p.t = Math.max(.12, p.t - dt * .8); if (p.y > H + 20) p.t = p.life + 1; } else p.t += dt;
        const k = Math.exp(-dt * p.drag); p.vx *= k; p.vy *= k; p.rot += p.w * dt * Math.exp(-p.t * .5);
        p.x += (p.vx + air.u(p.x, p.y) * .62 + 7) * dt; p.y += (p.vy + air.v(p.x, p.y) * .62 - 17) * dt;
      }
      for (let i = list.length - 1; i >= 0; i--) if (list[i].t > list[i].life) list.splice(i, 1);
      for (const q of rings) {
        q.t += dt; const far = 1 - Math.exp(-q.t * 1.05), z = 8.5 + 27 * far + 2.2 * q.t, R = 1.6 + 4.3 * (1 - Math.exp(-q.t * .55)); q.z = z; q.R = R * F / z; q.x += .35 * dt; q.cx = q.x * F / z; q.cy = 422 + (5.6 - 7.6 * far - .32 * q.t) / z * F; q.core = (.25 + .20 * q.t) * F / z;
        const wild = .012 + .075 * ss(1.4, 5, q.t);
        for (const d of q.dots) { d.rot += dt * 2.6 * Math.exp(-q.t * .35); const k = 1 + wild * (Math.sin(d.a * 2 + q.w[0] + q.t * .5) + .7 * Math.sin(d.a * 5 + q.w[1] - q.t * .7) + .5 * Math.sin(d.a * 9 + q.w[2])); d.x = q.cx + Math.cos(d.a) * q.R * k + d.ox; d.y = q.cy + Math.sin(d.a) * q.R * .94 * k + d.oy; const s = .25 + .55 * ss(.6, 3, q.t); d.ox += air.u(d.x, d.y) * s * dt; d.oy += (air.v(d.x, d.y) * s - 5 * ss(1, 4, q.t)) * dt; }
      }
      for (let i = rings.length - 1; i >= 0; i--) if (rings[i].t > rings[i].life) rings.splice(i, 1);
    },
    fill(q) { for (const p of list) { const g = 1 - Math.exp(-p.t * 1.15), s = p.r0 + p.grow * g, k = p.t / p.life; q.put(p.x, p.y, s, p.rot, p.m * .66 * ss(0, .12, p.t) * (p.r0 / s) ** 1.5 * (1 - k) ** 1.2, p.u, p.v, p.t); }
      for (const o of rings) { const a = .42 * o.much * ss(0, .22, o.t) * (1 - ss(o.life * .42, o.life, o.t)); for (const d of o.dots) q.put(d.x, d.y, o.core * (1.25 + .3 * d.k), d.rot, a * d.k, d.u, d.v, o.t * 1.6); } },
  };
};

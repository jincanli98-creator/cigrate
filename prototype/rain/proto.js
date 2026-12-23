// 「雨夜」的小样用的：从 ../proto.js 抄了一份（2026-12-24），接上 rain.js 那一层玻璃，只为了能连着点烟、吸、吐一起玩。
// 要看这个玩法怎么做的看 rain.js；这一份不用跟着原型改。
//
// 动效原型：打火机点火 → 吸 → 吐 → 弹灰 → 掐灭。
// 只用 Canvas 2D 和粒子，不用着色器，方便以后照着写成 Swift（SwiftUI Canvas / SpriteKit）。
// P 里的每个参数就是以后 Swift 版的同名参数。
(() => {
  'use strict';

  // ---------- 小工具 ----------
  const W = 390, H = 844, TAU = Math.PI * 2;
  const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
  const lerp = (a, b, t) => a + (b - a) * t;
  const smooth = (a, b, x) => { const t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
  const rand = (a = 1, b) => (b === undefined ? Math.random() * a : a + Math.random() * (b - a));
  const hash = (n) => { const s = Math.sin(n * 127.1 + 311.7) * 43758.5453; return s - Math.floor(s); };
  const vnoise = (x) => { const i = Math.floor(x), f = x - i, u = f * f * (3 - 2 * f); return lerp(hash(i), hash(i + 1), u); };
  const sn = (x) => vnoise(x) * 2 - 1;                       // 平滑噪声，-1..1
  const fbm = (x) => sn(x) * 0.62 + sn(x * 2.17 + 13.7) * 0.28 + sn(x * 4.61 + 71.3) * 0.10;
  const hash2 = (i, j) => { const s = Math.sin(i * 127.1 + j * 311.7) * 43758.5453; return s - Math.floor(s); };
  const vnoise2 = (x, y) => {
    const i = Math.floor(x), j = Math.floor(y), fx = x - i, fy = y - j;
    const ux = fx * fx * (3 - 2 * fx), uy = fy * fy * (3 - 2 * fy);
    return lerp(lerp(hash2(i, j), hash2(i + 1, j), ux), lerp(hash2(i, j + 1), hash2(i + 1, j + 1), ux), uy);
  };
  const fbm2 = (x, y) => vnoise2(x, y) * 0.55 + vnoise2(x * 2.1 + 5.2, y * 2.1 + 1.3) * 0.3 + vnoise2(x * 4.3 + 9.1, y * 4.3 + 7.7) * 0.15;
  const distSeg = (px, py, ax, ay, bx, by) => {
    const dx = bx - ax, dy = by - ay, l2 = dx * dx + dy * dy || 1;
    const t = clamp(((px - ax) * dx + (py - ay) * dy) / l2, 0, 1);
    return Math.hypot(px - ax - dx * t, py - ay - dy * t);
  };
  const mkCanvas = (w, h) => { const c = document.createElement('canvas'); c.width = w; c.height = h; return c; };
  const $ = (id) => document.getElementById(id);

  // ---------- 参数 ----------
  // [键, 中文名, 最小, 最大, 步长, 默认]
  const SCHEMA = [
    ['细烟（烟头自己冒的烟）', [
      ['wispRate', '发射密度', 20, 160, 1, 50],
      ['wispRise', '上升速度', 20, 160, 1, 78],
      ['wispLife', '停留时间（秒）', 1.5, 9, 0.1, 6],
      ['wispWidth0', '起始粗细', 0.5, 6, 0.1, 1.6],
      ['wispWidth1', '散开后粗细', 10, 120, 1, 44],
      ['wispAlpha', '浓度', 0.05, 1.5, 0.01, 0.7],
      ['wispSway', '摆动幅度', 0, 90, 1, 36],
      ['wispSwayFreq', '摆动快慢', 0.2, 3, 0.05, 0.9],
    ]],
    ['吐出的烟', [
      ['puffCount', '烟量', 10, 160, 1, 44],
      ['puffSpeed', '喷出速度', 100, 1200, 10, 780],
      ['puffSpread', '扩散角度', 0.05, 1.2, 0.01, 0.44],
      ['puffLife', '停留时间（秒）', 1.5, 9, 0.1, 5.2],
      ['puffSize0', '起始大小', 8, 80, 1, 30],
      ['puffSize1', '散开后大小', 60, 400, 2, 240],
      ['puffAlpha', '浓度', 0.03, 0.6, 0.01, 0.26],
      ['puffDrag', '空气阻力', 0.3, 4, 0.05, 1.1],
      ['turbulence', '翻卷强度', 0, 120, 1, 34],
    ]],
    ['燃烧', [
      ['burnIdleSec', '不吸时烧完一根（秒）', 30, 600, 5, 300],
      ['burnInhaleMul', '吸气时加速倍数', 1, 25, 0.5, 9],
      ['emberIdle', '平时火星亮度', 0, 1, 0.01, 0.34],
      ['emberInhale', '吸气时火星亮度', 0.3, 1.5, 0.01, 1],
      ['emberDecay', '变暗用时（秒）', 0.2, 4, 0.05, 1.5],
      ['inhaleMax', '一口最长（秒）', 1, 6, 0.1, 3],
      ['ashMax', '烟灰自己掉的长度', 20, 140, 1, 62],
    ]],
    ['打火机和火苗', [
      ['flameHeight', '火苗高度', 30, 120, 1, 62],
      ['flameWidth', '火苗宽度', 8, 30, 0.5, 15],
      ['flameFlicker', '抖动幅度', 0, 0.6, 0.01, 0.16],
      ['flameLean', '拖动时歪斜', 0, 1.5, 0.05, 0.6],
      ['igniteChance', '一次打着的概率', 0.2, 1, 0.05, 0.7],
      ['lightTime', '点着烟要烤多久（秒）', 0.2, 3, 0.05, 0.9],
    ]],
    ['环境', [
      ['wind', '横向风', -60, 60, 1, 0],
      ['timeScale', '燃烧快进倍数', 1, 20, 1, 1],
    ]],
  ];
  const STORE = 'cig-proto-params-v5';
  const P = {};
  let saved = {};
  try { saved = JSON.parse(localStorage.getItem(STORE) || '{}'); } catch (e) { saved = {}; }
  for (const [, items] of SCHEMA) for (const [k, , mn, mx, , def] of items) P[k] = typeof saved[k] === 'number' ? clamp(saved[k], mn, mx) : def;

  // ---------- 画布 ----------
  const cv = $('stage'), ctx = cv.getContext('2d');
  const SM = mkCanvas(2, 2), sctx = SM.getContext('2d');   // 烟雾单独画在半分辨率的画布上，再叠回去
  const BG = mkCanvas(2, 2);
  let K = 1;                                               // 逻辑坐标 → 画布像素
  const SMK = 0.6;                                        // 烟雾画布相对主画布的分辨率

  // 预先生成的贴图
  const SOFT = (() => {
    const c = mkCanvas(64, 64), g = c.getContext('2d'), r = g.createRadialGradient(32, 32, 0, 32, 32, 32);
    r.addColorStop(0, 'rgba(255,255,255,1)'); r.addColorStop(0.22, 'rgba(255,255,255,.7)');
    r.addColorStop(0.48, 'rgba(255,255,255,.28)'); r.addColorStop(0.74, 'rgba(255,255,255,.08)');
    r.addColorStop(1, 'rgba(255,255,255,0)');
    g.fillStyle = r; g.fillRect(0, 0, 64, 64); return c;
  })();
  const WISP = (() => {                                    // 细烟用：中间一个亮芯，外面一圈淡淡的柔边，合成一张贴图，每个点只画一次
    const n = 128, c = mkCanvas(n, n), g = c.getContext('2d');
    g.globalAlpha = 0.3; g.drawImage(SOFT, 0, 0, n, n);
    const m = n / 2.1; g.globalAlpha = 1; g.drawImage(SOFT, (n - m) / 2, (n - m) / 2, m, m);
    return c;
  })();
  const CLOUDS = [0, 1, 2, 3].map((s) => {
    const n = 128, c = mkCanvas(n, n), g = c.getContext('2d'), im = g.createImageData(n, n), d = im.data;
    for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) {
      const dx = (x - n / 2) / (n / 2), dy = (y - n / 2) / (n / 2);
      let f = clamp(1 - Math.sqrt(dx * dx + dy * dy), 0, 1); f = f * f * (3 - 2 * f);
      const a = f * clamp(0.25 + 1.25 * fbm2(x * 0.05 + s * 37.1, y * 0.05 + s * 11.7), 0, 1);
      const i = (y * n + x) * 4; d[i] = d[i + 1] = d[i + 2] = 255; d[i + 3] = a * 255;
    }
    g.putImageData(im, 0, 0); return c;
  });
  const ASH_TEX = (() => {
    const c = mkCanvas(48, 96), g = c.getContext('2d'), im = g.createImageData(48, 96), d = im.data;
    for (let y = 0; y < 96; y++) for (let x = 0; x < 48; x++) {
      const m = hash2(x, y); let v = 118 + fbm2(x * 0.22, y * 0.22) * 70 + (m - 0.5) * 46;
      if (vnoise2(x * 0.5 + 9, y * 0.12 + 3) > 0.74) v -= 48;       // 裂纹
      if (m > 0.965) v += 60;                                       // 白色碎屑
      const i = (y * 48 + x) * 4; d[i] = v; d[i + 1] = v - 1; d[i + 2] = v - 4; d[i + 3] = 255;
    }
    g.putImageData(im, 0, 0); return c;
  })();
  const CORK_TEX = (() => {
    const c = mkCanvas(40, 40), g = c.getContext('2d'); g.fillStyle = '#d49a56'; g.fillRect(0, 0, 40, 40);
    for (let i = 0; i < 70; i++) {
      g.fillStyle = `rgba(${(240 + rand(15)) | 0},${(205 + rand(30)) | 0},${(140 + rand(40)) | 0},${rand(0.25, 0.6)})`;
      g.beginPath(); g.ellipse(rand(40), rand(40), rand(0.6, 1.9), rand(0.4, 1.1), rand(3), 0, TAU); g.fill();
    }
    for (let i = 0; i < 24; i++) {
      g.fillStyle = `rgba(120,70,25,${rand(0.15, 0.35)})`;
      g.beginPath(); g.ellipse(rand(40), rand(40), rand(0.5, 1.4), rand(0.4, 0.9), rand(3), 0, TAU); g.fill();
    }
    return c;
  })();
  const PAT = { ash: ctx.createPattern(ASH_TEX, 'repeat'), cork: ctx.createPattern(CORK_TEX, 'repeat') };

  // ---------- 几何 ----------
  // 香烟：滤嘴底端在 CB，向左上方倾斜。局部坐标里沿 -y 方向是烟头。
  const CB = { x: 296, y: 690 }, CA = -32 * Math.PI / 180, CW = 27, FL = 78, TL = 214, CL = FL + TL, EH = 7;
  const REST = { x: 124, y: 600 };                          // 打火机平时待的位置（机身上沿中点）；盖子往左翻开，左边要留够地方
  const BW = 78, BH = 104, LH = 52;                          // 打火机机身宽、高，盖子高
  const HOLES = [[-21, -33], [-10, -33], [1, -33], [-21, -20], [-10, -20], [1, -20], [12, -20]];

  const shade = ctx.createLinearGradient(-CW / 2, 0, CW / 2, 0);   // 圆柱体的明暗
  [[0, 'rgba(0,0,0,.5)'], [0.14, 'rgba(0,0,0,.2)'], [0.38, 'rgba(255,255,255,.14)'], [0.62, 'rgba(0,0,0,.06)'], [0.86, 'rgba(0,0,0,.26)'], [1, 'rgba(0,0,0,.55)']]
    .forEach(([o, c]) => shade.addColorStop(o, c));
  const G = {
    metal: (() => { const g = ctx.createLinearGradient(-BW / 2, 0, BW / 2, 0); [[0, '#5c5e63'], [0.12, '#b9bbc0'], [0.3, '#ecedee'], [0.52, '#a4a6ab'], [0.76, '#d5d6d9'], [1, '#5e6065']].forEach(([o, c]) => g.addColorStop(o, c)); return g; })(),
    metalLid: (() => { const g = ctx.createLinearGradient(0, 0, BW, 0); [[0, '#56585d'], [0.12, '#b3b5ba'], [0.3, '#e6e7e9'], [0.52, '#9ea0a5'], [0.76, '#cfd0d4'], [1, '#585a5f']].forEach(([o, c]) => g.addColorStop(o, c)); return g; })(),
    bodyV: (() => { const g = ctx.createLinearGradient(0, 0, 0, BH); g.addColorStop(0, 'rgba(255,255,255,.10)'); g.addColorStop(1, 'rgba(0,0,0,.34)'); return g; })(),
    lidV: (() => { const g = ctx.createLinearGradient(0, -LH, 0, 0); g.addColorStop(0, 'rgba(255,255,255,.16)'); g.addColorStop(1, 'rgba(0,0,0,.12)'); return g; })(),
    insert: (() => { const g = ctx.createLinearGradient(-30, 0, 30, 0); [[0, '#4a4c50'], [0.2, '#a9abb0'], [0.45, '#d4d5d8'], [0.7, '#8f9196'], [1, '#45474b']].forEach(([o, c]) => g.addColorStop(o, c)); return g; })(),
  };

  // ---------- 状态 ----------
  const newCig = () => ({ lit: false, burn: 0, ashBase: 0, glow: 0, lightProg: 0, puffs: 0, litT: 0, kick: 0, sink: 0, boost: 0 });
  const S = {
    t: 0, phase: 'ready',                 // ready 没点 | smoking 在抽 | ending 正在灭 | done 结束
    cig: newCig(),
    lt: { x: REST.x, y: REST.y, px: REST.x, open: 0, ov: 0, target: 0, lit: false, flame: 0, wheelRot: 0, wheelTo: 0, vxs: 0, home: false, failT: -9 },
    inh: { active: false, dur: 0, ui: 0, full: false },
    ex: null, exT: -9, endT: 0, endKind: '', endStats: null,
  };
  const wisps = [[], [], []], WS = [11.3, 47.9, 83.1], WK = [0.95, 1, 1.05];   // 三缕烟，各有自己的摆动和速度
  const puffs = [], rings = [], debris = [], sparks = [];
  let wispAcc = 0;

  const c2w = (lx, ly) => { const cs = Math.cos(CA), s_ = Math.sin(CA); return { x: CB.x + lx * cs - ly * s_, y: CB.y + S.cig.sink * 10 + lx * s_ + ly * cs }; };
  const emberPos = () => c2w(0, -(CL - S.cig.burn) - EH * 0.6);
  const tipPos = () => c2w(0, -(CL - S.cig.burn));
  const ashLen = () => (S.cig.burn - S.cig.ashBase) * 0.85;
  const flameBase = () => ({ x: S.lt.x - 6, y: S.lt.y - 56 });
  const flameLean = () => clamp(-S.lt.vxs * P.flameLean * 0.09, -34, 34) + P.wind * 0.25;

  // ---------- 声音（合成的，正式版换成录音） ----------
  let AC = null, master = null, noiseBuf = null, soundOn = true, inhaleSnd = null;
  function audio() {
    if (!AC) {
      try {
        AC = new (window.AudioContext || window.webkitAudioContext)();
        master = AC.createGain(); master.gain.value = 0.7; master.connect(AC.destination);
        const n = AC.sampleRate * 2; noiseBuf = AC.createBuffer(1, n, AC.sampleRate);
        const d = noiseBuf.getChannelData(0); for (let i = 0; i < n; i++) d[i] = Math.random() * 2 - 1;
      } catch (e) { AC = null; }
    }
    if (AC && AC.state === 'suspended') AC.resume();
    return AC;
  }
  function tone(f, dur, g, type = 'sine', when = 0) {
    if (!soundOn || !audio()) return;
    const t = AC.currentTime + when, o = AC.createOscillator(), v = AC.createGain();
    o.type = type; o.frequency.value = f; v.gain.setValueAtTime(g, t); v.gain.exponentialRampToValueAtTime(0.0001, t + dur);
    o.connect(v).connect(master); o.start(t); o.stop(t + dur + 0.02);
  }
  function noise(dur, { type = 'bandpass', f = 2000, f2 = 0, q = 1, g = 0.3, attack = 0.002, when = 0, hold = false } = {}) {
    if (!soundOn || !audio()) return null;
    const t = AC.currentTime + when, s = AC.createBufferSource(), fl = AC.createBiquadFilter(), v = AC.createGain();
    s.buffer = noiseBuf; s.loop = true; fl.type = type; fl.Q.value = q; fl.frequency.setValueAtTime(f, t);
    if (f2) fl.frequency.exponentialRampToValueAtTime(f2, t + dur);
    v.gain.setValueAtTime(0.0001, t); v.gain.exponentialRampToValueAtTime(g, t + attack);
    if (!hold) v.gain.exponentialRampToValueAtTime(0.0001, t + dur);
    s.connect(fl).connect(v).connect(master); s.start(t, Math.random());
    if (!hold) s.stop(t + dur + 0.05);
    return { stop() { const n = AC.currentTime; v.gain.cancelScheduledValues(n); v.gain.setValueAtTime(Math.max(v.gain.value, 0.0001), n); v.gain.exponentialRampToValueAtTime(0.0001, n + 0.15); s.stop(n + 0.2); } };
  }
  const SFX = {
    lidOpen() { tone(2350, 0.5, 0.16); tone(3530, 0.35, 0.1); tone(5270, 0.22, 0.06); noise(0.03, { type: 'highpass', f: 3000, g: 0.25 }); },
    lidClose() { tone(820, 0.09, 0.2, 'triangle'); tone(1640, 0.07, 0.1); noise(0.05, { f: 1800, q: 0.8, g: 0.4 }); },
    strike() { for (let i = 0; i < 4; i++) noise(0.022, { f: 4200 + i * 300, q: 1.2, g: 0.32, when: i * 0.018 }); },
    ignite() { noise(0.35, { type: 'lowpass', f: 500, f2: 180, g: 0.35, attack: 0.04 }); },
    crackle() { noise(0.012 + Math.random() * 0.02, { type: 'highpass', f: 2500 + Math.random() * 3000, g: 0.04 + Math.random() * 0.07 }); },
    exhale(d) { noise(d + 0.4, { type: 'lowpass', f: 900, f2: 400, q: 0.5, g: 0.12, attack: d * 0.35 }); },
    ash() { noise(0.05, { type: 'lowpass', f: 700, g: 0.3 }); tone(180, 0.06, 0.12); },
    stub() { noise(0.5, { f: 3000, f2: 900, q: 0.7, g: 0.15, attack: 0.02 }); },
    ring() { noise(0.25, { f: 600, q: 2, g: 0.14, attack: 0.05 }); },
  };

  // ---------- 震动点位 ----------
  const HAP = {
    lidOpen: ['开盖', [10]], lidClose: ['合盖', [14]], wheel: ['搓火轮', [5]], ignite: ['打着火', [18]],
    cigLit: ['烟点着', [12, 30, 12]], inhale: ['开始吸', [6]], full: ['吸满', [10]], exhale: ['吐气', [8]],
    ash: ['弹烟灰', [8]], ashFall: ['烟灰自己掉', [5]], ring: ['吐烟圈', [8]], stub: ['掐灭', [20]],
  };
  const hapEls = {};
  function haptic(name) {
    const h = HAP[name]; if (!h) return;
    // 浏览器只允许在用户点过页面以后震动；iPhone 的浏览器不支持，要等真机上用 Core Haptics
    try { if (navigator.vibrate && navigator.userActivation && navigator.userActivation.hasBeenActive) navigator.vibrate(h[1]); } catch (e) { /* 不支持就算了 */ }
    const el = hapEls[name]; if (el) { el.classList.add('fire'); setTimeout(() => el.classList.remove('fire'), 60); }
  }

  HAP.wiper = ['雨刷起步', [8]]; HAP.wiperEnd = ['雨刷到头', [12]]; HAP.window = ['亮一扇窗', [10, 60, 14]];
  const RAIN = window.makeRain({ W, H, TAU, clamp, lerp, smooth, rand, hash, hash2, mkCanvas, noise, tone, haptic });

  // ---------- 动作 ----------
  function setLid(open) {
    const L = S.lt; if ((L.target === 1) === open) return;
    L.target = open ? 1 : 0;
    if (open) { SFX.lidOpen(); haptic('lidOpen'); }
    else { L.lit = false; setTimeout(() => SFX.lidClose(), 70); haptic('lidClose'); if (S.cig.lit) L.home = true; }
  }
  function strike() {
    const L = S.lt; if (L.target !== 1 || L.open < 0.6) return;
    L.wheelTo += 1.1; SFX.strike(); haptic('wheel');
    const n = (10 + rand(8)) | 0;
    for (let i = 0; i < n; i++) sparks.push({ x: L.x + 12 + rand(-2, 2), y: L.y - 52 + rand(-2, 2), vx: rand(-230, -30), vy: rand(-170, 60), age: 0, life: rand(0.12, 0.34) });
    if (!L.lit) {
      if (Math.random() < P.igniteChance) { L.lit = true; L.failT = -9; SFX.ignite(); haptic('ignite'); }
      else L.failT = S.t;
    }
  }
  function igniteCig() {
    const cg = S.cig; if (cg.lit) return;
    cg.lit = true; cg.lightProg = 1; cg.glow = 0.9; cg.litT = S.t; cg.boost = 1; S.phase = 'smoking'; haptic('cigLit');
    const e = emberPos();
    for (let i = 0; i < 6; i++) addPuff(e.x + rand(-4, 4), e.y + rand(-4, 4), rand(-14, 14), rand(-60, -25), { life: 2.4, s0: 8, s1: 70, a: 0.12, buoy: 26 });
  }
  function startInhale() {
    if (S.phase !== 'smoking' || S.inh.active) return;
    S.inh.active = true; S.inh.dur = 0; S.inh.full = false; S.ex = null;
    if (S.lt.target === 1) { setLid(false); S.lt.home = true; }
    inhaleSnd = noise(1, { f: 1500, q: 0.6, g: 0.05, attack: 0.25, hold: true });
    haptic('inhale');
  }
  function endInhale(silent) {
    const I = S.inh; if (!I.active) return;
    I.active = false; if (inhaleSnd) { inhaleSnd.stop(); inhaleSnd = null; }
    if (silent) return;
    S.cig.boost = 1;
    if (I.dur >= 0.3) {
      S.cig.puffs++;
      const d = clamp(I.dur * 0.9, 0.5, 3.2);
      S.ex = { t: 0, dur: d, total: P.puffCount * I.dur, done: 0 }; S.exT = S.t;
      SFX.exhale(d); haptic('exhale');
    }
  }
  function dropAsh(auto) {
    const cg = S.cig; if (!cg.lit || S.phase !== 'smoking') return;
    cg.kick = 1;
    const len = ashLen(); if (len < 3) return;
    const c = c2w(0, -(CL - cg.burn) - EH - len / 2);
    debris.push({ type: 'chunk', x: c.x, y: c.y, vx: rand(-30, -8), vy: rand(-20, 10), rot: CA, vr: rand(-3.5, -1), w: CW * 0.9, h: len, age: 0, life: 1, broke: false });
    for (let i = 0; i < 4; i++) debris.push({ type: 'spark', x: c.x + rand(-5, 5), y: c.y + len * 0.4, vx: rand(-40, 40), vy: rand(-30, 30), rot: 0, vr: 0, w: rand(0.6, 1.3), h: 0, age: 0, life: rand(0.4, 0.9) });
    cg.ashBase = cg.burn; cg.glow = Math.max(cg.glow, 0.8);
    SFX.ash(); haptic(auto ? 'ashFall' : 'ash');
  }
  function blowRing() {
    if (S.phase !== 'smoking') return;
    rings.push({ x: W * 0.5, y: H * 0.86, vy: -210, r: 15, age: 0, life: 4.2, seed: rand(100) });
    SFX.ring(); haptic('ring');
  }
  function finish(kind) {
    if (S.phase !== 'smoking') return;
    endInhale(true); S.ex = null;
    S.endStats = { puffs: S.cig.puffs, sec: S.t - S.cig.litT };
    S.phase = 'ending'; S.endKind = kind; S.endT = 0;
    const e = emberPos();
    for (let i = 0; i < 10; i++) addPuff(e.x + rand(-6, 6), e.y + rand(-6, 6), rand(-30, 30), rand(-70, -20), { life: 2.6, s0: 14, s1: 90, a: 0.2, buoy: 30 });
    SFX.stub(); haptic('stub');
    setTimeout(() => { RAIN.defog(); RAIN.sweep(() => RAIN.lightWindow()); }, 500);
  }
  function reset() {
    endInhale(true);
    S.cig = newCig(); S.phase = 'ready'; S.ex = null;
    setLid(false); S.lt.lit = false; S.lt.home = true; RAIN.soak();
    $('end').classList.remove('on');
    $('endQ').textContent = '现在还想抽吗？'; $('endAns').style.display = '';
  }
  function skipLighting() {
    if (S.phase === 'done' || S.phase === 'ending') reset();
    if (S.phase === 'ready') igniteCig();
  }

  // ---------- 粒子 ----------
  function addPuff(x, y, vx, vy, o = {}) {
    puffs.push({
      x, y, vx, vy, age: 0, life: (o.life || P.puffLife) * rand(0.75, 1.15),
      s0: (o.s0 || P.puffSize0) * rand(0.7, 1.3), s1: (o.s1 || P.puffSize1) * rand(0.75, 1.25),
      rot: rand(TAU), spin: rand(-0.5, 0.5), spr: (Math.random() * CLOUDS.length) | 0,
      a: (o.a || P.puffAlpha) * rand(0.7, 1.1), drag: o.drag || P.puffDrag, buoy: o.buoy === undefined ? 14 : o.buoy,
    });
  }
  function emitWisp(dt, e, rateMul) {
    wispAcc += P.wispRate * dt;            // 点数不变；浓淡靠每个点的权重 w（吸气时变淡，刚吸完变浓），否则烟会断成虚线
    const wx = Math.cos(CA), wy = Math.sin(CA), n = Math.floor(wispAcc); wispAcc -= n;
    for (let j = 0; j < n; j++) {
      // 每个点照它真正该冒出来的那一刻算（一秒 wispRate 个，匀着冒），不是把这一帧的几个点在这一帧里摊开：
      // 摊开的话，帧率跟 wispRate 对不上时点和点一会儿近一会儿远，一缕烟上隔一段就有一道缺口，看着是一串珠子
      const age = (wispAcc + (n - 1 - j)) / P.wispRate;
      for (let s = 0; s < 3; s++) {
        const off = (s - 1) * 4, y0 = e.y + wy * off, k = WK[s], v = P.wispRise * k * 0.5;
        wisps[s].push({ x0: e.x + wx * off, y0, y: y0 - v * age, age, te: S.t - age, life: P.wispLife * (1 + (s - 1) * 0.06), k, dr: 0, v, w: rateMul });
      }
    }
  }
  function updateParticles(dt) {
    for (const st of wisps) {
      let n = 0;
      for (let i = 0; i < st.length; i++) {
        const p = st[i]; p.age += dt; if (p.age >= p.life) continue;
        p.v = P.wispRise * p.k * (0.5 + 0.5 * Math.min(1, p.age / 0.7));
        p.y -= p.v * dt; p.dr += P.wind * dt * Math.min(1, p.age / 1.2);
        st[n++] = p;
      }
      st.length = n;
    }
    let n = 0;
    for (let i = 0; i < puffs.length; i++) {
      const p = puffs[i]; p.age += dt; if (p.age >= p.life) continue;
      const dr = Math.exp(-p.drag * dt); p.vx *= dr; p.vy *= dr; p.vy -= p.buoy * dt;
      const tx = Math.sin(p.y * 0.013 + S.t * 0.7 + p.rot) + Math.sin((p.x + p.y) * 0.021 - S.t * 0.9);
      const ty = Math.cos(p.x * 0.015 - S.t * 0.6 + p.rot) + Math.sin(p.x * 0.027 + S.t * 0.5);
      const tu = P.turbulence * smooth(0.1, 1.2, p.age);
      p.x += (p.vx + tx * tu * 0.5 + P.wind * 0.6) * dt; p.y += (p.vy + ty * tu * 0.35) * dt; p.rot += p.spin * dt;
      puffs[n++] = p;
    }
    puffs.length = n;
    n = 0;
    for (let i = 0; i < rings.length; i++) {
      const r = rings[i]; r.age += dt; if (r.age >= r.life) continue;
      r.vy *= Math.exp(-0.75 * dt); r.y += r.vy * dt; r.x += P.wind * 0.4 * dt; r.r += (74 * Math.exp(-r.age * 0.85) + 7) * dt;
      rings[n++] = r;
    }
    rings.length = n;
    n = 0;
    for (let i = 0; i < debris.length; i++) {
      const d = debris[i]; d.age += dt; if (d.age >= d.life || d.y > H + 40) continue;
      d.vy += (d.type === 'chunk' ? 900 : d.type === 'flake' ? 520 : 260) * dt;
      if (d.type !== 'chunk') { d.vx *= Math.exp(-1.8 * dt); d.vy *= Math.exp(-0.9 * dt); }
      d.x += d.vx * dt; d.y += d.vy * dt; d.rot += d.vr * dt;
      if (d.type === 'chunk' && !d.broke && d.age > 0.14) {       // 掉下去一小段后碎开
        d.broke = true; d.life = d.age + 0.12;
        const cnt = 6 + Math.round(d.h / 4), cs = Math.cos(d.rot), s_ = Math.sin(d.rot);
        for (let j = 0; j < cnt; j++) {
          const oy = rand(-d.h / 2, d.h / 2), ox = rand(-d.w / 2, d.w / 2);
          debris.push({ type: 'flake', x: d.x + ox * cs - oy * s_, y: d.y + ox * s_ + oy * cs, vx: d.vx + rand(-60, 60), vy: d.vy + rand(-70, 40), rot: rand(TAU), vr: rand(-9, 9), w: rand(1.5, 5.5), h: rand(1.2, 4), age: 0, life: rand(0.7, 1.5), g: (150 + rand(70)) | 0 });
        }
        for (let j = 0; j < 3; j++) addPuff(d.x + rand(-6, 6), d.y + rand(-6, 6), d.vx * 0.3 + rand(-20, 20), d.vy * 0.2 + rand(-10, 20), { life: 1.3, s0: 10, s1: 46, a: 0.09, buoy: -20 });
      }
      debris[n++] = d;
    }
    debris.length = n;
    n = 0;
    for (let i = 0; i < sparks.length; i++) {
      const s = sparks[i]; s.age += dt; if (s.age >= s.life) continue;
      s.vy += 500 * dt; s.x += s.vx * dt; s.y += s.vy * dt; sparks[n++] = s;
    }
    sparks.length = n;
  }

  // ---------- 每帧更新 ----------
  function update(dt) {
    const L = S.lt, cg = S.cig, I = S.inh;

    // 打火机：盖子是带一点回弹的弹簧
    const acc = (L.target - L.open) * 380 - L.ov * 24; L.ov += acc * dt; L.open += L.ov * dt;
    if (L.open < 0) { L.open = 0; L.ov *= -0.2; } else if (L.open > 1.06) { L.open = 1.06; L.ov *= -0.2; }
    L.wheelRot = lerp(L.wheelRot, L.wheelTo, 1 - Math.exp(-30 * dt));
    L.flame = lerp(L.flame, L.lit ? 1 : 0, 1 - Math.exp(-(L.lit ? 14 : 30) * dt));
    if (L.home && !ptr.dragging) {
      const k = 1 - Math.exp(-7 * dt); L.x = lerp(L.x, REST.x, k); L.y = lerp(L.y, REST.y, k);
      if (Math.hypot(L.x - REST.x, L.y - REST.y) < 0.5) L.home = false;
    }
    L.vxs = lerp(L.vxs, (L.x - L.px) / dt, 1 - Math.exp(-12 * dt)); L.px = L.x;

    // 用火苗点烟：烟头要在火苗上半段里烤够时间
    if (S.phase === 'ready' && L.lit) {
      const fb = flameBase(), tp = tipPos(), lean = flameLean();
      const d = distSeg(tp.x, tp.y, fb.x + lean * 0.25, fb.y - P.flameHeight * 0.25, fb.x + lean, fb.y - P.flameHeight * 0.82);
      if (d < 22) { cg.lightProg += dt / P.lightTime; cg.glow = Math.max(cg.glow, cg.lightProg * 0.5); if (Math.random() < dt * 9) SFX.crackle(); if (cg.lightProg >= 1) igniteCig(); }
      else { cg.lightProg = Math.max(0, cg.lightProg - dt * 0.6); cg.glow = Math.max(0, cg.glow - dt); }
    } else if (S.phase === 'ready') { cg.lightProg = Math.max(0, cg.lightProg - dt * 0.6); cg.glow = Math.max(0, cg.glow - dt); }

    if (S.phase === 'smoking') {
      const rate = TL / P.burnIdleSec * (I.active ? P.burnInhaleMul : 1) * P.timeScale;
      cg.burn = Math.min(TL - 1, cg.burn + rate * dt);
      const target = (I.active ? P.emberInhale : P.emberIdle) * (1 + 0.08 * fbm(S.t * 3.1));
      cg.glow += (target - cg.glow) * (1 - Math.exp(-dt / (target > cg.glow ? 0.22 : P.emberDecay)));
      if (I.active) {
        I.dur = Math.min(P.inhaleMax, I.dur + dt);
        if (I.dur >= P.inhaleMax && !I.full) { I.full = true; haptic('full'); }
        if (Math.random() < dt * 14) SFX.crackle();
      }
      if (ashLen() > P.ashMax) dropAsh(true);
      if (cg.burn >= TL - 1.5) finish('burnt');
    } else if (S.phase === 'ending') {
      S.endT += dt; cg.glow *= Math.exp(-dt * 6);
      if (S.endKind === 'stub') cg.sink = Math.min(1, cg.sink + dt * 5);
      if (S.endT > 5.2) showEnd();
    }
    cg.kick *= Math.exp(-9 * dt); cg.boost *= Math.exp(-dt / 0.9);
    I.ui = lerp(I.ui, I.active ? 1 : 0, 1 - Math.exp(-10 * dt));

    // 吐烟：开头喷得多，后面变少
    if (S.ex) {
      const E = S.ex; E.t += dt; const u = clamp(E.t / E.dur, 0, 1);
      const want = E.total * (1 - Math.pow(1 - u, 1.8));
      while (E.done < want) {
        E.done++;
        const ang = -Math.PI / 2 - 0.1 + rand(-1, 1) * P.puffSpread * rand(0.3, 1);
        const sp = P.puffSpeed * rand(0.45, 1) * (1 - 0.35 * u);
        addPuff(W * 0.5 + rand(-12, 12), H + 26, Math.cos(ang) * sp, Math.sin(ang) * sp);
      }
      if (u >= 1) S.ex = null;
    }

    // 烟头自己冒的细烟：吸气时被吸走大半，刚吸完的一小会儿更浓
    if (cg.lit && (S.phase === 'smoking' || (S.phase === 'ending' && S.endT < 0.35))) {
      emitWisp(dt, emberPos(), I.active ? 0.25 : 1 + 0.9 * cg.boost);
    }
    updateParticles(dt);
    RAIN.update(dt, puffs);
    updateHud();
  }

  // ---------- 画 ----------
  function rr(c, x, y, w, h, r) {
    const [a, b, cc, d] = Array.isArray(r) ? r : [r, r, r, r];
    c.beginPath(); c.moveTo(x + a, y); c.lineTo(x + w - b, y); c.quadraticCurveTo(x + w, y, x + w, y + b);
    c.lineTo(x + w, y + h - cc); c.quadraticCurveTo(x + w, y + h, x + w - cc, y + h);
    c.lineTo(x + d, y + h); c.quadraticCurveTo(x, y + h, x, y + h - d);
    c.lineTo(x, y + a); c.quadraticCurveTo(x, y, x + a, y); c.closePath();
  }
  function edge(yBase, amp, seed) {          // 横跨烟身的一条不规则边
    const pts = [];
    for (let i = 0; i <= 8; i++) pts.push([-CW / 2 + CW * i / 8, yBase + amp * sn(i * 1.73 + seed + S.cig.burn * 0.09)]);
    return pts;
  }

  function drawCig(c) {
    const cg = S.cig, hw = CW / 2, yF = -(CL - cg.burn), g1 = cg.glow;
    c.save(); c.translate(CB.x, CB.y + cg.sink * 10); c.rotate(CA + 0.05 * cg.kick * Math.sin(S.t * 42));

    // 滤嘴
    c.beginPath(); c.moveTo(-hw, -FL); c.lineTo(hw, -FL); c.lineTo(hw, -3); c.quadraticCurveTo(hw, 0, hw - 3, 0);
    c.lineTo(-hw + 3, 0); c.quadraticCurveTo(-hw, 0, -hw, -3); c.closePath();
    c.fillStyle = PAT.cork; c.fill();
    c.fillStyle = '#f3d992'; c.fillRect(-hw, -FL, CW, 2.4);
    c.fillStyle = 'rgba(243,217,146,.75)'; c.fillRect(-hw, -FL + 5.2, CW, 1.1);

    // 烟纸
    const sc = Math.max(cg.lit ? 1 : 0, cg.lightProg);
    const lower = sc > 0 ? edge(yF, 2.4 * sc, 5) : [[-hw, yF], [hw, yF]];
    c.beginPath(); c.moveTo(-hw, -FL); for (const p of lower) c.lineTo(p[0], p[1]); c.lineTo(hw, -FL); c.closePath();
    c.fillStyle = '#f5f2ea'; c.fill();
    c.save(); c.clip();
    c.strokeStyle = 'rgba(110,100,85,.08)'; c.lineWidth = 0.6; c.beginPath();
    for (let y = -FL - 3; y > yF - 4; y -= 3.1) { c.moveTo(-hw, y); c.lineTo(hw, y); }
    c.stroke();
    if (sc > 0) {                              // 烧焦的一圈，和火星映在纸上的光
      let g = c.createLinearGradient(0, yF - 3, 0, yF + 18);
      g.addColorStop(0, `rgba(22,13,8,${0.95 * sc})`); g.addColorStop(0.3, `rgba(86,52,26,${0.7 * sc})`);
      g.addColorStop(0.6, `rgba(170,128,80,${0.3 * sc})`); g.addColorStop(1, 'rgba(170,128,80,0)');
      c.fillStyle = g; c.fillRect(-hw, yF - 4, CW, 24);
      g = c.createLinearGradient(0, yF, 0, yF + 80);
      g.addColorStop(0, `rgba(255,140,50,${0.42 * g1})`); g.addColorStop(1, 'rgba(255,140,50,0)');
      c.fillStyle = g; c.fillRect(-hw, yF - 4, CW, 86);
    }
    c.restore();

    if (!cg.lit) {                             // 没点着：露出烟丝
      c.fillStyle = '#5a3d22'; c.fillRect(-hw + 0.5, yF - 2.6, CW - 1, 3.2);
      for (let i = 0; i < 16; i++) { c.fillStyle = hash(i + 2) > 0.5 ? 'rgba(170,120,60,.8)' : 'rgba(40,25,12,.8)'; c.fillRect(-hw + 1 + hash(i) * (CW - 3), yF - 2.6 + hash(i + 9) * 2, 1.6, 1.1); }
      if (cg.lightProg > 0) { c.fillStyle = `rgba(255,120,30,${0.8 * cg.lightProg})`; c.fillRect(-hw + 0.5, yF - 2.6, CW - 1, 3.2); }
    } else {
      const al = ashLen(), top = edge(yF - EH, 1.8, 31), expose = 1 - smooth(0, 6, al);
      // 火星
      c.beginPath(); c.moveTo(lower[0][0], lower[0][1]); for (const p of lower) c.lineTo(p[0], p[1]);
      for (let i = top.length - 1; i >= 0; i--) { const p = top[i], q = p[0] / hw; c.lineTo(p[0] * (1 - 0.14 * expose * Math.abs(q)), p[1] - expose * 5 * (1 - q * q)); }
      c.closePath();
      c.save(); c.clip();
      c.fillStyle = `rgb(${lerp(46, 150, g1) | 0},${lerp(12, 40, g1) | 0},${lerp(6, 10, g1) | 0})`;
      c.fillRect(-hw - 2, yF - EH - 10, CW + 4, EH + 16);
      c.globalCompositeOperation = 'lighter';
      for (let i = 0; i < 8; i++) {
        const cx = -hw + CW * (i + 0.5) / 8 + sn(i * 3.1 + cg.burn * 0.05) * 1.6, cy = yF - EH * 0.5 + sn(i * 7.7 + cg.burn * 0.07) * 2 - expose * 2;
        const fl = clamp(0.55 + 0.45 * sn(S.t * (2.2 + i * 0.6) + i * 13), 0, 1) * Math.min(1, g1 * 1.2), r = 5 + 3 * hash(i + 3);
        const g = c.createRadialGradient(cx, cy, 0, cx, cy, r);
        g.addColorStop(0, `rgba(255,${(190 + 40 * g1) | 0},${(90 + 60 * g1) | 0},${fl})`); g.addColorStop(0.5, `rgba(255,90,15,${0.6 * fl})`); g.addColorStop(1, 'rgba(255,60,0,0)');
        c.fillStyle = g; c.fillRect(cx - r, cy - r, r * 2, r * 2);
      }
      c.restore();
      // 烟灰
      if (al > 0.8) {
        const topY = yF - EH - al, n = 6;
        c.beginPath(); c.moveTo(top[0][0], top[0][1]); for (const p of top) c.lineTo(p[0], p[1]);
        for (let i = n; i >= 0; i--) { const q = i / n * 2 - 1; c.lineTo(q * hw * 0.9, topY + 1.6 * sn(i * 2.3 + cg.ashBase * 0.21) - 2.4 * (1 - q * q)); }
        c.closePath();
        c.save(); c.clip();
        c.fillStyle = PAT.ash; c.fillRect(-hw - 2, topY - 8, CW + 4, al + 18);
        c.fillStyle = shade; c.fillRect(-hw - 2, topY - 8, CW + 4, al + 18);
        const g = c.createLinearGradient(0, yF - EH, 0, yF - EH - 20);
        g.addColorStop(0, `rgba(255,110,30,${0.6 * Math.min(1, g1)})`); g.addColorStop(1, 'rgba(255,110,30,0)');
        c.fillStyle = g; c.fillRect(-hw, yF - EH - 20, CW, 22);
        c.restore();
      }
    }
    // 整根烟的圆柱明暗
    c.fillStyle = shade; c.fillRect(-hw, yF + 2.5, CW, CL - cg.burn - 2.5);
    c.restore();
  }

  function drawLighter(c) {
    const L = S.lt, hw = BW / 2, warm = L.flame;
    c.save(); c.translate(L.x, L.y); c.rotate(clamp(L.vxs * 0.00035, -0.1, 0.1));
    if (L.open > 0.03) {
      rr(c, -30, -46, 60, 52, [4, 4, 0, 0]); c.fillStyle = G.insert; c.fill();                    // 内胆
      c.fillStyle = 'rgba(10,10,12,.85)';
      for (const [hx, hy] of HOLES) { c.beginPath(); c.arc(hx, hy, 3.1, 0, TAU); c.fill(); }
      c.fillStyle = '#d9ccb0'; rr(c, -8.5, -55, 5, 10, 1.5); c.fill();                            // 棉芯
      c.fillStyle = '#2b2118'; rr(c, -8.5, -56, 5, 3.5, 1.2); c.fill();
      c.save(); c.translate(17, -44);                                                             // 火轮
      c.fillStyle = '#2e3035'; c.beginPath(); c.arc(0, 0, 11, 0, TAU); c.fill();
      c.rotate(L.wheelRot); c.strokeStyle = 'rgba(190,195,205,.55)'; c.lineWidth = 1; c.beginPath();
      for (let i = 0; i < 18; i++) { const a = i / 18 * TAU; c.moveTo(Math.cos(a) * 7.5, Math.sin(a) * 7.5); c.lineTo(Math.cos(a) * 11, Math.sin(a) * 11); }
      c.stroke(); c.fillStyle = '#83868d'; c.beginPath(); c.arc(0, 0, 3, 0, TAU); c.fill();
      c.restore();
      if (warm > 0.01) {                                                                          // 火光映在内胆上
        c.save(); c.globalCompositeOperation = 'lighter';
        const g = c.createRadialGradient(-6, -50, 0, -6, -50, 62);
        g.addColorStop(0, `rgba(255,160,70,${0.4 * warm})`); g.addColorStop(1, 'rgba(255,160,70,0)');
        c.fillStyle = g; rr(c, -30, -46, 60, 52, [4, 4, 0, 0]); c.fill(); c.restore();
      }
    }
    rr(c, -hw, 0, BW, BH, [2, 2, 8, 8]); c.fillStyle = G.metal; c.fill(); c.fillStyle = G.bodyV; c.fill();    // 机身
    c.strokeStyle = 'rgba(255,255,255,.28)'; c.lineWidth = 1; c.beginPath(); c.moveTo(-hw + 2, 1); c.lineTo(hw - 2, 1); c.stroke();
    c.save(); c.translate(-hw, 0); c.rotate(-L.open * 1.98);                                      // 盖子，绕左上角的铰链转
    rr(c, 0, -LH, BW, LH, [8, 8, 2, 2]); c.fillStyle = G.metalLid; c.fill(); c.fillStyle = G.lidV; c.fill();
    c.strokeStyle = 'rgba(0,0,0,.4)'; c.beginPath(); c.moveTo(1, -0.5); c.lineTo(BW - 1, -0.5); c.stroke();
    c.restore();
    c.fillStyle = '#4b4d52'; rr(c, -hw - 2.5, -7, 5, 14, 2); c.fill();                            // 铰链
    c.restore();
  }

  function drawFlame(c) {
    const L = S.lt, k = L.flame; if (k < 0.02) return;
    const b = flameBase(), x = b.x, y = b.y;
    const h = P.flameHeight * k * (1 + P.flameFlicker * fbm(S.t * 8.3));
    const w = P.flameWidth * (0.85 + 0.15 * k) * (1 + P.flameFlicker * 0.5 * fbm(S.t * 6.1 + 50));
    const lean = flameLean() + fbm(S.t * 5.2 + 20) * w * 1.5 * P.flameFlicker;
    c.save();
    c.globalCompositeOperation = 'lighter';
    let g = c.createRadialGradient(x + lean * 0.4, y - h * 0.45, 0, x + lean * 0.4, y - h * 0.45, h * 2.4);
    g.addColorStop(0, `rgba(255,150,60,${0.30 * k})`); g.addColorStop(0.4, `rgba(255,110,30,${0.10 * k})`); g.addColorStop(1, 'rgba(255,110,30,0)');
    c.fillStyle = g; c.fillRect(x - h * 2.5, y - h * 3, h * 5, h * 5);
    c.globalCompositeOperation = 'source-over';
    const shape = (sx, sy) => {
      const ww = w * sx, hh = h * sy, tX = x + lean * sy, tY = y - hh;
      c.beginPath(); c.moveTo(x - ww * 0.5, y - 1);
      c.bezierCurveTo(x - ww * 0.95, y - hh * 0.38, tX - ww * 0.22 + lean * 0.15, tY + hh * 0.3, tX, tY);
      c.bezierCurveTo(tX + ww * 0.22 + lean * 0.15, tY + hh * 0.3, x + ww * 0.95, y - hh * 0.38, x + ww * 0.5, y - 1);
      c.quadraticCurveTo(x, y + ww * 0.3, x - ww * 0.5, y - 1); c.closePath();
    };
    c.shadowColor = 'rgba(255,160,50,.9)'; c.shadowBlur = 16 * K;
    shape(1, 1); g = c.createLinearGradient(0, y, 0, y - h);
    g.addColorStop(0, 'rgba(70,120,255,.55)'); g.addColorStop(0.16, 'rgba(255,150,40,.92)'); g.addColorStop(0.5, 'rgba(255,196,80,.95)');
    g.addColorStop(0.85, 'rgba(255,225,140,.75)'); g.addColorStop(1, 'rgba(255,235,170,0)');
    c.fillStyle = g; c.fill();
    c.shadowBlur = 0;
    shape(0.52, 0.62); g = c.createLinearGradient(0, y, 0, y - h * 0.62);
    g.addColorStop(0, 'rgba(120,170,255,.75)'); g.addColorStop(0.3, 'rgba(255,246,220,.95)'); g.addColorStop(1, 'rgba(255,255,255,0)');
    c.fillStyle = g; c.fill();
    c.restore();
  }

  function drawSparks(c) {
    if (!sparks.length) return;
    c.save(); c.globalCompositeOperation = 'lighter'; c.lineCap = 'round';
    for (const s of sparks) {
      const u = s.age / s.life; c.strokeStyle = `rgba(255,${(220 - 90 * u) | 0},${(150 - 110 * u) | 0},${1 - u})`; c.lineWidth = 1.4 * (1 - u * 0.6);
      c.beginPath(); c.moveTo(s.x, s.y); c.lineTo(s.x - s.vx * 0.022, s.y - s.vy * 0.022); c.stroke();
    }
    c.restore();
  }

  function drawDebris(c) {
    for (const d of debris) {
      const u = d.age / d.life; c.save(); c.translate(d.x, d.y); c.rotate(d.rot);
      if (d.type === 'chunk') {
        c.globalAlpha = d.broke ? clamp(1 - (d.age - 0.14) / 0.12, 0, 1) : 1;
        c.fillStyle = PAT.ash; c.fillRect(-d.w / 2, -d.h / 2, d.w, d.h);
        c.fillStyle = 'rgba(0,0,0,.28)'; c.fillRect(-d.w / 2, -d.h / 2, d.w * 0.22, d.h);
      } else if (d.type === 'flake') {
        c.globalAlpha = clamp(1.4 * (1 - u), 0, 1); c.fillStyle = `rgb(${d.g},${d.g},${d.g - 4})`; c.fillRect(-d.w / 2, -d.h / 2, d.w, d.h);
      } else {
        c.globalCompositeOperation = 'lighter'; c.globalAlpha = clamp(1 - u, 0, 1); c.fillStyle = '#ffb057';
        c.beginPath(); c.arc(0, 0, d.w, 0, TAU); c.fill();
      }
      c.restore();
    }
  }

  function renderSmoke() {
    const c = sctx, k2 = K * SMK;
    c.setTransform(1, 0, 0, 1, 0, 0); c.globalCompositeOperation = 'source-over'; c.globalAlpha = 1; c.clearRect(0, 0, SM.width, SM.height);
    c.setTransform(k2, 0, 0, k2, 0, 0);       // 用普通叠加：叠得再多也只是慢慢变浓，不会变成一块死白
    // 细烟：沿着一条会摆动的曲线密密地盖柔和的小圆点，连起来就是一缕烟。
    // 每个点左右偏多少，由它冒出来那一刻的噪声决定，升得越高偏得越多，所以波纹是跟着烟一起往上走的。
    const f = P.wispSwayFreq;
    for (let s = 0; s < 3; s++) {
      const st = wisps[s], seed = WS[s];
      for (let i = 0; i < st.length; i++) {
        const p = st[i], u = p.age / p.life, hgt = p.y0 - p.y, A = P.wispSway * smooth(0, 190, hgt);
        const dx = A * fbm(p.te * f * 1.15 + seed) + A * 0.55 * smooth(90, 380, hgt) * sn(p.te * f * 3.3 + seed * 2.1 + S.t * 0.25);
        const size = Math.max(3.2 / k2, lerp(P.wispWidth0, P.wispWidth1, Math.pow(u, 2)) * 2);
        const a = p.w * P.wispAlpha * (p.v / P.wispRate) / size * 3.4 * Math.min(1, p.age / 0.1) * Math.pow(1 - u, 1.2) * Math.min(1, Math.pow(7 / size, 0.35));
        if (a < 0.003) continue;
        // 散开以后的点又大又淡，隔几个画一个就够了，看不出差别，能省掉大部分绘制
        const skip = size > 44 ? 4 : size > 20 ? 2 : 1; if (i % skip) continue;
        const x = p.x0 + p.dr + dx, full = size * 2.1, aa = a * skip;
        c.globalAlpha = aa > 1 ? 1 : aa; c.drawImage(WISP, x - full / 2, p.y - full / 2, full, full);
      }
    }
    // 烟圈：一圈小烟团，压扁成椭圆，越飘越大越散
    for (const r of rings) {
      const u = r.age / r.life, N = 72, fade = Math.min(1, r.age / 0.25) * Math.pow(1 - u, 1.3);
      const size = 11 + r.r * 0.3 + r.age * 6, brk = 0.16 * smooth(0.8, 3.6, r.age);
      for (let i = 0; i < N; i++) {
        const ang = i / N * TAU, wob = 1 + brk * sn(i * 0.33 + r.seed + r.age * 0.35);
        c.globalAlpha = 0.3 * fade * (0.72 + 0.28 * Math.sin(ang));
        c.drawImage(SOFT, r.x + Math.cos(ang) * r.r * wob - size / 2, r.y + Math.sin(ang) * r.r * 0.36 * wob - size / 2, size, size);
      }
    }
    // 吐出来的烟团
    for (const p of puffs) {
      const u = p.age / p.life, size = lerp(p.s0, p.s1, 1 - Math.pow(1 - u, 2.2));
      const a = p.a * Math.min(1, p.age / 0.14) * Math.pow(1 - u, 1.5); if (a < 0.003) continue;
      const cs = Math.cos(p.rot) * k2, s_ = Math.sin(p.rot) * k2;
      c.setTransform(cs, s_, -s_, cs, p.x * k2, p.y * k2); c.globalAlpha = a;
      c.drawImage(CLOUDS[p.spr], -size / 2, -size / 2, size, size);
    }
    // 统一染成烟的颜色，再让靠近火星和火苗的烟带一点暖光
    c.setTransform(1, 0, 0, 1, 0, 0); c.globalAlpha = 1; c.globalCompositeOperation = 'source-in';
    c.fillStyle = '#cfd7e4'; c.fillRect(0, 0, SM.width, SM.height);
    c.setTransform(k2, 0, 0, k2, 0, 0); c.globalCompositeOperation = 'source-atop';
    const cg = S.cig, L = S.lt;
    if (cg.glow > 0.02) {
      const e = emberPos(), R = 30 + 110 * cg.glow, g = c.createRadialGradient(e.x, e.y, 0, e.x, e.y, R);
      g.addColorStop(0, `rgba(255,150,70,${Math.min(1, 0.85 * cg.glow)})`); g.addColorStop(1, 'rgba(255,150,70,0)');
      c.fillStyle = g; c.fillRect(e.x - R, e.y - R, R * 2, R * 2);
    }
    if (L.flame > 0.02) {
      const b = flameBase(), R = 150, g = c.createRadialGradient(b.x, b.y - 30, 0, b.x, b.y - 30, R);
      g.addColorStop(0, `rgba(255,170,90,${0.7 * L.flame})`); g.addColorStop(1, 'rgba(255,170,90,0)');
      c.fillStyle = g; c.fillRect(b.x - R, b.y - 30 - R, R * 2, R * 2);
    }
  }

  function render() {
    const c = ctx, cg = S.cig, e = emberPos();
    c.setTransform(K, 0, 0, K, 0, 0); c.globalAlpha = 1; c.globalCompositeOperation = 'source-over';
    RAIN.draw(c, { x: e.x, y: e.y, glow: cg.glow });
    if (cg.glow > 0.01) {                       // 火星照亮周围
      c.globalCompositeOperation = 'lighter';
      const R = 60 + 170 * cg.glow, g = c.createRadialGradient(e.x, e.y, 0, e.x, e.y, R);
      g.addColorStop(0, `rgba(255,120,40,${0.34 * cg.glow})`); g.addColorStop(0.35, `rgba(255,90,20,${0.12 * cg.glow})`); g.addColorStop(1, 'rgba(255,90,20,0)');
      c.fillStyle = g; c.fillRect(e.x - R, e.y - R, R * 2, R * 2); c.globalCompositeOperation = 'source-over';
    }
    drawCig(c);
    if (cg.lit && cg.glow > 0.05) {             // 火星的光晕盖在烟身上面一点
      c.globalCompositeOperation = 'lighter';
      const R = 12 + 20 * cg.glow, g = c.createRadialGradient(e.x, e.y, 0, e.x, e.y, R);
      g.addColorStop(0, `rgba(255,150,60,${0.5 * Math.min(1, cg.glow)})`); g.addColorStop(1, 'rgba(255,120,40,0)');
      c.fillStyle = g; c.fillRect(e.x - R, e.y - R, R * 2, R * 2); c.globalCompositeOperation = 'source-over';
    }
    drawLighter(c); drawFlame(c); drawSparks(c);
    renderSmoke();
    c.globalAlpha = 0.86; c.drawImage(SM, 0, 0, W, H); c.globalAlpha = 1;
    drawDebris(c);
    const I = S.inh;
    if (I.ui > 0.02) {                          // 吸气进度圈
      const R = 44, pr = clamp(I.dur / P.inhaleMax, 0, 1);
      c.lineWidth = 1.5; c.strokeStyle = `rgba(255,255,255,${0.14 * I.ui})`; c.beginPath(); c.arc(e.x, e.y, R, 0, TAU); c.stroke();
      c.lineWidth = 2.5; c.lineCap = 'round'; c.strokeStyle = `rgba(240,180,96,${0.95 * I.ui})`;
      c.beginPath(); c.arc(e.x, e.y, R, -Math.PI / 2, -Math.PI / 2 + TAU * pr); c.stroke();
    }
  }

  function buildBG() {
    BG.width = cv.width; BG.height = cv.height;
    const g = BG.getContext('2d'); g.setTransform(K, 0, 0, K, 0, 0);
    let r = g.createRadialGradient(W * 0.42, H * 0.52, 20, W * 0.42, H * 0.52, H * 0.78);
    r.addColorStop(0, '#2a1b12'); r.addColorStop(0.5, '#150e0a'); r.addColorStop(1, '#070504');
    g.fillStyle = r; g.fillRect(0, 0, W, H);
    r = g.createLinearGradient(0, H * 0.72, 0, H);                 // 底部压暗，按钮更清楚
    r.addColorStop(0, 'rgba(0,0,0,0)'); r.addColorStop(1, 'rgba(0,0,0,.5)');
    g.fillStyle = r; g.fillRect(0, H * 0.72, W, H * 0.28);
  }

  // ---------- 界面文字 ----------
  const hud = { big: '', small: '', hint: '', on: null };
  const fmt = (s) => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, '0')}`;
  function hintText() {
    const L = S.lt, cg = S.cig, I = S.inh;
    if (S.phase === 'ending') return S.endT > 1.9 ? '城里又亮了一扇窗' : '';
    if (S.phase === 'done') return '';
    if (S.phase === 'ready') {
      if (L.target === 0) return S.t < 9 && !swiped ? '点一下雨刷；手指在玻璃上划，擦掉雾' : '轻点打火机，打开盖子';
      if (!L.lit) return S.t - L.failT < 1.2 ? '没打着，再搓一下' : '在火轮上往下搓';
      return cg.lightProg > 0.05 ? '再烤一会儿' : '把火苗拖到烟头下面';
    }
    if (I.active) return I.full ? '吸满了，松开' : `吸气 ${I.dur.toFixed(1)} 秒`;
    if (S.ex || S.t - S.exT < 0.4) return '慢慢吐气';
    if (cg.puffs === 0) return '按住屏幕吸气，松开吐气';
    if (S.t - S.exT < 7) return '玻璃起雾了，拿手指擦一下';
    return '';
  }
  function updateHud() {
    const cg = S.cig;
    const big = cg.lit && S.phase !== 'done' ? fmt(S.t - cg.litT) : '—';
    const small = cg.lit ? `吸了 ${cg.puffs} 口` : '还没点';
    if (big !== hud.big) $('statBig').textContent = hud.big = big;
    if (small !== hud.small) $('statSmall').textContent = hud.small = small;
    const h = hintText();
    if (h) { if (h !== hud.hint) $('hint').textContent = hud.hint = h; }
    $('hint').classList.toggle('on', !!h);
    const on = S.phase === 'smoking';
    if (on !== hud.on) { hud.on = on; for (const id of ['btnAsh', 'btnRing', 'btnStub']) $(id).disabled = !on; }
  }
  function showEnd() {
    if (S.phase === 'done') return;
    S.phase = 'done';
    $('endPuffs').textContent = S.endStats.puffs; $('endTime').textContent = fmt(S.endStats.sec);
    $('end').classList.add('on');
  }

  // ---------- 手指 / 鼠标 ----------
  let swiped = false;
  const ptr = { px: 0, py: 0, id: null, mode: '', sx: 0, sy: 0, ox: 0, oy: 0, dragging: false, anchor: 0, struck: false };
  const toStage = (ev) => { const r = cv.getBoundingClientRect(); return { x: (ev.clientX - r.left) / r.width * W, y: (ev.clientY - r.top) / r.height * H }; };
  cv.addEventListener('pointerdown', (ev) => {
    if (ptr.id !== null) return;
    audio();
    const p = toStage(ev), L = S.lt, dx = p.x - L.x, dy = p.y - L.y;
    ptr.sx = p.x; ptr.sy = p.y; ptr.dragging = false; ptr.struck = false; ptr.mode = '';
    if (S.phase !== 'done' && S.phase !== 'ending') {
      if (L.open > 0.6 && Math.hypot(dx - 17, dy + 44) < 24) { ptr.mode = 'wheel'; ptr.anchor = p.y; }
      else if (dx > -48 && dx < 48 && dy > -62 && dy < BH + 8) { ptr.mode = 'lighter'; ptr.ox = dx; ptr.oy = dy; L.home = false; }
      else if (RAIN.onWiper(p.x, p.y)) { RAIN.sweep(); swiped = true; }
      else if (S.phase === 'smoking') { ptr.mode = 'inhale'; startInhale(); }
      else ptr.mode = 'rub';
    }
    ptr.px = p.x; ptr.py = p.y;
    if (!ptr.mode) return;
    ptr.id = ev.pointerId; try { cv.setPointerCapture(ev.pointerId); } catch (e) { /* 忽略 */ }
  });
  cv.addEventListener('pointermove', (ev) => {
    if (ev.pointerId !== ptr.id) return;
    const p = toStage(ev), L = S.lt;
    if (ptr.mode === 'inhale' && S.inh.dur < 0.35 && Math.hypot(p.x - ptr.sx, p.y - ptr.sy) > 9) { endInhale(true); ptr.mode = 'rub'; ptr.px = ptr.sx; ptr.py = ptr.sy; }
    if (ptr.mode === 'rub') { RAIN.wipe(ptr.px, ptr.py, p.x, p.y); swiped = true; ptr.px = p.x; ptr.py = p.y; return; }
    if (ptr.mode === 'wheel') {
      if (p.y - ptr.anchor > 9) { strike(); ptr.struck = true; ptr.anchor = p.y + 6; }
      else if (p.y < ptr.anchor) ptr.anchor = p.y;
    } else if (ptr.mode === 'lighter') {
      if (!ptr.dragging && Math.hypot(p.x - ptr.sx, p.y - ptr.sy) > 6) ptr.dragging = true;
      if (ptr.dragging) { L.x = clamp(p.x - ptr.ox, 118, W - 44); L.y = clamp(p.y - ptr.oy, 150, H - 150); }
    }
  });
  const up = (ev) => {
    if (ev.pointerId !== ptr.id) return;
    if (ptr.mode === 'wheel' && !ptr.struck) strike();
    else if (ptr.mode === 'lighter' && !ptr.dragging) setLid(S.lt.target === 0);
    else if (ptr.mode === 'inhale') endInhale(false);
    ptr.id = null; ptr.mode = ''; ptr.dragging = false;
  };
  cv.addEventListener('pointerup', up); cv.addEventListener('pointercancel', up);
  cv.addEventListener('contextmenu', (e) => e.preventDefault());

  window.addEventListener('keydown', (e) => {
    if (e.target && /INPUT|TEXTAREA/.test(e.target.tagName)) return;
    if (e.code === 'Space') { e.preventDefault(); if (!e.repeat) { audio(); startInhale(); } }
    else if (e.key === 'a' || e.key === 'A') dropAsh(false);
    else if (e.key === 'r' || e.key === 'R') blowRing();
  });
  window.addEventListener('keyup', (e) => { if (e.code === 'Space') endInhale(false); });

  $('btnAsh').onclick = () => dropAsh(false);
  $('btnRing').onclick = () => blowRing();
  $('btnStub').onclick = () => finish('stub');
  $('btnWiper').onclick = () => { audio(); swiped = true; RAIN.sweep(); };
  $('btnAgain').onclick = () => reset();
  $('endAns').onclick = (e) => {
    const a = e.target && e.target.dataset && e.target.dataset.a; if (!a) return;
    $('endQ').textContent = a === 'no' ? '记下了：这次烟瘾过去了。' : '记下了。再做几次深呼吸试试。';
    $('endAns').style.display = 'none';
  };
  $('btnSound').onclick = () => { soundOn = !soundOn; $('btnSound').textContent = soundOn ? '音效 开' : '音效 关'; if (!soundOn && inhaleSnd) { inhaleSnd.stop(); inhaleSnd = null; } };
  $('btnPanel').onclick = () => { $('panel').classList.toggle('hidden'); layout(); };

  // ---------- 调参面板 ----------
  const inputs = {};
  function buildPanel() {
    const root = $('sliders');
    for (const [title, items] of SCHEMA) {
      const h = document.createElement('h3'); h.textContent = title; root.appendChild(h);
      for (const [k, name, mn, mx, step] of items) {
        const lab = document.createElement('label'), n = document.createElement('span'), v = document.createElement('span'), inp = document.createElement('input');
        n.textContent = name; v.className = 'v'; v.textContent = P[k];
        inp.type = 'range'; inp.min = mn; inp.max = mx; inp.step = step; inp.value = P[k];
        inp.oninput = () => { P[k] = +inp.value; v.textContent = P[k]; try { localStorage.setItem(STORE, JSON.stringify(P)); } catch (e) { /* 忽略 */ } };
        lab.append(n, v, inp); root.appendChild(lab); inputs[k] = { inp, v };
      }
    }
    const hr = $('haps');
    for (const k in HAP) { const s = document.createElement('span'); s.textContent = HAP[k][0]; hr.appendChild(s); hapEls[k] = s; }
  }
  $('pSkip').onclick = () => skipLighting();
  $('pNew').onclick = () => reset();
  $('pReset').onclick = () => {
    for (const [, items] of SCHEMA) for (const [k, , , , , def] of items) { P[k] = def; inputs[k].inp.value = def; inputs[k].v.textContent = def; }
    try { localStorage.removeItem(STORE); } catch (e) { /* 忽略 */ }
  };
  $('pExport').onclick = () => {
    const txt = JSON.stringify(P, null, 2), out = $('pOut');
    out.style.display = 'block'; out.value = txt; out.select();
    if (navigator.clipboard) navigator.clipboard.writeText(txt).then(() => { $('pExport').textContent = '已复制'; setTimeout(() => { $('pExport').textContent = '导出参数'; }, 1200); }, () => {});
  };

  // ---------- 布局 ----------
  function layout() {
    const narrow = window.innerWidth < 820, left = $('left'), pad = narrow ? 0 : 14;
    layout.narrow = narrow;
    const s = Math.max(0.2, Math.min((left.clientWidth - pad * 2) / W, (left.clientHeight - pad * 2) / H));
    $('box').style.width = W * s + 'px'; $('box').style.height = H * s + 'px';
    $('phone').style.transform = `scale(${s})`; $('phone').classList.toggle('full', narrow);
    K = Math.min(3, s * Math.min(window.devicePixelRatio || 1, 2.5));
    cv.width = Math.round(W * K); cv.height = Math.round(H * K);
    SM.width = Math.ceil(W * K * SMK); SM.height = Math.ceil(H * K * SMK);
    buildBG(); RAIN.resize(K);
  }
  window.addEventListener('resize', layout);

  // ---------- 主循环 ----------
  let last = performance.now(), paused = false;
  const fps = { n: 0, t0: last };
  function frame(now) {
    let dt = (now - last) / 1000; last = now;
    if (dt > 0.05) dt = 0.05; if (dt <= 0) dt = 0.001;
    if (!paused) { S.t += dt; update(dt); }
    render();
    fps.n++; if (now - fps.t0 > 500) { $('fps').textContent = Math.round(fps.n * 1000 / (now - fps.t0)); fps.n = 0; fps.t0 = now; }
    requestAnimationFrame(frame);
  }

  buildPanel(); layout();
  requestAnimationFrame(frame);

  // 调试用：在控制台里可以直接改状态
  window.proto = { RAIN, S, P, strike, setLid, igniteCig, skipLighting, startInhale, endInhale, dropAsh, blowRing, finish, reset, pause(v) { paused = v; }, render, renderSmoke, wisps, puffs, rings, counts: () => ({ wisps: wisps[0].length * 3, puffs: puffs.length, rings: rings.length }), step(sec) { for (let t = 0; t < sec; t += 1 / 60) { S.t += 1 / 60; update(1 / 60); } render(); } };
})();

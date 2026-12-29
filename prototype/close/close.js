// 近景小样：第一人称抽一根。屏幕底边就是嘴，烟从那里伸出去。
// 这个文件管「走到哪一步了」和「一帧怎么拼起来」；着色器在 shaders.js，城在 town.js，窗外各处在 scenes.js，
// 气流和烟在 smoke.js，烟和打火机的样子在 kit.js。
// 长度单位跟原型一样：画面高 844；x 从画面正中算起，y 从上往下。镜头里的长度是厘米：x 右、y 下、z 往前。
'use strict';
{
  const $ = (id) => document.getElementById(id);
  const cv = $('gl'), stage = $('stage'), say = $('say'), stubBtn = $('stub'), again = $('again'), ringBtn = $('ring'), swap = $('swap');
  const { H, F, TAU, clamp, mix, ss, rng, add, norm, cross, lerp3 } = window.K, KIT = window.KIT;
  const G = window.makeGPU(cv); if (!G) { $('no').style.display = 'grid'; throw new Error('no webgl2 float target'); }
  const scr = (p) => [p[0] / p[2] * F, 422 + p[1] / p[2] * F, 1 / p[2]];   // 镜头里的一点落在画面哪

  // ---------- 一张能平铺的噪声：红的粗、绿的中、蓝的细、透明那一路是白噪声 ----------
  const noi = (() => {
    const N = 256, r = rng(7), out = new Uint8Array(N * N * 4);
    const layer = (per) => {
      const g = new Float32Array(per * per * 2);
      for (let i = 0; i < per * per; i++) { const a = r() * TAU; g[i * 2] = Math.cos(a); g[i * 2 + 1] = Math.sin(a); }
      return (x, y) => {
        const X = x * per, Y = y * per, i = Math.floor(X), j = Math.floor(Y), fx = X - i, fy = Y - j;
        const q = (a, b) => { const k = (((j + b) % per) * per + ((i + a) % per)) * 2; return g[k] * (fx - a) + g[k + 1] * (fy - b); };
        const sx = fx * fx * fx * (fx * (fx * 6 - 15) + 10), sy = fy * fy * fy * (fy * (fy * 6 - 15) + 10);
        return mix(mix(q(0, 0), q(1, 0), sx), mix(q(0, 1), q(1, 1), sx), sy);
      };
    };
    const L = [[layer(5), layer(10)], [layer(18), layer(36)], [layer(60), layer(120)]];
    for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) {
      const k = (y * N + x) * 4;
      for (let c = 0; c < 3; c++) out[k + c] = 255 * clamp(.5 + L[c][0](x / N, y / N) * .72 + L[c][1](x / N, y / N) * .36);
      out[k + 3] = r() * 256;
    }
    return G.image(out, N, N);
  })();
  const air = window.makeAir(G), wisp = window.makeWisp(G, air), mouth = window.makeMouth(air), SC = window.makeScenes(G, noi), town = SC.town;

  // ---------- 声音：先用合成的 ----------
  const snd = (() => {
    let ac = null, out, nb, loops = {};
    function wake() {
      if (!ac) {
        try { ac = new (window.AudioContext || window.webkitAudioContext)(); } catch { return false; }
        out = ac.createDynamicsCompressor(); out.threshold.value = -14; const g = ac.createGain(); g.gain.value = 1.5; out.connect(g).connect(ac.destination);
        nb = ac.createBuffer(1, ac.sampleRate * 3, ac.sampleRate); const d = nb.getChannelData(0); for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
        loop('room', [['lowpass', 430, .3]], .075); loop('draw', [['bandpass', 1250, .55], ['highpass', 500, .5]]); loop('blow', [['bandpass', 760, .5], ['lowpass', 1900, .4]]); loop('fire', [['lowpass', 330, .5]]);
      }
      if (ac.state === 'suspended') ac.resume(); return true;
    }
    function loop(name, fs, g0 = 0) { const s = ac.createBufferSource(), g = ac.createGain(); s.buffer = nb; s.loop = true; let n = s; for (const [t, f, q] of fs) { const b = ac.createBiquadFilter(); b.type = t; b.frequency.value = f; b.Q.value = q; n.connect(b); n = b; } g.gain.value = g0; n.connect(g).connect(out); s.start(0, Math.random() * 2); loops[name] = g.gain; }
    const set = (n, v, k = .06) => { if (ac && loops[n]) loops[n].setTargetAtTime(v, ac.currentTime, k); };
    function burst(t, dur, type, f, q, g) { const s = ac.createBufferSource(), b = ac.createBiquadFilter(), v = ac.createGain(), n = ac.currentTime + t; s.buffer = nb; b.type = type; b.frequency.value = f; b.Q.value = q; v.gain.setValueAtTime(g, n); v.gain.exponentialRampToValueAtTime(1e-4, n + dur); s.connect(b).connect(v).connect(out); s.start(n, Math.random() * 2.5, dur + .02); }
    function bell(t, parts, g) { for (const [f, d, a] of parts) { const o = ac.createOscillator(), v = ac.createGain(), n = ac.currentTime + t; o.frequency.value = f * (1 + (Math.random() - .5) * .012); v.gain.setValueAtTime(0, n); v.gain.linearRampToValueAtTime(g * a, n + .0015); v.gain.exponentialRampToValueAtTime(1e-4, n + d); o.connect(v).connect(out); o.start(n); o.stop(n + d + .02); } }
    const CL = [[2140, .20, .5], [3410, .34, 1], [4870, .26, .7], [6620, .20, .55], [8950, .12, .35], [11200, .07, .2]];
    const on = (f) => (...a) => { if (ac) f(...a); };
    return {
      wake, set,
      open: on(() => { burst(0, .012, 'highpass', 3000, .7, .5); bell(0, CL, .11); bell(.055, CL.map(([f, d, a]) => [f * 1.04, d * .7, a]), .06); }),
      shut: on(() => { burst(0, .03, 'bandpass', 1500, .8, .6); bell(0, [[610, .07, 1], [1180, .08, .8], [2320, .10, .6], [3900, .08, .4]], .105); }),
      strike: on(() => { for (let i = 0; i < 9; i++) burst(i * .0085, .012, 'bandpass', 3600 + i * 330, 1.1, .34 + .1 * Math.random()); }),
      whoomp: on(() => { burst(0, .26, 'lowpass', 420, .7, .8); burst(.005, .16, 'bandpass', 950, .6, .55); }),
      tick: on((g) => burst(0, .002 + Math.random() * .007, 'bandpass', 2200 + Math.random() * 6200, 1.6, g)),
      tap: on(() => { burst(0, .03, 'lowpass', 900, .8, .7); burst(.02, .05, 'bandpass', 2600, .6, .1); }),
      stub: on(() => { for (let i = 0; i < 26; i++) burst(.02 * i + Math.random() * .02, .02, 'bandpass', 1500 + Math.random() * 3500, .9, .16 * (1 - i / 28)); burst(0, .5, 'highpass', 3800, .5, .10); }),
      warm: on(() => bell(0, [[392, 2.6, 1], [587.3, 2.2, .5], [784, 1.8, .28]], .035)),
      hush(q) { if (ac) q ? ac.suspend() : ac.resume(); },
    };
  })();

  // ---------- 选的这一套 ----------
  const pick = { place: 'rooftop', cig: 'regular', skin: 'chrome', tint: 'natural', size: 1, smoke: 'natural', sc: { days: 9, raining: false, christmas: false, progress: .4 } };
  let kit = null;   // 照着选的画好的贴图
  function dress() {
    const c = typeof pick.cig === 'string' ? KIT.CIGS[pick.cig] : pick.cig, s = typeof pick.skin === 'string' ? KIT.SKINS[pick.skin] : pick.skin, a = KIT.paintCig(c), b = KIT.paintLighter(s);
    if (kit) for (const t of kit.tex) G.gl.deleteTexture(t);
    const tex = [a.skin, a.mat, b.skin, b.mat].map((q) => G.image(q)); kit = { tex, c, s, kd: KIT.KINDS[s.kind], cs: tex[0], cm: tex[1], ls: tex[2], lm: tex[3], wrap: KIT.wrap(s), l0: KIT.lin(s.base), l1: KIT.lin(s.cap || '#999999'), l2: KIT.lin(s.accent || '#999999') };
  }

  // ---------- 这一根走到哪了 ----------
  const S = {}; let wins = 0;   // 亮了几扇窗
  const P = { power: 1, spread: 1, dense: 1, life: 1 };   // 这一口怎么吐的，都是平常的几倍（App 里对着手机吹有轻有重，见 CloseScene 的 Plume；网页上一直是 1）
  function fresh(first) {
    Object.assign(S, { mode: first ? 'door' : 'wait', t: 0, press: false, stir: false, held: 0, pose: 1, poseV: 0, show: first ? -.9 : -.2, focus: first ? 1 : 0, light: first ? .10 : 1, lt: 0, lid: 0, lidV: 0, lidTo: 0, flame: 0, flameTo: 0, flare: 0, age: 0, wheel: 0, slosh: 0, sloshV: 0, tl: 0, catch: 0, lit: false, burn: 0, ash: .02, heat: 0, draw: 0, inh: 0, puffs: 0, exh: 0, exhT: 0, exhS: 0, jerk: 0, gone: 0, bend: 0, wins0: wins, where: pick.place, cut: 0 }, first ? { zoom: 1, zx: 0, zy: 430, pan: 0 } : {});
  }
  const calm = matchMedia('(prefers-reduced-motion: reduce)').matches ? .25 : 1;   // 手机上开了「减弱动态效果」的，镜头少动
  let T = 0, dist = 5200, mineK = 0, sparks = [], kicks = [], look = { x: 0, y: 0, tx: 0, ty: 0 }, stirs = [], pd = null, sight = null;
  const R1 = rng(3);
  fresh(true);
  let said = '';
  function tell(a, b = '') { const k = a + b; if (said === k) return; said = k; if (!a) { say.classList.remove('on'); return; } say.innerHTML = ''; say.append(a); if (b) { const s = document.createElement('small'); s.textContent = b; say.append(s); } say.classList.add('on'); }
  const LIPS = norm([.004, -.365, .931]), HAND = norm([-.42, -.62, .66]), MOUTH = [.02, 3.95, 7.4], HELD = [1.0, 1.55, 12.5];   // 叼着时嘴在哪、拿着时火头在哪
  function pose() {
    const p = S.pose, w = (1 - p * .6) * calm, long = kit.c.len, sw = [Math.sin(T * .83) * .035 + Math.sin(T * 1.91 + 1) * .014, Math.sin(T * .67 + 2) * .040, 0];
    const ax = norm(add(lerp3(HAND, LIPS, p), [sw[0] * .16 * w, sw[1] * .16 * w + S.jerk * .10, 0]));
    const full = lerp3(HELD, add(MOUTH, LIPS, long), p);   // 没烧的时候火头在哪
    let tip = add(add(full, ax, -S.burn * .72), sw, w);
    tip = add(tip, [look.x * .10, (1 - ss(0, 1, S.show)) * 5.5 + S.gone * 6 + S.jerk * .22, 0]);
    const up = [0, -1, 0], U = norm(cross(ax, up)), V = cross(U, ax);
    return { tip, ax, U, V, base: long - S.burn };
  }
  /// 手里那样东西（打火机、火柴、火柴盒）朝哪：往后仰、侧过来、歪着
  const axes = (pitch, yaw, roll) => {
    let x = [1, 0, 0], y = [0, -Math.cos(pitch), -Math.sin(pitch)], z = cross(x, y); const c = Math.cos(yaw), s = Math.sin(yaw); [x, z] = [add(x.map((v) => v * c), z, s), add(z.map((v) => v * c), x, -s)];
    const r = (v) => [v[0] * Math.cos(roll) - v[1] * Math.sin(roll), v[0] * Math.sin(roll) + v[1] * Math.cos(roll), v[2]]; return [r(x), r(y), r(z)];
  };
  const matOf = ([x, y, z]) => [x[0], y[0], z[0], x[1], y[1], z[1], x[2], y[2], z[2]], BIG = 1.02;   // 打火机画多大：下半截要伸到画面外面去，像拿在手里
  const BOX = { o: [-1.75, 5.55, 14.6], ax: axes(.52, .16, -.20) };   // 火柴盒在左下角
  function lighterPose() {
    const kd = kit.kd, k = ss(0, 1, S.lt), match = kit.s.kind === 'match', gap = { flip: .80, plastic: .78, torch: .98, arc: .06, match: .62 }[kit.s.kind], tip = add(MOUTH, LIPS, kit.c.len), root = [...kd.root]; if (match) root[1] -= S.age * .20 > 1.9 ? 1.9 : S.age * .20;
    let wick = [tip[0] - .31 + Math.sin(T * 1.3) * .03, tip[1] + gap + Math.sin(T * 1.7) * .03 + look.y * .05, tip[2] + .27], roll = kd.roll + (1 - k) * .35, box = 0;
    if (match) {   // 先在盒子边上划一下，再送过来
      const at = (u) => add(add(add(BOX.o, BOX.ax[0], u * BIG), BOX.ax[1], 1.86 * BIG), BOX.ax[2], .55), t = S.tl, a = at(-2.1 + 4.3 * ss(.24, .50, t)), g = ss(.56, 1.12, t); box = ss(0, .22, t) * ss(1.5, .8, t); wick = add(lerp3(a, wick, g), [0, -1, 0], Math.sin(g * Math.PI) * .5); roll = mix(.95, kd.roll, g); wick = add(wick, [2.4 + S.wag * .6, 6.5, 0], 1 - k); roll += S.wag * .5;
    } else wick = add(wick, [-2.6, 7.6, 0], 1 - k);
    const [x, y, z] = axes(.34, -.24, roll), o = add(add(add(wick, x, -root[0] * BIG), y, -root[1] * BIG), z, -root[2] * BIG);
    return { o, m: matOf([x, y, z]), x, y, z, wick, box, lean: roll };
  }
  // 每一类怎么打着：几秒开盖、几秒搓、几秒有火
  const ACT = { flip: { open: .34, strike: [.80, 1.12], on: 1.12 }, plastic: { strike: [.44, .82], on: .82 }, torch: { press: .60, on: .63 }, arc: { open: .34, press: .82, on: .86 }, match: { scrape: .26, on: .47 } };
  function down() {
    snd.wake(); if (S.mode === 'door') return; S.press = true; S.held = 0; S.stir = false; if (S.exh > 0) S.exh = Math.min(S.exh, Math.max(S.exhT, 0) + .12);
    if (S.mode === 'end' && S.t > 5) { fresh(false); S.press = false; }
  }
  const putOut = () => { S.flameTo = 0; if (S.lidTo) { S.lidTo = 0; setTimeout(() => snd.shut(), 90); } };
  function up() {
    snd.wake(); if (S.mode === 'door') { S.mode = 'wait'; S.t = 0; return; }
    if (!S.press) return; S.press = false; if (S.stir && S.inh < .12) return;
    if (S.mode === 'light') { if (S.lit) { S.mode = 'smoke'; S.t = 0; breathe(); } else { S.mode = 'wait'; S.t = 0; } putOut(); }
    else if (S.mode === 'smoke') { if (S.held < .2 && S.inh < .12) { if (S.where === 'rain') SC.pane.sweep(); flick(); } else breathe(); }
  }
  function breathe() { if (S.inh > .12) { S.puffs++; S.exhS = clamp(S.inh / 2.2, .35, 1.15); S.exh = .55 + S.inh * .62; S.exhT = -.32; } S.inh = 0; }
  function flick() {
    S.jerk = 1; snd.tap(); if (S.ash < .55) return; const wide = kit.c.R / .4;
    const q = pose(), e = scr(add(q.tip, q.ax, S.ash * .6)); const big = clamp(S.ash / 1.2, .5, 1.4); for (let i = 0; i < 44 * big; i++) { const c = i < 5, hot = !c && R1() < .16; sparks.push({ x: e[0] + (R1() - .5) * 38 * wide, y: e[1] + (R1() - .5) * 26, vx: (R1() - .5) * (c ? 40 : 110), vy: -30 + R1() * 80, g: c ? 780 : 420 + R1() * 300, t: 0, life: .9 + R1() * .7, hot: hot ? 1 : 0, r: hot ? .9 : c ? (5 + R1() * 5 * big) * wide : .8 + R1() * 2.6 }); }
    S.ash = .30;
  }
  function finish() { if (S.mode !== 'smoke') return; S.mode = 'end'; S.t = 0; S.press = false; S.inh = 0; snd.stub(); if (S.where === 'rain') SC.pane.sweep(); }
  stubBtn.addEventListener('click', finish);
  ringBtn.addEventListener('click', () => { if (S.mode === 'smoke' && S.puffs) { mouth.ring(1, (R1() - .5) * .8); snd.tick(.12); } });
  // 没点着的时候，底下三个淡淡的字：换个地方、换打火机、换烟
  const PLACES = [['rooftop', {}, '窗边'], ['train', {}, '高铁'], ['plane', {}, '飞机'], ['sea', {}, '海边'], ['rain', {}, '雨夜，车里'], ['rooftop', { days: 26 }, '窗边，天快亮了'], ['rooftop', { christmas: true }, '窗边，圣诞'], ['dark', {}, '暗处']]; let nth = [0, 0, 0];
  const own = [{ ...KIT.CIGS.regular, name: '自己做的：星空', paper: '#22304F', pattern: 'stars', color2: '#F3E3B0', foil: 1, filter: 'white', filterColor: '#22304F', trim: '#D9B866' }, { ...KIT.CIGS.regular, name: '自己做的：印几个字', text: '最后一根', ink: '#A3221E' }, { ...KIT.CIGS.regular, name: '自己做的：菱格', paper: '#14463C', pattern: 'diamonds', color2: '#D9B45F', foil: 1 }];
  const ownLt = [{ kind: 'flip', name: '自己做的：刻字', base: '#CFCECA', metal: 1, text: '不抽了', ink: '#2A2A2E' }, { kind: 'plastic', name: '自己做的：圆点', base: '#3EBF8E', cap: '#D9D6D0', accent: '#2A2A2E', pattern: 'dots', color2: '#FFFFFF' }];
  const cigs = [...Object.values(KIT.CIGS), ...own], skins = [...Object.values(KIT.SKINS), ...ownLt];
  swap.addEventListener('click', (e) => { const k = +e.target.dataset.k; if (S.mode !== 'wait' || !e.target.dataset.k) return; nth[k]++; let name = '';
    if (k === 0) { const [p, sc, n] = PLACES[nth[0] % PLACES.length]; pick.place = S.where = p; pick.sc = { days: 9, raining: false, christmas: false, progress: .4, ...sc }; SC.pane.clear(); name = n; } else if (k === 1) { pick.skin = skins[nth[1] % skins.length]; name = pick.skin.name; } else { pick.cig = cigs[nth[2] % cigs.length]; name = pick.cig.name; }
    if (k) dress(); S.t = -1.6; tell(name); });
  const isButton = (e) => e.target.closest && e.target.closest('button');
  stage.addEventListener('pointerdown', (e) => { if (isButton(e)) return; e.preventDefault(); try { stage.setPointerCapture(e.pointerId); } catch { /* 合成的事件抓不住，不要紧 */ } const q = at(e); pd = { ...q, x0: q.x, y0: q.y }; down(); });
  stage.addEventListener('touchstart', (e) => { if (!isButton(e)) e.preventDefault(); }, { passive: false });
  stage.addEventListener('pointermove', (e) => { const q = at(e); look.tx = clamp(q.x / (G.W / 2), -1, 1); look.ty = clamp((q.y - 422) / 422, -1, 1); if (pd) { const dx = q.x - pd.x, dy = q.y - pd.y; if (S.held < .24 && Math.hypot(q.x - pd.x0, q.y - pd.y0) > 14) S.stir = true; if (Math.hypot(dx, dy) > 3) { stirs.push([q.x, q.y, dx, dy]); pd.x = q.x; pd.y = q.y; } } });
  stage.addEventListener('touchend', () => snd.wake());   // 苹果手机上，手指抬起来才算「人点过了」，声音才放得出来
  for (const k of ['pointerup', 'pointercancel']) stage.addEventListener(k, () => { pd = null; up(); });
  addEventListener('contextmenu', (e) => e.preventDefault());
  addEventListener('keydown', (e) => { if (e.code === 'Space' && !e.repeat) { e.preventDefault(); down(); } }); addEventListener('keyup', (e) => { if (e.code === 'Space') up(); });
  function at(e) { const r = stage.getBoundingClientRect(); return { x: ((e.clientX - r.left) / r.width - .5) * G.W, y: (e.clientY - r.top) / r.height * H }; }

  function step(dt) {
    T += dt; S.t += dt; if (S.press) S.held += dt; const kind = kit.s.kind, act = ACT[kind], city = S.where === 'rooftop' || S.where === 'rain';
    const go = (v, to, k) => v + (to - v) * (1 - Math.exp(-dt * k)), speed = S.where === 'plane' ? 240 : 82 * (1 - .8 * ss(.94, 1, pick.sc.progress)); dist += speed * dt; S.speed = speed;
    look.x = go(look.x, look.tx, 3); look.y = go(look.y, look.ty, 3);
    if (S.mode !== 'door') { S.show = Math.min(1, S.show + dt / 1.6); S.light = go(S.light, 1, 1.5); } S.jerk = go(S.jerk, 0, 11);
    if (S.mode === 'wait' && S.press && S.lt < .05) { S.mode = 'light'; S.t = 0; S.tl = 0; S.catch = 0; S.age = 0; }
    if (S.mode === 'light') {
      const a = S.tl; S.tl += dt; const pass = (x) => a < x && S.tl >= x, burst = (n, spread, from, power, tint) => { const l = lighterPose(), q = scr(add(l.wick, l.y, .05)); for (let i = 0; i < n; i++) { const g = from + R1() * spread, v = power * (.3 + R1()); sparks.push({ x: q[0] + (kind === 'match' ? 0 : 26) + R1() * 8, y: q[1] - 6, vx: Math.cos(g) * v - (kind === 'match' ? -60 : 130), vy: Math.sin(g) * v, g: 700, t: 0, life: .10 + R1() * .26, hot: 1, r: .7 + R1() * .8, line: 1, tint }); } };
      if (act.open && pass(act.open)) { S.lidTo = 1; snd.open(); }
      for (const x of act.strike || []) if (pass(x)) { snd.strike(); S.wheel += 1.3; burst(kind === 'plastic' ? 18 : 26, 1.5, -1.9, 420); }
      if (act.press && pass(act.press)) snd.tap(); if (act.scrape && S.tl > act.scrape && S.tl < act.on && R1() < dt * 60) { if (R1() < .3) snd.strike(); burst(3, 1.6, -2.4, 260); }
      if (pass(act.on)) { S.flameTo = 1; S.flare = 1; S.age = 0; snd.whoomp(); if (kind === 'match') burst(22, 3, -3.1, 300); }
      if (S.flame > .7 && (kind !== 'match' || S.tl > 1.1)) S.catch += dt / (1.05 * kit.c.light);
      if (S.catch >= 1 && !S.lit) { S.lit = true; S.heat = .8; S.ash = .24; S.doneAt = S.tl; }
      if (S.lit && S.tl > S.doneAt + 1.1) S.flameTo = 0;
      if (S.lit && S.tl > S.doneAt + 1.4 && S.lidTo) { S.lidTo = 0; snd.shut(); }
    }
    const lighterUp = S.mode === 'light' && !(S.lit && S.tl > S.doneAt + 1.6) ? 1 : 0;
    S.lt = clamp(S.lt + (lighterUp ? dt / .5 : -dt / .55)); S.flare = go(S.flare, 0, 5); if (S.flame > .1) S.age += dt; S.wag = kind === 'match' && !S.flameTo && S.lt > 0 && S.tl > 1 ? Math.sin(T * 38) * ss(0, .3, S.lt) : 0;
    S.lidV += ((S.lidTo * kit.kd.lid - S.lid) * 420 - S.lidV * 26) * dt; S.lid += S.lidV * dt; if (S.lid < 0) { S.lid = 0; S.lidV *= -.25; }
    S.sloshV += ((-Math.tan(.24) * 0 - S.slosh) * 60 - S.sloshV * 2.4 + (lighterUp ? 1 : -1) * (S.lt > .02 && S.lt < .98 ? 9 : 0)) * dt; S.slosh += S.sloshV * dt;
    S.flame = go(S.flame, S.flameTo, S.flameTo ? (kit.kd.fire === 0 ? 9 : 22) : 16);
    const sucking = S.press && !S.stir && ((S.mode === 'smoke' && S.held > .16) || (S.mode === 'light' && S.catch > .35));
    const toLips = S.mode === 'wait' || S.mode === 'light' || (S.mode === 'smoke' && (S.press && !S.stir && S.held > .12 || S.exhT < .15 && S.exh > 0)) ? 1 : 0;
    S.poseV += ((toLips - S.pose) * 95 - S.poseV * 17) * dt; S.pose = clamp(S.pose + S.poseV * dt, -.05, 1.05);
    S.draw = go(S.draw, sucking && S.pose > .7 && (S.inh < 3.6) ? 1 : 0, sucking ? 3.4 : 7);
    if (sucking && S.draw > .1) S.inh += dt;
    if (S.mode === 'smoke' && S.inh > 3.7) up();
    if (S.lit) {
      const eat = (.010 + .185 * S.draw) * kit.c.burn * dt; if (S.mode !== 'end') { S.burn += eat; S.ash += eat * .92; }
      const to = S.mode === 'end' ? 0 : .40 + .05 * Math.sin(T * 1.3) + .03 * Math.sin(T * 3.7) + S.draw * .75; S.heat = go(S.heat, to, S.mode === 'end' ? 5 : S.draw > .3 ? 5 : 1.7);
      if (S.ash > 2.1 && S.draw < .1) flick();
      if (S.burn > kit.c.len * .5 && !S.press && S.exh <= 0) finish();
      if (S.draw > .15) { let n = dt * 46 * S.draw; while (R1() < n) { snd.tick(.03 + .34 * R1() ** 5); n -= 1; } }
      if (S.draw > .5 && R1() < dt * 1.6) { const q = pose(), e = scr(q.tip); sparks.push({ x: e[0] + (R1() - .5) * 30, y: e[1] - 6, vx: (R1() - .5) * 60, vy: -40 - R1() * 90, g: -30, t: 0, life: .5 + R1() * .7, hot: 1, r: .8 }); }
    }
    const glance = S.mode === 'smoke' && !S.press && sight && !(S.exh > 0);   // 窗外有东西来了，眼睛看过去
    S.focus = go(S.focus, S.mode === 'door' || S.mode === 'light' ? 1 : S.mode === 'smoke' ? (S.press ? 1 : glance ? .14 : .86) : 0, S.mode === 'end' ? (S.t > .9 ? 1.25 : .2) : S.mode === 'wait' ? 1.7 : glance ? 1.8 : 3.2);
    if (S.mode === 'end') {   // 在别处抽的：淡黑一下，换到那座城
      const late = city && S.where === pick.place ? 0 : 1.1; S.gone = ss(.1, .8, S.t); if (late) { S.cut = ss(.9, 1.5, S.t) * ss(2.5, 1.7, S.t); if (S.t > 1.6) { S.where = 'rooftop'; S.focus = Math.max(S.focus, .35 * ss(2.6, 1.6, S.t)); } }
      if (S.t > 2.4 + late) { if (wins === S.wins0) { wins = Math.min(wins + 1, town.mine.length); snd.warm(); } } const k = ss(1.2 + late, 6.5 + late, S.t), m = town.mine[Math.min(S.wins0, town.mine.length - 1)]; S.zx = m.x; S.zy = m.y; S.zoom = 1 + .42 * k * calm; S.pan = .62 * k * calm; mineK = go(mineK, S.t > 2.4 + late ? 1 : 0, 1.4);
    } else { S.zoom = go(S.zoom, 1, 1.5); S.pan = go(S.pan, 0, 1.5); mineK = go(mineK, 0, 1.4); }
    if (sight) { sight.t += dt; if (sight.tap >= 0) sight.tap += dt; if (sight.t > sight.dur) sight = null; }
    // 气流：嘴里吹出来的、烟头烤热的、手指搅的、窗缝里进来的一点点
    const q = pose(), e = scr(add(q.tip, q.ax, Math.min(S.ash, .3) * .5)), thick = Math.sqrt(kit.c.R / .4);
    S.puff = 0; S.still = (S.still || 0) + dt;
    for (const c of kicks) { c.t += dt; air.push(c.x, c.y, c.r, c.fx * dt, c.fy * dt, 0); } kicks = kicks.filter((c) => c.t < c.life);
    if (S.exh > 0) {
      S.exhT += dt; if (S.exhT > 0) {
        const k = ss(0, .34, S.exhT) * ss(S.exh, S.exh * .45, S.exhT); S.puff = k * S.exhS; if (S.puff > .02) S.still = 0;
        const go = S.exhT / S.exh, w = clamp(.4 + .6 * P.spread, .6, 1.5), reach = Math.max(60, H - 60 - 330 * ss(0, .5, S.exhT) * S.exhS * P.power);
        air.push(Math.sin(T * 2.3) * 14, H + 2, 78 * w, (Math.sin(T * 5.1) * 90 + Math.sin(T * 13.7) * 60) * w, -(330 + 470 * S.exhS) * k * P.power, .5 * k);
        air.swell(Math.sin(T * 1.7) * 30, mix(H - 40, reach, .55), 120, 5.0 * k * (1 - .4 * go) * w); air.swell(Math.sin(T * 2.9) * 60, reach, 104, 4.0 * k * (1 - .5 * go) * w);
        if (R1() < dt * 34) { const d = 30 + R1() * (H - reach + 60), a = (R1() - .5) * 1.2 * w, m = 2600 * k; kicks.push({ x: Math.sin(a) * d, y: H - Math.cos(a) * d, r: 30 + R1() * 40, fx: (R1() - .5) * 2 * m, fy: (R1() - .5) * 1.5 * m, t: 0, life: .10 + R1() * .16 }); }
        if (S.exhT > S.exh) S.exh = 0;
      }
    }
    if (S.lit && S.mode !== 'end') air.push(e[0], e[1] - 14, 20, 0, -34 * dt * 10, 0);
    if (S.flame > .1 && kit.kd.fire < 2) { const l = scr(lighterPose().wick); air.push(l[0], l[1] - 90, 46, 0, -420 * dt * S.flame, 0); }
    if (S.draw > .2) air.push(e[0], e[1] - 20, 46, 0, 240 * dt * S.draw, 0);
    for (const [x, y, dx, dy] of stirs) { if (S.draw < .1) air.push(x, y, 34, dx * 9, dy * 9, 0); if (S.where === 'rain') SC.pane.rub(x - dx, y - dy, x, y); } stirs.length = 0;
    air.push(Math.sin(T * .21) * 120, 260 + Math.sin(T * .17) * 180, 190, Math.sin(T * .29 + 1) * 13 * dt, 0, 0);
    air.step(dt); mouth.step(dt, S.puff * kit.c.puff * P.dense, ((330 + 520 * S.exhS) * P.power - 330) / 520, P.spread, 1, 0, P.life);
    const cold = S.lit ? clamp(S.heat / .4) : 0;
    wisp.step(dt, [e[0], e[1] - 12], S.lit && S.mode !== 'end', cold * (1 - .55 * S.draw) * kit.c.wisp, [0, -1], thick);
    for (const p of sparks) { p.t += dt; p.vy += p.g * dt; if (p.g < 0) p.vx += Math.sin(T * 9 + p.life * 40) * 160 * dt; p.x += p.vx * dt; p.y += p.vy * dt; } sparks = sparks.filter((p) => p.t < p.life);
    S.bend = go(S.bend, S.mode === 'light' ? .10 + .16 * ss(.3, .8, S.catch) : 0, 5);
    // 声音
    snd.set('room', .075 * S.light * (1 - .55 * S.draw), .3); snd.set('draw', S.draw * .115); snd.set('blow', Math.max(S.puff * .20, kit.kd.fire === 1 ? S.flame * .10 : 0), .09); snd.set('fire', S.flame * (.16 + .08 * Math.sin(T * 17) + .05 * Math.sin(T * 41)), .03);
    // 那一行字
    const m = S.mode;
    if (m === 'door') tell(S.t > .4 ? '点一下，到窗边来' : '', S.t > .4 ? '有声音' : ''); else if (m === 'wait') S.t < 0 ? 0 : tell(S.t > 2.1 ? '按住，点上' : ''); else if (m === 'light') tell('');
    else if (m === 'smoke') tell(S.puffs === 1 && S.exh <= 0 && !S.press && S.t > 1.2 ? '按住吸，松手吐' : S.puffs === 2 && S.exh <= 0 && !S.press && S.ash > .55 ? '点一下，弹灰' : '');
    else tell(S.t > 4.6 ? '这一阵，过去了' : '', S.t > 4.6 ? '城里亮了一扇窗，是你的' : '');
    again.classList.toggle('on', m === 'end' && S.t > 9);
    stubBtn.classList.toggle('on', m === 'smoke' && S.puffs > 1 && !S.press); ringBtn.classList.toggle('on', m === 'smoke' && S.puffs > 0 && !S.press && S.exh <= 0); swap.classList.toggle('on', m === 'wait' && S.show > .9); stage.classList.toggle('idle', m === 'wait' && S.show > .9);
  }

  // ---------- 画一帧 ----------
  let R = null, fine = 1.5e6, slow = 0, made = 0;   // fine：最多画多少个点
  const bits = G.batch(260), soft = G.batch(900);
  function resize() {
    const r = stage.getBoundingClientRect(), dpr = Math.min(window.devicePixelRatio || 1, 2), k = Math.min(1, Math.sqrt(fine / (r.width * r.height * dpr * dpr)));
    const w = Math.round(r.width * dpr * k), h = Math.round(r.height * dpr * k); if (R && cv.width === w && cv.height === h) return;
    const W1 = H * r.width / r.height, same = R && Math.abs(W1 - G.W) < 2; cv.width = w; cv.height = h; if (!same) G.W = W1;
    if (R) { for (const t of R.all) t.free(); if (!same) for (const t of R.haze) t.free(); }
    const all = [], W = G.W, mk = (a, b, to = all) => { const t = G.target(a, b); to.push(t); return t; }, dw = Math.round(W * .7), dh = Math.round(H * .7), old = R, chain = (n, to = []) => { for (const i of n) to.push(mk(w >> i, h >> i)); return to; };
    R = { all, haze: [], made: same ? old.made : ++made, bg: mk(w, h), sc: mk(w, h), g: chain([1, 2, 3, 4, 3, 2]), s: chain([1, 2, 3, 2]), hdr: mk(w, h), obj: mk(w, h), obj2: mk(w, h), lit: mk(w, h), wsp: mk(w, h), bl: chain([1, 2, 3, 4, 5, 6]), up: chain([1, 2, 3, 4, 5, 6]) };
    if (same) { R.haze = old.haze; R.d = old.d; R.den = old.den; R.smk = old.smk; return; }   // 只是画粗画细，烟和气流接着用原来的
    const hz = (a, b) => mk(a, b, R.haze); R.d = [hz(dw, dh), hz(dw, dh), hz(dw, dh), hz(dw, dh)]; R.den = hz(W * .6, H * .6); R.smk = hz(W * .6, H * .6);
    air.size(W);
  }
  function draw(dt) {
    const w = cv.width, h = cv.height, { gl } = G, kd = kit.kd, coc = .55 + 21.5 * S.focus ** 1.15, sway = S.where === 'train' ? [1.1 * Math.sin(T * 5.3) * Math.sin(T * 1.9), .8 * Math.sin(T * 7.1 + 1) * Math.sin(T * 2.3)] : [0, 0];
    const shift = [-look.x * 3 - Math.sin(T * .4) * .8 - S.zx * S.pan + sway[0], -look.y * 2 + (430 - S.zy) * S.pan + sway[1]];
    const q = pose(), l = lighterPose(), f = scr(l.wick), tipS = scr(add(q.tip, q.ax, .1)), coal = scr(add(q.tip, q.ax, .12)), [f0, f1, f2, fc] = KIT.fireColors(pick.tint, kd.fire, T);
    const wild = kd.fire === 2 ? .75 + .4 * Math.sin(T * 91) * Math.sin(T * 57) : .90 + .10 * Math.sin(T * 13.1) + .06 * Math.sin(T * 29.7), fire = S.flame * wild * (kd.fire === 0 ? 1 : kd.fire === 1 ? .62 : .5) * (.6 + .4 * pick.size) * (1 + S.flare * (kit.s.kind === 'match' ? 1.5 : .25)), shine = S.flame * wild * (1 + S.flare * .3), emI = S.lit ? S.heat * (.10 + 1.25 * S.draw) : 0;
    const E = [coal[0], coal[1], emI, 34 + 46 * S.draw], jy = scr(add(l.wick, l.y, .8)), jet = -Math.atan2(jy[0] - f[0], f[1] - jy[1]), tall = kd.flame * pick.size * (1 + S.flare * (kit.s.kind === 'match' ? .5 : .1)) * (.55 + .45 * S.flame), fs = [f[0], f[1], tall, kd.fire === 1 ? jet : l.lean * .10], flPos = add(l.wick, [0, -1, 0], kd.fire === 0 ? 1.25 : kd.fire === 1 ? .9 : .05), flS = scr(flPos);
    // 窗外
    const mw = town.mine[clamp(wins - 1, 0, town.mine.length - 1)], dim = (1 - .24 * S.focus) * (1 - .22 * S.draw);   // 眼睛在火头上的时候，窗外暗一点
    const v = SC.draw({ place: S.where, sc: S.where === pick.place ? pick.sc : { ...pick.sc, raining: false }, T, dist, speed: S.speed, coc, focus: S.focus, shift, zoom: [S.zx, S.zy, S.zoom], dim, E, fire, fc, fp: [flS[0], flS[1]], flash: 0, mine: [mw.x, mw.y, mineK * (1 + .10 * Math.sin(T * 1.9))], lit: wins, fresh: mineK, shown: S.mode === 'end' ? 0 : 1, sight, puff: S.puff, black: 0, draw: S.draw }, R.bg, R, dt);
    const [s1, s2, s3, bgs] = R.s; for (const [a, b] of [[R.bg, s1], [s1, s2], [s2, s3]]) G.pass('down', b, { src: a, uTx: [1 / a.w, 1 / a.h] }); G.pass('up', bgs, { src: s3, uTx: [1 / s3.w, 1 / s3.h] });
    // 吐出来的烟：吐得又宽又慢的，一处就淡一点（一口烟就那么多，摊开了自然薄）
    const wide = clamp(.4 + .6 * P.spread, .6, 1.5), sm = KIT.SMOKES[pick.smoke], rb = pick.smoke === 'rainbow' ? 1 : 0, base = { air: air.send(), noi, uG: air.g, uT: T }, [d0, d1, d2, d3] = R.d;
    G.pass('go', d1, { ...base, src: d0, uDt: dt }); G.pass('go', d2, { ...base, src: d1, uDt: -dt });
    G.pass('fix', d3, { ...base, src: d0, fwd: d1, bak: d2, uDt: dt, uM: [Math.sin(T * 2.3) * 14, H + 6, Math.max(78 * wide, 82 + 20 * ss(.8, 4, S.still || 0)), S.puff * 13 * kit.c.puff * P.dense * Math.min(1, P.power / wide)], uK: Math.exp(-dt * (S.mode === 'end' ? .75 : .30)), uRes: [d0.w, d0.h] }); R.d = [d3, d1, d2, d0];
    G.pass('copy', R.den, { src: d3, uK: .17 }); soft.reset(); mouth.fill(soft); soft.draw('puff', R.den, { noi }, 'add');
    G.pass('lit', R.smk, { den: R.den, bgs, uE: E, uFl: [flS[0], flS[1], fire * .5, 0], uFc: fc, uSm: sm, uSky: v.light.sky, uRb: rb, uT: T });
    G.clear(R.wsp); wisp.draw(R.wsp);
    // 打火机
    const useLt = S.lt > .001; if (useLt) {
      const same = { noi, bgs, uPx: h / H, uFl: flPos, uFc: fc, uFI: fire, uT: T, uEnv: v.light.env, uL0: kit.l0, uL1: kit.l1, uL2: kit.l2, uSc: BIG, uLid: kit.s.kind === 'plastic' ? S.slosh : S.lid, uWheel: kit.s.kind === 'torch' ? S.flameTo : S.wheel, uBurn: kit.s.kind === 'match' ? Math.max(S.age > 0 ? .02 : 0, Math.min(S.age * .20, 1.9)) : 0, uWrap: kit.wrap };
      G.clear(R.lit); if (l.box > .001) { const o = add(BOX.o, [-1.2, 3.4, 0], 1 - l.box); G.pass('matchbox', R.lit, { ...same, skin: kit.ls, mat: kit.lm, uO: o, uM: matOf(BOX.ax), uSk: kd.skin, uBx: [0, 0, 2.7, 1.9] }, 'over'); }
      G.pass(kd.frag, R.lit, { ...same, skin: kit.ls, mat: kit.lm, uO: l.o, uM: l.m, uSk: kd.skin, uBx: kd.box }, 'over');
    }
    // 烟
    const c = kit.c, near = 2.6 * (1 - S.focus);
    G.pass('cig', R.obj, { noi, skin: kit.cs, mat: kit.cm, uTip: q.tip, uAx: q.ax, uU: q.U, uV: q.V, uFl: flPos, uFc: fc, uFI: fire, uRim: v.light.rim, uKey: v.light.key, uKi: [c.leaf ? 1 : 0, c.rolled ? 1 : 0, 0], uR: c.R, uLen: c.len, uAsh: S.lit ? S.ash : 0, uDraw: S.draw, uHeat: S.lit ? S.heat : 0, uLit: S.lit ? 1 : ss(.2, 1, S.catch) * .6, uBase: q.base, uT: T, uPx: H / h, uWm: 1, uCut: 2.2 });
    const a0 = scr(q.tip), b0 = scr(add(q.tip, q.ax, -4)); G.pass('soft', R.obj2, { src: R.obj, uA: a0, uB: b0, uFz: a0[2] * .985, uK: 190, uNear: near, uR: c.R });
    // 合
    const arc = (x, z) => scr(add(add(add(l.o, l.x, x * BIG), l.y, .62 * BIG), l.z, z * BIG)), aa = arc(-.46, .17), ab = arc(.46, -.17);
    G.pass('mix', R.hdr, { noi, bg: R.bg, bgs, smk: R.smk, wsp: R.wsp, litr: R.lit, obj: R.obj2, uE: E, uTipS: tipS, uT: T, uLt: useLt ? 1 : 0, uTx: [1 / w, 1 / h], uFs: fs, uBend: S.bend, uFI: shine, uFk: kd.fire, uFt: T, uF0: f0, uF1: f1, uF2: f2, uFc: fc, uAr: [aa[0], aa[1], ab[0], ab[1]], uSm: sm, uSky: v.light.sky, uGl: v.light.gl, uRf: v.light.ref, uRb: rb });
    if (sparks.length) {
      bits.reset(); for (const p of sparks) { const k = 1 - p.t / p.life; if (p.hot) bits.put(p.x, p.y, p.line ? p.vx * .012 : 0, p.line ? p.vy * .012 : 0, 9 * k, 3.4 * k * k, .7 * k * k, p.r, 0); else { const a = ss(1, .7, p.t / p.life); bits.put(p.x, p.y, p.vx * .008, p.vy * .008, .11 * a, .10 * a, .092 * a, p.r, .55 * a); } }
      bits.draw('spark', R.hdr, {}, 'over');
    }
    // 泛光
    let s = R.hdr; R.bl.forEach((t) => { G.pass('down', t, { src: s, uTx: [1 / s.w, 1 / s.h] }); s = t; });
    let u = R.bl[5]; for (let i = 4; i >= 0; i--) { const t = R.up[i]; G.pass('up', t, { src: u, uTx: [1 / u.w, 1 / u.h] }); G.pass('up', t, { src: R.bl[i], uTx: [.5 / R.bl[i].w, .5 / R.bl[i].h] }, 'add'); u = t; }
    G.pass('out', null, { src: R.hdr, blm: R.up[0], noi, uExp: 1.32 * S.light * (1 - .20 * S.flame) * (1 - .06 * S.draw) * (1 - S.cut), uT: T, uVig: .55 + .35 * S.draw, uBlm: .115, uE2: [E[0], E[1], v.black] }); void gl;
  }
  // ---------- 单独摆出来看：选款的小样、自己做的时候用 ----------
  let studio = null;
  /// what：'cig' 或 'lighter'；c、s 是样子（kit.js 里那种）；w、h 多少个点；how：{ yaw, pitch, roll, z, lid }
  function still(what, look, w, h, how = {}) {
    if (!studio) { SC.draw({ place: 'rooftop', sc: { days: 9 }, T: 3, dist: 0, speed: 0, coc: 22, focus: 1, shift: [0, 0], zoom: [0, 430, 1], dim: .9, E: [0, 0, 0, 40], fire: 0, fc: [1, 1, 1], fp: [0, 0], flash: 0, mine: [0, 0, 0], lit: 0, fresh: 0, shown: 1, sight: null, puff: 0, draw: 0 }, R.bg, R, 0); studio = [G.target(R.bg.w >> 2, R.bg.h >> 2), G.target(R.bg.w >> 3, R.bg.h >> 3)]; const t = G.target(R.bg.w >> 1, R.bg.h >> 1); G.pass('down', t, { src: R.bg, uTx: [1 / R.bg.w, 1 / R.bg.h] }); G.pass('down', studio[0], { src: t, uTx: [1 / t.w, 1 / t.h] }); G.pass('down', studio[1], { src: studio[0], uTx: [1 / studio[0].w, 1 / studio[0].h] }); t.free(); }
    const keep = G.W, raw = G.target(w * 2, h * 2), out = G.target(w, h), px2 = h * 2 / H; G.W = H * w / h; const lamp = [-5.5, -6, 3.5], shine = [10.5, 10.2, 10.4], rim = [.62, .50, .42], key = [.30, .31, .35], env = [2.3, 2.15, 2.1];   // 左上方打一盏灯
    const art = what === 'cig' ? KIT.paintCig(look) : KIT.paintLighter(look), skin = G.image(art.skin), mat = G.image(art.mat); G.clear(raw);
    if (what === 'cig') { const z = how.z || 13, tilt = how.pitch || 0, lean = how.roll || 0, ax = norm([Math.sin(lean), -Math.cos(lean) * Math.cos(tilt), Math.sin(tilt)]), tip = add([how.x || 0, how.y || 0, z], ax, look.len / 2), a = how.yaw || 0, U0 = norm(cross(ax, [0, 0, -1])), V0 = cross(U0, ax), U = add(U0.map((v) => v * Math.cos(a)), V0, Math.sin(a)), V = cross(U, ax);
      G.pass('cig', raw, { noi, skin, mat, uTip: tip, uAx: ax, uU: U, uV: V, uFl: lamp, uFc: shine, uFI: 1, uRim: rim, uKey: key, uKi: [look.leaf ? 1 : 0, look.rolled ? 1 : 0, 0], uR: look.R, uLen: look.len, uAsh: 0, uDraw: 0, uHeat: 0, uLit: 0, uBase: look.len, uT: 0, uPx: 1 / px2, uWm: 1, uCut: 0 });
    } else { const kd = KIT.KINDS[look.kind], box = look.kind === 'match', [x, y, z] = axes(how.pitch ?? .16, how.yaw ?? -.42, how.roll || 0), bx = box ? [0, 0, 2.7, 1.9] : how.lid ? kd.box : { flip: [0, -2.65, 2.0, 4.9], arc: [0, -3.0, 1.2, 4.7] }[look.kind] || kd.box, o = add(add([how.x || 0, how.y || 0, how.z || (box ? 13 : 17)], y, -bx[1]), x, how.lid ? 0 : -bx[0]);
      G.pass(box ? 'matchbox' : kd.frag, raw, { noi, skin, mat, bgs: studio[1], uO: o, uM: matOf([x, y, z]), uFl: lamp, uFc: shine, uFI: look.kind === 'plastic' ? .22 : 1, uEnv: env, uL0: KIT.lin(look.base), uL1: KIT.lin(look.cap || '#999999'), uL2: KIT.lin(look.accent || '#999999'), uSk: kd.skin, uBx: bx, uLid: how.lid ? kd.lid : 0, uT: 0, uWheel: 0, uSc: 1, uPx: px2, uBurn: 0, uWrap: KIT.wrap(look) }); }
    G.pass('still', out, { src: raw, uExp: 1.9 }); const d = new Float32Array(w * h * 4); G.gl.bindFramebuffer(G.gl.FRAMEBUFFER, out.fb); G.gl.readPixels(0, 0, w, h, G.gl.RGBA, G.gl.FLOAT, d); G.W = keep; raw.free(); out.free(); G.gl.deleteTexture(skin); G.gl.deleteTexture(mat);
    const c = document.createElement('canvas'); c.width = w; c.height = h; const im = new ImageData(w, h); for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const a = ((h - 1 - y) * w + x) * 4, b = (y * w + x) * 4, k = Math.max(d[a + 3], 1e-3); for (let i = 0; i < 3; i++) im.data[b + i] = d[a + i] / k * 255; im.data[b + 3] = d[a + 3] * 255; } c.getContext('2d').putImageData(im, 0, 0); return c;
  }
  let last = 0, run = true;
  let owed = 0;
  function tick(now) {
    if (!run) return; const gap = now - last, dt = clamp(gap / 1000, .001, 1 / 20); last = now;
    if (gap < 120 && !window.__shot) { slow = Math.max(0, slow + (gap > 22 ? gap : -gap * 2)); if (slow > 1300 && fine > 8e5) { fine *= .7; slow = 0; } }
    resize(); owed = Math.min(owed + dt, .06);
    let done = 0; while (owed > .008) { const h = Math.min(owed, 1 / 60); step(h); owed -= h; done += h; }
    if (done) draw(done); requestAnimationFrame(tick);
  }
  cv.addEventListener('webglcontextlost', () => { run = false; if (T > 12) location.reload(); else $('no').style.display = 'grid'; });   // 手机把显卡收走了：放过一阵的从头来，刚开就这样的是画不动
  document.addEventListener('visibilitychange', () => snd.hush(document.hidden));
  dress(); resize(); requestAnimationFrame((t) => { last = t; tick(t); });

  // 给本机截图用（地址后面加 #shot）：停下来，照剧本往前走几秒再画
  if (location.hash === '#shot') window.__shot = {
    S, P, cv, snd, pick, G, SC, KIT, still, mouth, air, get T() { return T; }, set T(v) { T = v; }, get kit() { return kit; }, dress, paint() { draw(1e-4); }, stop() { run = false; }, go() { if (!run) { run = true; last = performance.now(); requestAnimationFrame(tick); } },
    see(kind, t, tap = -1) { sight = kind ? { kind, t, dur: SC.DUR[kind], seed: 3, tap, tapAt: [0, 300] } : null; },
    reset(first) { fresh(!!first); wisp.clear(); mouth.clear(); air.still(); for (const q of R.d) G.clear(q); SC.pane.clear(); sparks = []; kicks = []; wins = 0; mineK = 0; },
    set wins(n) { wins = n; },
    play(list) { run = false; resize(); for (const [what, sec] of list) { if (what === 'down') down(); else if (what === 'up') up(); else if (what === 'flick') flick(); else if (what === 'end') finish(); for (let q = 0; q < sec; q += 1 / 60) { step(1 / 60); draw(1 / 60); } } return S.mode + ' ' + S.t.toFixed(2); },
  };
}

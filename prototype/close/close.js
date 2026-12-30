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
  const pick = { place: 'rooftop', seat: 'window', cig: 'regular', skin: 'chrome', tint: 'natural', size: 1, smoke: 'natural', soft: false, sc: { days: 9, raining: false, christmas: false } };
  let kit = null;   // 照着选的画好的贴图
  function dress() {
    const c = typeof pick.cig === 'string' ? KIT.CIGS[pick.cig] : pick.cig, s = typeof pick.skin === 'string' ? KIT.SKINS[pick.skin] : pick.skin, a = KIT.paintCig(c), b = KIT.paintLighter(s);
    if (kit) for (const t of kit.tex) G.gl.deleteTexture(t);
    const tex = [a.skin, a.mat, b.skin, b.mat].map((q) => G.image(q)); kit = { tex, c, s, kd: KIT.KINDS[s.kind], cs: tex[0], cm: tex[1], ls: tex[2], lm: tex[3], wrap: KIT.wrap(s), l0: KIT.lin(s.base), l1: KIT.lin(s.cap || '#999999'), l2: KIT.lin(s.accent || '#999999') };
  }

  // ---------- 这一根走到哪了 ----------
  // 没点着的时候照原版那样摆：整根烟斜在眼前，整个打火机竖着站在左下。点着以后烟拿近、落到底下来抽（S.near 从 0 到 1）。
  // TIP：烟头在画面上哪、离眼睛几厘米；ACROSS：烟朝哪。STAND：火的根在画面上哪、打火机画成真的几成大、歪多少；DEEP：打火机离眼睛几厘米；LOW：火有近处画的几成高
  const TIP = [-44, 346, 24.6], ACROSS = norm([-.53, -.83, -.10]), DEEP = 24.9, LOW = .62;
  const STAND = { flip: [-50, 540, .75, .02], plastic: [-86, 540, .82, .02], torch: [-84, 546, .80, .02], arc: [-78, 540, .84, .02], match: [-56, 584, .88, .50] };
  const S = {}; let wins = 0;   // 亮了几扇窗
  const P = { power: 1, spread: 1, dense: 1, life: 1 };   // 这一口怎么吐的，都是平常的几倍（App 里对着手机吹有轻有重，见 CloseScene 的 Plume；网页上一直是 1）
  function fresh(first) {
    Object.assign(S, { mode: first ? 'door' : 'wait', t: 0, press: false, stir: false, held: 0, auto: 0, hold: null, down: false, on: '', at: STAND[kit ? kit.s.kind : 'flip'].slice(0, 2), fuse: 0, strip: 0, run: 0, u: 0, box: 0, move: [0, 0], near: 0, sway: 0, miss: 0, missed: false, begun: false, popped: false, pop: 0, spent: false, veil: first ? 1 : S.veil || 0, pose: 1, poseV: 0, show: first ? -.5 : -.2, focus: first ? 1 : 0, light: first ? .10 : 1, lt: 0, lid: 0, lidV: 0, lidTo: 0, flame: 0, flameTo: 0, flare: 0, age: 0, wheel: 0, wheelTo: 0, slosh: 0, sloshV: 0, catch: 0, lit: false, burn: 0, ash: .02, heat: 0, draw: 0, inh: 0, puffs: 0, exh: 0, exhT: 0, exhS: 0, jerk: 0, gone: 0, bend: 0, wins0: wins, where: pick.place }, first ? { zoom: 1, zx: 0, zy: 430, pan: 0, lean: [0, 0] } : {});
  }
  const calm = matchMedia('(prefers-reduced-motion: reduce)').matches ? .25 : 1;   // 手机上开了「减弱动态效果」的，镜头少动
  let T = 0, dist = 5200, mineK = 0, sparks = [], kicks = [], look = { x: 0, y: 0, tx: 0, ty: 0 }, stirs = [], pd = null, sight = null;
  const R1 = rng(3);
  fresh(true);
  let said = '';
  function tell(a, b = '') { const k = a + b; if (said === k) return; said = k; if (!a) { say.classList.remove('on'); return; } say.innerHTML = ''; say.append(a); if (b) { const s = document.createElement('small'); s.textContent = b; say.append(s); } say.classList.add('on'); }
  const LIPS = norm([.004, -.365, .931]), HAND = norm([-.42, -.62, .66]), MOUTH = [.02, 3.95, 7.4], HELD = [1.0, 1.55, 12.5];   // 叼着时嘴在哪、拿着时火头在哪
  /// 烟这会儿在哪：没点着的时候整根斜在眼前；点着以后拿近，落到底下
  function pose() {
    const p = S.pose, k = S.near, w = (1 - p * .6) * calm, long = kit.c.len, sw = [Math.sin(T * .83) * .035 + Math.sin(T * 1.91 + 1) * .014, Math.sin(T * .67 + 2) * .040, 0];
    let ax = norm(add(lerp3(HAND, LIPS, p), [sw[0] * .16 * w, sw[1] * .16 * w + S.jerk * .10, 0]));
    const full = lerp3(HELD, add(MOUTH, LIPS, long), p);   // 没烧的时候火头在哪
    let tip = add(add(full, ax, -S.burn * .72), sw, w);
    tip = add(tip, [look.x * .10, S.gone * 6 + S.jerk * .22, 0]);
    if (k < 1) {
      const z = TIP[2], low = 1 - ss(0, 1, S.show), far = [(TIP[0] + S.move[0]) / F * z + sw[0] * .6 * calm + low * 4, (TIP[1] + S.move[1] - 422) / F * z + sw[1] * .6 * calm + low * 13 + S.jerk * .10, z];
      tip = lerp3(far, tip, k); ax = norm(lerp3(norm(add(ACROSS, [sw[0] * .12 * calm, 0, sw[1] * .3 * calm])), ax, k));
    }
    const U = norm(cross(ax, lerp3([0, 0, -1], [0, -1, 0], k))), V = cross(U, ax);   // V 是朝着眼睛的那一面
    return { tip, ax, U, V, base: long - S.burn };
  }
  /// 手里那样东西（打火机、火柴、火柴盒）朝哪：往后仰、侧过来、歪着
  const axes = (pitch, yaw, roll) => {
    let x = [1, 0, 0], y = [0, -Math.cos(pitch), -Math.sin(pitch)], z = cross(x, y); const c = Math.cos(yaw), s = Math.sin(yaw); [x, z] = [add(x.map((v) => v * c), z, s), add(z.map((v) => v * c), x, -s)];
    const r = (v) => [v[0] * Math.cos(roll) - v[1] * Math.sin(roll), v[0] * Math.sin(roll) + v[1] * Math.cos(roll), v[2]]; return [r(x), r(y), r(z)];
  };
  const matOf = ([x, y, z]) => [x[0], y[0], z[0], x[1], y[1], z[1], x[2], y[2], z[2]];
  const BOX = { o: [-2.75, 7.75, 25.3], ax: axes(.50, .20, -.05), big: .80 };   // 火柴盒在左下角
  /// 火柴盒上边那一道擦皮：u 从左到右
  const strip = (u) => add(add(add(BOX.o, BOX.ax[0], u * BOX.big), BOX.ax[1], 1.84 * BOX.big), BOX.ax[2], .40), STRIP = [-2.2, 2.3];
  /// 打火机这会儿在哪：o 机身上沿的正中，x、y、z 三个轴，wick 火的根，big 画多大。火柴烧着烧着，火顺着杆子往下走
  const burnt = () => (kit.s.kind === 'match' ? Math.min(S.age * .12, 1.9) : 0);
  function lighterPose() {
    const kind = kit.s.kind, kd = kit.kd, st = STAND[kind], big = st[2], root = kd.root, low = 1 - ss(0, 1, S.lt);
    const roll = st[3] + clamp(S.sway * .00035, -.16, .16) + S.wag * .5, [x, y, z] = axes(.15, kind === 'match' ? -.24 : -.36, roll);
    const at = [S.at[0] / F * DEEP + S.wag * .4, (S.at[1] - 422) / F * DEEP + low * 12, DEEP], o = add(add(add(at, x, -root[0] * big), y, -root[1] * big), z, -root[2] * big);
    return { o, m: matOf([x, y, z]), x, y, z, wick: add(at, y, -burnt() * big), big, box: S.box, lean: roll };
  }
  /// 打火机上的一点（厘米，从机身上沿的正中量起）落在画面哪
  const part = (l, p) => scr(add(add(add(l.o, l.x, p[0] * l.big), l.y, p[1] * l.big), l.z, p[2] * l.big));
  /// 点到线段多远
  const away = (x, y, a, b) => { const dx = b[0] - a[0], dy = b[1] - a[1], t = clamp(((x - a[0]) * dx + (y - a[1]) * dy) / (dx * dx + dy * dy || 1)); return Math.hypot(x - a[0] - dx * t, y - a[1] - dy * t); };
  // ---------- 点火：自己来，跟原版一样 ----------
  // 翻盖：点一下（甩一下）开盖，在火轮上往下搓，打着了一直着，再点一下合上就灭。塑料：搓着了按住别松，手指到哪跟到哪。防风：点一下着，再点一下灭。
  // 电弧：开盖，按正面的按钮，着九秒自己停。火柴：捏住，在盒边上划。哪一种都能抓着拖走，拖到哪停在哪；火苗的上半截烤着烟头，一会儿就着。
  const LID = { flip: 1, arc: 1 }, WHEEL = { flip: [1.24, .92, 0], plastic: [.64, .56, 0], arc: [0, -1.45, .6] }, REACH = { flip: 30, plastic: 30, arc: 24 };   // 有盖子的；火轮、按钮在哪；手指离它多近算按着
  const LUCK = { flip: .72, plastic: .72, torch: .92, arc: 1, match: .62 }, SLOW = { flip: 1, plastic: 1, torch: .5, arc: .65, match: 1.2 }, LASTS = { arc: 9, match: 15.8 };   // 打一下多半着；要烤多久；着多久自己灭
  /// 爆珠在哪
  const bead = () => { const q = pose(); return scr(add(q.tip, q.ax, -(q.base - kit.c.filt + 1.55))); };
  /// 手指按在哪：wheel 火轮、按钮；lighter 打火机；bead 爆珠；cig 烟；别处是空的
  function what(x, y) {
    const kind = kit.s.kind, kd = kit.kd, l = lighterPose();
    if (S.lt > .85 && !S.spent) {
      if (WHEEL[kind] && (!LID[kind] || S.lid > kd.lid * .6)) { const w = part(l, WHEEL[kind]); if (Math.hypot(x - w[0], y - w[1]) < REACH[kind]) return 'wheel'; }
      if (kind === 'match') { if (away(x, y, scr(l.wick), part(l, [0, -5, 0])) < 26) return 'lighter'; }
      else {
        const o = scr(l.o), u = F / l.o[2] * l.big, dx = (x - o[0]) / u, dy = (y - o[1]) / u, c = Math.cos(l.lean), n = Math.sin(l.lean), lx = dx * c + dy * n, ly = dx * n - dy * c, [left, top, w, h] = kd.skin, m = 10 / u;
        if (Math.abs(lx) < w / 2 + m && ly < Math.max(top, kd.root[1] + .3) + m && ly > top - h - m) return 'lighter';
        const up = LID[kind] ? { flip: 1.93, arc: 1.43 }[kind] : 0; if (up && S.lid > .5 && lx < left && lx > left - w * -Math.cos(kd.lid) - up * Math.sin(kd.lid) - m && ly > -1 - m && ly < w * Math.sin(kd.lid) + m) return 'lighter';   // 翻开的盖子
      }
    }
    const q = pose(), b = bead(); if (kit.c.capsule && !S.popped && Math.hypot(x - b[0], y - b[1]) < 27) return 'bead';
    return away(x, y, scr(q.tip), scr(add(q.tip, q.ax, -q.base))) < kit.c.R * F / TIP[2] + 13 ? 'cig' : '';
  }
  /// 火苗这会儿多高
  const tall = () => kit.kd.flame * LOW * pick.size * (1 + S.flare * (kit.s.kind === 'match' ? .5 : .1)) * (.55 + .45 * S.flame);
  /// 烟头在不在火里：软的是上半截，直火是那一道，电弧是正中间
  function heats() {
    if (!S.flameTo || S.flame < .5) return false; const [x, y] = scr(pose().tip), f = scr(lighterPose().wick), h = tall(), fire = kit.kd.fire;
    return fire === 2 ? Math.hypot(x - f[0], y - f[1]) < 22 : away(x, y, [f[0] + S.bend * h * .05, f[1] - h * .22], [f[0] + S.bend * h, f[1] - h * (fire ? .95 : .86)]) < (fire ? 18 : 25);
  }
  /// 烤着烟头的时候，火的根该在哪
  const spot = () => { const e = scr(pose().tip), to = [e[0] + 1, e[1] + (kit.kd.fire === 2 ? 3 : kit.kd.flame * LOW * pick.size * .52)], b = burnt(); if (!b) return to;
    const l = lighterPose(), f = scr(l.wick), h = scr(add(l.wick, l.y, b * l.big)); return [to[0] + h[0] - f[0], to[1] + h[1] - f[1]]; };   // 火柴烧短了，火比手里拿的那一头低，多抬上去一截
  function burst(n, from, spread, power, at, r = .6) { for (let i = 0; i < n; i++) { const g = from + R1() * spread, v = power * (.25 + R1()); sparks.push({ x: at[0] + (R1() - .5) * 5, y: at[1] + (R1() - .5) * 5, vx: Math.cos(g) * v, vy: Math.sin(g) * v, g: 620, t: 0, life: .09 + R1() * .25, hot: 1, r: r + R1() * .6, line: 1 }); } }
  const lidUp = () => { if (S.lidTo) return; S.begun = true; S.lidTo = 1; snd.open(); }, lidDown = () => { if (!S.lidTo) return; S.lidTo = 0; snd.shut(); };
  /// 打一下：蹦一把火星，多半就着了；连着两下没着，第三下一定着。防风、电弧着着的时候再按一下是关掉
  function strike(sure) {
    const kind = kit.s.kind, l = lighterPose(), wheel = kind === 'flip' || kind === 'plastic'; S.begun = true;
    if (!wheel && kind !== 'match' && S.flameTo) return putOut();
    if (kind === 'match' && (S.spent || S.flameTo)) return;
    if (wheel) { const w = part(l, WHEEL[kind]); snd.strike(); S.wheelTo += 1.3; burst(kind === 'flip' ? 24 : 17, -3.05, 1.5, 250, [w[0] - 7, w[1] - 10]); }
    else if (kind === 'match') { snd.strike(); burst(14, -2.6, 2.0, 210, scr(l.wick)); } else { snd.tap(); burst(5, -2.4, 1.7, 110, scr(l.wick), .4); }
    if (S.flameTo) return;
    if (sure || S.miss > 1 || R1() < LUCK[kind]) { S.miss = 0; S.fuse = wheel ? .11 : .05; } else { S.miss++; S.missed = true; }
  }
  function ignite() { S.fuse = 0; S.flameTo = 1; S.flare = 1; S.age = 0; S.missed = false; snd.whoomp(); if (kit.s.kind === 'match') burst(20, -2.9, 2.7, 230, scr(lighterPose().wick)); }
  /// 火灭了，没点着
  function putOut() { if (S.flameTo && kit.s.kind === 'match') { S.spent = true; S.spentAt = T; if (S.hold && S.hold.on === 'lighter') S.hold = null; } S.flameTo = 0; S.fuse = 0; S.auto = 0; }   // 烧完了还捏着的那根收走，手指这一下不再管它
  /// 打火机挪到哪：整个留在画面里，盖子翻开有地方
  function moveTo(x, y) { S.at = [clamp(x, -G.W / 2 + (kit.s.kind === 'flip' ? 104 : 46), G.W / 2 - 50), clamp(y, 170, kit.s.kind === 'match' ? 720 : 640)]; }
  function grab(on, x, y) { S.auto = 0; S.hold = { on, x0: x, y0: y, px: x, py: y, dx: S.at[0] - x, dy: S.at[1] - y, mark: y, run: 0, drag: false, struck: false, mx: S.move[0], my: S.move[1] }; }
  function drag(x, y) {
    const h = S.hold, kind = kit.s.kind; if (!h) return; const far = Math.hypot(x - h.x0, y - h.y0);
    if (h.on === 'wheel' && kind === 'arc' && far > 6) h.on = 'lighter';   // 按着按钮挪开了：是抓着它拖走，不算按
    if (h.on === 'wheel') {
      if (kind !== 'arc' && S.flameTo) {   // 着了：手指不用抬，接着走就是拿着它走
        if (!h.drag) { if (!h.lit) h.lit = [x, y]; if (Math.hypot(x - h.lit[0], y - h.lit[1]) > 7) { h.drag = true; h.dx = S.at[0] - x; h.dy = S.at[1] - y; } } if (h.drag) moveTo(x + h.dx, y + h.dy); }
      else if (kind !== 'arc') { if (y - h.mark > 9) { if (!S.fuse) strike(); h.struck = true; h.mark = y + 6; } else if (y < h.mark) h.mark = y; }   // 往下搓过一小段就打一下，可以连着搓
    } else if (far > 6 || h.drag) {
      h.drag = true; if (h.on === 'lighter') { const [ox, oy] = S.at; moveTo(x + h.dx, y + h.dy); if (kind === 'match') scrape(ox, oy, h); }
      else S.move = [clamp(h.mx + x - h.x0, -90, 60), clamp(h.my + y - h.y0, -120, 90)];
    }
    h.px = x; h.py = y;
  }
  /// 火柴头在盒边上刮过一小段，就是划了一下。手指离得近就贴上去，擦得着
  function scrape(ox, oy, h) {
    if (S.flameTo || S.spent || S.fuse) return; const a = scr(strip(STRIP[0])), b = scr(strip(STRIP[1])), x = S.at[0], y = S.at[1], line = mix(a[1], b[1], (x - a[0]) / (b[0] - a[0]));
    if (x < a[0] - 6 || x > b[0] + 6 || Math.abs(y - line) > 26) { h.run = 0; h.on2 = false; return; }
    S.at[1] = line; if (h.on2) { const d = Math.abs(x - ox); h.run += d; if (d > 1.5) { if (R1() < .3) snd.strike(); burst(2, -2.7, 1.9, 150, [x, line]); } } h.on2 = true;
    if (h.run > 30) { h.run = 0; strike(); }
  }
  function drop() {
    const h = S.hold, kind = kit.s.kind; S.hold = null; if (!h || S.lit) return;
    if (h.on === 'wheel') { if (!h.struck && !h.drag) strike(); if (kind === 'plastic') putOut(); }   // 塑料的一松手就灭
    else if (h.on === 'lighter' && !h.drag) { if (LID[kind]) { if (S.lidTo) { putOut(); lidDown(); } else lidUp(); } else if (kind === 'torch') strike(); }
    else if (h.on === 'bead' && !h.drag) pop();
  }
  // 没有手指，自己来（空格键；App 里是旁白的按钮、演示）：几秒开盖、几秒打
  const ACT = { flip: { open: .30, strike: .85 }, plastic: { strike: .45 }, torch: { strike: .45 }, arc: { open: .30, strike: .85 }, match: { scrape: .30 } };
  function byItself(dt) {
    const act = ACT[kit.s.kind], a = S.auto; S.auto += dt; const pass = (x) => a <= x && S.auto > x;
    if (act.open && pass(act.open)) lidUp(); if (act.strike && pass(act.strike) && !S.flameTo) strike(true);
    if (act.scrape && !S.flameTo) { const k = ss(0, act.scrape, S.auto), q = scr(strip(mix(STRIP[0], STRIP[1], ss(act.scrape, act.scrape + .26, S.auto)))); S.at = [mix(S.at[0], q[0], k), mix(S.at[1], q[1], k)]; if (S.auto > act.scrape && R1() < dt * 50) burst(3, -2.7, 1.9, 170, q); if (pass(act.scrape + .22)) strike(true); }
    if (S.flameTo && S.age > .25) { const to = spot(), k = 1 - Math.exp(-dt * 5); S.at = [mix(S.at[0], to[0], k), mix(S.at[1], to[1], k)]; }
  }
  /// 没点着的时候该教哪一步
  function teach() {
    const kind = kit.s.kind; if (S.flameTo) return S.catch > .05 ? '再烤一会儿' : { flip: '把火苗拖到烟头下面', plastic: '按住别松，把火苗拖到烟头下面', torch: '把火苗拖到烟头下面', arc: '把电弧凑到烟头上', match: '趁着火柴没烧完，凑到烟头下面' }[kind];
    if (kit.c.capsule && !S.popped && !S.begun && S.t < 9) return '点一下滤嘴，捏破爆珠'; if (T - (S.spentAt ?? -9) < 2.2) return '这根烧完了，换一根';
    if (LID[kind] && !S.lidTo) return '点一下打火机，翻开盖子'; const again = { flip: '再搓一下', plastic: '再搓一下', torch: '再点一下' }[kind]; if (S.missed) return kind === 'match' ? '没划着，再划一下' : '没打着，' + again;
    return { flip: '在火轮上往下搓', plastic: '在火轮上往下搓，搓着了按住别松', torch: '点一下打火机，打着火', arc: '按一下正面的按钮', match: '捏住火柴，在火柴盒边上划一下' }[kind];
  }
  function pop() { S.popped = true; S.jerk = .35; snd.tick(.5); snd.tap(); }
  function down(x = 0, y = 300, auto = false) {
    snd.wake(); if (S.mode === 'door') return;
    if (S.mode === 'end' && S.t > 5) { fresh(false); return; }
    if (S.mode === 'wait') { if (auto) { if (!S.auto) S.auto = 1e-3; } else { const on = what(x, y); if (on) grab(on, x, y); else S.on = 'glass'; } return; }
    S.down = true; if (S.near < .93) return;   // 烟还没拿到跟前：先记着，到了就吸
    draw1();
  }
  function draw1() { S.press = true; S.held = 0; S.stir = false; if (pd) { pd.x0 = pd.x; pd.y0 = pd.y; } if (S.exh > 0) S.exh = Math.min(S.exh, Math.max(S.exhT, 0) + .12); }
  function up() {
    snd.wake(); S.down = false; if (S.mode === 'door') { S.mode = 'wait'; S.t = 0; return; }
    S.on = ''; if (S.hold) return drop();
    if (!S.press) return; S.press = false; if (S.stir && S.inh < .12) return;
    if (S.mode === 'smoke') { if (S.held < .2 && S.inh < .12) flick(); else breathe(); }
  }
  function breathe() { if (S.inh > .12) { S.puffs++; S.exhS = clamp(S.inh / 2.2, .35, 1.15); S.exh = .55 + S.inh * .62; S.exhT = -.32; } S.inh = 0; }
  /// 甩一下手机：开盖、合盖；火柴是甩灭
  function shake() { if (S.lt < .85) return; if (LID[kit.s.kind]) { if (S.lidTo) { putOut(); lidDown(); } else lidUp(); } else if (kit.s.kind === 'match') putOut(); }
  function flick() {
    if (S.mode === 'wait') return shake(); S.jerk = 1; snd.tap(); if (S.ash < .55) return; const wide = kit.c.R / .4;
    const q = pose(), e = scr(add(q.tip, q.ax, S.ash * .6)); const big = clamp(S.ash / 1.2, .5, 1.4); for (let i = 0; i < 44 * big; i++) { const c = i < 5, hot = !c && R1() < .16; sparks.push({ x: e[0] + (R1() - .5) * 38 * wide, y: e[1] + (R1() - .5) * 26, vx: (R1() - .5) * (c ? 40 : 110), vy: -30 + R1() * 80, g: c ? 780 : 420 + R1() * 300, t: 0, life: .9 + R1() * .7, hot: hot ? 1 : 0, r: hot ? .9 : c ? (5 + R1() * 5 * big) * wide : .8 + R1() * 2.6 }); }
    S.ash = .30;
  }
  function finish() { if (S.mode !== 'smoke') return; S.mode = 'end'; S.t = 0; S.press = false; S.inh = 0; snd.stub(); }
  stubBtn.addEventListener('click', finish);
  ringBtn.addEventListener('click', () => { if (S.mode === 'smoke' && S.puffs) { mouth.ring(1, (R1() - .5) * .8); snd.tick(.12); } });
  // 没点着的时候，底下三个淡淡的字：换个地方、换打火机、换烟
  const PLACES = [['rooftop', {}, '窗边'], ['train', {}, '高铁'], ['train', {}, '高铁，司机位', 'front'], ['train', {}, '高铁，车尾', 'back'], ['plane', {}, '飞机'], ['plane', {}, '飞机，驾驶舱', 'front'], ['plane', {}, '飞机，往下看', 'below'], ['sea', {}, '海边'], ['rain', {}, '雨夜'], ['rooftop', { days: 26 }, '窗边，天快亮了'], ['rooftop', { christmas: true }, '窗边，圣诞'], ['dark', {}, '暗处']]; let nth = [0, 0, 0];
  const own = [{ ...KIT.CIGS.regular, name: '自己做的：星空', paper: '#22304F', pattern: 'stars', color2: '#F3E3B0', foil: 1, filter: 'white', filterColor: '#22304F', trim: '#D9B866' }, { ...KIT.CIGS.regular, name: '自己做的：印几个字', text: '最后一根', ink: '#A3221E' }, { ...KIT.CIGS.regular, name: '自己做的：菱格', paper: '#14463C', pattern: 'diamonds', color2: '#D9B45F', foil: 1 }];
  const ownLt = [{ kind: 'flip', name: '自己做的：刻字', base: '#CFCECA', metal: 1, text: '不抽了', ink: '#2A2A2E' }, { kind: 'plastic', name: '自己做的：圆点', base: '#3EBF8E', cap: '#D9D6D0', accent: '#2A2A2E', pattern: 'dots', color2: '#FFFFFF' }];
  const cigs = [...Object.values(KIT.CIGS), ...own], skins = [...Object.values(KIT.SKINS), ...ownLt];
  swap.addEventListener('click', (e) => { const k = +e.target.dataset.k; if (S.mode !== 'wait' || !e.target.dataset.k) return; nth[k]++; let name = '';
    if (k === 0) { const [p, sc, n, seat] = PLACES[nth[0] % PLACES.length]; pick.place = S.where = p; pick.seat = seat || 'window'; pick.sc = { days: 9, raining: false, christmas: false, ...sc }; SC.pane.clear(); name = n; } else if (k === 1) { pick.skin = skins[nth[1] % skins.length]; name = pick.skin.name; } else { pick.cig = cigs[nth[2] % cigs.length]; name = pick.cig.name; }
    if (k) dress(); if (k === 1) Object.assign(S, { at: STAND[kit.s.kind].slice(0, 2), lt: 0, lid: 0, lidV: 0, lidTo: 0, flame: 0, flameTo: 0, spent: false, missed: false, miss: 0 }); S.t = -1.6; tell(name); });
  const isButton = (e) => e.target.closest && e.target.closest('button');
  stage.addEventListener('pointerdown', (e) => { if (isButton(e)) return; e.preventDefault(); try { stage.setPointerCapture(e.pointerId); } catch { /* 合成的事件抓不住，不要紧 */ } const q = at(e); pd = { ...q, x0: q.x, y0: q.y }; down(q.x, q.y); });
  stage.addEventListener('touchstart', (e) => { if (!isButton(e)) e.preventDefault(); }, { passive: false });
  function touch(x, y) { const q = { x, y }; look.tx = clamp(q.x / (G.W / 2), -1, 1); look.ty = clamp((q.y - 422) / 422, -1, 1); if (pd && S.hold) { drag(q.x, q.y); pd.x = q.x; pd.y = q.y; } else if (pd) { const dx = q.x - pd.x, dy = q.y - pd.y; if (S.press && S.held < .24 && Math.hypot(q.x - pd.x0, q.y - pd.y0) > 14) S.stir = true; if (Math.hypot(dx, dy) > 3) { stirs.push([q.x, q.y, dx, dy]); pd.x = q.x; pd.y = q.y; } } }
  stage.addEventListener('pointermove', (e) => { const q = at(e); touch(q.x, q.y); });
  stage.addEventListener('touchend', () => snd.wake());   // 苹果手机上，手指抬起来才算「人点过了」，声音才放得出来
  for (const k of ['pointerup', 'pointercancel']) stage.addEventListener(k, () => { pd = null; up(); });
  addEventListener('contextmenu', (e) => e.preventDefault());
  addEventListener('keydown', (e) => { if (e.code === 'Space' && !e.repeat) { e.preventDefault(); down(0, 300, true); } }); addEventListener('keyup', (e) => { if (e.code === 'Space') up(); });
  function at(e) { const r = stage.getBoundingClientRect(); return { x: ((e.clientX - r.left) / r.width - .5) * G.W, y: (e.clientY - r.top) / r.height * H }; }

  /// 不是真在路上（没给 progress）：一根烟就是一程，烟往下烧，那座城就近了；坐在车尾的反过来，看着城越来越远
  const STRETCH = { window: [.40, .92], front: [.40, .92], below: [.40, .92], back: [.04, .24] }; let along = .4, alongAt = '';
  function travel(dt) { const [a, b] = STRETCH[pick.seat] || STRETCH.window, p = pick.sc.progress, to = p === undefined ? mix(a, b, clamp(S.burn / (kit.c.len * .5))) : p, key = S.where + pick.seat + p; along = key === alongAt ? along + (to - along) * (1 - Math.exp(-dt * .5)) : to; alongAt = key; }
  function step(dt) {
    travel(dt);
    T += dt; S.t += dt; if (S.press) S.held += dt; const kind = kit.s.kind, act = ACT[kind], city = S.where === 'rooftop' || S.where === 'rain';
    const go = (v, to, k) => v + (to - v) * (1 - Math.exp(-dt * k)), speed = S.where === 'plane' ? 240 * (S.mode === 'end' && pick.seat === 'below' ? 1 - .97 * ss(.4, 3.4, S.t) : 1) : 82 * (1 - .8 * ss(.94, 1, along)); dist += speed * dt; S.speed = speed;
    look.x = go(look.x, look.tx, 3); look.y = go(look.y, look.ty, 3);
    if (S.mode !== 'door') { S.show = Math.min(1, S.show + dt / 1.2); S.light = go(S.light, 1, 1.5); } S.jerk = go(S.jerk, 0, 11);
    S.veil = go(S.veil, S.mode === 'door' ? 1 : 0, 1.7); S.pop = go(S.pop, S.popped ? 1 : 0, 3.2);
    // 点火：火苗烤着烟头，烤够了就着；拿开了又凉下去
    const h = S.hold; if (S.mode === 'wait' && S.auto > 0) byItself(dt);
    if (S.fuse > 0) { S.fuse -= dt; if (S.fuse <= 0) ignite(); }
    const hot = S.mode === 'wait' && heats();
    if (S.mode === 'wait') {
      S.catch = Math.max(0, S.catch + (hot ? dt / (.95 * kit.c.light * SLOW[kind]) : -dt * .5));
      if (S.catch >= 1) { S.lit = true; S.mode = 'smoke'; S.t = 0; S.heat = 1; S.ash = .24; S.doneAt = T; S.down = !!h; S.hold = null; S.auto = 0; S.press = false; S.pose = 0; S.poseV = 0; const e = scr(pose().tip); burst(9, -2.4, 1.7, 120, e, .4); }
      else if (S.flameTo && LASTS[kind] && S.age > LASTS[kind]) putOut();   // 火柴烧到头了，电弧到时间了
    } else if (S.lit) {   // 点着了：火灭掉，盖子合上，打火机收走；烟拿近，落到底下来
      if (T > S.doneAt + .40) S.flameTo = 0; if (T > S.doneAt + .62) lidDown(); S.near = ss(0, 1, (T - S.doneAt - .45) / 1.25);
      if (S.down && !S.press && S.near > .93 && S.mode === 'smoke' && S.held <= 0) draw1();   // 手指一直按着的：拿到跟前接着就吸
    }
    if (!S.down) S.held = 0;
    const lighterUp = (S.mode === 'wait' && S.show > .2 && !S.spent) || (S.lit && T < S.doneAt + .85) ? 1 : 0;
    if (S.spent && S.lt <= 0 && !h) { S.spent = false; S.age = 0; S.at = STAND.match.slice(0, 2); }   // 换一根新的火柴
    const vx = (S.at[0] - (S.atX ?? S.at[0])) / dt; S.atX = S.at[0]; S.sway = go(S.sway, vx, 12); S.wheel = go(S.wheel, S.wheelTo, 26);
    S.box = go(S.box, kind === 'match' && S.mode === 'wait' && S.show > .2 ? 1 : 0, 5);
    S.lt = clamp(S.lt + (lighterUp ? dt / .6 : -dt / (S.spent ? .35 : .5))); S.flare = go(S.flare, 0, 5); if (S.flame > .1 && S.flameTo) S.age += dt; S.wag = kind === 'match' && !S.flameTo && (S.spent || S.lit) && S.lt > 0 ? Math.sin(T * 38) * ss(0, .3, S.lt) : 0;
    S.lidV += ((S.lidTo * kit.kd.lid - S.lid) * 420 - S.lidV * 26) * dt; S.lid += S.lidV * dt; if (S.lid < 0) { S.lid = 0; S.lidV *= -.25; }
    S.sloshV += ((-Math.tan(.24) * 0 - S.slosh) * 60 - S.sloshV * 2.4 + (lighterUp ? 1 : -1) * (S.lt > .02 && S.lt < .98 ? 9 : 0)) * dt; S.slosh += S.sloshV * dt;
    S.flame = go(S.flame, S.flameTo, S.flameTo ? (kit.kd.fire === 0 ? 9 : 22) : 16);
    const sucking = S.press && !S.stir && S.mode === 'smoke' && S.held > .16;
    const toLips = S.mode === 'smoke' && (S.press && !S.stir && S.held > .12 || S.exhT < .15 && S.exh > 0) ? 1 : 0;
    S.poseV += ((toLips - S.pose) * 95 - S.poseV * 17) * dt; S.pose = clamp(S.pose + S.poseV * dt, -.05, 1.05);
    S.draw = go(S.draw, sucking && S.pose > .7 && (S.inh < 3.6) ? 1 : 0, sucking ? 3.4 : 7);
    if (sucking && S.draw > .1) S.inh += dt;
    if (S.press && S.inh > 3.7) up();
    if (S.lit) {
      const eat = (.010 + .185 * S.draw) * kit.c.burn * dt; if (S.mode !== 'end') { S.burn += eat; S.ash += eat * .92; }
      const to = S.mode === 'end' ? 0 : .40 + .05 * Math.sin(T * 1.3) + .03 * Math.sin(T * 3.7) + S.draw * .75; S.heat = go(S.heat, to, S.mode === 'end' ? 5 : S.draw > .3 ? 5 : 1.7);
      if (S.ash > 2.1 && S.draw < .1) flick();
      if (S.burn > kit.c.len * .5 && !S.press && S.exh <= 0) finish();
      if (S.draw > .15) { let n = dt * 46 * S.draw; while (R1() < n) { snd.tick(.03 + .34 * R1() ** 5); n -= 1; } }
      if (S.draw > .5 && R1() < dt * 1.6) { const q = pose(), e = scr(q.tip); sparks.push({ x: e[0] + (R1() - .5) * 30, y: e[1] - 6, vx: (R1() - .5) * 60, vy: -40 - R1() * 90, g: -30, t: 0, life: .5 + R1() * .7, hot: 1, r: .8 }); }
    }
    const glance = S.mode === 'smoke' && !S.press && sight && !(S.exh > 0);   // 窗外有东西来了，眼睛看过去
    S.focus = go(S.focus, S.mode === 'door' ? 1 : S.mode === 'smoke' ? (S.press ? 1 : glance ? .14 : .86) * S.near : 0, S.mode === 'end' ? (S.t > .9 ? 1.25 : .2) : S.mode === 'wait' ? 1.7 : glance ? 1.8 : 3.2);
    if (S.mode === 'end') {   // 在哪抽的就在哪收尾：城里推近新亮的那扇窗；别处是远处亮起一盏灯，眼睛慢慢移过去
      S.gone = ss(.1, .8, S.t); if (S.t > 2.4 && wins === S.wins0) { wins = Math.min(wins + 1, town.mine.length); snd.warm(); } const k = ss(1.2, 6.5, S.t) * calm, far = SC.home(S.where, pick.seat); mineK = go(mineK, S.t > 2.4 ? 1 : 0, 1.4);
      if (far) S.lean = [-far[0] * .4 * k, (292 - far[1]) * k]; else { const m = town.mine[Math.min(S.wins0, town.mine.length - 1)]; S.zx = m.x; S.zy = m.y; S.zoom = 1 + .42 * k; S.pan = .62 * k; }
    } else { S.zoom = go(S.zoom, 1, 1.5); S.pan = go(S.pan, 0, 1.5); S.lean = [go(S.lean[0], 0, 1.5), go(S.lean[1], 0, 1.5)]; mineK = go(mineK, 0, 1.4); }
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
    if (S.flame > .1 && kit.kd.fire < 2) { const l = scr(lighterPose().wick); air.push(l[0], l[1] - 52, 32, 0, -300 * dt * S.flame, 0); }
    if (S.draw > .2) air.push(e[0], e[1] - 20, 46, 0, 240 * dt * S.draw, 0);
    for (const [x, y, dx, dy] of stirs) { if (S.draw < .1) air.push(x, y, 34, dx * 9, dy * 9, 0); if (SC.isWet(S.where, pick.sc)) SC.pane.rub(x - dx, y - dy, x, y); } stirs.length = 0;
    air.push(Math.sin(T * .21) * 120, 260 + Math.sin(T * .17) * 180, 190, Math.sin(T * .29 + 1) * 13 * dt, 0, 0);
    air.step(dt); mouth.step(dt, S.puff * kit.c.puff * P.dense, ((330 + 520 * S.exhS) * P.power - 330) / 520, P.spread, 1, 0, P.life);
    const cold = S.lit ? clamp(S.heat / .4) : 0;
    const warm = S.mode === 'wait' ? ss(.35, 1, S.catch) * .5 : 0;   // 快着的时候先冒一点烟
    wisp.step(dt, [e[0], e[1] - mix(6, 12, S.near)], S.lit && S.mode !== 'end' || warm > .02, Math.max(warm, cold * (1 - .55 * S.draw)) * kit.c.wisp, [0, -1], thick * mix(.6, 1, S.near));
    for (const p of sparks) { p.t += dt; p.vy += p.g * dt; if (p.g < 0) p.vx += Math.sin(T * 9 + p.life * 40) * 160 * dt; p.x += p.vx * dt; p.y += p.vy * dt; } sparks = sparks.filter((p) => p.t < p.life);
    S.bend = go(S.bend, clamp(-S.sway * .0010, -.42, .42) + (hot ? .05 + .06 * Math.sin(T * 7) : 0), 9);
    // 声音
    snd.set('room', .075 * S.light * (1 - .55 * S.draw), .3); snd.set('draw', S.draw * .115); snd.set('blow', Math.max(S.puff * .20, kit.kd.fire === 1 ? S.flame * .10 : 0), .09); snd.set('fire', S.flame * (.16 + .08 * Math.sin(T * 17) + .05 * Math.sin(T * 41)), .03);
    // 那一行字
    const m = S.mode;
    if (m === 'door') tell(S.t > .4 ? '点一下，到窗边来' : '', S.t > .4 ? '有声音' : ''); else if (m === 'wait') S.t < 0 ? 0 : tell(S.auto || S.t < 1.2 ? '' : teach());
    else if (m === 'smoke') tell(S.puffs < 2 && S.exh <= 0 && !S.press && S.near > .9 && S.t > 2.2 ? '按住吸，松手吐' : S.puffs === 2 && S.exh <= 0 && !S.press && S.ash > .55 ? '点一下，弹灰' : '');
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
    const w = cv.width, h = cv.height, { gl } = G, kd = kit.kd, haze = Math.max(S.veil, pick.soft ? S.focus : 0), coc = .55 + 21.5 * haze ** 1.15, sway = S.where === 'train' ? [1.1 * Math.sin(T * 5.3) * Math.sin(T * 1.9), .8 * Math.sin(T * 7.1 + 1) * Math.sin(T * 2.3)] : [0, 0];
    const shift = [-look.x * 3 - Math.sin(T * .4) * .8 - S.zx * S.pan + S.lean[0] + sway[0], -look.y * 2 + (430 - S.zy) * S.pan + S.lean[1] + sway[1]];
    const q = pose(), l = lighterPose(), BIG = l.big, f = scr(l.wick), tipS = scr(add(q.tip, q.ax, .1)), coal = scr(add(q.tip, q.ax, .12)), [f0, f1, f2, fc] = KIT.fireColors(pick.tint, kd.fire, T);
    const wild = kd.fire === 2 ? .75 + .4 * Math.sin(T * 91) * Math.sin(T * 57) : .90 + .10 * Math.sin(T * 13.1) + .06 * Math.sin(T * 29.7), fire = S.flame * wild * (kd.fire === 0 ? 1 : kd.fire === 1 ? .62 : .5) * (.6 + .4 * pick.size) * (1 + S.flare * (kit.s.kind === 'match' ? 1.5 : .25)), shine = S.flame * wild * (1 + S.flare * .3), emI = S.lit ? S.heat * (.10 + 1.25 * S.draw) : 0;
    const E = [coal[0], coal[1], emI, 34 + 46 * S.draw], jy = scr(add(l.wick, l.y, .8)), jet = -Math.atan2(jy[0] - f[0], f[1] - jy[1]), high = tall(), fs = [f[0], f[1], high, kd.fire === 1 ? jet : 0], flPos = add(l.wick, [0, -1, 0], kd.fire === 2 ? .05 : high * (kd.fire ? .30 : .42) / F * DEEP), flS = scr(flPos);
    // 窗外
    const mw = town.mine[clamp(wins - 1, 0, town.mine.length - 1)], dim = (1 - (pick.soft ? .24 : .08) * S.focus) * (1 - (pick.soft ? .22 : .12) * S.draw);   // 眼睛在火头上的时候，窗外暗一点
    const v = SC.draw({ place: S.where, seat: pick.seat, sc: { ...pick.sc, progress: along }, home: mineK, lean: S.lean, T, dist, speed: S.speed, coc, focus: haze, shift, zoom: [S.zx, S.zy, S.zoom], dim, E, fire, fc, fp: [flS[0], flS[1]], flash: 0, mine: [mw.x, mw.y, mineK * (1 + .10 * Math.sin(T * 1.9))], lit: wins, fresh: mineK, shown: S.mode === 'end' ? 0 : 1, sight, puff: S.puff, black: 0, draw: S.draw }, R.bg, R, dt);
    const [s1, s2, s3, bgs] = R.s; for (const [a, b] of [[R.bg, s1], [s1, s2], [s2, s3]]) G.pass('down', b, { src: a, uTx: [1 / a.w, 1 / a.h] }); G.pass('up', bgs, { src: s3, uTx: [1 / s3.w, 1 / s3.h] });
    // 吐出来的烟：吐得又宽又慢的，一处就淡一点（一口烟就那么多，摊开了自然薄）
    const wide = clamp(.4 + .6 * P.spread, .6, 1.5), sm = KIT.SMOKES[pick.smoke], rb = pick.smoke === 'rainbow' ? 1 : 0, base = { air: air.send(), noi, uG: air.g, uT: T }, [d0, d1, d2, d3] = R.d;
    G.pass('go', d1, { ...base, src: d0, uDt: dt }); G.pass('go', d2, { ...base, src: d1, uDt: -dt });
    G.pass('fix', d3, { ...base, src: d0, fwd: d1, bak: d2, uDt: dt, uM: [Math.sin(T * 2.3) * 14, H + 6, Math.max(78 * wide, 82 + 20 * ss(.8, 4, S.still || 0)), S.puff * 13 * kit.c.puff * P.dense * Math.min(1, P.power / wide)], uK: Math.exp(-dt * (S.mode === 'end' ? .75 : .30)), uRes: [d0.w, d0.h] }); R.d = [d3, d1, d2, d0];
    G.pass('copy', R.den, { src: d3, uK: .17 }); soft.reset(); mouth.fill(soft); soft.draw('puff', R.den, { noi }, 'add');
    G.pass('lit', R.smk, { den: R.den, bgs, uE: E, uFl: [flS[0], flS[1], fire * .5, 0], uFc: fc, uSm: sm, uSky: v.light.sky, uRb: rb, uT: T });
    G.clear(R.wsp); wisp.draw(R.wsp);
    // 打火机
    const useLt = S.lt > .001 || S.box > .01; if (useLt) {
      const same = { noi, bgs, uPx: h / H, uFl: flPos, uFc: fc, uFI: fire, uT: T, uEnv: v.light.env.map((c) => c * 1.7), uFill: [.32, .31, .32].map((c) => c * (1 - .5 * S.flame)), uL0: kit.l0, uL1: kit.l1, uL2: kit.l2, uSc: BIG, uLid: kit.s.kind === 'plastic' ? S.slosh : S.lid, uWheel: kit.s.kind === 'torch' ? S.flameTo : S.wheel, uBurn: kit.s.kind === 'match' ? Math.max(S.age > 0 ? .02 : 0, burnt()) : 0, uWrap: kit.wrap };
      G.clear(R.lit); if (l.box > .001) { const o = add(BOX.o, [-1.2, 6, 0], 1 - l.box); G.pass('matchbox', R.lit, { ...same, uSc: BOX.big, skin: kit.ls, mat: kit.lm, uO: o, uM: matOf(BOX.ax), uSk: kd.skin, uBx: [0, 0, 2.7, 1.9] }, 'over'); }
      G.pass(kd.frag, R.lit, { ...same, skin: kit.ls, mat: kit.lm, uO: l.o, uM: l.m, uSk: kd.skin, uBx: kd.box }, 'over');
    }
    // 烟。没点着的时候整根摆在眼前：屋里给一点光，看得清纸和滤嘴
    const c = kit.c, near = 2.6 * (1 - S.focus) * S.near;   // 没点着的时候整根都看得清
    G.pass('cig', R.obj, { noi, skin: kit.cs, mat: kit.cm, uTip: q.tip, uAx: q.ax, uU: q.U, uV: q.V, uFl: flPos, uFc: fc, uFI: fire, uRim: v.light.rim, uKey: v.light.key, uFill: [.42, .41, .415].map((q) => q * (1 - S.near) * (1 - .35 * S.flame)), uKi: [c.leaf ? 1 : 0, c.rolled ? 1 : 0, 0], uCap: [c.filt - 1.55, S.pop], uR: c.R, uLen: c.len, uAsh: S.lit ? S.ash : 0, uDraw: S.draw, uHeat: S.lit ? S.heat : 0, uLit: S.lit ? 1 : ss(.2, 1, S.catch) * .6, uBase: q.base, uT: T, uPx: H / h, uWm: 1, uCut: 2.2 * ss(.5, .8, S.near) });
    const a0 = scr(q.tip), b0 = scr(add(q.tip, q.ax, -4)); G.pass('soft', R.obj2, { src: R.obj, uA: a0, uB: b0, uFz: a0[2] * .985, uK: 190 * S.near, uNear: near, uR: c.R });
    // 合
    const arc = (x, z) => scr(add(add(add(l.o, l.x, x * BIG), l.y, .62 * BIG), l.z, z * BIG)), aa = arc(-.46, .17), ab = arc(.46, -.17);
    G.pass('mix', R.hdr, { noi, bg: R.bg, bgs, smk: R.smk, wsp: R.wsp, litr: R.lit, obj: R.obj2, uE: E, uTipS: tipS, uT: T, uLt: useLt ? 1 : 0, uTx: [1 / w, 1 / h], uFs: fs, uBend: S.bend, uFI: shine, uFk: kd.fire, uFt: T, uF0: f0, uF1: f1, uF2: f2, uFc: fc, uAr: [aa[0], aa[1], ab[0], ab[1]], uSm: sm, uSky: v.light.sky, uGl: v.light.gl, uRf: v.light.ref * mix(.4, 1, S.near), uRb: rb });
    if (sparks.length) {
      bits.reset(); for (const p of sparks) { const k = 1 - p.t / p.life; if (p.hot) bits.put(p.x, p.y, p.line ? p.vx * .012 : 0, p.line ? p.vy * .012 : 0, 9 * k, 3.4 * k * k, .7 * k * k, p.r, 0); else { const a = ss(1, .7, p.t / p.life); bits.put(p.x, p.y, p.vx * .008, p.vy * .008, .11 * a, .10 * a, .092 * a, p.r, .55 * a); } }
      bits.draw('spark', R.hdr, {}, 'over');
    }
    // 泛光
    let s = R.hdr; R.bl.forEach((t) => { G.pass('down', t, { src: s, uTx: [1 / s.w, 1 / s.h] }); s = t; });
    let u = R.bl[5]; for (let i = 4; i >= 0; i--) { const t = R.up[i]; G.pass('up', t, { src: u, uTx: [1 / u.w, 1 / u.h] }); G.pass('up', t, { src: R.bl[i], uTx: [.5 / R.bl[i].w, .5 / R.bl[i].h] }, 'add'); u = t; }
    G.pass('out', null, { src: R.hdr, blm: R.up[0], noi, uExp: 1.32 * S.light * (1 - .20 * S.flame) * (1 - .06 * S.draw), uT: T, uVig: .55 + .35 * S.draw, uBlm: .115, uE2: [E[0], E[1], v.black] }); void gl;
  }
  // ---------- 单独摆出来看：选款的小样、自己做的时候用 ----------
  let studio = null;
  /// what：'cig' 或 'lighter'；c、s 是样子（kit.js 里那种）；w、h 多少个点；how：{ yaw, pitch, roll, z, lid }
  function still(what, look, w, h, how = {}) {
    if (!studio) { SC.draw({ place: 'rooftop', sc: { days: 9 }, T: 3, dist: 0, speed: 0, coc: 22, focus: 1, shift: [0, 0], zoom: [0, 430, 1], dim: .9, E: [0, 0, 0, 40], fire: 0, fc: [1, 1, 1], fp: [0, 0], flash: 0, mine: [0, 0, 0], lit: 0, fresh: 0, shown: 1, sight: null, puff: 0, draw: 0 }, R.bg, R, 0); studio = [G.target(R.bg.w >> 2, R.bg.h >> 2), G.target(R.bg.w >> 3, R.bg.h >> 3)]; const t = G.target(R.bg.w >> 1, R.bg.h >> 1); G.pass('down', t, { src: R.bg, uTx: [1 / R.bg.w, 1 / R.bg.h] }); G.pass('down', studio[0], { src: t, uTx: [1 / t.w, 1 / t.h] }); G.pass('down', studio[1], { src: studio[0], uTx: [1 / studio[0].w, 1 / studio[0].h] }); t.free(); }
    const keep = G.W, raw = G.target(w * 2, h * 2), out = G.target(w, h), px2 = h * 2 / H; G.W = H * w / h; const lamp = [-5.5, -6, 3.5], shine = [10.5, 10.2, 10.4], rim = [.62, .50, .42], key = [.30, .31, .35], env = [2.3, 2.15, 2.1];   // 左上方打一盏灯
    const art = what === 'cig' ? KIT.paintCig(look) : KIT.paintLighter(look), skin = G.image(art.skin), mat = G.image(art.mat); G.clear(raw);
    if (what === 'cig') { const z = how.z || 13, tilt = how.pitch || 0, lean = how.roll || 0, ax = norm([Math.sin(lean), -Math.cos(lean) * Math.cos(tilt), Math.sin(tilt)]), tip = add([how.x || 0, how.y || 0, z], ax, look.len / 2), a = how.yaw || 0, U0 = norm(cross(ax, [0, 0, -1])), V0 = cross(U0, ax), U = add(U0.map((v) => v * Math.cos(a)), V0, Math.sin(a)), V = cross(U, ax);
      G.pass('cig', raw, { noi, skin, mat, uTip: tip, uAx: ax, uU: U, uV: V, uFl: lamp, uFc: shine, uFI: 1, uRim: rim, uKey: key, uFill: [0, 0, 0], uKi: [look.leaf ? 1 : 0, look.rolled ? 1 : 0, 0], uCap: [0, 0], uR: look.R, uLen: look.len, uAsh: 0, uDraw: 0, uHeat: 0, uLit: 0, uBase: look.len, uT: 0, uPx: 1 / px2, uWm: 1, uCut: 0 });
    } else { const kd = KIT.KINDS[look.kind], box = look.kind === 'match', [x, y, z] = axes(how.pitch ?? .16, how.yaw ?? -.42, how.roll || 0), bx = box ? [0, 0, 2.7, 1.9] : how.lid ? kd.box : { flip: [0, -1.7, 2.0, 3.95], arc: [0, -2.33, 1.2, 4.0] }[look.kind] || kd.box, o = add(add([how.x || 0, how.y || 0, how.z || (box ? 13 : 17)], y, -bx[1]), x, how.lid ? 0 : -bx[0]);
      G.pass(box ? 'matchbox' : kd.frag, raw, { noi, skin, mat, bgs: studio[1], uO: o, uM: matOf([x, y, z]), uFl: lamp, uFc: shine, uFI: look.kind === 'plastic' ? .22 : 1, uEnv: env, uFill: [0, 0, 0], uL0: KIT.lin(look.base), uL1: KIT.lin(look.cap || '#999999'), uL2: KIT.lin(look.accent || '#999999'), uSk: kd.skin, uBx: bx, uLid: how.lid ? kd.lid : 0, uT: 0, uWheel: 0, uSc: 1, uPx: px2, uBurn: 0, uWrap: KIT.wrap(look) }); }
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
    S, P, cv, snd, pick, G, SC, KIT, still, mouth, air, what, spot, on: (p) => part(lighterPose(), p), WHEEL, STAND, strip: (u) => scr(strip(u)), get T() { return T; }, set T(v) { T = v; }, get kit() { return kit; }, dress, paint() { draw(1e-4); }, stop() { run = false; }, go() { if (!run) { run = true; last = performance.now(); requestAnimationFrame(tick); } },
    see(kind, t, tap = -1) { sight = kind ? { kind, t, dur: SC.DUR[kind], seed: 3, tap, tapAt: [0, 300] } : null; },
    reset(first) { fresh(!!first); wisp.clear(); mouth.clear(); air.still(); for (const q of R.d) G.clear(q); SC.pane.clear(); sparks = []; kicks = []; wins = 0; mineK = 0; },
    set wins(n) { wins = n; },
    finger: [0, 0],
    /// 剧本：[动作, 几秒, x, y]。down 按下去、move 拖过去、up 松手、auto 自己点火；空的就是等
    play(list) { run = false; resize(); let [px, py] = this.finger; for (const [what, sec, x = px, y = py] of list) { const x0 = px, y0 = py; if (what === 'down') { px = x; py = y; pd = { x, y, x0: x, y0: y }; down(x, y); } else if (what === 'up') { pd = null; up(); } else if (what === 'auto') down(0, 300, true); else if (what === 'flick') flick(); else if (what === 'end') finish();
      for (let q = 0; q < sec; q += 1 / 60) { if (what === 'move') { const k = Math.min(1, (q + 1 / 60) / sec); touch(mix(x0, x, k), mix(y0, y, k)); } step(1 / 60); draw(1 / 60); } if (what === 'move') { px = x; py = y; } this.finger = [px, py]; } return S.mode + ' ' + S.t.toFixed(2); },
  };
}

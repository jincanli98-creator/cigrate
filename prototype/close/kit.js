// 烟和打火机的样子：每一种是一份数，外壳上的花（颜色、花纹、字、照片）先画成一张贴图，再由着色器包上去。
// 贴图有两张：一张是颜色；一张说明这块是什么料（红：金属几成；绿：烟是水松纸的斑、打火机是糙几成；蓝：印上去的，底下的纹理不透出来）。
// 尺寸的单位都是厘米。
'use strict';
window.KIT = (() => {
  const { TAU, hash } = window.K;
  const lin = (hex) => [1, 3, 5].map((i) => { const v = parseInt(hex.slice(i, i + 2), 16) / 255; return v <= .04045 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4; });
  /// 两张一起画的画布：坐标是厘米。料写成 [金属, 斑（糙）, 印的]
  /// up：这张画布的下沿朝上（烟的那张：从嘴往火头排），字和照片要倒过来画才是正的
  function art(pw, ph, cw, ch, up = false) {
    const cs = [0, 1].map(() => { const c = document.createElement('canvas'); c.width = pw; c.height = ph; const g = c.getContext('2d'); g.scale(pw / cw, ph / ch); return [c, g]; }), [[skin, g], [mat, m]] = cs;
    const ink = (k) => `rgb(${k.map((v) => Math.round(v * 255)).join()})`, both = (f, color, k) => { for (const [q, c] of [[g, color], [m, ink(k)]]) { q.save(); f(q, c); q.restore(); } };
    const A = {
      skin, mat, w: cw, h: ch, g,
      rect(x, y, w, h, color, k = [0, 0, 0]) { both((q, c) => { q.fillStyle = c; q.fillRect(x, y, w, h); }, color, k); },
      fade(x, y, w, h, stops, k = [0, 0, 0], across = false) { both((q, c) => { if (q === g) { const r = across ? g.createLinearGradient(x, 0, x + w, 0) : g.createLinearGradient(0, y, 0, y + h); stops.forEach((s, i) => r.addColorStop(i / (stops.length - 1), s)); q.fillStyle = r; } else q.fillStyle = c; q.fillRect(x, y, w, h); }, '', k); },
      line(pts, wide, color, k = [0, 0, 0], closed = false) { both((q, c) => { q.strokeStyle = c; q.lineWidth = wide; q.lineCap = q.lineJoin = 'round'; q.beginPath(); pts.forEach(([x, y], i) => (i ? q.lineTo(x, y) : q.moveTo(x, y))); if (closed) q.closePath(); q.stroke(); }, color, k); },
      shape(pts, color, k = [0, 0, 0], rule = 'evenodd') { both((q, c) => { q.fillStyle = c; q.beginPath(); pts.forEach(([x, y], i) => (i ? q.lineTo(x, y) : q.moveTo(x, y))); q.closePath(); q.fill(rule); }, color, k); },
      dot(x, y, r, color, k = [0, 0, 0]) { both((q, c) => { q.fillStyle = c; q.beginPath(); q.arc(x, y, r, 0, TAU); q.fill(); }, color, k); },
      ring(x, y, r, wide, color, k = [0, 0, 0]) { both((q, c) => { q.strokeStyle = c; q.lineWidth = wide; q.beginPath(); q.arc(x, y, r, 0, TAU); q.stroke(); }, color, k); },
      /// 字：正中放在 (x, y)，size 是字高，turn 转多少，最宽不超过 most
      text(s, x, y, size, color, k = [0, 0, 0], turn = 0, most = 99, font = 'Georgia, "Songti SC", "SimSun", serif') { both((q, c) => { q.translate(x, y); if (up) q.scale(1, -1); q.rotate(turn); q.font = `600 100px ${font}`; const z = Math.min(size / 100, most / Math.max(q.measureText(s).width, 1)); q.scale(z, z); q.fillStyle = c; q.textAlign = 'center'; q.textBaseline = 'middle'; q.fillText(s, 0, 4); }, color, k); },
      /// 照片：铺满这一块（多出来的裁掉），看的是 (cx, cy) 那一处，放大 zoom 倍
      photo(img, x, y, w, h, zoom = 1, cx = .5, cy = .5) { const z = Math.max(w / img.width, h / img.height) * zoom, sw = w / z, sh = h / z, sx = Math.min(img.width - sw, Math.max(0, img.width * cx - sw / 2)), sy = Math.min(img.height - sh, Math.max(0, img.height * cy - sh / 2)); g.save(); if (up) { g.translate(0, y * 2 + h); g.scale(1, -1); } g.drawImage(img, sx, sy, sw, sh, x, y, w, h); g.restore(); m.fillStyle = ink([0, .35, 1]); m.fillRect(x, y, w, h); },
      clip(x, y, w, h, f) { for (const q of [g, m]) { q.save(); q.beginPath(); q.rect(x, y, w, h); q.clip(); } f(); g.restore(); m.restore(); },
    };
    return A;
  }
  // ---------- 花纹：左右接得上（包在烟上要绕一圈），size 是一格多大 ----------
  const PATTERNS = ['plain', 'fade', 'stripes', 'diamonds', 'dots', 'waves', 'stars', 'marble'];
  // 两个颜色掺一掺；一串点中间补圆
  const blend = (a, b, t) => '#' + [1, 3, 5].map((i) => { const u = parseInt(a.slice(i, i + 2), 16), v = parseInt(b.slice(i, i + 2), 16); return Math.round(u + (v - u) * t).toString(16).padStart(2, '0'); }).join('');
  const smooth = (p) => { const out = []; for (let i = 0; i < p.length - 1; i++) { const a = p[Math.max(0, i - 1)], b = p[i], c = p[i + 1], d = p[Math.min(p.length - 1, i + 2)]; for (let j = 0; j < 6; j++) { const t = j / 6; out.push([0, 1, 2].map((q) => .5 * (2 * b[q] + (c[q] - a[q]) * t + (2 * a[q] - 5 * b[q] + 4 * c[q] - d[q]) * t * t + (3 * b[q] - a[q] - 3 * c[q] + d[q]) * t * t * t))); } } out.push(p[p.length - 1]); return out; };
  // 一条带子：第三个数是那儿有多粗，两边再各放宽 more
  const ribbon = (p, thick, more, off) => { const l = [], r = []; p.forEach(([x, y, z], i) => { const a = p[Math.max(0, i - 1)], b = p[Math.min(p.length - 1, i + 1)], dx = b[0] - a[0], dy = b[1] - a[1], d = Math.hypot(dx, dy) || 1, q = (thick * Math.max(z, .15) + more) / 2; l.push([x + off - dy / d * q, y + dx / d * q]); r.push([x + off + dy / d * q, y - dx / d * q]); }); return l.concat(r.reverse()); };
  function pattern(A, name, x, y, w, h, a, b, k, kb, size) {
    if (name === 'fade') { A.fade(x, y, w, h, [a, a, b, b], k); return; }
    A.rect(x, y, w, h, a, k); if (name === 'plain') return;
    A.clip(x, y, w, h, () => {
      const n = Math.max(2, Math.round(w / size)), s = w / n;
      if (name === 'stripes') for (let i = 0; i < n; i++) A.rect(x + i * s, y, s * .42, h, b, kb);
      else if (name === 'diamonds') { const v = s * 1.5; for (let i = -Math.ceil(h / v) - 1; i <= n + 1; i++) for (const q of [1, -1]) A.line([[x + (q > 0 ? i * s : w - i * s), y], [x + (q > 0 ? i * s : w - i * s) + q * h / v * s, y + h]], size * .075, b, kb); }
      else if (name === 'dots') for (let j = 0; j * s * .87 < h + s; j++) for (let i = -1; i <= n; i++) A.dot(x + (i + (j % 2 ? .5 : 0)) * s, y + j * s * .87, s * .21, b, kb);
      else if (name === 'waves') for (let j = -1; j * s * .55 < h + s; j++) { const p = []; for (let i = 0; i <= n * 12; i++) p.push([x + i * s / 12, y + j * s * .55 + Math.sin(i / 12 * TAU) * s * .16]); A.line(p, s * .09, b, kb); }
      else if (name === 'stars') for (let i = 0; i < w * h / (size * size) * 7; i++) for (const o of [-w, 0, w]) { const u = x + hash(i * 1.7 + 3) * w + o, v = y + hash(i * 2.3 + 9) * h, r = size * (.018 + .06 * hash(i * 3.1) ** 5), q = size * .26; if (u < x - q || u > x + w + q) continue; A.dot(u, v, r, b, kb); if (hash(i * 5.3) > .93) { A.shape([[u, v - q], [u + q * .16, v - q * .16], [u + q, v], [u + q * .16, v + q * .16], [u, v + q], [u - q * .16, v + q * .16], [u - q, v], [u - q * .16, v - q * .16]], b, kb); } }
      else if (name === 'marble') { const veins = []; for (let i = 0; i < 9; i++) { let u = x + hash(i * 7.1) * w, v = y - size; const p = [], lean = (hash(i * 3.7) - .35) * 1.1; for (let j = 0; v < y + h + size; j++) { p.push([u, v, .25 + 1.5 * hash(i * 17.3 + j * 2.7) ** 2]); u += (lean + (hash(i * 31 + j * 1.9) - .5) * 1.5) * size * .28; v += size * .28; } veins.push([smooth(p), size * (.012 + .055 * hash(i * 9.3) ** 3)]); }
        // 每道纹粗细沿路变；底下先一层一层晕开，再画细的那一道，纹才像长在石头里
        for (let n = 7; n >= 0; n--) for (const [p, thick] of veins) for (const o of [-w, 0, w]) A.shape(ribbon(p, thick, thick * n * .9 + size * n * .006, o), blend(a, b, n ? .30 * (1 - n / 8) ** 1.6 : 1), n ? k : kb, 'nonzero'); }
    });
  }
  // ---------- 烟 ----------
  // R 半径，len 从嘴到火头，filt 滤嘴多长；wisp、puff、burn、light 是细烟多粗、吐的烟多浓、烧得多快、要烤多久
  const CIGS = {
    regular: { name: '普通', R: .40, len: 8.3, filt: 2.55, paper: '#F0EDE4', filter: 'cork', perforated: 1, capsule: 1, mark: 1, wisp: 1, puff: 1, burn: 1, light: 1 },
    slim: { name: '细支', R: .285, len: 9.0, filt: 2.5, paper: '#F1EEE6', filter: 'white', filterColor: '#F1EEE6', trim: '#D9B866', perforated: 1, capsule: 1, wisp: .85, puff: .85, burn: 1.12, light: .9 },
    superslim: { name: '极细', R: .215, len: 9.4, filt: 2.4, paper: '#F5F2EC', filter: 'white', filterColor: '#F2EBE6', trim: '#D3A28C', perforated: 1, capsule: 1, wisp: .7, puff: .7, burn: 1.25, light: .8 },
    wide: { name: '粗支', R: .50, len: 8.0, filt: 2.6, paper: '#F0EDE4', filter: 'cork', perforated: 1, capsule: 1, mark: 1, wisp: 1.15, puff: 1.15, burn: .9, light: 1.1 },
    black: { name: '黑纸', R: .40, len: 8.3, filt: 2.55, paper: '#1E1D21', filter: 'white', filterColor: '#131315', trim: '#C9A04E', capsule: 1, wisp: 1, puff: 1, burn: 1, light: 1 },
    rolled: { name: '手卷', R: .33, len: 7.6, filt: 1.6, paper: '#EDE6D6', filter: 'white', filterColor: '#F6F3EC', rolled: 1, wisp: .95, puff: 1, burn: 1.15, light: .9 },
    cigarillo: { name: '小雪茄', R: .37, len: 8.4, filt: 2.4, paper: '#4B2F1C', leaf: 1, band: '#1F3B2E', wisp: 1.25, puff: 1.2, burn: .7, light: 1.3 },
    cigar: { name: '雪茄', R: .64, len: 8.6, filt: 2.9, paper: '#6B4426', leaf: 1, band: '#A3221E', wisp: 1.6, puff: 1.4, burn: .55, light: 1.7 },
  };
  const FOIL = [1, 0, 1];
  /// 把一根烟的外皮画出来。横着是绕一圈（正中朝着人），竖着从嘴到火头
  function paintCig(s) {
    const round = TAU * s.R, A = art(512, 2048, round, s.len, true), mid = round / 2, f = s.leaf ? 0 : s.filt, long = s.len - f;
    A.rect(0, 0, round, s.len, s.paper);
    if (s.pattern && s.pattern !== 'plain') pattern(A, s.pattern, 0, f, round, long, s.paper, s.color2, [0, 0, s.leaf ? 0 : 0], s.foil ? FOIL : [0, 0, 1], round / (s.pattern === 'stripes' ? 10 : s.pattern === 'marble' ? 3 : 5));
    if (s.photo) A.photo(s.photo, 0, f, round, long, s.zoom, s.cx, s.cy);
    if (!s.leaf) {
      const cork = s.filter === 'cork'; A.rect(0, 0, round, f, cork ? (s.filterColor || '#C59B65') : s.filterColor, [0, cork ? 1 : 0, cork ? 0 : 1]);
      if (cork) { A.rect(0, f - .075, round, .03, '#D8B46A', FOIL); A.rect(0, f - .16, round, .016, '#D8B46A', FOIL); }
      if (s.trim) { A.rect(0, f - .10, round, .065, s.trim, FOIL); A.rect(0, f - .20, round, .022, s.trim, FOIL); }
      if (s.perforated) for (let i = 0, n = Math.round(round / .11); i < n; i++) for (const y of [f - 1.02, f - .94]) A.dot((i + .5) / n * round, y, .012, cork ? '#5E3D1C' : '#B9B2A6', [0, 0, 1]);
      if (s.capsule) { const oval = (r, n = 40) => Array.from({ length: n }, (_, i) => [mid + Math.cos(i / n * TAU) * r, f - 1.55 + Math.sin(i / n * TAU) * r * 2.2]), light = s.trim || (cork ? '#6B4826' : '#9FB7A8'); A.line(oval(.17), .026, light, [0, 0, 1], true); A.shape(oval(.10), '#7FDDB4', [0, 0, 1]); }   // 爆珠在哪：顺着烟看是压扁的，所以画长一点
    }
    if (s.mark && !s.text && !s.photo && !s.pattern) { A.text('NOT A CIG', mid, f + .34, .115, '#8F8670', [0, 0, 1]); A.rect(mid - .42, f + .44, .84, .010, '#B39A62', FOIL); }
    if (s.band) {
      const y = s.filt - .1, h = s.R > .5 ? 1.25 : .8; A.rect(0, y, round, h, s.band, [0, 0, 1]);
      for (const [o, w] of [[.03, .05], [.12, .018], [h - .08, .05], [h - .14, .018]]) A.rect(0, y + o, round, w, '#D9B45F', FOIL);
      A.ring(mid, y + h / 2, h * .27, .03, '#D9B45F', FOIL); A.dot(mid, y + h / 2, h * .13, '#D9B45F', FOIL);
      for (let i = 0; i < 12; i++) { const a = i / 12 * TAU; A.dot(mid + Math.cos(a) * h * .20, y + h / 2 + Math.sin(a) * h * .20, .018, '#D9B45F', FOIL); }
      for (const o of [-1, 1]) for (let i = 1; i < 5; i++) A.dot(mid + o * (h * .32 + i * .11), y + h / 2, .022, '#D9B45F', FOIL);
    }
    if (s.text) {   // 印的字：中日韩的字一个个竖着往下排，别的转过来顺着烟写
      const y0 = f + (s.band ? 1.5 : .45), y1 = s.len - .5, z = Math.min(s.R * .95, .46), k = s.foil ? FOIL : [0, 0, 1], cs = [...s.text];
      if (/[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]/.test(s.text)) { const q = Math.min(z, (y1 - y0) / cs.length); const top = (y0 + y1 + cs.length * q) / 2; cs.forEach((c, i) => A.text(c, mid, top - (i + .5) * q, q * .92, s.ink, k)); }
      else A.text(s.text, mid, (y0 + y1) / 2, z, s.ink, k, -Math.PI / 2, y1 - y0);
    }
    return A;
  }
  // ---------- 打火机 ----------
  // root：火从哪冒；skin：外壳那张图对着机身哪一块（左上角、宽、高）；edge：圆角多大、半边多厚；box：整个装得下的盒子（正中、半宽、半高）
  const KINDS = {
    flip: { name: '翻盖', frag: 'flip', root: [-.12, 1.22, 0], skin: [-1.88, 1.93, 3.76, 7.3], edge: [.22, .64], box: [-2.1, -.58, 4.1, 4.95], lid: 2.05, roll: .30, flame: 168, fire: 0 },
    plastic: { name: '塑料', frag: 'plastic', root: [-.34, .98, 0], skin: [-1.24, 0, 2.48, 6.2], edge: [.56, .62], box: [0, -2.6, 1.5, 3.8], lid: 0, roll: .24, flame: 146, fire: 0 },
    torch: { name: '防风', frag: 'torch', root: [-.22, .70, 0], skin: [-1.52, .06, 3.04, 6.6], edge: [.24, .76], box: [0, -2.8, 1.85, 3.9], lid: 0, roll: .20, flame: 156, fire: 1 },
    arc: { name: '电弧', frag: 'arc', root: [0, .62, 0], skin: [-1.10, 1.43, 2.20, 7.5], edge: [.17, .58], box: [-1.2, -1.98, 2.5, 4.2], lid: 1.95, roll: .16, flame: 60, fire: 2 },
    match: { name: '火柴', frag: 'match', root: [0, .10, 0], skin: [-2.55, 1.72, 5.1, 3.44], edge: [.05, .62], box: [0, -2.32, .7, 2.75], lid: 0, roll: .62, flame: 138, fire: 0 },
  };
  const GOLD = '#D4AF5A', SKINS = {
    chrome: { name: '镜面银', kind: 'flip', base: '#CFCECA', metal: 1 }, brass: { name: '黄铜', kind: 'flip', base: '#D9AE56', metal: 1 }, black: { name: '黑漆', kind: 'flip', base: '#16171A', metal: .12 },
    burgundy: { name: '酒红', kind: 'flip', base: '#A3202F', metal: .72 }, midnight: { name: '夜蓝', kind: 'flip', base: '#24489A', metal: .72 },
    chromeFlame: { name: '银底火焰', kind: 'flip', base: '#CFCECA', metal: 1, pattern: 'flame', color2: '#3C3D41' }, blackDiamonds: { name: '黑底金菱', kind: 'flip', base: '#16171A', metal: .12, pattern: 'diamonds', color2: '#D9B45F', foil: 1 }, brassStripes: { name: '黄铜刻线', kind: 'flip', base: '#D9AE56', metal: 1, pattern: 'pins', color2: '#6A4A1A' },
    plasticRed: { name: '透明红', kind: 'plastic', base: '#E8332C', cap: '#D9D6D0', accent: '#2A2A2E' }, plasticBlue: { name: '透明蓝', kind: 'plastic', base: '#3E86EE', cap: '#D9D6D0', accent: '#E4E4E8' }, plasticSmoke: { name: '烟灰', kind: 'plastic', base: '#8A93A0', cap: '#4A4D54', accent: '#E0592A' },
    torchGunmetal: { name: '枪灰', kind: 'torch', base: '#5A5F69', metal: .85, accent: '#D0352E' }, torchBlackGold: { name: '黑金', kind: 'torch', base: '#1B1C20', metal: .25, trim: GOLD, accent: GOLD }, torchTitanium: { name: '烧蓝', kind: 'torch', base: '#6E7BD0', metal: 1, pattern: 'titanium', accent: '#2A2C33' },
    arcBlack: { name: '黑', kind: 'arc', base: '#1C1E22', metal: .3, accent: '#37E0FF' }, arcWhite: { name: '白', kind: 'arc', base: '#E9E9EA', metal: 0, accent: '#7C6BFF' }, arcRose: { name: '玫瑰金', kind: 'arc', base: '#E3A690', metal: 1, accent: '#FFF4EE' },
    matchRed: { name: '红盒', kind: 'match', base: '#B3261F', color2: '#F2E3C0', accent: '#A8241C' }, matchBlack: { name: '黑盒', kind: 'match', base: '#1A1B1E', color2: GOLD, foil: 1, accent: '#2F8F4E' }, matchKraft: { name: '牛皮纸盒', kind: 'match', base: '#B98F5E', color2: '#2B2118', accent: '#C8402E' },
  };
  const bez = (p, n = 14) => { const out = []; for (let i = 0; i + 3 < p.length; i += 3) for (let j = 0; j < n; j++) { const t = j / n, u = 1 - t, [a, b, c, d] = p.slice(i, i + 4); out.push([0, 1].map((q) => u * u * u * a[q] + 3 * u * u * t * b[q] + 3 * u * t * t * c[q] + t * t * t * d[q])); } return out; };
  /// 一朵火焰的花样：外圈一瓣，里头掏空一瓣。s 是多大，(x, y) 是上尖
  const emblem = (x, y, s) => { const at = (l) => bez(l.map(([a, b]) => [x + a * s, y + b * s])); return [at([[0, 0], [.066, .25], [.283, .35], [.25, .65], [.233, .87], [.133, 1], [0, 1], [-.133, 1], [-.233, .87], [-.25, .65], [-.283, .38], [-.033, .32], [0, 0]]), at([[.016, .416], [.05, .55], [.133, .6], [.116, .733], [.1, .83], [.05, .9], [0, .9], [-.05, .9], [-.1, .83], [-.1, .733], [-.116, .616], [0, .566], [.016, .416]])]; };
  /// 外皮那张图：左边 w 宽是正面（背面也是它），右边多出来的一条是侧面，都绕一圈接得上
  function paintLighter(s) {
    const kd = KINDS[s.kind], [, , w, h] = kd.skin, all = w + 2 * kd.edge[1] - .8584 * kd.edge[0], A = art(Math.round(512 * all / w), 1024, all, h), mt = [s.metal || 0, s.metal ? s.matte || 0 : s.matte || .2, 0], kb = s.foil ? [1, 0, 1] : [s.metal || 0, .9, 1], mid = w / 2;
    // 花纹绕机身一圈；错开一点，让正面的正中落在一格的正中或者边上，左右才对称
    const around = (a, b, k, kb, size) => { const c = all / Math.max(2, Math.round(all / size)), off = mid - Math.round(mid / c * 2) / 2 * c; for (const x of [off, off > 0 ? off - all : off + all]) pattern(A, s.pattern, x, 0, all, h, a, b, k, kb, size); };
    if (s.kind === 'match') {   // 盒面：两道框、一个圆、一朵火
      A.rect(0, 0, all, h, s.base, [0, .7, 1]); const k = s.foil ? [1, .2, 1] : [0, .7, 1], c = s.color2; if (s.pattern && s.pattern !== 'plain') around(s.base, c, [0, .7, 1], k, .62);
      if (s.photo) A.photo(s.photo, .2, .2, w - .4, h - .4, s.zoom, s.cx, s.cy);
      if (!s.photo && !s.pattern) { A.line([[.24, .24], [w - .24, .24], [w - .24, h - .24], [.24, h - .24]], .06, c, k, true); A.line([[.38, .38], [w - .38, .38], [w - .38, h - .38], [.38, h - .38]], .025, c, k, true); if (!s.text) { A.ring(mid, h / 2, .72, .06, c, k); const [o, i] = emblem(mid, h / 2 - .52, 1.02); A.shape(o, c, k); A.shape(i, s.base, [0, .7, 1]); for (const q of [-1, 1]) A.rect(mid + q * 1.45 - .42, h / 2 - .03, .84, .06, c, k); } }
      if (s.text) A.text(s.text, mid, h / 2, 1.05, s.ink || c, s.foil ? [1, .2, 1] : [0, .7, 1], 0, w * .74);
    } else {
      const top = s.kind === 'flip' ? 1.93 : s.kind === 'arc' ? 1.43 : 0;   // 盖子那一截多高
      if (s.pattern === 'titanium') { A.fade(0, 0, all, h, ['#3A5FE0', '#6FA8F2', '#8A5BD8', '#C9793A', '#D9A548', '#5A3FA8', '#2F56C8'], [1, .1, 0]); }
      else if (s.pattern === 'pins') { A.rect(0, 0, all, h, s.base, mt); for (let x = .28; x < w - .2; x += .20) A.rect(x, .35, .045, h - .7, s.color2, kb); }
      else if (s.pattern && s.pattern !== 'plain' && s.pattern !== 'flame') around(s.base, s.color2, s.kind === 'plastic' ? [0, .2, 0] : mt, kb, w / (s.pattern === 'marble' ? 2.2 : 5));
      else A.rect(0, 0, all, h, s.base, mt);
      if (s.photo) A.photo(s.photo, 0, s.kind === 'plastic' ? .3 : 0, w, h, s.zoom, s.cx, s.cy);
      if (s.pattern === 'flame') { const [o, i] = emblem(mid, top + .5, 4.2); A.shape(o, s.color2, [1, .8, 1]); A.shape(i, s.base, [1, 0, 0]); }
      if (s.trim) for (const y of [.55, .70, h - .75, h - .60]) A.rect(0, y, all, y === .55 || y === h - .60 ? .07 : .03, s.trim, [1, 0, 1]);
      if (s.kind === 'flip') { A.rect(0, h - .42, all, .03, '#000000', [s.metal || 0, .9, 1]); }
      if (s.text) { const k = s.foil ? [1, 0, 1] : [s.metal || 0, .9, 1], cs = [...s.text]; if (/[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]/.test(s.text) && cs.length > 2 && w < 3) { const y0 = top + (s.kind === 'arc' ? 2.3 : .7), q = Math.min(w * .46, (h - y0 - .8) / cs.length), y1 = y0 + Math.max(0, h - .8 - y0 - q * cs.length) * .4; cs.forEach((c, i) => A.text(c, mid, y1 + (i + .5) * q, q * .9, s.ink, k)); } else A.text(s.text, mid, top + (h - top) * .46, Math.min(w * .34, 1.2), s.ink, k, 0, w * .8); }
    }
    return A;
  }
  /// 花纹铺满的、印了照片的，顶上接着正面的边折过去；别的顶上就是边上的颜色
  const FULL = ['stripes', 'diamonds', 'dots', 'waves', 'stars', 'marble'], wrap = (s) => FULL.includes(s.pattern) || s.photo ? 1 : 0;
  // ---------- 火和烟的颜色（都是线性的） ----------
  const mixc = (a, b, t) => a.map((v, i) => v + (b[i] - v) * t), up = (c) => { const m = Math.max(...c); return c.map((v) => v / m); }, WHITE = [1, 1, 1];
  const FIRES = { natural: null, ice: ['#5FB9FF', '#285AFF'], emerald: ['#3CEB96', '#149678'], violet: ['#B969FF', '#6E32E6'], crimson: ['#FF485C', '#BE1446'], rainbow: 'rainbow' };
  const wheel = (u, s) => { const a = (n) => { const k = (n + u * 12) % 12; return .5 - s * .5 * Math.max(-1, Math.min(k - 3, 9 - k, 1)); }; return [a(0), a(8), a(4)].map((v) => v ** 2.2); };
  /// 这一刻的火是什么颜色：[外焰, 里头, 根上那点蓝, 照出去的光]。fire：0 软的，1 直火，2 电弧
  function fireColors(tint, fire, t) {
    let main, deep; const f = FIRES[tint];
    if (!f) { if (fire === 0) return [[1, .20, .022], [1, .60, .20], [.035, .13, .80], [1, .52, .20]]; [main, deep] = fire === 1 ? [[.10, .33, 1], [.04, .075, .86]] : [[.44, .22, 1], [.18, .06, 1]]; }
    else if (f === 'rainbow') { main = up(wheel(t * .12, .92)); deep = up(wheel(t * .12 + .09, .98)); } else { main = up(lin(f[0])); deep = up(lin(f[1])); }
    return [mixc(deep, main, .35), mixc(main, WHITE, .42), deep, up(mixc(main, WHITE, .18))];
  }
  const SMOKES = { natural: [1, 1, 1], ice: [.60, .86, 1.22], violet: [.90, .70, 1.30], rose: [1.25, .72, .94], gold: [1.24, .94, .52], rainbow: [1, 1, 1] };
  return { lin, art, PATTERNS, CIGS, KINDS, SKINS, FIRES, SMOKES, paintCig, paintLighter, wrap, fireColors };
})();

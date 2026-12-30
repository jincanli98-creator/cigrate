// 烟和打火机的样子：每一种是一份数，外壳上的花（颜色、花纹、字、照片）先画成一张贴图，再由着色器包上去。
// 贴图有两张：一张是颜色；一张说明这块是什么料（红：金属几成；绿：烟是水松纸的斑、打火机是糙几成；蓝：印上去的，底下的纹理不透出来）。
// 打火机的料子（龙鳞、苔藓、熔岩……）是着色器算出来的（shaders.js 的 stuff、relief），真的有高低。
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
  // R 半径，len 从嘴到火头，filt 滤嘴多长；wisp、puff、burn、light 是细烟多粗、吐的烟多浓、烧得多快（1 是三分钟一根，怎么抽都差不多）、要烤多久
  const CIGS = {
    regular: { name: '普通', R: .40, len: 8.3, filt: 2.55, paper: '#F0EDE4', filter: 'cork', perforated: 1, capsule: 1, mark: 1, wisp: 1, puff: 1, burn: 1, light: 1 },
    slim: { name: '细支', R: .285, len: 9.0, filt: 2.5, paper: '#F1EEE6', filter: 'white', filterColor: '#F1EEE6', trim: '#D9B866', perforated: 1, capsule: 1, wisp: .85, puff: .85, burn: 1.05, light: .9 },
    superslim: { name: '极细', R: .215, len: 9.4, filt: 2.4, paper: '#F5F2EC', filter: 'white', filterColor: '#F2EBE6', trim: '#D3A28C', perforated: 1, capsule: 1, wisp: .7, puff: .7, burn: 1.1, light: .8 },
    wide: { name: '粗支', R: .50, len: 8.0, filt: 2.6, paper: '#F0EDE4', filter: 'cork', perforated: 1, capsule: 1, mark: 1, wisp: 1.15, puff: 1.15, burn: .96, light: 1.1 },
    black: { name: '黑纸', R: .40, len: 8.3, filt: 2.55, paper: '#1E1D21', filter: 'white', filterColor: '#131315', trim: '#C9A04E', capsule: 1, wisp: 1, puff: 1, burn: 1, light: 1 },
    rolled: { name: '手卷', R: .33, len: 7.6, filt: 1.6, paper: '#EDE6D6', filter: 'white', filterColor: '#F6F3EC', rolled: 1, wisp: .95, puff: 1, burn: 1.06, light: .9 },
    cigarillo: { name: '小雪茄', R: .37, len: 8.4, filt: 2.4, paper: '#4B2F1C', leaf: 1, band: '#1F3B2E', wisp: 1.25, puff: 1.2, burn: .92, light: 1.3 },
    cigar: { name: '雪茄', R: .64, len: 8.6, filt: 2.9, paper: '#6B4426', leaf: 1, band: '#A3221E', wisp: 1.6, puff: 1.4, burn: .86, light: 1.7 },
  };
  const FOIL = [1, 0, 1];
  /// 印在烟上的字怎么分行：中日韩的字三个以内一行，四到六个两行（四个字是两行两列，像盖了个章），再多三行；别的长了就在最靠中间的空格那里断开。回来的是 [一行一行, 最宽的一行有几个字高那么宽]
  function rows(text) {
    const cs = [...text.trim()], n = cs.length;
    if (/[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]/.test(text)) { const each = Math.ceil(n / (n <= 3 ? 1 : n <= 6 ? 2 : 3)), out = []; for (let i = 0; i < n; i += each) out.push(cs.slice(i, i + each).join('')); return [out, each]; }
    let cut = -1; if (n > 6) cs.forEach((c, i) => { if (c === ' ' && (cut < 0 || Math.abs(i - (n - 1) / 2) < Math.abs(cut - (n - 1) / 2))) cut = i; });
    const out = cut < 0 ? [cs.join('')] : [cs.slice(0, cut).join(''), cs.slice(cut + 1).join('')]; return [out, Math.max(...out.map((r) => [...r].length)) * .66];
  }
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
    // 印的字在滤嘴和烟草相接的那一圈，横着排，像真的烟上印牌子的地方；雪茄的印在套着的那圈纸上
    const [words, wide] = rows(s.text || ''), tall = s.R > .5 ? 1.25 : .8, most = s.R * 1.92, q = Math.min(s.R * .85, most / Math.max(wide, 1), s.band ? (tall - .36) / (words.length * 1.16) : 9), block = words.length * q * 1.16, base = s.band ? s.filt - .1 + (tall - block) / 2 : s.filt + .15;
    if (s.band) {
      const y = s.filt - .1, h = tall; A.rect(0, y, round, h, s.band, [0, 0, 1]);
      for (const [o, w] of [[.03, .05], [.12, .018], [h - .08, .05], [h - .14, .018]]) A.rect(0, y + o, round, w, '#D9B45F', FOIL);
      if (!s.text) {
        A.ring(mid, y + h / 2, h * .27, .03, '#D9B45F', FOIL); A.dot(mid, y + h / 2, h * .13, '#D9B45F', FOIL);
        for (let i = 0; i < 12; i++) { const a = i / 12 * TAU; A.dot(mid + Math.cos(a) * h * .20, y + h / 2 + Math.sin(a) * h * .20, .018, '#D9B45F', FOIL); }
        for (const o of [-1, 1]) for (let i = 1; i < 5; i++) A.dot(mid + o * (h * .32 + i * .11), y + h / 2, .022, '#D9B45F', FOIL);
      }
    } else if (s.text && (s.photo || (s.pattern && s.pattern !== 'plain'))) { A.rect(0, s.filt, round, block + .30, s.paper); A.rect(0, s.filt + block + .27, round, .03, s.ink, s.foil ? FOIL : [0, 0, 1]); }   // 底下有花、有照片的，垫一圈素纸，字才看得清
    if (s.text) words.forEach((r, i) => A.text(r, mid - s.R * .13, base + block - (i + .5) * q * 1.16, q, s.ink, s.foil ? FOIL : [0, 0, 1], 0, most));
    return A;
  }
  // ---------- 打火机 ----------
  // 都是翻盖的。root：火从哪冒；wheel：火轮在哪；skin：外皮对着机身哪一块（左、上、宽、高）；round：绕机身一圈多长；box：开着盖子整个装得下的盒子（正中、半宽、半高），shut：合着的
  const LIGHTER = { root: [-.12, 1.22, 0], wheel: [1.24, .92, 0], skin: [-1.9, 2.2, 3.8, 6], round: 4.914, box: [-1.98, .28, 4.13, 4.23], shut: [0, -.8, 2.14, 3.16], lid: 1.9, flame: 168 };
  // 料子：着色器里的号码、起伏最高多少厘米、[幻彩, 上面罩一层清漆, 缝里透着火光, 毛茸茸]
  const STUFFS = {
    plain: [0, 0, [0, 0, 0, 0]], steel: [1, 0, [0, 0, 0, 0]], spectrum: [2, 0, [1, .25, 0, 0]], dragon: [3, .22, [0, 0, 0, 0]], moss: [4, .26, [0, 0, 0, 1]], resin: [5, .19, [0, 2.2, 0, 0]], lava: [6, .15, [0, 0, 1, 0]],
    hammered: [7, .08, [0, 0, 0, 0]], folded: [8, 0, [0, 0, 0, 0]], ice: [9, .22, [0, .55, 0, 0]], mended: [10, .06, [0, .8, 0, 0]], dew: [11, .10, [0, .6, 0, 0]], waves: [12, .09, [0, .8, 0, 0]],
  };
  // stuff 哪一种料子；base、color2、color3 是它的三样颜色；光面的（plain）整张外皮都是画上去的：metal 金属几成、matte 糙几成、花纹、字、照片
  const SKINS = {
    steel: { name: '雾面钢', stuff: 'steel', base: '#C9CBD0', color2: '#6E7178' }, spectrum: { name: '幻彩', stuff: 'spectrum', base: '#F2F2F2', color2: '#B9BCC4' }, dragon: { name: '龙鳞', stuff: 'dragon', base: '#3C3E45', color2: '#B7A88C' },
    lava: { name: '熔岩', stuff: 'lava', base: '#221E1D', color2: '#453E3B' }, brass: { name: '锤纹金', stuff: 'hammered', base: '#E3B45C', color2: '#8A5A2A' }, dew: { name: '雨滴', stuff: 'dew', base: '#141C2C', color2: '#5F7FA8', color3: '#FFC27A' },
    mended: { name: '金缮', stuff: 'mended', base: '#15161A', color2: '#E8B859' }, moss: { name: '苔藓', stuff: 'moss', base: '#5F8A1E', color2: '#2F4A16', color3: '#B6DC3A' }, resin: { name: '流彩', stuff: 'resin', base: '#1FA2E0', color2: '#F0609A', color3: '#FFAE00' },
    waves: { name: '海浪纹', stuff: 'waves', base: '#0B1626', color2: '#E6BC66' }, folded: { name: '花纹钢', stuff: 'folded', base: '#D3D5DA', color2: '#5C6068' }, ice: { name: '冰裂', stuff: 'ice', base: '#8CD4EC', color2: '#0E4A78', color3: '#F2FBFF' },
  };
  /// 外皮上画的：左边 w 宽是正面（背面也是它），右边多出来的一条是侧面，都绕一圈接得上。料的第三样是「印上去的」：别的料子只在印了东西的地方才盖上去
  function paintLighter(s) {
    const [, top, w, h] = LIGHTER.skin, all = LIGHTER.round, A = art(Math.round(768 * all / w), Math.round(768 * h / w), all, h), mt = [s.metal || 0, s.matte || 0, 0], kb = s.foil ? [1, 0, 1] : [s.metal || 0, .6, 1], mid = w / 2;
    A.rect(0, 0, all, h, s.base, mt);
    if (s.pattern && s.pattern !== 'plain') {   // 花纹绕机身一圈；错开一点，让正面的正中落在一格的正中或者边上，左右才对称
      const size = w / (s.pattern === 'marble' ? 2.2 : 5), c = all / Math.max(2, Math.round(all / size)), off = mid - Math.round(mid / c * 2) / 2 * c; for (const x of [off, off > 0 ? off - all : off + all]) pattern(A, s.pattern, x, 0, all, h, s.base, s.color2, mt, kb, size);
    }
    if (s.photo) A.photo(s.photo, 0, 0, w, h, s.zoom, s.cx, s.cy);
    if (s.text) A.text(s.text, mid, top + (h - top) * .46, Math.min(w * .34, 1.2), s.ink, kb, 0, w * .8);
    return A;
  }
  /// 这一个的料子怎么画：号码、起伏、几样光、三样颜色
  function stuffOf(s) { const [k, rel, fin] = STUFFS[s.stuff || 'plain'], g = (v) => lin(v || '#000000'); return { k, rel, fin: k ? fin : [0, (s.metal || 0) < .5 && !(s.matte > .5) ? .8 : 0, 0, 0], c: [g(s.base), g(s.color2), g(s.color3)] }; }
  // ---------- 火柴 ----------
  // 跟打火机排在一起（pick.skin 也能是它），一个立着的盒子加一根根火柴。half：盒子的半宽、半高、半厚；slide：抽屉往上推出来多少；stick：一根多长；
  // strip：右边侧面那条擦皮划得着的一段（从盒子正中量，上到下）；big：画成真的几成大；flame：火多高；lasts：一根烧多久（秒），burn：一秒往下烧几厘米
  const MATCH = { name: '火柴', half: [1.8, 2.8, .75], slide: 1.75, stick: 4.6, strip: [2.25, -2.2], big: .86, flame: 150, lasts: 15, burn: .115 };
  /// 盒子外面的纸：左边是正面，右边多出来一条是侧面（擦皮）。料：[金属, 糙, 印上去的]
  function paintBox() {
    const [a, b, c] = MATCH.half, w = a * 2, h = b * 2, d = c * 2, A = art(1224, 1344, w + d, h), mid = w / 2, GOLD = '#E9C47C', GILT = [1, .22, 1], PAPER = [0, .9, 0];
    A.fade(0, 0, w + d, h, ['#0A0F28', '#0F183A', '#19254E', '#2D3F70'], PAPER);
    // 月亮：烫金的一弯，外面一圈细线、一圈小点
    const [mx, my, R, r, ox, oy] = [mid, 1.70, .60, .50, .20, -.13], far = Math.hypot(ox, oy), way = Math.atan2(oy, ox), q = (R * R - r * r + far * far) / (2 * far), al = Math.acos(q / R), be = Math.acos((far - q) / r), moon = [];
    for (let i = 0; i <= 60; i++) { const t = way + al + (TAU - 2 * al) * i / 60; moon.push([mx + Math.cos(t) * R, my + Math.sin(t) * R]); }
    for (let i = 0; i <= 40; i++) { const t = way + Math.PI + be - 2 * be * i / 40; moon.push([mx + ox + Math.cos(t) * r, my + oy + Math.sin(t) * r]); }
    A.shape(moon, GOLD, GILT); A.ring(mx, my, .86, .014, GOLD, GILT); for (let i = 0; i < 40; i++) A.dot(mx + Math.cos(i / 40 * TAU) * 1.0, my + Math.sin(i / 40 * TAU) * 1.0, i % 5 ? .013 : .026, GOLD, GILT);
    // 星星：几颗四角的，别的是小点
    const star = (x, y, s) => A.shape([[x, y - s], [x + s * .14, y - s * .14], [x + s, y], [x + s * .14, y + s * .14], [x, y + s], [x - s * .14, y + s * .14], [x - s, y], [x - s * .14, y - s * .14]], GOLD, GILT);
    star(.66, .84, .15); star(2.98, 2.62, .13); star(.70, 2.86, .09); star(2.90, .72, .08);
    for (let i = 0; i < 26; i++) { const x = .45 + hash(i * 3.3 + 1) * (w - .9), y = .45 + hash(i * 5.7 + 2) * 2.9; if (Math.hypot(x - mx, y - my) > 1.12) A.dot(x, y, .010 + .012 * hash(i * 7.9), GOLD, GILT); }
    // 四角往里收的一道框：离边 o，角上缺一块半径 k 的
    const notched = (o, k) => { const p = [], corner = (x, y, from) => { for (let i = 0; i <= 10; i++) { const t = from - i / 10 * TAU / 4; p.push([x + Math.cos(t) * k, y + Math.sin(t) * k]); } }; corner(o, o, TAU / 4); corner(w - o, o, TAU / 2); corner(w - o, h - o, TAU * .75); corner(o, h - o, TAU); return p; };
    // 城：远的一排浅，近的一排深，近的亮着灯（有一扇暖一点、大一点的，是你的那扇）。[左边, 楼顶, 宽, 顶上立着什么]
    const FAR = [[.25, 3.74, .40], [.65, 3.42, .26, 1], [.91, 3.82, .36], [1.27, 3.32, .30, 1], [1.57, 3.70, .42], [1.99, 3.40, .28], [2.27, 3.76, .34], [2.61, 3.24, .26, 1], [2.87, 3.62, .48]], NEAR = [[.25, 4.28, .32], [.57, 3.98, .32, 1], [.89, 4.36, .24], [1.13, 3.74, .38, 2], [1.51, 4.12, .30], [1.81, 4.40, .24], [2.05, 3.86, .34, 1], [2.39, 4.20, .30], [2.69, 3.66, .32, 2], [3.01, 4.10, .34]], foot = 4.76;
    const tower = ([x, t, bw, on], color) => { A.rect(x, t, bw + .01, foot - t, color, PAPER); if (on === 2) A.rect(x + bw * .22, t - .09, bw * .56, .10, color, PAPER); if (on) A.rect(x + bw * .5 - .011, t - .30, .022, .3, color, PAPER); };
    FAR.forEach((q, i) => { tower(q, '#3A4C80'); for (let y = q[1] + .10; y < foot; y += .15) for (let u = q[0] + .06; u < q[0] + q[2] - .07; u += .11) if (hash(i * 7.7 + y * 31 + u * 17) > .55) A.rect(u, y, .035, .055, '#7688BC', PAPER); });
    NEAR.forEach((q, i) => { tower(q, '#080D22'); for (let y = q[1] + .11; y < foot - .10; y += .138) for (let u = q[0] + .055; u < q[0] + q[2] - .07; u += .095) if (hash(i * 3.1 + y * 23 + u * 41) > .46) A.rect(u, y, .048, .070, GOLD, GILT); });
    A.rect(2.09, 4.22, .175, .25, '#080D22', PAPER); A.rect(2.105, 4.246, .143, .208, '#FF9E3D', [.5, .3, 1]);
    // 底下一条，印着名字
    A.shape([[.25, foot], [w - .25, foot], ...notched(.25, .26).slice(22, 44)], '#080D22', PAPER); A.rect(.25, foot - .012, w - .5, .024, GOLD, GILT); A.text('N O T   A   C I G', mid, (foot + h - .25) / 2, .215, GOLD, GILT, 0, w - 1.0);
    A.line(notched(.16, .26), .048, GOLD, GILT, true); A.line(notched(.25, .26), .014, GOLD, GILT, true);
    // 侧面：一条擦皮，一格一格的小点；划过的地方留着几道白印子
    A.rect(w + .16, 0, d - .32, h, '#3A211C', [0, 1, 1]);
    for (let j = 0; j * .085 < h; j++) for (let i = 0; i < 11; i++) A.dot(w + .225 + (i + (j % 2 ? .5 : 0)) * .10, .03 + j * .085, .030, '#6A4236', [0, 1, 1]);
    for (let i = 0; i < 16; i++) { const x = w + .3 + hash(i * 2.9) * (d - .6), y = .5 + hash(i * 4.3) * (h - 2.6), l = .5 + hash(i * 6.1) * 1.6; A.line([[x, y], [x + (hash(i * 8.7) - .5) * .12, y + l]], .012 + .02 * hash(i * 9.9), i % 3 ? '#8A6458' : '#B49488', [0, 1, 1]); }
    return A;
  }
  // ---------- 火和烟的颜色（都是线性的） ----------
  const mixc = (a, b, t) => a.map((v, i) => v + (b[i] - v) * t), up = (c) => { const m = Math.max(...c); return c.map((v) => v / m); }, WHITE = [1, 1, 1];
  const FIRES = { natural: null, ice: ['#5FB9FF', '#285AFF'], emerald: ['#3CEB96', '#149678'], violet: ['#B969FF', '#6E32E6'], crimson: ['#FF485C', '#BE1446'], rainbow: 'rainbow' };
  const wheel = (u, s) => { const a = (n) => { const k = (n + u * 12) % 12; return .5 - s * .5 * Math.max(-1, Math.min(k - 3, 9 - k, 1)); }; return [a(0), a(8), a(4)].map((v) => v ** 2.2); };
  /// 这一刻的火是什么颜色：[外焰, 里头, 根上那点蓝, 照出去的光]
  function fireColors(tint, t) {
    let main, deep; const f = FIRES[tint]; if (!f) return [[1, .20, .022], [1, .60, .20], [.035, .13, .80], [1, .52, .20]];
    if (f === 'rainbow') { main = up(wheel(t * .12, .92)); deep = up(wheel(t * .12 + .09, .98)); } else { main = up(lin(f[0])); deep = up(lin(f[1])); }
    return [mixc(deep, main, .35), mixc(main, WHITE, .42), deep, up(mixc(main, WHITE, .18))];
  }
  const SMOKES = { natural: [1, 1, 1], ice: [.60, .86, 1.22], violet: [.90, .70, 1.30], rose: [1.25, .72, .94], gold: [1.24, .94, .52], rainbow: [1, 1, 1] };
  return { lin, art, PATTERNS, CIGS, LIGHTER, STUFFS, SKINS, MATCH, FIRES, SMOKES, paintCig, paintLighter, paintBox, stuffOf, fireColors };
})();

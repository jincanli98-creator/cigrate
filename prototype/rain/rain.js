// 小样：雨夜，把车停在江边，隔着挡风玻璃看对岸那座城。
// 只用 Canvas 2D 和贴图，不用着色器，跟原型一样方便以后照着写成 Swift。
//
// 玻璃分两面，各有各的一层（都是一张小画布，存的是「这儿有多湿 / 多雾」，0...1）：
//   外面是雨（WET）：雨点一滴一滴落上来，越积越糊；雨刷一刮就干净。
//   里面是雾（FOG）：车里坐久了自己起一点，吐烟的时候起一大片；手指一划就擦开。
// 窗外画两份：清楚的（SHARP）和隔着水看的（BLUR，灯都化开了）。哪儿湿、哪儿有雾，就在哪儿盖上糊的那一份。
(() => {
  'use strict';
  window.makeRain = (T) => {
    const { W, H, TAU, clamp, lerp, smooth, rand, hash, hash2, mkCanvas, noise, tone, haptic } = T;
    const GLASS = 672;                       // 玻璃的下沿，再往下是仪表台
    const HORIZON = 418, WATER = 540, SHORE = 634;
    const LAMP = { x: 316, y: 304 };         // 车旁边那盏路灯
    const MS = 0.5;                          // 湿、雾两张小画布相对画面的分辨率

    const SHARP = mkCanvas(2, 2), BLUR = mkCanvas(2, 2), TMP = mkCanvas(2, 2), DASH = mkCanvas(2, 2);
    const WET = mkCanvas(W * MS, GLASS * MS), wet = WET.getContext('2d');
    const FOG = mkCanvas(W * MS, GLASS * MS), fog = FOG.getContext('2d');
    const VEIL = mkCanvas(W * MS, GLASS * MS), veil = VEIL.getContext('2d');
    wet.setTransform(MS, 0, 0, MS, 0, 0); fog.setTransform(MS, 0, 0, MS, 0, 0);
    let K = 1, time = 0;

    // ---------- 贴图 ----------
    const DOT = (() => {                     // 柔的小圆点：往湿、雾两层上盖
      const c = mkCanvas(64, 64), g = c.getContext('2d'), r = g.createRadialGradient(32, 32, 0, 32, 32, 32);
      r.addColorStop(0, 'rgba(255,255,255,1)'); r.addColorStop(0.45, 'rgba(255,255,255,.72)'); r.addColorStop(1, 'rgba(255,255,255,0)');
      g.fillStyle = r; g.fillRect(0, 0, 64, 64); return c;
    })();
    const GRAIN = (() => {                   // 雾不是匀的：一张细细的斑
      const c = mkCanvas(W * MS, GLASS * MS), g = c.getContext('2d'), im = g.createImageData(c.width, c.height), d = im.data;
      for (let i = 0; i < d.length; i += 4) { d[i] = d[i + 1] = d[i + 2] = 255; d[i + 3] = 205 + Math.random() * 50; }
      g.putImageData(im, 0, 0); return c;
    })();
    const bokeh = {};
    const disc = (col) => {                  // 一盏灯隔着水化开的样子：一个圆片，边上略亮
      const key = col.join(); if (bokeh[key]) return bokeh[key];
      const c = mkCanvas(96, 96), g = c.getContext('2d'), r = g.createRadialGradient(48, 48, 0, 48, 48, 47);
      const a = (v) => `rgba(${col[0]},${col[1]},${col[2]},${v})`;
      r.addColorStop(0, a(0.72)); r.addColorStop(0.66, a(0.78)); r.addColorStop(0.86, a(0.9)); r.addColorStop(0.95, a(0.55)); r.addColorStop(1, a(0));
      g.fillStyle = r; g.fillRect(0, 0, 96, 96); return (bokeh[key] = c);
    };

    // ---------- 对岸那座城：跟 App 里天台上那片是同一套楼和窗 ----------
    const ROWS = [{ top: -46, tall: 44, lit: 0.9 }, { top: -18, tall: 60, lit: 1.2 }, { top: 34, tall: 70, lit: 0.6 }];
    const CITY = ROWS.map((s, row) => {
      const out = []; let x = -10 - hash(row * 7.3) * 20, i = 0;
      while (x < W && i < 40) {
        const seed = row * 100 + i, wide = 22 + hash(seed + 0.1) * 30, tower = hash(seed + 0.3) > 0.85;
        const rise = hash(seed + 0.2) * s.tall + (tower ? s.tall * 0.7 : 0);
        out.push({ row, seed, x, wide, roof: s.top + s.tall - rise, tower });
        x += wide + 1 + hash(seed + 0.4) * 5; i++;
      }
      return out;
    });
    const SHARE = 0.36;                      // 城里亮了几成
    const lights = [];                       // 窗外所有的灯：[x, y, 颜色, 多亮]
    const WARM = [255, 196, 118], AMBER = [255, 164, 82], WHITE = [214, 230, 255], TEAL = [92, 214, 200], RED = [255, 78, 62];

    function paintScene() {
      const g = SHARP.getContext('2d'); g.setTransform(K, 0, 0, K, 0, 0); lights.length = 0;
      let r = g.createLinearGradient(0, 0, 0, WATER);
      [[0, '#070a11'], [0.34, '#0c121d'], [0.6, '#171b29'], [0.79, '#2b2429'], [1, '#43302a']].forEach(([o, c]) => r.addColorStop(o, c));
      g.fillStyle = r; g.fillRect(0, 0, W, WATER);
      for (let i = 0; i < 16; i++) {         // 低云，被城里的灯照着
        const wx = 150 + hash(i + 3) * 200, wy = 26 + hash(i + 5) * 44;
        g.globalAlpha = 0.05 + hash(i + 7) * 0.07; g.filter = 'none';
        g.save(); g.translate(hash(i * 2.7 + 1) * W, 130 + hash(i * 4.1 + 2) * 250); g.scale(wx / 64, wy / 64);
        const cl = g.createRadialGradient(0, 0, 0, 0, 0, 32); cl.addColorStop(0, 'rgba(168,130,118,1)'); cl.addColorStop(1, 'rgba(168,130,118,0)');
        g.fillStyle = cl; g.fillRect(-32, -32, 64, 64); g.restore();
      }
      g.globalAlpha = 1;

      const body = ['#20202e', '#161824', '#0b0d15'];
      CITY.forEach((row, ri) => row.forEach((b) => {
        const top = HORIZON + b.roof;
        g.fillStyle = body[ri]; g.fillRect(b.x, top, b.wide, WATER - top);
        g.fillStyle = 'rgba(255,190,140,.05)'; g.fillRect(b.x, top, 1, WATER - top);
        const cols = Math.max(0, ((b.wide - 6) / 6) | 0);
        for (let f = 0; f * 8 + 5 < 130; f++) for (let c = 0; c < cols; c++) {
          const x = b.x + 4 + c * 6, y = top + 5 + f * 8; if (y > WATER - 10) continue;
          if (hash2(b.seed * 3.7 + c, f * 1.3 + b.seed) >= SHARE * ROWS[ri].lit) continue;
          const h = hash(b.seed * 5.1 + c * 3.3 + f * 7.7), col = h > 0.9 ? WHITE : h > 0.86 ? TEAL : h > 0.4 ? WARM : AMBER;
          const a = 0.55 + 0.45 * hash(h * 91);
          g.fillStyle = `rgba(${col[0]},${col[1]},${col[2]},${a})`; g.fillRect(x, y, 2.6, 3.4);
          lights.push([x + 1.3, y + 1.7, col, 0.3 * a]);
        }
        if (b.tower) { g.fillStyle = '#ff5a48'; g.beginPath(); g.arc(b.x + b.wide / 2, top - 3, 1.6, 0, TAU); g.fill(); lights.push([b.x + b.wide / 2, top - 3, RED, 0.75]); }
      }));
      for (let i = 0; i < 19; i++) {         // 对岸江边一排路灯
        const x = 5 + i * 21 + hash(i + 40) * 13, y = WATER - 7; if (hash(i + 44) < 0.16) continue;
        g.fillStyle = 'rgba(20,18,20,.9)'; g.fillRect(x - 0.4, y, 0.8, 7);
        g.globalCompositeOperation = 'lighter';
        const gl = g.createRadialGradient(x, y, 0, x, y, 9); gl.addColorStop(0, 'rgba(255,190,110,.9)'); gl.addColorStop(0.25, 'rgba(255,170,90,.35)'); gl.addColorStop(1, 'rgba(255,160,80,0)');
        g.fillStyle = gl; g.fillRect(x - 9, y - 9, 18, 18); g.globalCompositeOperation = 'source-over';
        lights.push([x, y, hash(i + 47) > 0.25 ? AMBER : WHITE, 0.72 + 0.4 * hash(i + 46)]);
      }

      // 江面：对岸的倒影，竖着拖长，被雨点打碎
      g.fillStyle = '#0a0d15'; g.fillRect(0, WATER, W, H - WATER);
      const src = 150, tall = 104;
      g.save(); g.beginPath(); g.rect(0, WATER, W, SHORE - WATER + 20); g.clip();
      for (let k = 0; k < 9; k++) {
        g.globalAlpha = 0.2; g.save(); g.translate(sway(k), WATER + tall + k * 3.4); g.scale(1, -tall / src);
        g.drawImage(SHARP, 0, (WATER - src) * K, W * K, src * K, 0, 0, W, src); g.restore();
      }
      g.globalAlpha = 1; g.globalCompositeOperation = 'lighter';
      for (const l of lights) {
        if (l[3] < 0.7) continue;
        const len = 46 + hash(l[0]) * 46, y = WATER + 2 + (WATER - l[1]) * 0.4;
        for (let s = 0; s < 14; s++) {
          const u = s / 14, w = 1.6 + 2.8 * u * hash(l[0] + s), a = 0.42 * l[3] * Math.pow(1 - u, 1.3) * (0.45 + 0.55 * hash(l[0] * 3 + s * 7));
          g.fillStyle = `rgba(${l[2][0]},${l[2][1]},${l[2][2]},${a})`; g.fillRect(l[0] - w / 2 + (hash(l[0] + s * 5) - 0.5) * 3 * u, y + u * len, w, len / 14 * 0.72);
        }
      }
      g.globalCompositeOperation = 'source-over';
      for (let i = 0; i < 150; i++) {        // 雨点在江面上打出来的细纹
        const y = WATER + 4 + Math.pow(hash(i + 60), 1.4) * (SHORE - WATER), w = 3 + 13 * (y - WATER) / 90 * hash(i + 61);
        g.fillStyle = hash(i + 62) > 0.45 ? 'rgba(6,8,14,.5)' : 'rgba(210,190,170,.09)'; g.fillRect(hash(i + 63) * W, y, w, 0.9);
      }
      g.restore();

      // 岸边：湿的水泥地、一排栏杆，路灯的光铺在上面
      r = g.createLinearGradient(0, SHORE - 6, 0, H); r.addColorStop(0, '#181617'); r.addColorStop(0.2, '#0f0e10'); r.addColorStop(1, '#070608');
      g.fillStyle = r; g.fillRect(0, SHORE, W, H - SHORE);
      g.globalCompositeOperation = 'lighter';
      const pool = g.createRadialGradient(0, 0, 0, 0, 0, 150); pool.addColorStop(0, 'rgba(255,170,90,.5)'); pool.addColorStop(1, 'rgba(255,150,70,0)');
      g.save(); g.translate(LAMP.x, SHORE + 22); g.scale(1, 0.2); g.fillStyle = pool; g.fillRect(-150, -150, 300, 300); g.restore();
      g.globalCompositeOperation = 'source-over';
      g.strokeStyle = '#0a090b'; g.lineWidth = 2.6; g.beginPath(); g.moveTo(0, SHORE - 21); g.lineTo(W, SHORE - 21); g.stroke();
      g.lineWidth = 1.4; g.beginPath(); g.moveTo(0, SHORE - 11); g.lineTo(W, SHORE - 11); g.stroke();
      g.strokeStyle = 'rgba(255,190,120,.3)'; g.lineWidth = 0.7; g.beginPath(); g.moveTo(150, SHORE - 22.4); g.lineTo(W, SHORE - 22.4); g.stroke();
      g.fillStyle = '#0a090b'; for (let x = 12; x < W; x += 34) g.fillRect(x, SHORE - 21, 2.4, 24);

      // 车旁边那盏路灯
      g.strokeStyle = '#0b0a0c'; g.lineWidth = 4; g.lineCap = 'round'; g.beginPath(); g.moveTo(LAMP.x + 42, H); g.lineTo(LAMP.x + 42, LAMP.y + 26);
      g.quadraticCurveTo(LAMP.x + 41, LAMP.y - 8, LAMP.x + 8, LAMP.y - 5); g.stroke();
      g.strokeStyle = 'rgba(255,190,120,.28)'; g.lineWidth = 0.9; g.beginPath(); g.moveTo(LAMP.x + 40.4, SHORE); g.lineTo(LAMP.x + 40.4, LAMP.y + 26); g.stroke();
      g.globalCompositeOperation = 'lighter';
      const hal = g.createRadialGradient(LAMP.x, LAMP.y, 0, LAMP.x, LAMP.y, 170);
      [[0, 'rgba(255,214,150,.85)'], [0.045, 'rgba(255,190,110,.5)'], [0.2, 'rgba(255,160,80,.17)'], [0.55, 'rgba(255,140,70,.05)'], [1, 'rgba(255,140,70,0)']].forEach(([o, c]) => hal.addColorStop(o, c));
      g.fillStyle = hal; g.fillRect(LAMP.x - 170, LAMP.y - 170, 340, 340);
      g.globalCompositeOperation = 'source-over';
      g.fillStyle = '#ffe9c4'; g.beginPath(); g.ellipse(LAMP.x, LAMP.y - 1, 10, 3.2, 0.06, 0, TAU); g.fill();
      lights.push([LAMP.x, LAMP.y, [255, 190, 112], 3.2]);
      paintBlur(); paintDrops();
    }
    const sway = (k) => (hash(k + 90) - 0.5) * 2.2;

    /// 隔着水看的那一份：整个糊开，再把每盏灯画成一个化开的圆片。
    function paintBlur() {
      const g = BLUR.getContext('2d'); g.setTransform(1, 0, 0, 1, 0, 0); g.globalCompositeOperation = 'source-over'; g.globalAlpha = 1;
      g.filter = `blur(${11 * K}px) brightness(1.18) saturate(1.2)`; g.drawImage(SHARP, 0, 0); g.filter = 'none';
      g.setTransform(K, 0, 0, K, 0, 0); g.globalCompositeOperation = 'lighter';
      lights.forEach((l, i) => {
        const p = l[3], n = hash(i * 1.7 + 11);
        if (p < 0.7 && n > 0.42) return;     // 窗太多，挑一部分化成圆片，别糊成一整条
        const R = p > 2 ? 21 : p >= 0.7 ? 7 + n * 13 : 5 + n * 15, a = p > 2 ? 0.5 : p >= 0.7 ? 0.17 + 0.17 * hash(i + 31) : 0.22 * (0.6 + n);
        const x = l[0] + (hash(i + 21) - 0.5) * 7, y = l[1] + (hash(i + 22) - 0.5) * 9;
        g.globalAlpha = a; g.drawImage(disc(l[2]), x - R, y - R, R * 2, R * 2);
        if (p > 2) for (const [ox, oy, s, k] of [[-13, 9, 0.62, 0.5], [15, 5, 0.5, 0.45], [3, 27, 0.72, 0.4], [-5, -17, 0.45, 0.4]]) { g.globalAlpha = a * k; g.drawImage(disc(l[2]), x + ox - R * s, y + oy - R * s, R * 2 * s, R * 2 * s); }
        if (p >= 0.7 && p < 2) { g.globalAlpha = a * 0.6; g.drawImage(disc(l[2]), x - R * 0.7, WATER + 24 + n * 40 - R, R * 1.4, R * 3.4); }   // 江面上的那一个
      });
      g.globalAlpha = 1; g.globalCompositeOperation = 'source-over';
    }

    /// 水珠：每一颗都是个小透镜，里面是上下颠倒、缩小了的窗外。按它在玻璃上哪一块，先做好几十张贴图，画的时候直接贴。
    const GX = 7, GY = 11, DW = 56, DH = 64; let lens = [], tiny = [];
    function paintDrops() {
      lens = []; tiny = [];
      const mid = mkCanvas(W, GLASS), m = mid.getContext('2d'); m.filter = 'blur(2.4px) brightness(1.9) saturate(1.3)'; m.drawImage(SHARP, 0, 0, W * K, GLASS * K, 0, 0, W, GLASS);
      m.filter = 'none'; m.globalCompositeOperation = 'lighter'; m.globalAlpha = 0.75; m.drawImage(BLUR, 0, 0, W * K, GLASS * K, 0, 0, W, GLASS);
      for (let j = 0; j < GY; j++) for (let i = 0; i < GX; i++) {
        const c = mkCanvas(DW, DH), g = c.getContext('2d'), cx = (i + 0.5) / GX * W, cy = (j + 0.5) / GY * GLASS;
        const rx = DW / 2 - 4, ry = DH / 2 - 4;
        g.save(); g.beginPath(); g.ellipse(DW / 2, DH / 2, rx, ry, 0, 0, TAU); g.clip();
        g.translate(DW / 2, DH / 2); g.scale(-1, -1);
        const vw = 210, vh = 330, sx = clamp(cx - vw / 2, 0, W - vw), sy = clamp(lerp(cy, 440, 0.62) - vh / 2, 0, GLASS - vh);
        g.drawImage(mid, sx, sy, vw, vh, -DW / 2, -DH / 2, DW, DH);
        g.restore();
        let r = g.createRadialGradient(DW / 2, DH / 2 + 3, rx * 0.35, DW / 2, DH / 2, ry);       // 边上暗一圈
        r.addColorStop(0, 'rgba(4,6,12,0)'); r.addColorStop(0.66, 'rgba(4,6,12,.1)'); r.addColorStop(1, 'rgba(4,6,12,.72)');
        g.globalCompositeOperation = 'source-atop'; g.fillStyle = r; g.fillRect(0, 0, DW, DH);
        g.globalCompositeOperation = 'source-over';
        g.strokeStyle = 'rgba(255,236,214,.72)'; g.lineWidth = 3.2; g.lineCap = 'round'; g.beginPath(); g.ellipse(DW / 2, DH / 2, rx - 3.4, ry - 3.4, 0, 0.32 * Math.PI, 0.7 * Math.PI); g.stroke();   // 底下一弯亮边
        r = g.createRadialGradient(DW * 0.36, DH * 0.3, 0, DW * 0.36, DH * 0.3, 7); r.addColorStop(0, 'rgba(255,255,255,.85)'); r.addColorStop(1, 'rgba(255,255,255,0)');
        g.fillStyle = r; g.fillRect(0, 0, DW, DH);
        lens.push(c);
        let half = c;                        // 一半一半地缩，缩到 14 点宽
        for (const k of [2, 4]) { const s = mkCanvas(DW / k, DH / k), h = s.getContext('2d'); h.imageSmoothingQuality = 'high'; h.drawImage(half, 0, 0, DW / k, DH / k); half = s; }
        tiny.push(half);
      }
    }

    // ---------- 水珠怎么走 ----------
    let drops = [], beads = [], hits = 0, tick = 0;
    const MAX = 300;
    const addDrop = (x, y, r) => { if (drops.length < MAX && x > -4 && x < W + 4 && y > -8 && y < GLASS + 6) drops.push({ x, y, r, v: 0, wait: rand(0.2, 2.6), trail: 0, wob: rand(TAU) }); };
    const stamp = (g, x, y, r, a) => { g.globalAlpha = a; g.drawImage(DOT, x - r, y - r, r * 2, r * 2); g.globalAlpha = 1; };
    const erase = (g, x0, y0, x1, y1, w, a) => {
      g.globalCompositeOperation = 'destination-out'; g.globalAlpha = a; g.lineCap = 'round'; g.lineWidth = w; g.strokeStyle = '#000';
      g.beginPath(); g.moveTo(x0, y0); g.lineTo(x1, y1 + 0.01); g.stroke(); g.globalCompositeOperation = 'source-over'; g.globalAlpha = 1;
    };

    function moveDrops(dt) {
      hits += 34 * dt;                       // 一秒落上来多少滴
      while (hits >= 1) {
        hits--; const x = rand(W), y = rand(GLASS), big = Math.random();
        addDrop(x, y, big > 0.95 ? rand(3.6, 5.2) : big > 0.62 ? rand(1.9, 3.3) : rand(0.9, 1.7));
        stamp(wet, x, y, rand(7, 19), rand(0.22, 0.5));
      }
      tick += dt;
      if (tick > 2) {                        // 慢慢变湿、慢慢起雾；雾多了又慢慢散
        tick -= 2;
        wet.globalAlpha = 0.07; wet.fillStyle = '#fff'; wet.fillRect(0, 0, W, GLASS);
        fog.globalCompositeOperation = 'destination-out'; fog.globalAlpha = 0.055; fog.fillStyle = '#000'; fog.fillRect(0, 0, W, GLASS);
        fog.globalCompositeOperation = 'source-over'; fog.globalAlpha = 0.011; fog.fillStyle = '#fff'; fog.fillRect(0, 0, W, GLASS);
        wet.globalAlpha = fog.globalAlpha = 1;
      }
      let n = 0;
      for (const d of drops) {
        if (d.gone) continue;
        if (d.r > 4) {                     // 够重了就往下滑：走走停停，一路吃掉小的，身后留一道干净的
          d.wait -= dt;
          if (d.wait < 0) { d.goal = Math.random() < 0.3 ? 0 : rand(18, 56) * (d.r - 3); d.wait = rand(0.25, 1.1); }
          d.v = lerp(d.v, d.goal || 0, 1 - Math.exp(-5 * dt));
          const y0 = d.y, x0 = d.x; d.y += d.v * dt; d.x += Math.sin(d.y * 0.05 + d.wob) * d.v * dt * 0.09;
          if (d.v > 4) {
            erase(wet, x0, y0, d.x, d.y, d.r * 1.7, 0.75);
            d.trail += d.y - y0;
            if (d.trail > 9 + d.r * 2) { d.trail = 0; addDrop(d.x + rand(-1, 1), d.y - d.r * 2.2, rand(0.7, 1.35)); d.r -= 0.035; }
            for (const o of drops) if (o !== d && !o.gone && o.r < d.r && Math.abs(o.x - d.x) < d.r + o.r * 0.6 && Math.abs(o.y - d.y - d.r * 0.5) < d.r + o.r * 0.6) { o.gone = true; d.r = Math.min(7.6, Math.cbrt(d.r ** 3 + o.r ** 3)); }
          }
          if (d.y > GLASS + 8) continue;
        }
        drops[n++] = d;
      }
      drops.length = n;
      if (drops.length > MAX - 30) for (let i = 0; i < 10; i++) { const k = (Math.random() * drops.length) | 0; if (drops[k].r < 1.6) drops.splice(k, 1); }

      n = 0;                                 // 玻璃里面，手指擦过以后往下淌的水
      for (const b of beads) {
        b.wait -= dt; if (b.wait > 0) { beads[n++] = b; continue; }
        b.v = lerp(b.v, 26 * b.r, 1 - Math.exp(-1.6 * dt)) * (Math.sin(time * 2.1 + b.wob) > -0.7 ? 1 : 0.86);
        const y0 = b.y, x0 = b.x; b.y += b.v * dt; b.x += Math.sin(b.y * 0.07 + b.wob) * b.v * dt * 0.12; b.r -= 0.0052 * (b.y - y0);
        erase(fog, x0, y0, b.x, b.y, b.r * 1.9, 0.9);
        if (b.r > 0.9 && b.y < GLASS) beads[n++] = b;
      }
      beads.length = n;
    }

    // ---------- 雨刷 ----------
    // 两根一起走，角度从右边水平的地方量起，往上转。歇着的时候贴着玻璃的下沿躺着。
    const ARMS = [{ x: 14, y: GLASS + 3, r0: 74, r1: 412 }, { x: 214, y: GLASS + 5, r0: 74, r1: 412 }];
    const A0 = 0.052, A1 = 1.69, STROKE = 0.62;
    const wiper = { t: -1, a: A0, load: 0, up: true, again: false, done: null };
    const dirOf = (a) => ({ x: Math.cos(a), y: -Math.sin(a) });

    function sweep(done) {
      if (wiper.t >= 0) { wiper.again = true; return; }
      wiper.t = 0; wiper.load = 0; wiper.up = true; wiper.done = done || null; swish(0.17); haptic('wiper');
    }
    const swish = (g) => { noise(STROKE + 0.12, { type: 'bandpass', f: 420, f2: 980, q: 0.7, g, attack: 0.16 }); tone(74, STROKE, 0.05, 'triangle'); };
    const thud = () => { tone(96, 0.09, 0.16, 'triangle'); noise(0.05, { type: 'lowpass', f: 420, g: 0.2 }); haptic('wiperEnd'); };

    function moveWiper(dt) {
      if (wiper.t < 0) return;
      const before = wiper.a; wiper.t += dt;
      const u = clamp(wiper.t / STROKE, 0, 2), v = u <= 1 ? u : 2 - u, e = v * v * (3 - 2 * v);
      wiper.a = lerp(A0, A1, e);
      if (wiper.up && u > 1) {               // 到顶：推着的水甩在边上，往下淌
        wiper.up = false; thud(); swish(0.12);
        for (const m of ARMS) for (let i = 0; i < 9; i++) { const q = dirOf(A1 + rand(0.008, 0.05)), rr = rand(m.r0 + 30, m.r1); addDrop(m.x + q.x * rr, m.y + q.y * rr, rand(1.7, 3.4 + wiper.load * 2.4)); }
      }
      const lo = Math.min(before, wiper.a), hi = Math.max(before, wiper.a);
      for (const m of ARMS) {
        wet.globalCompositeOperation = 'destination-out'; wet.fillStyle = '#000';
        wet.beginPath(); wet.arc(m.x, m.y, m.r1, -hi - 0.004, -lo + 0.004); wet.arc(m.x, m.y, m.r0, -lo + 0.004, -hi - 0.004, true); wet.closePath(); wet.fill();
        wet.globalCompositeOperation = 'source-over'; wet.lineWidth = 1.5; wet.strokeStyle = 'rgba(255,255,255,.3)';     // 胶条刮不干净的几道细痕
        for (const q of [0.41, 0.66, 0.87]) { wet.beginPath(); wet.arc(m.x, m.y, m.r1 * q, -hi, -lo); wet.stroke(); }
        for (const d of drops) {
          const dx = d.x - m.x, dy = m.y - d.y, rr = Math.hypot(dx, dy); if (rr < m.r0 || rr > m.r1 + 2) continue;
          const an = Math.atan2(dy, dx); if (an >= lo - 0.02 && an <= hi + 0.02) { d.gone = true; wiper.load = Math.min(1, wiper.load + 0.012); }
        }
        if (Math.random() < 0.55) { const q = dirOf(wiper.a), rr = m.r1 + rand(2, 7); addDrop(m.x + q.x * rr, m.y + q.y * rr, rand(1.1, 3.2)); }   // 边沿上挤出来的一串小水珠
      }
      if (u >= 2) {
        wiper.t = -1; wiper.a = A0; thud();
        const f = wiper.done; wiper.done = null; if (f) f();
        if (wiper.again) { wiper.again = false; sweep(); }
      }
    }

    function drawWiper(c) {
      const a = wiper.a, q = dirOf(a), nx = -q.y, ny = q.x;          // n 是刮片的右手边
      c.save(); c.lineCap = 'round';
      for (const m of ARMS) {
        const at = (rr, off = 0) => [m.x + q.x * rr + nx * off, m.y + q.y * rr + ny * off];
        if (wiper.t >= 0 && wiper.load > 0.02) {                     // 推在前面的那一道水
          const side = wiper.up ? -1 : 1;
          for (const [w, off, al] of [[7, 4.5, 0.1], [2.2, 3.4, 0.2]]) {
            c.beginPath();
            for (let i = 0; i <= 40; i++) { const p = at(lerp(m.r0, m.r1, i / 40), side * (off + wiper.load * 1.8 * Math.sin(i * 0.9 + time * 26) * hash(i))); i ? c.lineTo(p[0], p[1]) : c.moveTo(p[0], p[1]); }
            c.strokeStyle = `rgba(214,222,238,${al})`; c.lineWidth = w; c.stroke();
          }
          for (let i = 0; i < 16; i++) { const p = at(lerp(m.r0, m.r1, hash(i * 3.1 + 1)), side * (6 + 5 * hash(i + 2 + Math.floor(time * 20)))), rr = 1 + 1.6 * hash(i + 4); c.drawImage(tiny[40], p[0] - rr, p[1] - rr, rr * 2, rr * 2); }
        }
        const line = (r0, r1, off0, off1, w, col) => { const p = at(r0, off0), s = at(r1, off1); c.strokeStyle = col; c.lineWidth = w; c.beginPath(); c.moveTo(p[0], p[1]); c.lineTo(s[0], s[1]); c.stroke(); };
        line(m.r0, m.r1, 1.5, 1.5, 6.4, 'rgba(0,0,0,.32)');          // 影子
        line(m.r0, m.r1, 0, 0, 3.6, '#08080a');                      // 刮片
        line(m.r0, m.r1, -1.3, -1.3, 0.8, 'rgba(255,214,170,.3)');
        line(0, (m.r0 + m.r1) * 0.5, 9, 0, 4.6, '#0b0b0d');          // 臂
        line(8, (m.r0 + m.r1) * 0.5 - 4, 7.4, -1.4, 0.8, 'rgba(230,220,215,.24)');
        const j = at((m.r0 + m.r1) * 0.5); c.fillStyle = '#131316'; c.beginPath(); c.arc(j[0], j[1], 4.4, 0, TAU); c.fill();
      }
      c.restore();
    }

    // ---------- 手指擦 ----------
    let rubbed = 0;
    function wipe(x0, y0, x1, y1) {
      if (y0 > GLASS && y1 > GLASS) return;
      erase(fog, x0, y0, x1, y1, 34, 0.4); erase(fog, x0, y0, x1, y1, 25, 1);
      erase(wet, x0, y0, x1, y1, 23, 0.9);
      const dx = x1 - x0, dy = y1 - y0, l2 = dx * dx + dy * dy || 1;
      for (const d of drops) { const t = clamp(((d.x - x0) * dx + (d.y - y0) * dy) / l2, 0, 1); if (Math.hypot(d.x - x0 - dx * t, d.y - y0 - dy * t) < 11 && d.r < 3) d.gone = true; }
      rubbed += Math.sqrt(l2);
      if (rubbed > 74 && beads.length < 26) { rubbed = 0; beads.push({ x: x1 + rand(-7, 7), y: y1 + 11, r: rand(1.5, 2.5), v: 0, wait: rand(0.5, 1.8), wob: rand(TAU) }); }
    }

    /// 吐出来的烟碰到玻璃，凉下来就是一层雾。
    function breathe(puffs, dt) {
      for (const p of puffs) {
        if (p.s0 < 16 || p.age < 0.1 || p.age > 1.7 || p.y > GLASS + 30) continue;
        const u = p.age / p.life, size = lerp(p.s0, p.s1, 1 - Math.pow(1 - u, 2.2));
        stamp(fog, p.x, p.y, size * 0.4, 0.05 * dt * 60 * (1 - p.age / 1.8));
      }
    }

    // ---------- 又亮了一扇窗 ----------
    let mine = null, clearing = 0;
    function lightWindow() {
      // 挑一扇暗着的、没被烟和打火机挡住的
      for (let i = 0; i < 400; i++) {
        const row = CITY[(Math.random() * 2) | 0], b = row[(Math.random() * row.length) | 0], cols = ((b.wide - 6) / 6) | 0; if (cols < 1) continue;
        const col = (Math.random() * cols) | 0, f = (Math.random() * 5) | 0, x = b.x + 4 + col * 6 + 1.3, y = HORIZON + b.roof + 5 + f * 8 + 1.7;
        if (x < 210 || x > 360 || y > HORIZON + 34) continue;
        if (hash2(b.seed * 3.7 + col, f * 1.3 + b.seed) < SHARE * ROWS[b.row].lit) continue;
        mine = { x, y, t: 0 }; tone(660, 0.9, 0.05); tone(990, 1.1, 0.035, 'sine', 0.08); haptic('window'); return;
      }
    }

    // ---------- 仪表台 ----------
    function paintDash() {
      const g = DASH.getContext('2d'); g.setTransform(K, 0, 0, K, 0, 0); g.clearRect(0, 0, W, H);
      let r = g.createLinearGradient(0, 0, 0, 150); r.addColorStop(0, 'rgba(3,4,7,.86)'); r.addColorStop(0.45, 'rgba(3,4,7,.5)'); r.addColorStop(1, 'rgba(3,4,7,0)');
      g.fillStyle = r; g.fillRect(0, 0, W, 150);                     // 玻璃最上面那截遮阳的深色
      g.beginPath(); g.moveTo(0, 0); g.lineTo(40, 0); g.quadraticCurveTo(15, 250, 0, 486); g.closePath();
      r = g.createLinearGradient(0, 0, 34, 6); r.addColorStop(0, '#060607'); r.addColorStop(1, '#0d0c0e'); g.fillStyle = r; g.fill();
      g.strokeStyle = 'rgba(255,214,170,.1)'; g.lineWidth = 1; g.beginPath(); g.moveTo(40, 0); g.quadraticCurveTo(15, 250, 0, 486); g.stroke();
      const edge = (off) => { g.beginPath(); g.moveTo(-2, GLASS + 10 + off); g.quadraticCurveTo(W * 0.5, GLASS - 7 + off, W + 2, GLASS + 6 + off); };
      edge(0); g.lineTo(W + 2, H + 2); g.lineTo(-2, H + 2); g.closePath();
      r = g.createLinearGradient(0, GLASS - 6, 0, H); [[0, '#1d1a1a'], [0.09, '#141213'], [0.4, '#0b0a0b'], [1, '#060506']].forEach(([o, c]) => r.addColorStop(o, c));
      g.fillStyle = r; g.fill();
      g.save(); g.clip();
      for (let i = 0; i < 1500; i++) { g.fillStyle = hash(i + 0.5) > 0.5 ? 'rgba(255,240,225,.022)' : 'rgba(0,0,0,.2)'; g.fillRect(hash(i * 1.1 + 7) * W, GLASS - 6 + hash(i * 1.3 + 8) * 176, 1.1, 0.8); }   // 皮面的细颗粒
      g.strokeStyle = 'rgba(0,0,0,.75)'; g.lineWidth = 3; edge(15); g.stroke();                                                         // 出风口那一道缝
      g.strokeStyle = 'rgba(255,214,170,.07)'; g.lineWidth = 1; edge(17.5); g.stroke();
      g.lineWidth = 28; g.strokeStyle = '#121011'; g.beginPath(); g.arc(98, 958, 232, 0, TAU); g.stroke(); g.lineWidth = 12; g.strokeStyle = '#1b1817'; g.beginPath(); g.arc(98, 958, 236, 0, TAU); g.stroke();                              // 方向盘
      g.lineWidth = 1.3; g.strokeStyle = 'rgba(255,214,170,.26)'; g.beginPath(); g.arc(98, 958, 245, -2.3, -0.5); g.stroke();
      g.restore();
      g.strokeStyle = 'rgba(255,206,150,.34)'; g.lineWidth = 1.1; edge(0.4); g.stroke();
    }

    // ---------- 每一帧 ----------
    function update(dt, puffs) {
      time += dt;
      if (clearing > 0) { clearing -= dt; fog.globalCompositeOperation = 'destination-out'; fog.globalAlpha = Math.min(1, dt * 3.2); fog.fillStyle = '#000'; fog.fillRect(0, 0, W, GLASS); fog.globalCompositeOperation = 'source-over'; fog.globalAlpha = 1; }
      moveDrops(dt); breathe(puffs, dt); moveWiper(dt); if (mine) mine.t += dt;
    }

    function streaks(c) {                    // 玻璃外面正在下的雨
      c.lineWidth = 1; c.beginPath();
      for (let i = 0; i < 76; i++) {
        const sp = 640 + hash(i + 3) * 420, len = 15 + hash(i + 4) * 20, y = ((hash(i + 5) * 900 + time * sp) % 760) - 40, x = hash(i + 6) * (W + 60) - 20 - y * 0.05;
        c.moveTo(x, y); c.lineTo(x - len * 0.05, y + len);
      }
      c.strokeStyle = 'rgba(205,218,245,.13)'; c.stroke();
      c.beginPath();
      for (let i = 0; i < 34; i++) {         // 路灯底下的雨看得最清楚
        const sp = 620 + hash(i + 73) * 300, y = LAMP.y + ((hash(i + 75) * 260 + time * sp) % 200), f = (y - LAMP.y) / 200, x = LAMP.x + (hash(i + 76) - 0.5) * (26 + 150 * f);
        c.moveTo(x, y); c.lineTo(x - 0.9, y + 13);
      }
      c.strokeStyle = 'rgba(255,214,160,.22)'; c.stroke();
    }

    function draw(c, ember) {
      c.drawImage(SHARP, 0, 0, W, H);
      if (mine) {
        const k = smooth(0, 0.5, mine.t), ring = clamp(mine.t / 1.6, 0, 1);
        c.save(); c.globalCompositeOperation = 'lighter';
        const g = c.createRadialGradient(mine.x, mine.y, 0, mine.x, mine.y, 26); g.addColorStop(0, `rgba(255,206,130,${0.8 * k})`); g.addColorStop(0.3, `rgba(255,170,90,${0.25 * k})`); g.addColorStop(1, 'rgba(255,170,90,0)');
        c.fillStyle = g; c.fillRect(mine.x - 26, mine.y - 26, 52, 52); c.restore();
        c.fillStyle = `rgba(255,226,170,${k})`; c.fillRect(mine.x - 1.6, mine.y - 2, 3.2, 4);
        c.strokeStyle = `rgba(255,214,150,${0.9 * (1 - ring)})`; c.lineWidth = 1.4; c.beginPath(); c.arc(mine.x, mine.y, 8 + 26 * ring, 0, TAU); c.stroke();
        c.strokeStyle = `rgba(255,214,150,${0.55 * k})`; c.lineWidth = 1.1; c.beginPath(); c.arc(mine.x, mine.y, 10, 0, TAU); c.stroke();
      }
      streaks(c);
      // 哪儿湿、哪儿有雾，就在哪儿盖上糊的那一份
      const t = TMP.getContext('2d'), tw = TMP.width, th = TMP.height;
      t.globalCompositeOperation = 'copy'; t.globalAlpha = 1; t.drawImage(WET, 0, 0, tw, th);
      t.globalCompositeOperation = 'source-over'; t.globalAlpha = 0.7; t.drawImage(FOG, 0, 0, tw, th); t.globalAlpha = 1;
      t.globalCompositeOperation = 'source-in'; t.drawImage(BLUR, 0, 0, W * K, GLASS * K, 0, 0, tw, th);
      c.drawImage(TMP, 0, 0, W, GLASS);
      for (const d of drops) {               // 水珠
        const i = clamp((d.x / W * GX) | 0, 0, GX - 1), j = clamp((d.y / GLASS * GY) | 0, 0, GY - 1), s = 1.12 + Math.min(0.75, d.v * 0.009), w = d.r * 2.5, h = w * s;
        c.globalAlpha = d.r < 1.2 ? 0.75 : 0.95; c.drawImage((d.r < 2.6 ? tiny : lens)[j * GX + i], d.x - w / 2, d.y - h * 0.55, w, h);
      }
      c.globalAlpha = 1;
      drawWiper(c);
      // 玻璃里面那层雾
      veil.globalCompositeOperation = 'copy'; veil.drawImage(FOG, 0, 0);
      veil.globalCompositeOperation = 'destination-in'; veil.drawImage(GRAIN, 0, 0);
      veil.globalCompositeOperation = 'source-in'; const g = veil.createLinearGradient(0, 0, 0, VEIL.height);
      g.addColorStop(0, '#6d7b92'); g.addColorStop(0.5, '#b3adb2'); g.addColorStop(0.78, '#b9a596'); g.addColorStop(1, '#75707a');
      veil.fillStyle = g; veil.fillRect(0, 0, VEIL.width, VEIL.height);
      c.globalAlpha = 0.5; c.drawImage(VEIL, 0, 0, W, GLASS); c.globalAlpha = 1;
      for (const b of beads) { const w = b.r * 2.5, h = w * 1.35, i = clamp((b.x / W * GX) | 0, 0, GX - 1), j = clamp((b.y / GLASS * GY) | 0, 0, GY - 1); c.drawImage(lens[j * GX + i], b.x - w / 2, b.y - h / 2, w, h); }
      if (ember && ember.glow > 0.02) {      // 烟头的火星映在玻璃上
        c.save(); c.globalCompositeOperation = 'lighter'; const x = ember.x + 74, y = ember.y - 96, R = 26 + 22 * ember.glow;
        const e = c.createRadialGradient(x, y, 0, x, y, R); e.addColorStop(0, `rgba(255,176,96,${0.6 * ember.glow})`); e.addColorStop(0.12, `rgba(255,130,50,${0.3 * ember.glow})`); e.addColorStop(1, 'rgba(255,110,40,0)');
        c.fillStyle = e; c.fillRect(x - R, y - R, R * 2, R * 2); c.restore();
      }
      c.drawImage(DASH, 0, 0, W, H);
    }

    function resize(k) {
      K = k;
      for (const c of [SHARP, BLUR, DASH]) { c.width = Math.round(W * K); c.height = Math.round(H * K); }
      TMP.width = Math.round(W * K * 0.6); TMP.height = Math.round(GLASS * K * 0.6);
      paintScene(); paintDash();
    }

    /// 一打开就是坐了好一会儿的样子：玻璃全湿了，也起了一层薄雾。
    function soak() {
      drops = []; beads = []; mine = null;
      wet.globalAlpha = 1; wet.fillStyle = '#fff'; wet.fillRect(0, 0, W, GLASS);
      fog.clearRect(0, 0, W, GLASS); fog.globalAlpha = 0.17; fog.fillStyle = '#fff'; fog.fillRect(0, 0, W, GLASS); fog.globalAlpha = 1;
      for (let i = 0; i < 46; i++) stamp(fog, rand(W), GLASS - rand(0, 150) * rand(0.2, 1), rand(40, 90), 0.1);
      for (let i = 0; i < 210; i++) { const b = Math.random(); addDrop(rand(W), rand(GLASS), b > 0.92 ? rand(3.6, 5.4) : b > 0.58 ? rand(1.9, 3.3) : rand(0.9, 1.7)); }
    }
    soak();

    /// 点在雨刷上了吗（歇着的时候它躺在玻璃的下沿）。
    const onWiper = (x, y) => y > GLASS - 34 && y < GLASS + 26;
    return { resize, update, draw, wipe, sweep, soak, lightWindow, defog: () => { clearing = 1.8; }, onWiper, GLASS, wiper, stats: () => ({ drops: drops.length, beads: beads.length }), fogAll: (a) => { fog.globalAlpha = a; fog.fillStyle = '#fff'; fog.fillRect(0, 0, W, GLASS); fog.globalAlpha = 1; } };
  };
})();

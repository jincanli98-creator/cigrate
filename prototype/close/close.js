// 近景小样：第一人称抽一根。屏幕底边就是嘴，烟从那里伸出去。
// 画面全在显卡上画（WebGL2，以后对应 Metal），气流和细烟在处理器上算（以后对应 core 里的 Wind、Smoke）。
// 长度单位跟原型一样：画面高 844；x 从画面正中算起，y 从上往下。镜头里的长度是厘米：x 右、y 下、z 往前。
'use strict';
{
  const $ = (id) => document.getElementById(id);
  const cv = $('gl'), stage = $('stage'), say = $('say'), stubBtn = $('stub'), again = $('again');
  const H = 844, F = 900, TAU = Math.PI * 2;
  let W = 390;
  const clamp = (x, a = 0, b = 1) => (x < a ? a : x > b ? b : x);
  const mix = (a, b, t) => a + (b - a) * t;
  const ss = (a, b, x) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); };
  const rng = (s) => () => {
    s = (s + 0x6D2B79F5) | 0; let t = Math.imul(s ^ (s >>> 15), 1 | s);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  const add = (a, b, k = 1) => [a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k];
  const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
  const norm = (a) => { const l = Math.hypot(a[0], a[1], a[2]); return [a[0] / l, a[1] / l, a[2] / l]; };
  const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
  const lerp3 = (a, b, t) => [mix(a[0], b[0], t), mix(a[1], b[1], t), mix(a[2], b[2], t)];
  const scr = (p) => [p[0] / p[2] * F, 422 + p[1] / p[2] * F, 1 / p[2]];   // 镜头里的一点落在画面哪

  const gl = cv.getContext('webgl2', { alpha: false, antialias: false, powerPreference: 'high-performance' });
  const okFloat = gl && (gl.getExtension('EXT_color_buffer_float') || gl.getExtension('EXT_color_buffer_half_float'));
  if (!okFloat) { $('no').style.display = 'grid'; throw new Error('no webgl2 float target'); }

  // ---------- 显卡的几样小工具 ----------
  const HEAD = `#version 300 es
precision highp float; precision highp sampler2D;
uniform float uW; const float H=844.,F=900.,TAU=6.2831853;
`;
  const VS = HEAD + 'in vec2 a; out vec2 uv; void main(){ uv=a*.5+.5; gl_Position=vec4(a,0.,1.); }';
  const FS = HEAD + `in vec2 uv; out vec4 o;
vec2 P(){ return vec2((uv.x-.5)*uW,(1.-uv.y)*H); }
vec2 U(vec2 p){ return vec2(p.x/uW+.5,1.-p.y/H); }
float hash(vec2 p){ vec3 q=fract(vec3(p.xyx)*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
`;
  function prog(fs, vs = VS, names = ['a']) {
    const p = gl.createProgram();
    for (const [t, src] of [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]]) {
      const s = gl.createShader(t); gl.shaderSource(s, src); gl.compileShader(s);
      if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) {
        const log = gl.getShaderInfoLog(s), n = +(/ERROR: 0:(\d+)/.exec(log) || [0, 0])[1];
        throw new Error(log + '\n' + src.split('\n').slice(Math.max(0, n - 3), n + 2).join('\n'));
      }
      gl.attachShader(p, s);
    }
    names.forEach((n, i) => gl.bindAttribLocation(p, i, n));
    gl.linkProgram(p);
    if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(p));
    const u = {};
    for (let i = 0; i < gl.getProgramParameter(p, gl.ACTIVE_UNIFORMS); i++) {
      const f = gl.getActiveUniform(p, i); u[f.name] = { at: gl.getUniformLocation(p, f.name), type: f.type };
    }
    return { p, u };
  }
  function use(pr, dst, vals = {}) {
    gl.useProgram(pr.p);
    let unit = 0;
    const all = { uW: W, ...vals };
    for (const k in all) {
      const q = pr.u[k], v = all[k]; if (!q) continue;
      if (q.type === gl.SAMPLER_2D) { gl.activeTexture(gl.TEXTURE0 + unit); gl.bindTexture(gl.TEXTURE_2D, v.tex || v); gl.uniform1i(q.at, unit++); }
      else if (q.type === gl.FLOAT) gl.uniform1f(q.at, v);
      else if (q.type === gl.FLOAT_VEC2) gl.uniform2fv(q.at, v);
      else if (q.type === gl.FLOAT_VEC3) gl.uniform3fv(q.at, v);
      else if (q.type === gl.FLOAT_VEC4) gl.uniform4fv(q.at, v);
      else if (q.type === gl.FLOAT_MAT3) gl.uniformMatrix3fv(q.at, false, v);
    }
    gl.bindFramebuffer(gl.FRAMEBUFFER, dst ? dst.fb : null);
    gl.viewport(0, 0, dst ? dst.w : cv.width, dst ? dst.h : cv.height);
  }
  function target(w, h) {
    w = Math.max(2, Math.round(w)); h = Math.max(2, Math.round(h));
    const tex = gl.createTexture(), fb = gl.createFramebuffer();
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA16F, w, h, 0, gl.RGBA, gl.HALF_FLOAT, null);
    for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
    gl.bindFramebuffer(gl.FRAMEBUFFER, fb);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, tex, 0);
    gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT);
    return { tex, fb, w, h, free() { gl.deleteTexture(tex); gl.deleteFramebuffer(fb); } };
  }
  const clear = (t) => { gl.bindFramebuffer(gl.FRAMEBUFFER, t.fb); gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT); };
  const tri = gl.createVertexArray(), triBuf = gl.createBuffer();
  gl.bindVertexArray(tri); gl.bindBuffer(gl.ARRAY_BUFFER, triBuf);
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
  gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
  const fill = () => { gl.bindVertexArray(tri); gl.drawArrays(gl.TRIANGLES, 0, 3); };
  const additive = (on) => { if (on) { gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE); } else gl.disable(gl.BLEND); };
  // 一批小方片：每片八个数
  const corner = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, corner);
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW);
  function batch(max) {
    const vao = gl.createVertexArray(), buf = gl.createBuffer(), data = new Float32Array(max * 8);
    gl.bindVertexArray(vao);
    gl.bindBuffer(gl.ARRAY_BUFFER, corner); gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
    gl.bindBuffer(gl.ARRAY_BUFFER, buf); gl.bufferData(gl.ARRAY_BUFFER, data.byteLength, gl.DYNAMIC_DRAW);
    for (const [i, off] of [[1, 0], [2, 16]]) { gl.enableVertexAttribArray(i); gl.vertexAttribPointer(i, 4, gl.FLOAT, false, 32, off); gl.vertexAttribDivisor(i, 1); }
    let n = 0;
    return {
      reset() { n = 0; }, put(...v) { if (n < max) { data.set(v, n * 8); n++; } },
      draw() { if (!n) return; gl.bindVertexArray(vao); gl.bindBuffer(gl.ARRAY_BUFFER, buf); gl.bufferSubData(gl.ARRAY_BUFFER, 0, data.subarray(0, n * 8)); gl.drawArraysInstanced(gl.TRIANGLE_STRIP, 0, 4, n); },
    };
  }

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
    const t = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, t);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, N, N, 0, gl.RGBA, gl.UNSIGNED_BYTE, out); gl.generateMipmap(gl.TEXTURE_2D);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
    return t;
  })();

  // ---------- 一座夜里的城：一条江从中间流过去，楼照真的透视摆，灯各有各的亮 ----------
  const CW = 620, HOR = 392, CAM = 132;                       // 这幅画多宽、地平线在哪、我们在多高的楼上（米）
  const px = (x, z) => x / z * F, py = (y, z) => HOR + (CAM - y) / z * F;
  const BANK = 44, river = (z) => (1250 - z) * .022 - Math.max(0, z - 1250) ** 2 * .00016;   // 江有多宽（一半）、江心在哪：近处偏右，远处往左拐
  const srgb = (v) => Math.round(255 * clamp(v <= .0031308 ? v * 12.92 : 1.055 * v ** (1 / 2.4) - .055));
  const css = (c) => `rgb(${srgb(c[0])},${srgb(c[1])},${srgb(c[2])})`;
  const HAZE = [.030, .025, .033];
  const far = (c, z) => { const k = 1 - Math.exp(-z / 2900); return [0, 1, 2].map((i) => mix(c[i], HAZE[i], k)); };
  const WARM = [[1, .42, .11], [1, .50, .17], [1, .58, .25], [1, .70, .40]], COOL = [[.95, .93, .86], [.74, .90, 1], [.42, .62, 1]];
  const SIGN = [[.06, .62, .72], [1, .34, .05], [.26, .40, 1], [1, .44, .10], [.95, .88, .74]];
  const town = (() => {
    const r = rng(20261229), bell = () => Math.sqrt(-2 * Math.log(1 - r())) * Math.cos(TAU * r());
    const depth = new Float32Array(CW * H).fill(1e9), small = [], streaks = [], points = [], beacons = [], boxes = [];
    const c2 = document.createElement('canvas'); c2.width = CW * 2; c2.height = H * 2;
    const g = c2.getContext('2d'); g.scale(2, 2); g.translate(CW / 2, 0);
    const HUBS = [[-128, 880, 46, 210, 1], [178, 1240, 62, 250, 1.12], [-560, 2500, 190, 420, .95], [430, 2900, 260, 500, .85]];
    const hub = (x, z) => HUBS.reduce((m, [a, b, s, t, k]) => Math.max(m, k * Math.exp(-((x - a) ** 2) / (2 * s * s) - ((z - b) ** 2) / (2 * t * t))), 0);
    const gr = g.createLinearGradient(0, HOR, 0, H);
    gr.addColorStop(0, css(HAZE)); gr.addColorStop(.12, css([.022, .016, .015])); gr.addColorStop(1, css([.007, .0055, .005]));
    g.fillStyle = gr; g.fillRect(-CW / 2, HOR, CW, H - HOR);
    // 江：在这张图上挖空，水在显卡上画
    g.globalCompositeOperation = 'destination-out'; g.beginPath();
    const zs = []; for (let z = 225; z < 7000; z *= 1.03) zs.push(z);
    zs.forEach((z, i) => { const p = [px(river(z) - BANK, z), py(0, z)]; i ? g.lineTo(...p) : g.moveTo(...p); }); zs.reverse().forEach((z) => g.lineTo(px(river(z) + BANK, z), py(0, z)));
    g.fill(); g.globalCompositeOperation = 'source-over';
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
    boxes.sort((p, q) => q.z0 - p.z0 || Math.abs(q.a + q.b) - Math.abs(p.a + p.b));
    const plot = (x, y, z) => { const i = Math.floor(x + CW / 2), j = Math.floor(y); if (i >= 0 && i < CW && j >= 0 && j < H) depth[j * CW + i] = z; };
    const seen = (x, y, z) => { const i = Math.floor(x + CW / 2), j = Math.floor(y); return i >= 0 && i < CW && j >= 0 && j < H && depth[j * CW + i] > z - 4; };
    const quad = (c, ...p) => { g.fillStyle = c; g.beginPath(); p.forEach(([x, y], i) => (i ? g.lineTo(x, y) : g.moveTo(x, y))); g.closePath(); g.fill(); };
    const wall = (k, z, top, bot) => {
      const c = [.0036 * k, .0044 * k, .0074 * k], warm = add(c, [.024, .0125, .0045]), q = g.createLinearGradient(0, top, 0, bot), up = clamp((24 / z * F) / Math.max(bot - top, 1));
      q.addColorStop(0, css(far(c, z))); q.addColorStop(1 - up, css(far(add(c, [.0026, .0015, .0007]), z))); q.addColorStop(1, css(far(warm, z)));
      return q;
    };
    for (const b of boxes) {
      if (b.bridge) {
        const a = river(BZ) - BANK - 12, e = river(BZ) + BANK + 12;
        for (const X of [-24, 24]) quad(css(far([.010, .009, .010], BZ)), [px(river(BZ) + X - 1.6, BZ), py(BH, BZ)], [px(river(BZ) + X + 1.6, BZ), py(BH, BZ)], [px(river(BZ) + X + 1.6, BZ), py(0, BZ)], [px(river(BZ) + X - 1.6, BZ), py(0, BZ)]);
        quad(css(far([.050, .030, .014], BZ)), [px(a, BZ), py(BH, BZ)], [px(e, BZ), py(BH, BZ)], [px(e, BZ + 16), py(BH, BZ + 16)], [px(a, BZ + 16), py(BH, BZ + 16)]);
        quad(css(far([.013, .010, .010], BZ)), [px(a, BZ), py(BH, BZ)], [px(e, BZ), py(BH, BZ)], [px(e, BZ), py(BH - 3, BZ)], [px(a, BZ), py(BH - 3, BZ)]);
        continue;
      }
      const { a, z0, h } = b, z1 = z0 + b.dz, L = px(a, z0), Rr = px(b.b, z0), Tt = py(h, z0), B = py(0, z0);
      const xs = a > 0 ? a : b.b < 0 ? b.b : null;
      if (h < CAM) {
        const t1 = py(h, z1);
        quad(css(far([.0021 * b.tone, .0025 * b.tone, .0040 * b.tone], z0)), [L, Tt], [Rr, Tt], [px(b.b, z1), t1], [px(a, z1), t1]);
        if (z0 < 1100) for (let i = 0; i < 3; i++) { const X = mix(a, b.b, .15 + .6 * r()), Z = mix(z0, z1, .2 + .5 * r()), w = 2 + 4 * r(), q = 1.5 + 2.5 * r(); quad(css(far([.0040 * b.tone, .0044 * b.tone, .0064 * b.tone], z0)), [px(X, Z), py(h + q, Z)], [px(X + w, Z), py(h + q, Z)], [px(X + w, Z), py(h, Z)], [px(X, Z), py(h, Z)]); }
        for (let y = t1; y <= Tt; y++) { const z = (CAM - h) * F / (y - HOR); for (let x = px(a, z); x <= px(b.b, z); x++) plot(x, y, z); }
      }
      if (xs !== null) {
        const X0 = px(xs, z0), X1 = px(xs, z1);
        quad(wall(b.tone * 1.6, z1, Tt, B), [X0, Tt], [X1, py(h, z1)], [X1, py(0, z1)], [X0, B]);
        for (let x = Math.min(X0, X1); x <= Math.max(X0, X1); x++) { const z = clamp(xs * F / (x || 1e-3), z0, z1); for (let y = py(h, z); y <= py(0, z); y++) plot(x, y, z); }
      }
      g.fillStyle = wall(b.tone, z0, Tt, B); g.fillRect(L, Tt, Rr - L, B - Tt);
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
          const [X, Z] = f.at(i, f.n), y = py(5 + j * 3.5 + 1.4, Z), hh = 1.75 / Z * F;
          if (!(office ? r() < .82 / few : r() < p)) { if (Z < 950 && f.w > .5) { g.fillStyle = `rgba(120,140,190,${(.02 + .07 * r() * r()).toFixed(3)})`; g.fillRect(px(X, Z) - f.w / 2, y - hh / 2, f.w, hh); } continue; }
          const e = office ? dim * (.8 + .4 * r()) : .42 * Math.exp(.75 * bell());
          const c = office ? tint : r() < .92 ? WARM[Math.floor(r() * 4)] : COOL[Math.floor(r() * 3)];
          small.push({ x: px(X, Z), y, z: Z, w: f.w, h: hh, c, e: e * few, soft: 0, win: Z < 1500, X, Y: 5 + j * 3.5 });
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
      const c = hue[k] || (hue[k] = r() < .5 ? [1, .40, .08] : r() < .75 ? [1, .60, .28] : [.95, .93, .86]), X = px(x, z), e = m * (.7 + .6 * r());
      small.push({ x: X, y: py(y, z), z, w: .75 / z * F, h: .75 / z * F, c, e: 8.5 * e, soft: 1, lamp: z < 2600, quay: k[0] === 'q' || k === 'b', X: x, Y: y });
      if (z < 2400 && k !== 'b') small.push({ x: X, y: py(0, z), z: z - 3, w: 22 / z * F, h: 22 * CAM / (z * z) * F, c, e: .036 * e, soft: 1 });
    }
    for (let i = 0; i < 2200; i++) { const z = 5600 * (1 + 2.2 * r()), x = (r() - .5) * .72 * z; small.push({ x: px(x, z), y: py(14 * r(), z), z: 5000, w: .5, h: .5, c: r() < .8 ? WARM[Math.floor(r() * 4)] : COOL[Math.floor(r() * 2)], e: .8 * Math.exp(.8 * bell()), soft: 0 }); }
    const vis = small.filter((s) => s.x > -CW / 2 && s.x < CW / 2 && s.y > 0 && s.y < H && seen(s.x, s.y, s.z));
    // 江面上的倒影：一盏灯在水里拖成一道，往我们这边淌过来
    for (const s of vis) {
      if (!(s.quay || s.crown || (s.win && s.e > .8 && s.Y > 40)) || s.z > 3600) continue;
      const k = CAM / (CAM + s.Y), zw = s.z * k, xw = s.X * k; if (Math.abs(xw - river(zw)) > BANK - 1) continue;
      const top = HOR + CAM / zw * F, L = CAM / zw * F * (s.quay ? .95 : 1.3), w = Math.max((s.quay ? 5.5 : 5) / zw * F, 1.6);
      streaks.push([s.x, top, w, L, ...s.c.map((v) => v * (s.quay ? .25 : .16) * Math.min(s.e / 8, 1.4) * Math.min(1, .25 + s.z / 1100))]);
      if (s.quay && s.z < 2300) for (let i = 0; i < 2; i++) { const y = top + L * (.05 + .5 * r() * r()); if (points.every((p) => Math.hypot(p.x - s.x, p.y - y) > 9)) points.push({ x: s.x + (r() - .5) * w * .7, y, c: s.c, f: 22 * Math.exp(.5 * bell()), t: r() * 60, k: r(), wet: true }); }
    }
    // 挑一两百盏单独画：虚了以后是一个个光斑。彼此隔开，不然糊成一片
    const pick = (list, n, gap, f) => {
      for (let i = 0; i < n * 14 && n > 0 && list.length; i++) {
        const s = list.splice(Math.floor(r() * list.length), 1)[0], mid = Math.abs(s.x) < 40 && s.y > 405 && s.y < 520 ? 1.7 : 1;
        if (points.some((q) => !q.wet && Math.hypot(q.x - s.x, q.y - s.y) < gap * mid * (.75 + .5 * r()))) continue;
        s.big = true; n--; points.push({ x: s.x, y: s.y, c: s.c, f: f * Math.exp(.55 * bell()) / (mid > 1 ? 1.8 : 1) * clamp((760 / s.z) ** .7, .35, 1.25), t: r() * 50, k: r() });
      }
    };
    pick(vis.filter((s) => s.crown), 11, 17, 74); pick(vis.filter((s) => s.quay && s.z > 520), 26, 16, 64); pick(vis.filter((s) => s.quay && s.z <= 520), 9, 46, 78); pick(vis.filter((s) => s.lamp && !s.quay), 46, 21, 66); pick(vis.filter((s) => s.win && s.e > .5), 60, 19, 48);
    for (const q of points) if (!q.wet && r() < .06) q.c = SIGN[Math.floor(r() * 4)];
    // 你的窗：左岸半高处一户黑着的人家
    const mine = vis.filter((s) => s.win && !s.big && s.z > 380 && s.z < 900 && s.y > 420 && s.y < 560 && Math.abs(s.x + 118) < 46).sort((p, q) => Math.hypot(p.x + 112, p.y - 480) - Math.hypot(q.x + 112, q.y - 480));
    return { c2, vis: vis.filter((s) => !s.big), streaks, points, beacons, seen, mine: mine.map((m) => { m.big = true; return m; }).slice(0, 9), BZ, BH };
  })();

  // 会动的灯：沿江路上的车（去的红、来的白）、桥上的车、江里一条慢慢开的船
  const cars = (() => {
    const r = rng(5), out = [];
    for (let i = 0; i < 46; i++) { const s = r() < .5 ? -1 : 1, away = r() < .5; out.push({ s, off: BANK + 9 + (away ? 3 : -3), z: 262 + r() * 2300, v: (away ? 1 : -1) * (9 + 8 * r()), away }); }
    for (let i = 0; i < 7; i++) out.push({ bridge: true, x: (r() - .5) * 2 * BANK, v: (r() < .5 ? 1 : -1) * (7 + 5 * r()) });
    return out;
  })();
  const boat = { z: 690, lights: [-10, -6.6, -3.3, 0, 3.3, 6.6, 10] };

  const pSmall = prog(HEAD + `in vec2 q; in vec4 c; flat in float s; out vec4 o; void main(){ float d=dot(q,q); o=vec4(c.rgb*(s>.5?exp(-d*3.2):1.),0.); }`,
    HEAD + `in vec2 a; in vec4 l; in vec4 e; out vec2 q; out vec4 c; flat out float s;
void main(){ q=a*(e.w>.5?1.5:1.); c=vec4(e.rgb,0.); s=e.w; vec2 p=l.xy+q*l.zw*.5; gl_Position=vec4(p.x/uW*2.,1.-p.y/H*2.,0.,1.); }`, ['a', 'l', 'e']);
  const pStreak = prog(HEAD + `in vec2 q,sp; in vec3 c; uniform sampler2D pic,noi; out vec4 o;
void main(){ float w=1.-texture(pic,vec2(sp.x/uW+.5,sp.y/H)).a, z=132.*900./max(sp.y-392.,1.), v=q.y*.5+.5; vec2 g=vec2(sp.x*z/900.,z);
  float n=texture(noi,g*vec2(.0062,.0105)).g*.62+texture(noi,g*vec2(.0055,.0120)+.4).b*.38;
  o=vec4(c*smoothstep(0.,.05,v)*exp(-v*2.9)*exp(-q.x*q.x*3.2)*smoothstep(.40,.64,n+.07*(1.-v))*w*step(392.,sp.y),0.); }`,
    HEAD + `in vec2 a; in vec4 l; in vec4 e; out vec2 q,sp; out vec3 c;
void main(){ q=a; c=e.rgb; sp=vec2(l.x+a.x*l.z,l.y+(a.y*.5+.5)*l.w); gl_Position=vec4(sp.x/uW*2.,1.-sp.y/H*2.,0.,1.); }`, ['a', 'l', 'e']);
  // 天和水：城把云底照亮，水把天边那一道光接过来
  const pBase = prog(FS + `uniform sampler2D pic,noi;
vec3 lin(vec3 c){ return mix(c/12.92,pow((c+.055)/1.055,vec3(2.4)),step(.04045,c)); }
void main(){ vec2 p=P(); float h=max(392.-p.y,0.);
  vec3 c=vec3(.0022,.0034,.0082)+vec3(.0072,.0082,.0160)*exp(-h/210.)+vec3(.044,.026,.022)*exp(-h/58.);
  vec2 q=vec2(p.x*.00085+.13,p.y*.0021); float n=texture(noi,q).r*.62+texture(noi,q*2.3+.4).r*.26+texture(noi,q*1.9+.7).g*.12;
  float cl=smoothstep(.47,.74,n)*smoothstep(-10.,90.,h);
  c+=cl*(vec3(.030,.020,.019)*exp(-h/190.)+vec3(.0030,.0036,.0056));
  float st=hash(floor(p*2.)); c+=smoothstep(.99955,1.,st)*vec3(.30,.33,.40)*(1.-cl)*smoothstep(90.,300.,h);
  vec2 m=p-vec2(112.,96.); float r=length(m), all=smoothstep(9.0,8.2,r), lit=all*smoothstep(7.8,9.2,length(m-vec2(-4.0,-2.8)));
  float mare=.80+.3*texture(noi,m*.012+.2).r-.2*texture(noi,m*.03+.6).r;
  c+=(vec3(1.,.93,.80)*2.3*mare*lit+vec3(.010,.012,.018)*all+vec3(.030,.030,.032)*exp(-r/15.)+vec3(.007,.008,.011)*exp(-r/70.))*(1.-.7*cl);
  vec4 t=texture(pic,vec2(uv.x,1.-uv.y)); float wet=0.;
  if(p.y>392.){ wet=1.-t.a; float z=132.*900./(p.y-392.); vec2 g=vec2(p.x*z/900.,z);
    float k=texture(noi,g*vec2(.0055,.0095)).g*.6+texture(noi,g*vec2(.0050,.0110)+.3).b*.4;
    c=mix(vec3(.0026,.0040,.0072),vec3(.030,.021,.022),smoothstep(260.,2600.,z))*(.35+1.3*smoothstep(.34,.70,k)); }
  c=c*(1.-t.a)+lin(t.rgb/max(t.a,.004))*t.a; o=vec4(c,wet); }`);
  const pDisc = prog(FS + `uniform sampler2D src; uniform float uR,uN;
void main(){ vec2 p=P(); vec3 s=vec3(0.); float a0=hash(gl_FragCoord.xy)*TAU*.12;
  for(float i=0.;i<uN;i++){ float a=i*2.399963+a0,r=sqrt((i+.5)/uN)*uR; s+=texture(src,U(p+r*vec2(cos(a),sin(a)))).rgb; } o=vec4(s/uN,1.); }`);
  const city = (() => {
    const keep = W; W = CW;
    const pic = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, pic);
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, town.c2);
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, false);
    for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
    const b = [target(CW * 2, H * 2), target(CW, H), target(CW, H), target(CW, H)];
    use(pBase, b[0], { pic, noi }); fill();
    const q = batch(Math.max(town.vis.length, town.streaks.length));
    for (const s of town.vis) { const w = Math.max(s.w, .5), h = Math.max(s.h, .5), e = s.e * (s.w / w) * (s.h / h); q.put(s.x, s.y, w, h, s.c[0] * e, s.c[1] * e, s.c[2] * e, s.soft); }
    additive(true); use(pSmall, b[0]); q.draw();
    q.reset(); for (const s of town.streaks) q.put(...s, 0); use(pStreak, b[0], { pic, noi }); q.draw(); additive(false);
    use(pDisc, b[1], { src: b[0], uR: 4.5, uN: 90 }); fill();
    use(pDisc, b[2], { src: b[1], uR: 10, uN: 140 }); fill();
    use(pDisc, b[3], { src: b[2], uR: 20, uN: 200 }); fill();
    W = keep; return b;
  })();

  // ---------- 每一帧要用的几段画法 ----------
  const pBg = prog(FS + `uniform sampler2D b0,b1,b2,b3,noi; uniform float uC,uT,uG; uniform vec2 uS; uniform vec3 uZ,uMine;
void main(){ vec2 p=(P()-uS-uZ.xy)/uZ.z+uZ.xy; vec2 q=vec2(p.x/620.+.5,1.-p.y/H); vec3 c;
  if(uC<9.&&p.y>394.){ float m=texture(b0,q).a; if(m>.02){ float z=132.*900./(p.y-392.); vec2 g=vec2(p.x*z/900.,z);
    vec2 d=vec2(texture(noi,g*vec2(.0060,.0090)+vec2(uT*.006,uT*.021)).g,texture(noi,g*vec2(.0052,.0110)-vec2(uT*.005,-uT*.017)).b)-.5;
    q+=d*m*(1.-uC/9.)*vec2(15.,8.)*clamp(700./z,.35,1.8)/vec2(620.,H); } }
  if(uC<4.5) c=mix(texture(b0,q).rgb,texture(b1,q).rgb,smoothstep(0.,4.5,uC));
  else if(uC<11.) c=mix(texture(b1,q).rgb,texture(b2,q).rgb,(uC-4.5)/6.5);
  else c=mix(texture(b2,q).rgb,texture(b3,q).rgb,min((uC-11.)/11.,1.)); float wr=length(p-uMine.xy); c=c*uG*(1.-.30*uMine.z*smoothstep(20.,150.,wr))+vec3(1.,.50,.16)*uMine.z*(.55*exp(-wr*wr/26.)+.16*exp(-wr/9.)+.035*exp(-wr/38.)); o=vec4(c,1.); }`);
  // 单独画的灯：对得上焦是一个亮点，虚了是一个光斑（边上亮一点，跟真镜头一样）
  const pLamp = prog(HEAD + `in vec2 q; in vec3 c; flat in vec2 cat; flat in float R,sq,sh; out vec4 o; void main(){ vec2 k=abs(q); float d=mix(length(q),max(k.x*1.1,k.y*.9)*1.15,sq); d=max(d,length(q+cat)-R*.12*sh);
  float e=smoothstep(R+.7,R-.7,d), ring=mix(1.,mix(.80,1.22,smoothstep(.45,.96,d/R)),sh); o=vec4(c*e*ring,0.); }`,
    HEAD + `in vec2 a; in vec4 l; in vec4 e; uniform float uC,uG; uniform vec2 uS; uniform vec3 uZ; out vec2 q; out vec3 c; flat out vec2 cat; flat out float R,sq,sh;
void main(){ R=sqrt(l.z*l.z*uZ.z*uZ.z+uC*uC); sq=l.w*smoothstep(5.,1.5,uC); sh=smoothstep(3.,9.,uC); q=a*(R+1.5); c=e.rgb*uG*min(e.w*uZ.z*uZ.z/pow(3.1416*R*R,.86),6.5);
  vec2 p=(l.xy-uZ.xy)*uZ.z+uZ.xy+uS; cat=(p-vec2(0.,422.))/422.*R*.62*sh; p+=q; gl_Position=vec4(p.x/uW*2.,1.-p.y/H*2.,0.,1.); }`, ['a', 'l', 'e']);

  // 吐出来的烟：一张跟着气流走的浓淡图。来回各走一遍，把走糊的那一点补回来
  const CARRY = `uniform sampler2D src,air,noi; uniform vec4 uG; uniform float uDt,uT;
vec2 cub(vec2 st){ vec2 n=uG.xy,x=st*n-.5,f=fract(x); x-=f; vec2 w0=(1.-f)*(1.-f)*(1.-f)/6.,w1=(4.-6.*f*f+3.*f*f*f)/6.,w3=f*f*f/6.,w2=1.-w0-w1-w3,g0=w0+w1,g1=w2+w3,h0=(x-.5+w1/g0)/n,h1=(x+1.5+w3/g1)/n;
  return (texture(air,vec2(h0.x,h0.y)).xy*g0.x+texture(air,vec2(h1.x,h0.y)).xy*g1.x)*g0.y+(texture(air,vec2(h0.x,h1.y)).xy*g0.x+texture(air,vec2(h1.x,h1.y)).xy*g1.x)*g1.y; }
vec2 vel(vec2 p){ vec2 st=(p-uG.zw)/(uG.xy*8.); vec2 v=cub(st); float k=clamp(length(v)/90.,0.,1.);
  const float e=2.; vec2 q=p+vec2(0.,uT*30.);
  #define PSI(z) (texture(noi,(z)*.0019+vec2(uT*.012,0.)).r*2100.+texture(noi,(z)*.0015-vec2(uT*.008,uT*.013)).g*560.)
  float a=PSI(q+vec2(e,0.)),b=PSI(q-vec2(e,0.)),c=PSI(q+vec2(0.,e)),d=PSI(q-vec2(0.,e));
  return v+vec2(c-d,b-a)*(1.+3.2*k)/(2.*e)+vec2(7.+9.*sin(uT*.23),-24.); }
`;
  const pGo = prog(FS + CARRY + `void main(){ vec2 p=P(); vec2 q=U(p-vel(p)*uDt); o=(q.y<0.||q.y>1.||q.x<0.||q.x>1.)?vec4(0.):texture(src,q); }`);
  const pFix = prog(FS + CARRY + `uniform sampler2D fwd,bak; uniform vec4 uM; uniform float uK; uniform vec2 uRes;
void main(){ vec2 p=P(),v=vel(p),q=U(p-v*uDt),t=1./uRes; float c=texture(fwd,uv).r+.5*(texture(src,uv).r-texture(bak,uv).r);
  vec2 b=(floor(q*uRes-.5)+.5)*t; float a0=texture(src,b).r,a1=texture(src,b+vec2(t.x,0.)).r,a2=texture(src,b+vec2(0.,t.y)).r,a3=texture(src,b+t).r;
  c=clamp(c,min(min(a0,a1),min(a2,a3)),max(max(a0,a1),max(a2,a3)));
  vec2 h=t*1.5; float av=.25*(texture(fwd,uv+vec2(h.x,0.)).r+texture(fwd,uv-vec2(h.x,0.)).r+texture(fwd,uv+vec2(0.,h.y)).r+texture(fwd,uv-vec2(0.,h.y)).r); c=mix(c,av,.22);
  if(q.y<0.||q.y>1.||q.x<0.||q.x>1.) c=0.;
  c*=uK;
  vec2 d=(p-uM.xy)/uM.z; float n=texture(noi,vec2(p.x*.0030+uT*.11,p.y*.0022+uT*.19)).r;
  c=max(c-.018*uDt,0.)+uM.w*exp(-dot(d,d)*1.6)*(.45+1.2*smoothstep(.30,.70,n))*uDt; o=vec4(c,0.,0.,1.); }`);
  // 把烟照亮：烟头从里头照，城的灯从后头透过来，月光从左上来；浓的地方自己挡自己
  const pLit = prog(FS + `uniform sampler2D den,bg; uniform vec4 uE,uFl; uniform float uGo;
float D(vec2 p){ return texture(den,U(p)).r; }
float march(vec2 p,vec2 to,float n){ vec2 s=to/n; float a=0.; for(float i=.6;i<n;i++) a+=D(p+s*i); return a*length(s); }
void main(){ vec2 p=P(); float d=D(p); if(d<.0015){ o=vec4(0.); return; }
  vec2 g=vec2(D(p+vec2(3.,0.))-D(p-vec2(3.,0.)),D(p+vec2(0.,3.))-D(p-vec2(0.,3.)));
  float a=1.-exp(-d*1.7);
  vec3 L=vec3(.092,.108,.148)*exp(-march(p,vec2(-46.,-62.),6.)*.022)*(1.+clamp(dot(g,vec2(.6,.8))*1.5,-.4,.5));
  L+=texture(bg,vec2(p.x/620.+.5,1.-p.y/H)).rgb*.95+vec3(.056,.046,.046)+vec3(.020,.012,.006)*smoothstep(250.,520.,p.y);
  vec2 e=uE.xy-p; float r=length(e); L+=vec3(1.,.36,.10)*uE.z*exp(-march(p,e*min(1.,80./r),6.)*.030)/(1.+r*r/(uE.w*uE.w));
  e=uFl.xy-p; r=length(e); L+=vec3(1.,.55,.22)*uFl.z*exp(-march(p,e*min(1.,90./r),5.)*.026)/(1.+r*r/9000.);
  o=vec4(L*a*.92,a*.90); }`);

  // 烟头那缕细烟：一根一根的细丝，挤在一起的地方自然就亮；越老越粗越淡
  const pWisp = prog(HEAD + `in vec2 q; out vec4 o; void main(){ float d=q.x*q.x; o=vec4(q.y*max(exp(-d*3.)-.05,0.),0.,0.,0.); }`,
    HEAD + `in vec4 a; out vec2 q; void main(){ q=a.zw; gl_Position=vec4(a.x/uW*2.,1.-a.y/H*2.,0.,1.); }`);
  // 吐的烟：一团一团各自翻着、慢慢撑大，叠在一起就有了厚薄
  const pPuff = prog(HEAD + `in vec2 q,r; flat in vec4 f; uniform sampler2D noi; out vec4 o; void main(){ float d=length(q); if(d>1.){ o=vec4(0.); return; }
  float n=texture(noi,r*.080+f.yz+f.w*.0075).r*.52+texture(noi,r*.058+f.zy*1.7-f.w*.005).g*.32+texture(noi,r*.047+f.yz*2.3+f.w*.004).b*.16;
  o=vec4(smoothstep(.22,1.10,(1.-d)*1.20+(n-.5)*2.1*smoothstep(1.,.55,d))*f.x,0.,0.,0.); }`,
    HEAD + `in vec2 a; in vec4 l; in vec4 e; out vec2 q,r; flat out vec4 f; void main(){ q=a; float c=cos(l.w),s=sin(l.w); r=vec2(a.x*c-a.y*s,a.x*s+a.y*c); f=e; vec2 p=l.xy+a*l.z; gl_Position=vec4(p.x/uW*2.,1.-p.y/H*2.,0.,1.); }`, ['a', 'l', 'e']);
  const pCopy = prog(FS + `uniform sampler2D src; uniform float uK; void main(){ o=vec4(texture(src,uv).r*uK,0.,0.,0.); }`);

  // 烟：光线一步一步走到纸面上，看碰上的是纸、焦边、火还是灰
  const pCig = prog(FS + `uniform sampler2D noi; uniform vec3 uTip,uAx,uU,uV,uFl; uniform float uAsh,uDraw,uHeat,uLit,uBase,uFI,uT,uPx;
const float R=.40;
float ashR(float u,float s){ vec4 a=texture(noi,vec2(u,s*.42)),b=texture(noi,vec2(u*2.,s*.8+.3));
  float k=(a.r-.5)*.10+(a.g-.5)*.085+(b.b-.5)*.03, t=smoothstep(uAsh-.42,uAsh+.05,s);
  return R*.95+k*smoothstep(-.02,.16,s)+sin(s*31.+a.r*7.)*.005-t*t*.22; }
float map(vec3 p,out float s,out float u){ vec3 q=p-uTip; s=dot(q,uAx); vec3 r=q-s*uAx;
  r+=uV*.05*uAsh*smoothstep(.3,2.,max(s,0.))*-1.; float x=dot(r,uU),y=dot(r,uV),h=length(vec2(x,y)); u=atan(y,x)/TAU;
  s-=((texture(noi,vec2(u,.37)).r-.5)*.24+(texture(noi,vec2(u,.77)).g-.5)*.10)*uLit;
  float d=h-(s<0.?R:min(R*1.02,ashR(u,s))); return max(d,s-max(uAsh,.012)); }
vec3 bb(float x){ x=max(x,0.); return vec3(x,.27*pow(x,1.32),.030*pow(x,1.75)); }
float LD; vec4 nz(vec2 c,float k){ return textureLod(noi,c,max(LD+log2(k),0.)); }
void main(){ vec2 p=P(); vec3 d=normalize(vec3(p.x,p.y-422.,F));
  float dv=dot(d,uAx),mv=-dot(uTip,uAx); vec3 dp=d-uAx*dv,mp=-uTip-uAx*mv; float A=dot(dp,dp),B=dot(dp,mp),Rb=R+.035,C=dot(mp,mp)-Rb*Rb,q=B*B-A*C;
  if(q<0.){ o=vec4(0.); return; } q=sqrt(q); float t=(-B-q)/A,t1=(-B+q)/A,s,u,m=1.;
  for(int i=0;i<36;i++){ m=map(d*t,s,u); if(m<.0022||t>t1) break; t+=m*.8; }
  if(m>.02||t>t1||t<2.||dot(d*t-uTip,uAx)<-uBase-2.2){ o=vec4(0.); return; }
  vec3 x=d*t,n,q0=x-uTip; float s0=dot(q0,uAx); n=normalize(q0-s0*uAx);
  float C2=dot(mp,mp)-R*R,edge=B*B-A*C2,cov=s<0.?clamp(edge/max(fwidth(edge),1e-7)+.5,0.,1.):1.;
  if(s>0.){ vec2 e=vec2(.012,0.); float a,b; float m0=map(x,a,b); n=normalize(vec3(map(x+e.xyy,a,b),map(x+e.yxy,a,b),map(x+e.yyx,a,b))-m0+1e-6); if(dot(n,d)>0.) n=normalize(n-d*dot(n,d)*1.02); }
  LD=log2(max(256.*t/F*uPx/max(sqrt(1.-dv*dv),.25),1e-3)); float fr=1.+dot(n,d); fr=fr*fr*fr;
  float lap=s0+uBase; // 从嘴那头量过来
  // 纸
  vec4 k=nz(vec2(u*2.,s0*.55),.55); float line=.5+.5*cos(s0*TAU/.088)*smoothstep(1.5,.2,LD-3.);
  vec3 alb=vec3(.82,.80,.765)*(.90+.10*k.b+.05*k.g)*(.972+.028*line)*(1.-.10*smoothstep(.012,.0,abs(u-.21)));
  if(lap<2.55){ vec4 f=nz(vec2(u*3.,s0*.9),.9); alb=mix(vec3(.50,.27,.10),vec3(.66,.42,.19),smoothstep(.52,.66,f.b)); alb*=.9+.2*f.g; alb=mix(alb,vec3(.62,.50,.28),smoothstep(.03,.0,abs(lap-2.50))); }
  vec3 em=vec3(0.); float glow=uHeat;
  if(s<0.){ float c1=smoothstep(-.42,-.08,s+(k.r-.5)*.16)*uLit,c2=smoothstep(-.13,-.015,s+(k.g-.5)*.08)*uLit;
    alb*=mix(vec3(1.),vec3(.40,.21,.095),c1*c1); alb*=1.-.94*c2;
    em+=vec3(1.,.25,.040)*exp(s/vec3(.62,.30,.16))*glow*(.34+.62*uDraw)*(1.-.75*c2)*(.8+.4*k.g)*uLit;
    float ed=exp(-pow(s/(.024+.03*uDraw),2.)); em+=bb(ed*(.5+1.2*k.b)*(1.0+1.5*uDraw)*glow)*uLit;
  } else { vec4 a=nz(vec2(u,s*.42),.42),b=nz(vec2(u*2.,s*.8+.3),.8),c=nz(vec2(u*3.,s*1.6+.6),1.6);
    float h=clamp((a.r-.3)*.8+(a.g-.5)*.9+(b.b-.5)*.8+.25,0.,1.), old=smoothstep(.02,.55,s);
    alb=mix(vec3(.045,.042,.040),mix(vec3(.22,.21,.205),vec3(.66,.645,.62),h),.18+.82*old);
    float rg=1.-abs(2.*a.g-1.),r2=1.-abs(2.*c.g-1.); float cr=smoothstep(.80,.985,rg)*.8+smoothstep(.84,.99,r2)*.55;
    alb*=1.-.5*cr*(1.-.4*old);
    float reach=.11+.15*uDraw, hot=exp(-s/reach);
    float fl=.86+.14*sin(uT*9.+a.r*30.)+.10*sin(uT*23.+a.g*40.);
    em+=bb(hot*(.10+1.05*cr+.80*smoothstep(.42,.72,b.g)*(.4+.6*a.g)+uDraw*.16)*(1.0+1.35*uDraw)*glow*fl)*uLit; }
  if(uLit<.5){ float c=smoothstep(-.02,.0,s); alb=mix(alb,vec3(.30,.17,.07)*(.5+k.b),c*step(.0,s)); }
  // 光：背后的城勾边，左上一点月光，屋里几乎没有光；火和烟头是两盏真的灯
  float up=-n.y*.5+.5; vec3 L=mix(vec3(.006,.005,.006),vec3(.012,.0135,.020),up)+vec3(.036,.046,.070)*max(dot(n,normalize(vec3(-.74,-.60,-.28))),0.);
  L+=vec3(.42,.29,.21)*fr*.95;
  vec3 l=uFl-x; float ll=dot(l,l); L+=vec3(1.,.52,.20)*uFI*(max(dot(n,l/sqrt(ll)),0.)*.85+.15)/(.35+ll*.42)*2.6;
  l=uTip+uAx*.35-x; ll=dot(l,l); if(s<0.) L+=vec3(1.,.34,.09)*glow*(.10+.75*uDraw)*uLit/(.12+ll*1.1)*.34;
  vec3 c=alb*L*mix(.62,1.,max(uLit,min(uFI,1.)))+em; o=vec4(c*cov,cov); }`);
  // 只虚近处：离焦点越远越虚，嘴边那一截最虚
  const pSoft = prog(FS + `uniform sampler2D src; uniform vec3 uA,uB; uniform float uFz,uK,uNear;
void main(){ vec2 p=P(),b=uB.xy-uA.xy; float t=dot(p-uA.xy,b)/dot(b,b),z=mix(uA.z,uB.z,t),r=clamp(abs(z-uFz)*uK+uNear,0.,30.);
  if(abs((p.x-uA.x)*b.y-(p.y-uA.y)*b.x)/length(b)>.47*z*F+r||t<-.75){ o=vec4(0.); return; }
  if(r<.8){ o=texture(src,uv); return; } vec4 s=vec4(0.); float a0=hash(gl_FragCoord.xy)*TAU;
  for(float i=0.;i<44.;i++){ float a=i*2.399963+a0,q=sqrt((i+.5)/44.)*r; s+=texture(src,U(p+q*vec2(cos(a),sin(a)))); } o=s/44.; }`);

  // 打火机：没有牌子，拉丝的金属，反的是窗外的城和自己的火
  const pLighter = prog(FS + `uniform sampler2D noi; uniform vec3 uO,uFl; uniform mat3 uM; uniform float uLid,uFI,uT,uWheel,uSc,uPx;
float box(vec3 p,vec3 b,float r){ vec3 q=abs(p)-b+r; return length(max(q,0.))+min(max(q.x,max(q.y,q.z)),0.)-r; }
vec2 mn(vec2 a,vec2 b){ return a.x<b.x?a:b; }
vec2 map(vec3 p){ vec2 d=vec2(box(p-vec3(0.,-3.62,0.),vec3(1.88,3.6,.64),.22),1.);
  d=mn(d,vec2(box(p-vec3(0.,.03,0.),vec3(1.74,.12,.50),.06),2.));
  vec3 c=p-vec3(-.12,.72,0.); float s=box(c,vec3(.95,.66,.42),.16); s=max(s,-box(c-vec3(0.,.30,0.),vec3(.88,.80,.35),.12));
  vec2 h=c.xy-vec2(0.,-.06); float row=step(0.,h.y)*2.-1.; h.y=abs(h.y)-.20; h.x+=row>0.?0.:.0; h.x=abs(abs(h.x)-.27)-.0; h.x=min(h.x,abs(abs(c.x)-.62)); s=max(s,-(length(h)-.115));
  d=mn(d,vec2(s,2.));
  vec3 w=p-vec3(1.24,.92,0.); float a=atan(w.y,w.x)+uWheel; vec2 q=abs(vec2(length(w.xy),w.z))-vec2(.40+.016*cos(a*38.),.21); d=mn(d,vec2(min(max(q.x,q.y),0.)+length(max(q,0.)),3.));
  d=mn(d,vec2(box(p-vec3(1.28,.36,0.),vec3(.20,.34,.24),.05),2.));
  d=mn(d,vec2(length(vec2(length(c.xz)-.0,max(abs(c.y-.25)-.42,0.)))-.10,4.));
  vec3 k=p-vec3(-1.87,.0,0.); float cs=cos(uLid),sn=sin(uLid); k=vec3(cs*k.x+sn*k.y,-sn*k.x+cs*k.y,k.z)+vec3(-1.87,0.,0.); k-=vec3(0.,.98,0.);
  float l=box(k,vec3(1.88,.95,.64),.22); l=max(l,-box(k+vec3(0.,.35,0.),vec3(1.78,1.15,.55),.16)); d=mn(d,vec2(l,1.));
  return d; }
float warm=0.;
vec3 env(vec3 r,float w){ float y=r.y; vec3 c=mix(vec3(.010,.012,.020),vec3(.012,.009,.008),smoothstep(-.3,.4,y));
  float band=exp(-pow((y-.06)/(.13+w*.25),2.)); float n=texture(noi,vec2(r.x*.55,.31)).g; if(r.z>0.) c+=band*vec3(.30,.19,.11)*(.35+1.8*smoothstep(.45,.8,n));
  c+=vec3(.36,.27,.20)*exp(-pow((r.x-.42)/(.10+w*.2),2.))*exp(-y*y*2.2)*step(r.z,.25);
  c+=vec3(.17,.22,.33)*exp(-pow((r.x+.55)/(.16+w*.2),2.))*exp(-pow((y+.2)*1.1,2.));
  float me=smoothstep(.10,-.45,r.z)*exp(-pow((r.x+.10)/.62,2.)); c+=me*(vec3(.50,.215,.070)*uFI*warm*exp(-pow((y-.42)/.40,2.))+vec3(.012,.0145,.021)); return c; }
vec4 ray(vec2 p){ vec3 rd=normalize(vec3(p.x,p.y-422.,F)); vec3 ro=uM*(-uO)/uSc, d=uM*rd;
  vec3 iv=1./d,n0=iv*(vec3(-2.1,-1.6,0.)-ro),a1=abs(iv)*vec3(4.1,5.9,.70),tA=n0-a1,tB=n0+a1; float t=max(max(tA.x,tA.y),tA.z),te=min(min(tB.x,tB.y),tB.z); if(t>te) return vec4(0.);   // 先看这条光线进不进它那个盒子
  vec2 h=vec2(1.); bool hit=false; float mc=1e3,tm=t,cov=1.;
  for(int i=0;i<64;i++){ h=map(ro+d*t); if(h.x<.003){ hit=true; break; } if(h.x/t<mc){ mc=h.x/t; tm=t; } t+=h.x*.92; if(t>te) break; }
  if(!hit){ cov=1.-mc*F*uPx; if(cov<.02) return vec4(0.); t=tm; }   // 擦着边过去的，按擦得多近给一点，边上就不起锯齿
  vec3 x=ro+d*t; if(!hit) h=map(x); vec2 e=vec2(.007,0.); vec3 n=normalize(vec3(map(x+e.xyy).x-map(x-e.xyy).x,map(x+e.yxy).x-map(x-e.yxy).x,map(x+e.yyx).x-map(x-e.yyx).x));
  float ao=clamp(map(x+n*.16).x/.16,0.,1.)*.6+.4; float rough=.35; vec3 f0=vec3(.62,.615,.60);
  float grain=1.;
  if(h.y<1.5){ float b=texture(noi,vec2(x.y*1.9,x.x*.045)).b+texture(noi,vec2(x.y*3.1+.3,x.x*.06)).b-1.; n=normalize(n+vec3(0.,b*.16,0.)); rough=.30; grain=1.+b*1.5; }
  else if(h.y<2.5){ f0=vec3(.50,.495,.48); rough=.45; float b=texture(noi,x.xy*.9).b-.5; n=normalize(n+vec3(b,b,0.)*.07); }
  else if(h.y<3.5){ f0=vec3(.30,.29,.28); rough=.6; }
  vec3 N=n*uM, r=reflect(rd,N), c;
  vec3 X=rd*t*uSc; vec3 l=uFl-X; float ll=dot(l,l); l/=sqrt(ll); warm=grain*1.5/(1.+ll*.30)*(.55+.45*exp(-pow((x.x+.1)/1.3,2.))); float sp=pow(max(dot(r,l),0.),mix(60.,9.,rough)),df=max(dot(N,l),0.);
  if(h.y>3.5) c=vec3(.10,.085,.07)*(df*uFI+.02)+vec3(1.4,.42,.06)*uFI*smoothstep(1.0,1.35,x.y);
  else { float fr=pow(1.+dot(N,rd),4.); c=env(r,rough)*mix(f0,vec3(1.),fr*.6)*ao; c+=vec3(1.,.50,.17)*uFI*(sp*1.5+df*.11+.012)*f0*ao/(.18+ll*.17); c*=.12+.88*smoothstep(.02,.30,-dot(N,rd)); }   // 快要背过去的那一线反光不到一个点宽，留着就是一串虚点
  return vec4(c*cov,cov); }
// 上沿那几道亮边不到一个点宽，一个点里走四条光线，边才是连着的
void main(){ vec2 p=P(); float k=1./uPx; o=.25*(ray(p+k*vec2(.125,.375))+ray(p+k*vec2(-.375,.125))+ray(p+k*vec2(-.125,-.375))+ray(p+k*vec2(.375,-.125))); }`);

  const FLAME = `uniform vec4 uFs; uniform float uBend,uFI;
vec3 flame(vec2 p,float t){ vec2 q=(p-uFs.xy)/uFs.z; q.y=-q.y; float y=q.y; if(y<-.12||y>1.25||abs(q.x)>.6) return vec3(0.);
  float n=texture(noi,vec2(.13+t*.05,y*.16-t*.42)).r-.5,n2=texture(noi,vec2(.6-t*.03,y*.30-t*.72)).g-.5,k=max(y,0.);
  float x=q.x-(n*.30*k*k+n2*.09*k)-uBend*k*k, top=.93+.14*(texture(noi,vec2(t*.21,.5)).r-.5)*2.; float v=clamp(y/top,0.,1.);
  float w=.262*pow(v+.05,.50)*pow(1.-v,.78)*(1.+.22*n2)+.0001, d=abs(x)/w;
  float b=smoothstep(1.06,.30,d), core=smoothstep(.82,.0,d), up=smoothstep(.03,.40,v);
  vec3 c=mix(vec3(1.,.20,.022),vec3(1.,.60,.20),core)*b*(.22+1.5*core)*up*(1.15-.55*v)*6.2;
  c*=smoothstep(1.,.90,v); c+=vec3(1.,.34,.06)*b*.22*(1.-up);
  c+=vec3(.035,.13,.80)*smoothstep(1.25,.55,d)*smoothstep(.16,.62,d+.25)*exp(-pow((v-.05)/.11,2.))*1.0;
  return c*uFI*step(y,1.2); }
`;
  // 合到一起：城、玻璃上的倒影、远处的烟、细烟、打火机、火、烟、近处的烟
  const pMix = prog(FS + `uniform sampler2D noi,bg,smk,wsp,lit,obj; uniform vec4 uE; uniform vec3 uTipS; uniform float uT,uLt; uniform vec2 uTx;
` + FLAME + `
// 打火机的边是直的，锯齿看得见：顺着边的方向抹一下（FXAA 那个公开的做法）
float lu(vec4 v){ return dot(v.rgb/(1.+v.rgb),vec3(.3,.59,.11))+v.a*.35; }
vec4 fine(){ vec4 m=texture(lit,uv); float A=lu(texture(lit,uv-uTx)),B=lu(texture(lit,uv+uTx*vec2(1.,-1.))),C=lu(texture(lit,uv+uTx*vec2(-1.,1.))),D=lu(texture(lit,uv+uTx)),M=lu(m),lo=min(M,min(min(A,B),min(C,D))),hi=max(M,max(max(A,B),max(C,D)));
  if(hi-lo<.015) return m; vec2 g=vec2(C+D-A-B,A+C-B-D); g=clamp(g/(min(abs(g.x),abs(g.y))+max((A+B+C+D)*.03,.008)),-8.,8.)*uTx;
  vec4 s=.5*(texture(lit,uv-g/6.)+texture(lit,uv+g/6.)),t=s*.5+.25*(texture(lit,uv-g*.5)+texture(lit,uv+g*.5)); float q=lu(t); return q<lo||q>hi?s:t; }
float g2(vec2 d){ return exp(-dot(d,d)); }
void main(){ vec2 p=P(); vec3 c=texture(bg,uv).rgb;
  // 窗玻璃：火和烟头各映一个小小的影子，两层玻璃所以是重影
  vec2 fq=vec2(uFs.x*.34-74.,344.+(uFs.y-uFs.z*.45-422.)*.34); vec2 gd=p-fq;
  c+=vec3(1.,.48,.15)*uFI*(.34*g2(gd/vec2(6.,20.))+.15*g2((gd-vec2(7.,-4.))/vec2(7.,21.))+.030*g2(gd/vec2(44.,64.)));
  gd=p-vec2(uE.x*.34-74.,344.+(uE.y-422.)*.34); c+=vec3(1.,.24,.045)*uE.z*(.34*g2(gd/6.)+.15*g2((gd-vec2(7.,-4.))/7.)+.022*g2(gd/36.));
  vec4 s=texture(smk,uv); float f=smoothstep(520.,850.,p.y); vec3 sc=s.rgb/max(s.a,1e-4); float a1=1.-pow(1.-s.a,1.-f),a2=1.-pow(1.-s.a,f);
  c=mix(c,sc,a1);
  float w=texture(wsp,uv).r; vec2 e=p-uE.xy; float r2=dot(e,e);
  vec3 wl=vec3(.40,.46,.58)*.62+texture(bg,uv).rgb*.8+vec3(1.,.34,.09)*uE.z*1.3/(1.+r2/2600.)+vec3(1.,.55,.22)*uFI*.9/(1.+dot(p-uFs.xy,p-uFs.xy)/14000.);
  w=1.-exp(-w*1.15); c=c*(1.-w*.55)+wl*w;
  if(uLt>.5){ vec4 l=fine(); c=c*(1.-l.a)+l.rgb; }
  vec3 fl=uFI>.003?flame(p,uT):vec3(0.); c+=fl;
  vec4 b=texture(obj,uv); c=c*(1.-b.a)+b.rgb;
  float near=exp(-dot(p-uTipS.xy,p-uTipS.xy)/900.); c+=fl*b.a*.42*near;
  c=mix(c,sc,a2); o=vec4(c,1.); }`);
  const pSpark = prog(HEAD + `in vec2 q; in vec3 c; out vec4 o; void main(){ float d=length(q); o=vec4(c*smoothstep(1.,.1,d),0.); }`,
    HEAD + `in vec2 a; in vec4 l; in vec4 e; out vec2 q; out vec3 c; void main(){ q=a; c=e.rgb; vec2 v=l.zw; float n=length(v)+1e-4; v/=n; vec2 p=l.xy+v*a.x*(n+e.w)+vec2(-v.y,v.x)*a.y*e.w; gl_Position=vec4(p.x/uW*2.,1.-p.y/H*2.,0.,1.); }`, ['a', 'l', 'e']);
  const pDown = prog(FS + `uniform sampler2D src; uniform vec2 uPx; void main(){ vec3 s=vec3(0.); for(int j=-1;j<=1;j++) for(int i=-1;i<=1;i++){ float w=(i==0?2.:1.)*(j==0?2.:1.); s+=min(texture(src,uv+vec2(i,j)*uPx).rgb,vec3(14.))*w; } o=vec4(s/16.,1.); }`);
  const pUp = prog(FS + `uniform sampler2D src; uniform vec2 uPx; uniform float uG; void main(){ vec3 s=vec3(0.); for(int j=-1;j<=1;j++) for(int i=-1;i<=1;i++){ float w=(i==0?2.:1.)*(j==0?2.:1.); s+=texture(src,uv+vec2(i,j)*uPx).rgb*w; } o=vec4(s/16.*uG,1.); }`);
  // 收尾：曝光、胶片的曲线、暗角、颗粒
  const pOut = prog(FS + `uniform sampler2D src,blm,noi; uniform float uExp,uT,uVig;
void main(){ vec3 c=texture(src,uv).rgb+texture(blm,uv).rgb*.115; vec2 q=uv-.5; c*=uExp*mix(1.,smoothstep(1.02,.22,length(q*vec2(.86,1.))),uVig);
  c=(c*(2.51*c+.03))/(c*(2.43*c+.59)+.14); c=pow(clamp(c,0.,1.),vec3(1./2.2));
  float l=dot(c,vec3(.3,.6,.1)); c=mix(c,c*vec3(.96,1.,1.06),smoothstep(.45,.0,l)*.7);
  float n=texture(noi,gl_FragCoord.xy/256.+vec2(fract(uT*7.13),fract(uT*3.77))).a-.5; c+=n*mix(.030,.014,l); o=vec4(c,1.); }`);

  // ---------- 气流：一张粗格子 ----------
  const air = (() => {
    const C = 8; let nx, ny, u, v, a, b, p, q, w, ex, both, tex = gl.createTexture(), x0, y0 = -30;
    function size() {
      nx = Math.round((W + 60) / C); ny = Math.round((H + 70) / C); x0 = -nx * C / 2; const n = nx * ny;
      [u, v, a, b, p, q, w, ex] = Array.from({ length: 8 }, () => new Float32Array(n)); both = new Float32Array(n * 2);
    }
    function look(f, x, y) {
      x = clamp((x - x0) / C - .5, 0, nx - 1.001); y = clamp((y - y0) / C - .5, 0, ny - 1.001);
      const i = x | 0, j = y | 0, s = x - i, t = y - j, k = j * nx + i;
      return (f[k] * (1 - s) + f[k + 1] * s) * (1 - t) + (f[k + nx] * (1 - s) + f[k + nx + 1] * s) * t;
    }
    function push(x, y, r, fx, fy, set) {   // set：直接定成这个速度（嘴里吹出来的），不然是加一把力
      const i0 = Math.max(0, Math.floor((x - r - x0) / C)), i1 = Math.min(nx - 1, Math.ceil((x + r - x0) / C)), j0 = Math.max(0, Math.floor((y - r - y0) / C)), j1 = Math.min(ny - 1, Math.ceil((y + r - y0) / C));
      for (let j = j0; j <= j1; j++) for (let i = i0; i <= i1; i++) {
        const dx = (x0 + (i + .5) * C - x) / r, dy = (y0 + (j + .5) * C - y) / r, g = Math.exp(-(dx * dx + dy * dy) * 2.2), k = j * nx + i;
        if (set) { u[k] += (fx - u[k]) * g * set; v[k] += (fy - v[k]) * g * set; } else { u[k] += fx * g; v[k] += fy * g; }
      }
    }
    function swell(x, y, r, much) {
      const i0 = Math.max(1, Math.floor((x - r - x0) / C)), i1 = Math.min(nx - 2, Math.ceil((x + r - x0) / C)), j0 = Math.max(1, Math.floor((y - r - y0) / C)), j1 = Math.min(ny - 2, Math.ceil((y + r - y0) / C));
      for (let j = j0; j <= j1; j++) for (let i = i0; i <= i1; i++) { const dx = (x0 + (i + .5) * C - x) / r, dy = (y0 + (j + .5) * C - y) / r; ex[j * nx + i] += much * C * Math.exp(-(dx * dx + dy * dy) * 2.2); }
    }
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
    function send() {
      for (let k = 0; k < nx * ny; k++) { both[k * 2] = u[k]; both[k * 2 + 1] = v[k]; }
      gl.bindTexture(gl.TEXTURE_2D, tex); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RG16F, nx, ny, 0, gl.RG, gl.FLOAT, both);
      for (const [k, x] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, x);
      return tex;
    }
    return { size, push, swell, step, send, u: (x, y) => look(u, x, y), v: (x, y) => look(v, x, y), get g() { return [nx, ny, x0, y0]; }, still() { u.fill(0); v.fill(0); p.fill(0); } };
  })();

  // ---------- 细烟：从烟头冒出来的一圈一圈，连成一张薄片 ----------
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
      t[0] = f[p0] * w0 + f[p1] * w1 + f[p2] * w2 + f[p3] * w3 + f[p4] * w4 + f[p5] * w5 + f[p6] * w6 + f[p7] * w7;
      t[1] = f[p0 + 1] * w0 + f[p1 + 1] * w1 + f[p2 + 1] * w2 + f[p3 + 1] * w3 + f[p4 + 1] * w4 + f[p5 + 1] * w5 + f[p6 + 1] * w6 + f[p7 + 1] * w7;
      t[2] = f[p0 + 2] * w0 + f[p1 + 2] * w1 + f[p2 + 2] * w2 + f[p3 + 2] * w3 + f[p4 + 2] * w4 + f[p5 + 2] * w5 + f[p6 + 2] * w6 + f[p7 + 2] * w7;
      return t;
    };
  })();
  const wisp = (() => {
    const K = 28, LIFE = 4.4, RATE = 45, sheets = [{ dx: -3, w: 1, rows: [], due: 0, z: 0 }, { dx: 4, w: .62, rows: [], due: 0, z: 9 }, { dx: 9, w: .34, rows: [], due: 0, z: 40 }];
    const MAX = (Math.ceil(LIFE * RATE) + 6) * sheets.length * K, vert = new Float32Array(MAX * 8), idx = new Uint32Array(MAX * 2 + K * 3);
    const vao = gl.createVertexArray(), vb = gl.createBuffer(), ib = gl.createBuffer();
    gl.bindVertexArray(vao); gl.bindBuffer(gl.ARRAY_BUFFER, vb); gl.bufferData(gl.ARRAY_BUFFER, vert.byteLength, gl.DYNAMIC_DRAW);
    gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 4, gl.FLOAT, false, 16, 0);
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, ib); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, idx.byteLength, gl.DYNAMIC_DRAW);
    let clock = 0, was = null;
    function step(dt, at, on, strength) {
      clock += dt; if (!on || !was) was = at;
      for (const s of sheets) {
        s.due += dt * RATE;
        while (s.due >= 1) {
          s.due -= 1; if (!on) { if (s.rows.length) s.rows.push(null); continue; }
          const late = s.due / RATE, h = clamp(late / dt), ax = mix(at[0], was[0], h), ay = mix(at[1], was[1], h) - 46 * late;
          const r = { t: late, m: strength * s.w * (.8 + .4 * Math.sin(clock * 1.7 + s.z)), x: new Float32Array(K), y: new Float32Array(K), z: new Float32Array(K) };
          for (let k = 0; k < K; k++) { const a = k / K * TAU, j = 1 + .25 * Math.sin(a * 3 + clock * 2.1 + s.z); r.x[k] = ax + s.dx + Math.cos(a) * 9.5 * s.w * j; r.y[k] = ay + Math.sin(a) * 2.5; r.z[k] = s.z + Math.sin(a) * 9.5 * s.w * j; }
          s.rows.push(r);
        }
        for (let i = 1; i < s.rows.length - 1; i++) { const a = s.rows[i - 1], r = s.rows[i], b = s.rows[i + 1]; if (!a || !r || !b || r.t < .22) continue; const q = Math.min(.26, .06 + .06 * r.t); for (let k = 0; k < K; k++) { r.x[k] += ((a.x[k] + b.x[k]) * .5 - r.x[k]) * q; r.y[k] += ((a.y[k] + b.y[k]) * .5 - r.y[k]) * q; } }
        while (s.rows.length && (!s.rows[0] || s.rows[0].t > LIFE)) s.rows.shift(); if (s === sheets[2]) was = at;
        for (const r of s.rows) {
          if (!r) continue; r.t += dt * (1 + Math.min(Math.hypot(air.u(r.x[0], r.y[0]), air.v(r.x[0], r.y[0])) / 150, 2)); const t = r.t, rise = 46 + 118 * ss(0, .75, t) - 18 * ss(2, 4.5, t), wild = ss(.5, 2.6, t), n1 = 7 + 38 * wild, n2 = 1.2 + 17 * wild * wild, pull = 2.4 * Math.exp(-t * 2.6);
          let cx = 0; for (let k = 0; k < K; k++) cx += r.x[k]; cx /= K;
          for (let k = 0; k < K; k++) {
            const x = r.x[k], y = r.y[k], z = r.z[k];
            const c = curl(x * .062, y * .046 + clock * 3.9, z * .062 + clock * .9), a = c[0] * n1, b = c[1] * n1 * .55, d = c[2] * n1;
            const e = curl(x * .155 + 7, y * .125 + clock * 10.5, z * .155 + 3 - clock * 1.7);
            const gx = air.u(x, y), gy = air.v(x, y), slow = 1 - .5 * clamp(Math.hypot(gx, gy) / 220);
            r.x[k] = x + (a + e[0] * n2 - (x - cx) * pull + gx * 1.05) * dt; r.y[k] = y + (-rise * slow + b + e[1] * n2 * .6 + gy) * dt; r.z[k] = z + (d + e[2] * n2 - (z - s.z) * pull) * dt;
          }
        }
      }
    }
    function draw() {
      let v = 0, n = 0, id = 0;
      for (const s of sheets) {
        const L = s.rows, N = L.length;
        for (const r of L) if (r) { r.h = 1.9 + 1.5 * r.t + .55 * r.t * r.t; r.e = r.m * .17 * (2.2 / r.h) * ss(0, .16, r.t) * (1 - ss(LIFE * .35, LIFE, r.t)); }
        for (let k = 0; k < K; k++) {
          for (let i = 0; i < N; i++) {
            const r = L[i]; if (!r) { idx[n++] = 0xFFFFFFFF; continue; }
            const a = L[i - 1] || r, b = L[i + 1] || r; let tx = b.x[k] - a.x[k], ty = b.y[k] - a.y[k]; const l = Math.hypot(tx, ty) + 1e-3, e = r.e * Math.min(1.5, 6.2 / l); tx *= r.h / l; ty *= r.h / l;
            const x = r.x[k], y = r.y[k];
            vert[v] = x - ty; vert[v + 1] = y + tx; vert[v + 2] = -1; vert[v + 3] = e; vert[v + 4] = x + ty; vert[v + 5] = y - tx; vert[v + 6] = 1; vert[v + 7] = e; v += 8; idx[n++] = id++; idx[n++] = id++;
          }
          idx[n++] = 0xFFFFFFFF;
        }
      }
      if (!id) return;
      gl.bindVertexArray(vao); gl.bindBuffer(gl.ARRAY_BUFFER, vb); gl.bufferSubData(gl.ARRAY_BUFFER, 0, vert.subarray(0, v)); gl.bufferSubData(gl.ELEMENT_ARRAY_BUFFER, 0, idx.subarray(0, n));
      gl.drawElements(gl.TRIANGLE_STRIP, n, gl.UNSIGNED_INT, 0);
    }
    return { step, draw, clear() { for (const s of sheets) s.rows.length = 0; } };
  })();

  // ---------- 吐出来的那一口：一团一团的软烟，跟着气流走 ----------
  const mouth = (() => {
    const r = rng(41), list = []; let due = 0;
    return {
      list, clear() { list.length = 0; },
      step(dt, puff, hard) {
        if (puff > .02) for (due += dt * (26 + 60 * puff); due >= 1; due--) {
          const a = (r() + r() + r() - 1.5) * .62, v = (330 + 520 * hard) * (.55 + .75 * r());
          list.push({ x: (r() - .5) * 46, y: H + 26, vx: Math.sin(a) * v, vy: -Math.cos(a) * v, t: 0, life: 1.9 + 2.1 * r(), r0: 34 + 18 * r(), grow: 74 + 82 * r(), rot: r() * TAU, w: (r() - .5) * .7, u: r(), v: r(), m: (.45 + .8 * r()) * (.10 + .85 * puff), drag: 1.7 + .9 * r() });
        }
        for (const p of list) {
          p.t += dt; const k = Math.exp(-dt * p.drag); p.vx *= k; p.vy *= k; p.rot += p.w * dt * Math.exp(-p.t * .5);
          p.x += (p.vx + air.u(p.x, p.y) * .62 + 7) * dt; p.y += (p.vy + air.v(p.x, p.y) * .62 - 17) * dt;
        }
        for (let i = list.length - 1; i >= 0; i--) if (list[i].t > list[i].life) list.splice(i, 1);
      },
      fill(q) { for (const p of list) { const g = 1 - Math.exp(-p.t * 1.15), s = p.r0 + p.grow * g, k = p.t / p.life; q.put(p.x, p.y, s, p.rot, p.m * .66 * ss(0, .12, p.t) * (p.r0 / s) ** 1.5 * (1 - k) ** 1.2, p.u, p.v, p.t); } },
    };
  })();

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

  // ---------- 这一根走到哪了 ----------
  const S = {}; let wins = 0;   // 亮了几扇窗
  function fresh(first) {
    Object.assign(S, { mode: first ? 'door' : 'wait', t: 0, press: false, stir: false, held: 0, pose: 1, poseV: 0, show: first ? -.9 : -.2, focus: first ? 1 : 0, light: first ? .10 : 1, lt: 0, lid: 0, lidV: 0, lidTo: 0, flame: 0, flameTo: 0, wheel: 0, tl: 0, catch: 0, lit: false, burn: 0, ash: .02, heat: 0, draw: 0, inh: 0, puffs: 0, exh: 0, exhT: 0, exhS: 0, jerk: 0, gone: 0, bend: 0, wins0: wins }, first ? { zoom: 1, zx: 0, zy: 430, pan: 0 } : {});
  }
  const calm = matchMedia('(prefers-reduced-motion: reduce)').matches ? .25 : 1;   // 手机上开了「减弱动态效果」的，镜头少动
  let T = 0, mineK = 0, sparks = [], kicks = [], look = { x: 0, y: 0, tx: 0, ty: 0 }, stirs = [], pd = null;
  const R1 = rng(3);
  fresh(true);
  let said = '';
  function tell(a, b = '') { const k = a + b; if (said === k) return; said = k; if (!a) { say.classList.remove('on'); return; } say.innerHTML = ''; say.append(a); if (b) { const s = document.createElement('small'); s.textContent = b; say.append(s); } say.classList.add('on'); }
  const LONG = 8.3, LIPS = norm([.004, -.365, .931]), HAND = norm([-.42, -.62, .66]), MOUTH = [.02, 3.95, 7.4], HELD = [1.0, 1.55, 12.5];   // 叼着时嘴在哪、拿着时火头在哪
  function pose() {
    const p = S.pose, w = (1 - p * .6) * calm, sw = [Math.sin(T * .83) * .035 + Math.sin(T * 1.91 + 1) * .014, Math.sin(T * .67 + 2) * .040, 0];
    const ax = norm(add(lerp3(HAND, LIPS, p), [sw[0] * .16 * w, sw[1] * .16 * w + S.jerk * .10, 0]));
    const full = lerp3(HELD, add(MOUTH, LIPS, LONG), p);   // 没烧的时候火头在哪
    let tip = add(add(full, ax, -S.burn * .72), sw, w);
    tip = add(tip, [look.x * .10, (1 - ss(0, 1, S.show)) * 5.5 + S.gone * 6 + S.jerk * .22, 0]);
    const up = [0, -1, 0], U = norm(cross(ax, up)), V = cross(U, ax);
    return { tip, ax, U, V: V, base: LONG - S.burn };
  }
  const SC = 1.02;   // 打火机画多大：下半截要伸到画面外面去，像拿在手里
  function lighterPose() {
    const k = ss(0, 1, S.lt), pitch = .34, yaw = -.24, roll = .30 + (1 - k) * .35;
    let x = [1, 0, 0], y = [0, -Math.cos(pitch), -Math.sin(pitch)], z = cross(x, y);
    const c = Math.cos(yaw), s = Math.sin(yaw); [x, z] = [add(x.map((v) => v * c), z, s), add(z.map((v) => v * c), x, -s)];
    const r = (v) => [v[0] * Math.cos(roll) - v[1] * Math.sin(roll), v[0] * Math.sin(roll) + v[1] * Math.cos(roll), v[2]];
    x = r(x); y = r(y); z = r(z);
    const wick = [-.26 + Math.sin(T * 1.3) * .03 + (1 - k) * -2.6, 1.72 + Math.sin(T * 1.7) * .03 + (1 - k) * 7.6 + look.y * .05, 15.4], o = add(add(wick, y, -1.22 * SC), x, .12 * SC);
    return { o, m: [x[0], y[0], z[0], x[1], y[1], z[1], x[2], y[2], z[2]], wick, y };
  }
  function down() {
    snd.wake(); if (S.mode === 'door') return; S.press = true; S.held = 0; S.stir = false; if (S.exh > 0) S.exh = Math.min(S.exh, Math.max(S.exhT, 0) + .12);
    if (S.mode === 'end' && S.t > 5) { fresh(false); S.press = false; }
  }
  function up() {
    snd.wake(); if (S.mode === 'door') { S.mode = 'wait'; S.t = 0; return; }
    if (!S.press) return; S.press = false; if (S.stir && S.inh < .12) return;
    if (S.mode === 'light') {
      if (S.lit) { S.mode = 'smoke'; S.t = 0; breathe(); } else { S.mode = 'wait'; S.t = 0; }
      S.flameTo = 0; if (S.lidTo) { S.lidTo = 0; setTimeout(() => snd.shut(), 90); }
    } else if (S.mode === 'smoke') { if (S.held < .2 && S.inh < .12) flick(); else breathe(); }
  }
  function breathe() { if (S.inh > .12) { S.puffs++; S.exhS = clamp(S.inh / 2.2, .35, 1.15); S.exh = .55 + S.inh * .62; S.exhT = -.32; } S.inh = 0; }
  function flick() {
    S.jerk = 1; snd.tap(); if (S.ash < .55) return;
    const q = pose(), e = scr(add(q.tip, q.ax, S.ash * .6)); const big = clamp(S.ash / 1.2, .5, 1.4); for (let i = 0; i < 44 * big; i++) { const c = i < 5, hot = !c && R1() < .16; sparks.push({ x: e[0] + (R1() - .5) * 38, y: e[1] + (R1() - .5) * 26, vx: (R1() - .5) * (c ? 40 : 110), vy: -30 + R1() * 80, g: c ? 780 : 420 + R1() * 300, t: 0, life: .9 + R1() * .7, hot: hot ? 1 : 0, r: hot ? .9 : c ? 5 + R1() * 5 * big : .8 + R1() * 2.6 }); }
    S.ash = .30;
  }
  function finish() { if (S.mode !== 'smoke') return; S.mode = 'end'; S.t = 0; S.press = false; S.inh = 0; snd.stub(); }
  stubBtn.addEventListener('click', finish);
  stage.addEventListener('pointerdown', (e) => { if (e.target === stubBtn) return; e.preventDefault(); try { stage.setPointerCapture(e.pointerId); } catch { /* 合成的事件抓不住，不要紧 */ } const q = at(e); pd = { ...q, x0: q.x, y0: q.y }; down(); });
  stage.addEventListener('touchstart', (e) => { if (e.target !== stubBtn) e.preventDefault(); }, { passive: false });
  stage.addEventListener('pointermove', (e) => { const q = at(e); look.tx = clamp(q.x / (W / 2), -1, 1); look.ty = clamp((q.y - 422) / 422, -1, 1); if (pd) { const dx = q.x - pd.x, dy = q.y - pd.y; if (S.held < .24 && Math.hypot(q.x - pd.x0, q.y - pd.y0) > 14) S.stir = true; if (Math.hypot(dx, dy) > 3) { stirs.push([q.x, q.y, dx, dy]); pd.x = q.x; pd.y = q.y; } } });
  stage.addEventListener('touchend', () => snd.wake());   // 苹果手机上，手指抬起来才算「人点过了」，声音才放得出来
  for (const k of ['pointerup', 'pointercancel']) stage.addEventListener(k, () => { pd = null; up(); });
  addEventListener('contextmenu', (e) => e.preventDefault());
  addEventListener('keydown', (e) => { if (e.code === 'Space' && !e.repeat) { e.preventDefault(); down(); } }); addEventListener('keyup', (e) => { if (e.code === 'Space') up(); });
  function at(e) { const r = stage.getBoundingClientRect(); return { x: ((e.clientX - r.left) / r.width - .5) * W, y: (e.clientY - r.top) / r.height * H }; }

  function step(dt) {
    T += dt; S.t += dt; if (S.press) S.held += dt;
    const go = (v, to, k) => v + (to - v) * (1 - Math.exp(-dt * k));
    look.x = go(look.x, look.tx, 3); look.y = go(look.y, look.ty, 3);
    if (S.mode !== 'door') { S.show = Math.min(1, S.show + dt / 1.6); S.light = go(S.light, 1, 1.5); } S.jerk = go(S.jerk, 0, 11);
    if (S.mode === 'wait' && S.press) { S.mode = 'light'; S.t = 0; S.tl = 0; S.catch = 0; }
    if (S.mode === 'light') {
      const a = S.tl; S.tl += dt; const pass = (x) => a < x && S.tl >= x;
      if (pass(.34)) { S.lidTo = 1; snd.open(); }
      for (const x of [.80, 1.12]) if (pass(x)) {
        snd.strike(); S.wheel += 1.3; const l = lighterPose(), q = scr(add(l.wick, l.y, .05));
        for (let i = 0; i < 26; i++) { const g = -1.9 + R1() * 1.5, v = 160 + R1() * 420; sparks.push({ x: q[0] + 26 + R1() * 8, y: q[1] - 6, vx: Math.cos(g) * v - 130, vy: Math.sin(g) * v, g: 700, t: 0, life: .10 + R1() * .26, hot: 1, r: .7 + R1() * .8, line: 1 }); }
        if (x > 1) { S.flameTo = 1; snd.whoomp(); }
      }
      if (S.flame > .7) S.catch += dt / 1.05;
      if (S.catch >= 1 && !S.lit) { S.lit = true; S.heat = .8; S.ash = .24; }
      if (S.lit && S.tl > 3.3) { S.flameTo = 0; }
      if (S.lit && S.tl > 3.6 && S.lidTo) { S.lidTo = 0; snd.shut(); }
    }
    const lighterUp = S.mode === 'light' && !(S.lit && S.tl > 3.8) ? 1 : 0;
    S.lt = clamp(S.lt + (lighterUp ? dt / .5 : -dt / .55));
    S.lidV += ((S.lidTo * 2.05 - S.lid) * 420 - S.lidV * 26) * dt; S.lid += S.lidV * dt; if (S.lid < 0) { S.lid = 0; S.lidV *= -.25; }
    S.flame = go(S.flame, S.flameTo, S.flameTo ? 9 : 16);
    const sucking = S.press && !S.stir && ((S.mode === 'smoke' && S.held > .16) || (S.mode === 'light' && S.catch > .35));
    const toLips = S.mode === 'wait' || S.mode === 'light' || (S.mode === 'smoke' && (S.press && !S.stir && S.held > .12 || S.exhT < .15 && S.exh > 0)) ? 1 : 0;
    S.poseV += ((toLips - S.pose) * 95 - S.poseV * 17) * dt; S.pose = clamp(S.pose + S.poseV * dt, -.05, 1.05);
    S.draw = go(S.draw, sucking && S.pose > .7 && (S.inh < 3.6) ? 1 : 0, sucking ? 3.4 : 7);
    if (sucking && S.draw > .1) S.inh += dt;
    if (S.mode === 'smoke' && S.inh > 3.7) up();
    if (S.lit) {
      const eat = (.013 + .235 * S.draw) * dt; if (S.mode !== 'end') { S.burn += eat; S.ash += eat * .92; }
      const to = S.mode === 'end' ? 0 : .40 + .05 * Math.sin(T * 1.3) + .03 * Math.sin(T * 3.7) + S.draw * .75; S.heat = go(S.heat, to, S.mode === 'end' ? 5 : S.draw > .3 ? 5 : 1.7);
      if (S.ash > 2.1 && S.draw < .1) flick();
      if (S.burn > 4.15 && !S.press && S.exh <= 0) finish();
      if (S.draw > .15) { let n = dt * 46 * S.draw; while (R1() < n) { snd.tick(.03 + .34 * R1() ** 5); n -= 1; } }
      if (S.draw > .5 && R1() < dt * 1.6) { const q = pose(), e = scr(q.tip); sparks.push({ x: e[0] + (R1() - .5) * 30, y: e[1] - 6, vx: (R1() - .5) * 60, vy: -40 - R1() * 90, g: -30, t: 0, life: .5 + R1() * .7, hot: 1, r: .8 }); }
    }
    S.focus = go(S.focus, S.mode === 'door' || S.mode === 'light' ? 1 : S.mode === 'smoke' ? (S.press ? 1 : .86) : 0, S.mode === 'end' ? (S.t > .9 ? 1.25 : .2) : S.mode === 'wait' ? 1.7 : 3.2);
    if (S.mode === 'end') { S.gone = ss(.1, .8, S.t); if (S.t > 2.4) { if (wins === S.wins0) { wins = Math.min(wins + 1, town.mine.length); snd.warm(); } } const k = ss(1.2, 6.5, S.t), m = town.mine[Math.min(S.wins0, town.mine.length - 1)]; S.zx = m.x; S.zy = m.y; S.zoom = 1 + .42 * k * calm; S.pan = .62 * k * calm; } else { S.zoom = go(S.zoom, 1, 1.5); S.pan = go(S.pan, 0, 1.5); }
    mineK = go(mineK, S.mode === 'end' && S.t > 2.4 ? 1 : 0, 1.4);
    town.mine.forEach((m, i) => { m.k = go(m.k || 0, i >= wins ? 0 : S.mode === 'end' && i === wins - 1 ? 1 : .5, 1.4); });
    // 气流：嘴里吹出来的、烟头烤热的、手指搅的、窗缝里进来的一点点
    const q = pose(), e = scr(add(q.tip, q.ax, Math.min(S.ash, .3) * .5));
    S.puff = 0;
    for (const c of kicks) { c.t += dt; air.push(c.x, c.y, c.r, c.fx * dt, c.fy * dt, 0); } kicks = kicks.filter((c) => c.t < c.life);
    if (S.exh > 0) {
      S.exhT += dt; if (S.exhT > 0) {
        const k = ss(0, .34, S.exhT) * ss(S.exh, S.exh * .45, S.exhT); S.puff = k * S.exhS;
        const go = S.exhT / S.exh, reach = H - 60 - 330 * ss(0, .5, S.exhT) * S.exhS;
        air.push(Math.sin(T * 2.3) * 14, H + 2, 78, Math.sin(T * 5.1) * 90 + Math.sin(T * 13.7) * 60, -(330 + 470 * S.exhS) * k, .5 * k);
        air.swell(Math.sin(T * 1.7) * 30, mix(H - 40, reach, .55), 120, 5.0 * k * (1 - .4 * go)); air.swell(Math.sin(T * 2.9) * 60, reach, 104, 4.0 * k * (1 - .5 * go));
        if (R1() < dt * 34) { const d = 30 + R1() * (H - reach + 60), a = (R1() - .5) * 1.2, m = 2600 * k; kicks.push({ x: Math.sin(a) * d, y: H - Math.cos(a) * d, r: 30 + R1() * 40, fx: (R1() - .5) * 2 * m, fy: (R1() - .5) * 1.5 * m, t: 0, life: .10 + R1() * .16 }); }
        if (S.exhT > S.exh) S.exh = 0;
      }
    }
    if (S.lit && S.mode !== 'end') air.push(e[0], e[1] - 14, 20, 0, -34 * dt * 10, 0);
    if (S.flame > .1) { const l = scr(lighterPose().wick); air.push(l[0], l[1] - 90, 46, 0, -420 * dt * S.flame, 0); }
    if (S.draw > .2) air.push(e[0], e[1] - 20, 46, -(e[0] - e[0]) * dt, 240 * dt * S.draw, 0);
    for (const [x, y, dx, dy] of stirs) if (S.draw < .1) air.push(x, y, 34, dx * 9, dy * 9, 0); stirs.length = 0;
    air.push(Math.sin(T * .21) * 120, 260 + Math.sin(T * .17) * 180, 190, Math.sin(T * .29 + 1) * 13 * dt, 0, 0);
    air.step(dt); mouth.step(dt, S.puff, S.exhS);
    const cold = S.lit ? clamp(S.heat / .4) : 0;
    wisp.step(dt, [e[0], e[1] - 12], S.lit && S.mode !== 'end', cold * (1 - .55 * S.draw));
    for (const p of sparks) { p.t += dt; p.vy += p.g * dt; if (p.g < 0) p.vx += Math.sin(T * 9 + p.life * 40) * 160 * dt; p.x += p.vx * dt; p.y += p.vy * dt; } sparks = sparks.filter((p) => p.t < p.life);
    for (const c of cars) { if (c.bridge) { c.x += c.v * dt; if (Math.abs(c.x) > BANK + 10) c.x = -Math.sign(c.x) * (BANK + 9); continue; } c.z += c.v * dt; if (c.z > 2600) c.z = 262; if (c.z < 260) c.z = 2590; }
    boat.z -= dt * 5; if (boat.z < 300) boat.z = 1180;
    S.bend = go(S.bend, S.mode === 'light' ? .10 + .16 * ss(.3, .8, S.catch) : 0, 5);
    // 声音
    snd.set('room', .075 * S.light * (1 - .55 * S.draw), .3); snd.set('draw', S.draw * .115); snd.set('blow', S.puff * .20, .09); snd.set('fire', S.flame * (.16 + .08 * Math.sin(T * 17) + .05 * Math.sin(T * 41)), .03);
    // 那一行字
    const m = S.mode;
    if (m === 'door') tell(S.t > .4 ? '点一下，到窗边来' : '', S.t > .4 ? '有声音' : ''); else if (m === 'wait') tell(S.t > 2.1 ? '按住，点上' : ''); else if (m === 'light') tell('');
    else if (m === 'smoke') tell(S.puffs === 1 && S.exh <= 0 && !S.press && S.t > 1.2 ? '按住吸，松手吐' : S.puffs === 2 && S.exh <= 0 && !S.press && S.ash > .55 ? '点一下，弹灰' : '');
    else tell(S.t > 3.6 ? '这一阵，过去了' : '', S.t > 3.6 ? '城里亮了一扇窗，是你的' : '');
    again.classList.toggle('on', m === 'end' && S.t > 8);
    stubBtn.classList.toggle('on', m === 'smoke' && S.puffs > 1 && !S.press);
  }

  // ---------- 画一帧 ----------
  let R = null, fine = 1.5e6, slow = 0;   // fine：最多画多少个点
  const lamps = batch(700), bits = batch(200), soft = batch(420);
  function resize() {
    const r = stage.getBoundingClientRect(), dpr = Math.min(window.devicePixelRatio || 1, 2), k = Math.min(1, Math.sqrt(fine / (r.width * r.height * dpr * dpr)));
    const w = Math.round(r.width * dpr * k), h = Math.round(r.height * dpr * k); if (R && cv.width === w && cv.height === h) return;
    const W1 = H * r.width / r.height, same = R && Math.abs(W1 - W) < 2; cv.width = w; cv.height = h; if (!same) W = W1;
    if (R) { for (const t of R.all) t.free(); if (!same) for (const t of R.haze) t.free(); }
    const all = [], mk = (a, b, to = all) => { const t = target(a, b); to.push(t); return t; }, dw = Math.round(W * .7), dh = Math.round(H * .7), old = R;
    R = { all, haze: [], bg: mk(w, h), hdr: mk(w, h), obj: mk(w, h), obj2: mk(w, h), lit: mk(w, h), wsp: mk(w, h), bl: [], up: [] };
    for (let i = 1; i <= 6; i++) { R.bl.push(mk(w >> i, h >> i)); R.up.push(mk(w >> i, h >> i)); }
    if (same) { R.haze = old.haze; R.d = old.d; R.den = old.den; R.smk = old.smk; return; }   // 只是画粗画细，烟和气流接着用原来的
    const hz = (a, b) => mk(a, b, R.haze); R.d = [hz(dw, dh), hz(dw, dh), hz(dw, dh), hz(dw, dh)]; R.den = hz(W * .6, H * .6); R.smk = hz(W * .6, H * .6);
    air.size();
  }
  function draw(dt) {
    const w = cv.width, h = cv.height, coc = .55 + 21.5 * S.focus ** 1.15, shift = [-look.x * 3 - Math.sin(T * .4) * .8 - S.zx * S.pan, -look.y * 2 + (430 - S.zy) * S.pan];
    const q = pose(), l = lighterPose(), f = scr(add(l.wick, l.y, .02)), tipS = scr(add(q.tip, q.ax, .1)), coal = scr(add(q.tip, q.ax, .12));
    const flick2 = S.flame * (.90 + .10 * Math.sin(T * 13.1) + .06 * Math.sin(T * 29.7)), emI = S.lit ? S.heat * (.10 + 1.25 * S.draw) : 0;
    const E = [coal[0], coal[1], emI, 34 + 46 * S.draw], fs = [f[0], f[1], 168 * (.55 + .45 * S.flame), 0], flPos = add(l.wick, [0, -1, 0], 1.25), flS = scr(flPos);
    // 城
    const mw = town.mine[clamp(wins - 1, 0, town.mine.length - 1)], zoom = [S.zx, S.zy, S.zoom], dim = (1 - .24 * S.focus) * (1 - .22 * S.draw);   // 眼睛在火头上的时候，城暗一点
    use(pBg, R.bg, { b0: city[0], b1: city[1], b2: city[2], b3: city[3], noi, uC: coc, uS: shift, uT: T, uZ: zoom, uG: dim, uMine: [mw.x, mw.y, mineK * (1 + .10 * Math.sin(T * 1.9))] }); fill();
    lamps.reset();
    for (const p of town.points) {
      const k = p.wet ? 1.7 * Math.max(0, Math.sin(T * (1.6 + p.k * 1.9) + p.t) * Math.sin(T * (2.7 + p.k) + p.t * 2)) : 1 - .18 * (p.k > .7 ? .5 + .5 * Math.sin(T * (1 + p.k * 3) + p.t) : 0);
      if (k > .02) lamps.put(p.x, p.y, 1.2, 0, p.c[0] * k, p.c[1] * k, p.c[2] * k, p.f);
    }
    for (const c of cars) {
      const z = c.bridge ? town.BZ + 5 : c.z, X = c.bridge ? river(z) + c.x : river(z) + c.s * c.off, x = px(X, z), y = py(c.bridge ? town.BH + 1 : .8, z); if (Math.abs(x) > W / 2 + 30 || !town.seen(x, y, z)) continue;
      const red = c.bridge ? c.v > 0 : c.away; lamps.put(x, y, 1.0, 0, 1, red ? .05 : .74, red ? .025 : .46, (red ? 62 : 84) * clamp(620 / z, .16, 1.2));
    }
    for (const [dx, h, c, f] of [[0, 4, [1, .62, .28], 120], [-3, 3, [1, .10, .05], 40], [1, 9, [.9, .95, 1], 60], [0, -5, [1, .58, .24], 34 + 20 * Math.sin(T * 3.1)]]) lamps.put(px(river(boat.z) + 9 + dx, boat.z), py(h, boat.z), 1.3, 0, ...c, f);
    for (const b of town.beacons) { const k = ss(.0, .2, (T + b.t) % 2.6) * ss(1.1, .5, (T + b.t) % 2.6); if (k > .01) lamps.put(b.x, b.y, 1.1, 0, k, .04 * k, .02 * k, 58); }
    for (const m of town.mine) if (m.k > .01) lamps.put(m.x, m.y, 2.6, 1, 1, .60, .25, 90 * m.k + 480 * Math.max(0, m.k - .5));
    additive(true); use(pLamp, R.bg, { uC: coc, uS: shift, uZ: zoom, uG: dim }); lamps.draw(); additive(false);
    // 吐出来的烟
    const base = { air: air.send(), noi, uG: air.g, uT: T }, [d0, d1, d2, d3] = R.d;
    use(pGo, d1, { ...base, src: d0, uDt: dt }); fill(); use(pGo, d2, { ...base, src: d1, uDt: -dt }); fill();
    use(pFix, d3, { ...base, src: d0, fwd: d1, bak: d2, uDt: dt, uM: [Math.sin(T * 2.3) * 14, H + 6, 78, S.puff * 13], uK: Math.exp(-dt * (S.mode === 'end' ? .75 : .30)), uRes: [d0.w, d0.h] }); fill();
    R.d = [d3, d1, d2, d0];
    use(pCopy, R.den, { src: d3, uK: .17 }); fill(); soft.reset(); mouth.fill(soft); additive(true); use(pPuff, R.den, { noi }); soft.draw(); additive(false);
    use(pLit, R.smk, { den: R.den, bg: city[3], uE: E, uFl: [flS[0], flS[1], flick2 * .5, 0] }); fill();
    // 细烟
    clear(R.wsp); additive(true); use(pWisp, R.wsp); wisp.draw(); additive(false);
    // 打火机
    const useLt = S.lt > .001; if (useLt) { use(pLighter, R.lit, { noi, uSc: SC, uPx: h / H, uO: l.o, uM: l.m, uLid: S.lid, uFl: flPos, uFI: flick2, uT: T, uWheel: S.wheel }); fill(); }
    // 烟
    const near = 2.6 * (1 - S.focus);
    use(pCig, R.obj, { noi, uTip: q.tip, uAx: q.ax, uU: q.U, uV: q.V, uFl: flPos, uFI: flick2, uAsh: S.lit ? S.ash : 0, uDraw: S.draw, uHeat: S.lit ? S.heat : 0, uLit: S.lit ? 1 : ss(.2, 1, S.catch) * .6, uBase: q.base, uT: T, uPx: H / h }); fill();
    const a0 = scr(q.tip), b0 = scr(add(q.tip, q.ax, -4));
    use(pSoft, R.obj2, { src: R.obj, uA: a0, uB: b0, uFz: a0[2] * .985, uK: 190, uNear: near }); fill();
    // 合
    use(pMix, R.hdr, { noi, bg: R.bg, smk: R.smk, wsp: R.wsp, lit: R.lit, obj: R.obj2, uE: E, uTipS: tipS, uT: T, uLt: useLt ? 1 : 0, uTx: [1 / w, 1 / h], uFs: fs, uBend: S.bend, uFI: flick2 }); fill();
    if (sparks.length) {
      bits.reset(); for (const p of sparks) { const k = 1 - p.t / p.life; if (p.hot) bits.put(p.x, p.y, p.line ? p.vx * .012 : 0, p.line ? p.vy * .012 : 0, 9 * k, 3.4 * k * k, .7 * k * k, p.r); }
      additive(true); use(pSpark, R.hdr); bits.draw();
      bits.reset(); for (const p of sparks) if (!p.hot) { const k = ss(1, .7, p.t / p.life); bits.put(p.x, p.y, p.vx * .008, p.vy * .008, .15 * k, .135 * k, .125 * k, p.r); } bits.draw(); additive(false);
    }
    // 泛光
    let s = R.hdr; R.bl.forEach((t) => { use(pDown, t, { src: s, uPx: [1 / s.w, 1 / s.h] }); fill(); s = t; });
    let u = R.bl[5]; for (let i = 4; i >= 0; i--) { const t = R.up[i]; use(pUp, t, { src: u, uPx: [1 / u.w, 1 / u.h], uG: 1 }); fill(); additive(true); use(pUp, t, { src: R.bl[i], uPx: [.5 / R.bl[i].w, .5 / R.bl[i].h], uG: 1 }); fill(); additive(false); u = t; }
    use(pOut, null, { src: R.hdr, blm: R.up[0], noi, uExp: 1.32 * S.light * (1 - .20 * S.flame) * (1 - .06 * S.draw), uT: T, uVig: .55 + .35 * S.draw }); fill();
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
  resize(); requestAnimationFrame((t) => { last = t; tick(t); });

  // 给本机截图用（地址后面加 #shot）：停下来，照剧本往前走几秒再画
  if (location.hash === '#shot') window.__shot = {
    S, cv, snd, paint() { draw(1e-4); }, stop() { run = false; }, go() { if (!run) { run = true; last = performance.now(); requestAnimationFrame(tick); } },
    reset(first) { fresh(!!first); wisp.clear(); mouth.clear(); air.still(); for (const q of R.d) clear(q); sparks = []; kicks = []; wins = 0; mineK = 0; },
    play(list) { run = false; resize(); for (const [what, sec] of list) { if (what === 'down') down(); else if (what === 'up') up(); else if (what === 'flick') flick(); else if (what === 'end') finish(); for (let q = 0; q < sec; q += 1 / 60) { step(1 / 60); draw(1 / 60); } } return S.mode + ' ' + S.t.toFixed(2); },
  };
}

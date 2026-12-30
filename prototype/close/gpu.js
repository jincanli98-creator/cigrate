// 显卡的几样小工具（WebGL2）：把 shaders.js 里那一份拼成能用的着色器，开画布，画一批小方片。
'use strict';
window.makeGPU = (cv) => {
  const gl = cv.getContext('webgl2', { alpha: false, antialias: false, powerPreference: 'high-performance' });
  if (!gl || !(gl.getExtension('EXT_color_buffer_float') || gl.getExtension('EXT_color_buffer_half_float'))) return null;
  const G = { gl, W: 390 };
  // ---------- 着色器：照 shaders.js 里的 @ 段拼 ----------
  const parts = {}, defs = {}; let lib = '';
  for (const chunk of ('\n' + window.SHADERS).split(/\n@(?=lib|part|frag|sprite|mesh)/).slice(1)) {
    const nl = chunk.indexOf('\n'), [kind, name, ...tex] = chunk.slice(0, nl).trim().split(/\s+/), body = chunk.slice(nl + 1);
    if (kind === 'lib') lib = body; else if (kind === 'part') parts[name] = body; else defs[name] = { kind, tex, body };
  }
  const open = (s) => { while (/%\w+%/.test(s)) s = s.replace(/%(\w+)%/g, (_, k) => parts[k]); return s; };
  const HEAD = `#version 300 es
precision highp float; precision highp sampler2D;
uniform float uW;
#define FC gl_FragCoord.xy
#define atan2(y,x) atan(y,x)
#define textureB(t,p,b) texture(t,p,b)
`;
  const GLUE = `vec2 U(vec2 p){ return vec2(p.x/uW+.5,1.-p.y/H); }
vec2 UC(vec2 p){ return vec2(p.x/620.+.5,1.-p.y/H); }
`;
  const PLACE = 'void main(){ vec2 p=place(A); gl_Position=vec4(p.x/uW*2.,1.-p.y/H*2.,0.,1.); }';
  function compile(vs, fs, names) {
    const p = gl.createProgram();
    for (const [t, src] of [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]]) {
      const s = gl.createShader(t); gl.shaderSource(s, src); gl.compileShader(s);
      if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) {
        const log = gl.getShaderInfoLog(s), n = +(/ERROR: 0:(\d+)/.exec(log) || [0, 0])[1];
        throw new Error(log + '\n' + src.split('\n').slice(Math.max(0, n - 2), n + 1).join('\n').slice(0, 900));
      }
      gl.attachShader(p, s);
    }
    names.forEach((n, i) => gl.bindAttribLocation(p, i, n)); gl.linkProgram(p);
    if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(p));
    const u = {};
    for (let i = 0; i < gl.getProgramParameter(p, gl.ACTIVE_UNIFORMS); i++) { const f = gl.getActiveUniform(p, i); u[f.name] = { at: gl.getUniformLocation(p, f.name), type: f.type }; }
    return { p, u };
  }
  const made = {};
  function get(name) {
    if (made[name]) return made[name];
    const d = defs[name], sam = d.tex.map((t) => `uniform sampler2D ${t};\n`).join('');
    try {
      if (d.kind === 'frag') return (made[name] = compile(HEAD + 'in vec2 a; out vec2 uv; void main(){ uv=a*.5+.5; gl_Position=vec4(a,0.,1.); }', HEAD + sam + lib + GLUE + 'in vec2 uv; out vec4 o;\n' + open(d.body) + 'void main(){ o=shade(vec2((uv.x-.5)*uW,(1.-uv.y)*H)); }', ['a']));
      const [top, vert, pix] = d.body.split(/@vert|@pix/), dir = (w) => open(top).replace(/\b(vary|flat) /g, (_, k) => (k === 'flat' ? 'flat ' : '') + w + ' ');
      const at = d.kind === 'mesh' ? 'in vec4 l,e;\n' : 'in vec2 a; in vec4 l,e,m;\n';
      return (made[name] = compile(HEAD + sam + lib + GLUE + at + dir('out') + vert + PLACE.replace('A', d.kind === 'mesh' ? '' : 'a'), HEAD + sam + lib + GLUE + 'out vec4 o;\n' + dir('in') + pix + 'void main(){ o=shade(); }', d.kind === 'mesh' ? ['l', 'e'] : ['a', 'l', 'e', 'm']));
    } catch (e) { e.message = name + ': ' + e.message; throw e; }
  }
  G.names = Object.keys(defs); G.get = get;
  G.use = (name, dst, vals = {}) => {
    const pr = get(name); gl.useProgram(pr.p); let unit = 0; const all = { uW: G.W, ...vals };
    for (const k in pr.u) {
      const q = pr.u[k], v = all[k];
      if (v === undefined) throw new Error(`${name}: 没给 ${k}`);
      if (q.type === gl.SAMPLER_2D) { gl.activeTexture(gl.TEXTURE0 + unit); gl.bindTexture(gl.TEXTURE_2D, v.tex || v); gl.uniform1i(q.at, unit++); }
      else if (q.type === gl.FLOAT) gl.uniform1f(q.at, v);
      else if (q.type === gl.FLOAT_VEC2) gl.uniform2fv(q.at, v);
      else if (q.type === gl.FLOAT_VEC3) gl.uniform3fv(q.at, v);
      else if (q.type === gl.FLOAT_VEC4) gl.uniform4fv(q.at, v);
      else if (q.type === gl.FLOAT_MAT3) gl.uniformMatrix3fv(q.at, false, v);
    }
    gl.bindFramebuffer(gl.FRAMEBUFFER, dst ? dst.fb : null); gl.viewport(0, 0, dst ? dst.w : cv.width, dst ? dst.h : cv.height);
  };
  // ---------- 画布、贴图 ----------
  const edge = (min, wrap) => { for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, min], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, wrap], [gl.TEXTURE_WRAP_T, wrap]]) gl.texParameteri(gl.TEXTURE_2D, k, v); };
  G.target = (w, h, samples = 0) => {
    w = Math.max(2, Math.round(w)); h = Math.max(2, Math.round(h));
    const tex = gl.createTexture(), fb = gl.createFramebuffer(); gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA16F, w, h, 0, gl.RGBA, gl.HALF_FLOAT, null); edge(gl.LINEAR, gl.CLAMP_TO_EDGE);
    gl.bindFramebuffer(gl.FRAMEBUFFER, fb); gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, tex, 0); gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT);
    const t = { tex, fb, w, h, free() { gl.deleteTexture(tex); gl.deleteFramebuffer(fb); } };
    if (samples) {   // 边上不起锯齿的一份：先画在多取几个点的缓冲里，再并回来
      const ms = gl.createFramebuffer(), rb = gl.createRenderbuffer(); gl.bindRenderbuffer(gl.RENDERBUFFER, rb); gl.renderbufferStorageMultisample(gl.RENDERBUFFER, samples, gl.RGBA16F, w, h);
      gl.bindFramebuffer(gl.FRAMEBUFFER, ms); gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.RENDERBUFFER, rb);
      t.fb = ms; t.resolve = () => { gl.bindFramebuffer(gl.READ_FRAMEBUFFER, ms); gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, fb); gl.blitFramebuffer(0, 0, w, h, 0, 0, w, h, gl.COLOR_BUFFER_BIT, gl.NEAREST); };
      t.free = () => { gl.deleteTexture(tex); gl.deleteFramebuffer(fb); gl.deleteFramebuffer(ms); gl.deleteRenderbuffer(rb); };
    }
    return t;
  };
  /// 算出来当贴图用的一张：平铺，画完再补上多级
  G.sheet = (w, h) => { const t = G.target(w, h); gl.bindTexture(gl.TEXTURE_2D, t.tex); edge(gl.LINEAR, gl.REPEAT); return t; };
  G.mips = (t) => { gl.bindTexture(gl.TEXTURE_2D, t.tex); gl.generateMipmap(gl.TEXTURE_2D); edge(gl.LINEAR_MIPMAP_LINEAR, gl.REPEAT); };
  G.clear = (t) => { gl.bindFramebuffer(gl.FRAMEBUFFER, t.fb); gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT); };
  G.image = (src, w, h) => {   // 平铺、带多级的贴图：噪声、外壳上的花
    const t = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, t); gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, false);
    if (w) gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, w, h, 0, gl.RGBA, gl.UNSIGNED_BYTE, src); else gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, src);
    gl.generateMipmap(gl.TEXTURE_2D); edge(gl.LINEAR_MIPMAP_LINEAR, gl.REPEAT); return t;
  };
  G.grid = (t, w, h, data) => { gl.bindTexture(gl.TEXTURE_2D, t); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RG16F, w, h, 0, gl.RG, gl.FLOAT, data); edge(gl.LINEAR, gl.CLAMP_TO_EDGE); return t; };
  // ---------- 画 ----------
  const tri = gl.createVertexArray(), triBuf = gl.createBuffer(); gl.bindVertexArray(tri); gl.bindBuffer(gl.ARRAY_BUFFER, triBuf);
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW); gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
  G.fill = () => { gl.bindVertexArray(tri); gl.drawArrays(gl.TRIANGLES, 0, 3); };
  G.pass = (name, dst, vals, how) => { G.blend(how); G.use(name, dst, vals); G.fill(); G.blend(); };
  G.blend = (how) => { if (!how) { gl.disable(gl.BLEND); return; } gl.enable(gl.BLEND); if (how === 'add') gl.blendFunc(gl.ONE, gl.ONE); else if (how === 'over') gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA); else gl.blendFunc(gl.ZERO, gl.ONE_MINUS_SRC_COLOR); };
  const corner = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, corner); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW);
  /// 一批小方片，每片十二个数（l、e、m）
  G.batch = (max) => {
    const vao = gl.createVertexArray(), buf = gl.createBuffer(), data = new Float32Array(max * 12); gl.bindVertexArray(vao);
    gl.bindBuffer(gl.ARRAY_BUFFER, corner); gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
    gl.bindBuffer(gl.ARRAY_BUFFER, buf); gl.bufferData(gl.ARRAY_BUFFER, data.byteLength, gl.DYNAMIC_DRAW);
    for (let i = 0; i < 3; i++) { gl.enableVertexAttribArray(i + 1); gl.vertexAttribPointer(i + 1, 4, gl.FLOAT, false, 48, i * 16); gl.vertexAttribDivisor(i + 1, 1); }
    let n = 0;
    return {
      get n() { return n; }, reset() { n = 0; }, put(...v) { if (n >= max) return; const o = n * 12; for (let i = 0; i < 12; i++) data[o + i] = v[i] || 0; n++; },
      draw(name, dst, vals, how) { if (!n) return; G.blend(how); G.use(name, dst, vals); gl.bindVertexArray(vao); gl.bindBuffer(gl.ARRAY_BUFFER, buf); gl.bufferSubData(gl.ARRAY_BUFFER, 0, data.subarray(0, n * 12)); gl.drawArraysInstanced(gl.TRIANGLE_STRIP, 0, 4, n); G.blend(); },
    };
  };
  /// 现成的三角形，每个顶点八个数（l、e）；四个数的只有 l
  G.mesh = (floats, each = 8, indices = 0) => {
    const vao = gl.createVertexArray(), vb = gl.createBuffer(), ib = indices ? gl.createBuffer() : null; gl.bindVertexArray(vao); gl.bindBuffer(gl.ARRAY_BUFFER, vb); gl.bufferData(gl.ARRAY_BUFFER, floats * 4, gl.DYNAMIC_DRAW);
    for (let i = 0; i < each / 4; i++) { gl.enableVertexAttribArray(i); gl.vertexAttribPointer(i, 4, gl.FLOAT, false, each * 4, i * 16); }
    if (ib) { gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, ib); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, indices * 4, gl.DYNAMIC_DRAW); }
    return { draw(name, dst, vals, how, vert, idx) { G.blend(how); G.use(name, dst, vals); gl.bindVertexArray(vao); gl.bindBuffer(gl.ARRAY_BUFFER, vb); gl.bufferSubData(gl.ARRAY_BUFFER, 0, vert); if (idx) { gl.bufferSubData(gl.ELEMENT_ARRAY_BUFFER, 0, idx); gl.drawElements(gl.TRIANGLE_STRIP, idx.length, gl.UNSIGNED_INT, 0); } else gl.drawArrays(gl.TRIANGLES, 0, vert.length / each); G.blend(); } };
  };
  return G;
};

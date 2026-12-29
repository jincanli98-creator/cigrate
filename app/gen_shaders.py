#!/usr/bin/env python3
"""把小样的着色器（prototype/close/shaders.js，WebGL2 的 GLSL）翻成 App 用的两个文件：

  app/Cigrate/CloseShaders.metal   着色器本身
  app/Cigrate/CloseShaders.swift   每一段要的数值和贴图：一段一个类型，少给一样就编不过

改画面只改 shaders.js，再跑一遍这个脚本；两个文件提交进仓库，CI 查是不是最新的（--check）。
shaders.js 开头写着两边都要守的规矩。这里只认那里用到的写法，碰上不认识的，Metal 编译会报错。

    python3 app/gen_shaders.py
    python3 app/gen_shaders.py --check
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "prototype/close/shaders.js"
METAL = ROOT / "app/Cigrate/CloseShaders.metal"
SWIFT = ROOT / "app/Cigrate/CloseShaders.swift"

# 平铺、带多级的贴图；别的都夹边
TILED = {"noi", "skin", "mat"}
METAL_TYPES = {"float": "float", "vec2": "float2", "vec3": "float3", "vec4": "float4", "mat3": "float3x3"}
SWIFT_TYPES = {"float": "Float", "vec2": "SIMD2<Float>", "vec3": "SIMD3<Float>", "vec4": "SIMD4<Float>",
               "mat3": "simd_float3x3"}

NOTE = "// 由 app/gen_shaders.py 照 prototype/close/shaders.js 生成，别手改：改那边，再跑一遍脚本。\n"

HEAD = """#include <metal_stdlib>
using namespace metal;

constexpr sampler tiled(filter::linear, mip_filter::linear, address::repeat);
constexpr sampler edged(filter::linear, address::clamp_to_edge);
static float4 atTiled(texture2d<float> t, float2 p) { return t.sample(tiled, p); }
static float4 atTiledLod(texture2d<float> t, float2 p, float l) { return t.sample(tiled, p, level(l)); }
static float4 atTiledBias(texture2d<float> t, float2 p, float b) { return t.sample(tiled, p, bias(b)); }
static float4 atEdged(texture2d<float> t, float2 p) { return t.sample(edged, p); }
// 很多地方是反着写的（前一个数比后一个大），系统自带的那个不保证这样写也对
static float sstep(float a, float b, float x) { float t = saturate((x - a) / (b - a)); return t * t * (3. - 2. * t); }

struct ScreenOut { float4 at [[position]]; float2 uv; };
// 铺满画面的一个大三角形。uv 从左上角算起
vertex ScreenOut screenVertex(uint id [[vertex_id]]) {
    float2 a = float2(id == 1 ? 3. : -1., id == 2 ? 3. : -1.);
    return { float4(a, 0., 1.), float2(a.x * .5 + .5, .5 - a.y * .5) };
}
"""

# 画布上的位置：两边的画布都是上面在前，所以不用像网页那边那样倒过来
GLUE = "float2 U(float2 p){ return float2(p.x/uW+.5,p.y/H); }\nfloat2 UC(float2 p){ return float2(p.x/620.+.5,p.y/H); }\n"


def fail(text):
    sys.exit("gen_shaders.py: " + text)


def load():
    """拆成 @ 开头的一段一段：公用的函数、会被引用的几段、每一段程序。"""
    text = SOURCE.read_text(encoding="utf-8")
    text = text[text.index("String.raw`") + len("String.raw`"):text.rindex("`;")]
    lib, parts, programs = "", {}, []
    for chunk in re.split(r"\n@(?=lib|part|frag|sprite|mesh)", "\n" + text)[1:]:
        head, body = chunk.split("\n", 1)
        kind, *names = head.split()
        if kind == "lib":
            lib = body
        elif kind == "part":
            parts[names[0]] = body
        else:
            programs.append((kind, names[0], names[1:], body))
    return lib, parts, programs


def opened(body, parts):
    while re.search(r"%\w+%", body):
        body = re.sub(r"%(\w+)%", lambda m: parts[m[1]], body)
    return body


def pull(body, word):
    """把 `word 类型 a,b,c;` 这样的声明都抽出来，剩下的原样还回来。"""
    found = []

    def take(m):
        found.extend((name.strip(), m[1]) for name in m[2].split(","))
        return ""

    return re.sub(rf"\b{word} (\w+) ([\w, ]+);[ ]?", take, body), found


def to_metal(code):
    code = re.sub(r"\b(vec[234]|mat3)\b", lambda m: METAL_TYPES[m[1]], code)
    code = re.sub(r"\b(?:in)?out (\w+) (\w+)", r"thread \1 &\2", code)
    code = re.sub(r"\bsmoothstep\(", "sstep(", code)

    def sample(m):
        way, name = m[1] or "", m[2]
        if name in TILED:
            return {"": "atTiled(", "Lod": "atTiledLod(", "B": "atTiledBias("}[way] + name + ","
        if way:
            fail(f"{name} 没有多级，不能用 texture{way}")
        return f"atEdged({name},"

    code = re.sub(r"\btexture(Lod|B)?\((\w+),", sample, code)
    left = re.search(r"\b(texture\w*\(|uniform|gl_\w+|mod\(|lessThan|discard)", code)
    if left:
        fail("不认识的写法：" + code[left.start():left.start() + 60])
    return re.sub(r"\n{2,}", "\n", code).strip("\n") + "\n"


def cap(name):
    return name[0].upper() + name[1:]


def note_of(body):
    """这一段开头的那几行说明，和剩下的。"""
    lines = body.split("\n")
    count = 0
    while count < len(lines) and lines[count].startswith("//"):
        count += 1
    return lines[:count], "\n".join(lines[count:])


def metal_struct(name, fields, functions):
    return f"struct {name} {{\n" + "".join(f"    {f};\n" for f in fields) + functions + "};\n"


def make(lib, parts, programs):
    metal = [NOTE, HEAD, "\n", to_metal(re.sub(r"\bconst float\b", "constant float", re.sub(
        r"^(float|vec\d) (\w+)\(", r"static \1 \2(", lib, flags=re.M)))]
    swift = [NOTE, "import Metal\nimport simd\n\n",
             "/// 一段着色器：叫什么、是哪一种、要的数值和贴图。\n",
             "protocol CloseShader {\n    associatedtype Uniforms\n    static var name: String { get }\n",
             "    var uniforms: Uniforms { get set }\n    /// 画面多宽（点）。画之前由画的那一边填上。\n",
             "    var width: Float { get set }\n    var textures: [any MTLTexture] { get }\n}\n\n",
             "/// 铺满画面的一遍；一批小方片（每片十二个数）；现成的三角形（一个顶点几个数）。\n",
             "protocol CloseScreen: CloseShader {}\nprotocol CloseSprite: CloseShader {}\n",
             "protocol CloseMesh: CloseShader { static var floatsPerVertex: Int { get } }\n"]
    for kind, name, textures, raw in programs:
        body = opened(raw, parts)
        body, uniforms = pull(body, "uniform")
        uniforms = list(dict.fromkeys(uniforms))
        names = [u for u, _ in uniforms]
        if len(set(names)) != len(names):
            fail(f"{name} 里同一个名字有两种类型")
        uniform_type = f"U_{name}"
        metal.append(f"\n// ---- {name}\n")
        metal.append(f"struct {uniform_type} {{ " + "".join(
            f"{METAL_TYPES[t]} {u}; " for u, t in uniforms) + "float uW; };\n")
        defines = "".join(f"#define {u} (U_->{u})\n" for u in names + ["uW"])
        undefines = "".join(f"#undef {u}\n" for u in names + ["uW"])
        slots = "".join(f", texture2d<float> {t} [[texture({i})]]" for i, t in enumerate(textures))
        handed = "".join(f", {t}" for t in textures)
        texture_fields = [f"texture2d<float> {t}" for t in textures]
        floats = 0
        if kind == "frag":
            comment, body = note_of(body)
            metal += [line + "\n" for line in comment]
            metal.append(defines)
            metal.append(metal_struct(f"P_{name}", [f"constant {uniform_type} *U_"] + texture_fields
                                      + ["float2 uv", "float2 FC"], GLUE + to_metal(body)))
            metal.append(undefines)
            metal.append(f"fragment float4 {name}Pixel(ScreenOut in [[stage_in]], constant {uniform_type} &u "
                         f"[[buffer(0)]]{slots}) {{\n    P_{name} s = {{ &u{handed}, in.uv, in.at.xy }};\n"
                         f"    return s.shade(float2((in.uv.x - .5) * u.uW, in.uv.y * H));\n}}\n")
        else:
            body, varying = pull(body, "vary")
            body, steady = pull(body, "flat")
            top, vert, pix = re.split(r"@vert|@pix", body)
            comment, top = note_of(top.strip("\n"))
            if top.strip():
                fail(f"{name} 开头除了声明还有别的：{top.strip()[:60]}")
            metal += [line + "\n" for line in comment]
            across = varying + steady
            fields = [f"{METAL_TYPES[t]} {v}" for v, t in across]
            metal.append(f"struct V_{name} {{ float4 at [[position]]; " + "".join(
                f"{METAL_TYPES[t]} {v}; " for v, t in varying) + "".join(
                f"{METAL_TYPES[t]} {v} [[flat]]; " for v, t in steady) + "};\n")
            metal.append(defines)
            metal.append(metal_struct(f"A_{name}", [f"constant {uniform_type} *U_", "float4 l", "float4 e", "float4 m"]
                                      + fields, GLUE + to_metal(vert)))
            metal.append(metal_struct(f"P_{name}", [f"constant {uniform_type} *U_"] + texture_fields + ["float2 FC"]
                                      + fields, GLUE + to_metal(pix)))
            metal.append(undefines)
            if kind == "sprite":
                floats = 12
                fetch = "quads[n * 3], quads[n * 3 + 1], quads[n * 3 + 2]"
                place = "s.place(float2(id & 1 ? 1. : -1., id & 2 ? 1. : -1.))"
                args = "uint id [[vertex_id]], uint n [[instance_id]]"
            else:
                floats = 8 if re.search(r"\be\b", vert) else 4
                fetch = ("quads[id * 2], quads[id * 2 + 1], float4(0.)" if floats == 8
                         else "quads[id], float4(0.), float4(0.)")
                place = "s.place()"
                args = "uint id [[vertex_id]]"
            metal.append(f"vertex V_{name} {name}Vertex({args}, constant {uniform_type} &u [[buffer(0)]], "
                         f"const device float4 *quads [[buffer(1)]]) {{\n    A_{name} s = {{ &u, {fetch} }};\n"
                         f"    float2 p = {place};\n    return {{ float4(p.x / u.uW * 2., 1. - p.y / H * 2., 0., 1.)"
                         + "".join(f", s.{v}" for v, _ in across) + " };\n}\n")
            metal.append(f"fragment float4 {name}Pixel(V_{name} in [[stage_in]], constant {uniform_type} &u "
                         f"[[buffer(0)]]{slots}) {{\n    P_{name} s = {{ &u{handed}, in.at.xy"
                         + "".join(f", in.{v}" for v, _ in across) + " };\n    return s.shade();\n}\n")
        swift.append(swift_type(kind, name, textures, uniforms, floats))
    return "".join(metal), "".join(swift)


def swift_type(kind, name, textures, uniforms, floats):
    shader = f"{cap(name)}Shader"
    protocol = {"frag": "CloseScreen", "sprite": "CloseSprite", "mesh": "CloseMesh"}[kind]
    out = [f"\nstruct {shader}: {protocol} {{\n    static let name = \"{name}\"\n"]
    if kind == "mesh":
        out.append(f"    static let floatsPerVertex = {floats}\n")
    out.append("    struct Uniforms {\n")
    out += [f"        var {u}: {SWIFT_TYPES[t]}\n" for u, t in uniforms]
    out.append("        var uW: Float = 390\n    }\n\n    var uniforms: Uniforms\n")
    out.append("    var textures: [any MTLTexture]\n")
    out.append("    var width: Float {\n        get { uniforms.uW }\n        set { uniforms.uW = newValue }\n    }\n\n")
    given = [f"{u}: {SWIFT_TYPES[t]}" for u, t in uniforms] + [f"{t}: any MTLTexture" for t in textures]
    out.append("    init(" + ", ".join(given) + ") {\n")
    out.append("        uniforms = Uniforms(" + ", ".join(f"{u}: {u}" for u, _ in uniforms) + ")\n")
    out.append("        textures = [" + ", ".join(textures) + "]\n    }\n}\n")
    return "".join(out)


def main():
    metal, swift = make(*load())
    if "--check" in sys.argv:
        stale = [p.name for p, text in ((METAL, metal), (SWIFT, swift))
                 if not p.exists() or p.read_text(encoding="utf-8") != text]
        if stale:
            fail("不是最新的：" + "、".join(stale) + "。改过 prototype/close/shaders.js 以后要再跑一遍这个脚本")
        print("CloseShaders 是最新的")
        return
    for path, text in ((METAL, metal), (SWIFT, swift)):
        path.write_text(text, encoding="utf-8", newline="\n")
        print(f"写好了 {path.relative_to(ROOT)}（{len(text)} 字）")


if __name__ == "__main__":
    main()

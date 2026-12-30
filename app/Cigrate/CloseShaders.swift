// 由 app/gen_shaders.py 照 prototype/close/shaders.js 生成，别手改：改那边，再跑一遍脚本。
import Metal
import simd

/// 一段着色器：叫什么、是哪一种、要的数值和贴图。
protocol CloseShader {
    associatedtype Uniforms
    static var name: String { get }
    var uniforms: Uniforms { get set }
    /// 画面多宽（点）。画之前由画的那一边填上。
    var width: Float { get set }
    var textures: [any MTLTexture] { get }
}

/// 铺满画面的一遍；一批小方片（每片十二个数）；现成的三角形（一个顶点几个数）。
protocol CloseScreen: CloseShader {}
protocol CloseSprite: CloseShader {}
protocol CloseMesh: CloseShader { static var floatsPerVertex: Int { get } }

struct WallShader: CloseMesh {
    static let name = "wall"
    static let floatsPerVertex = 8
    struct Uniforms {
        var uDawn: Float
        var uSnow: Float
        var uHz: SIMD3<Float>
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uDawn: Float, uSnow: Float, uHz: SIMD3<Float>) {
        uniforms = Uniforms(uDawn: uDawn, uSnow: uSnow, uHz: uHz)
        textures = []
    }
}

struct BaseShader: CloseScreen {
    static let name = "base"
    struct Uniforms {
        var uDawn: Float
        var uMoon: Float
        var uCloud: Float
        var uSun: Float
        var uHz: SIMD3<Float>
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uDawn: Float, uMoon: Float, uCloud: Float, uSun: Float, uHz: SIMD3<Float>, pic: any MTLTexture, noi: any MTLTexture) {
        uniforms = Uniforms(uDawn: uDawn, uMoon: uMoon, uCloud: uCloud, uSun: uSun, uHz: uHz)
        textures = [pic, noi]
    }
}

struct SmallShader: CloseSprite {
    static let name = "small"
    struct Uniforms {
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init() {
        uniforms = Uniforms()
        textures = []
    }
}

struct StreakShader: CloseSprite {
    static let name = "streak"
    struct Uniforms {
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(pic: any MTLTexture, noi: any MTLTexture) {
        uniforms = Uniforms()
        textures = [pic, noi]
    }
}

struct DiscShader: CloseScreen {
    static let name = "disc"
    struct Uniforms {
        var uR: Float
        var uN: Float
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uR: Float, uN: Float, src: any MTLTexture) {
        uniforms = Uniforms(uR: uR, uN: uN)
        textures = [src]
    }
}

struct BgTownShader: CloseScreen {
    static let name = "bgTown"
    struct Uniforms {
        var uC: Float
        var uT: Float
        var uG: Float
        var uFlash: Float
        var uS: SIMD2<Float>
        var uZ: SIMD3<Float>
        var uMine: SIMD3<Float>
        var uBolt: SIMD4<Float>
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uC: Float, uT: Float, uG: Float, uFlash: Float, uS: SIMD2<Float>, uZ: SIMD3<Float>, uMine: SIMD3<Float>, uBolt: SIMD4<Float>, b0: any MTLTexture, b1: any MTLTexture, b2: any MTLTexture, b3: any MTLTexture, noi: any MTLTexture) {
        uniforms = Uniforms(uC: uC, uT: uT, uG: uG, uFlash: uFlash, uS: uS, uZ: uZ, uMine: uMine, uBolt: uBolt)
        textures = [b0, b1, b2, b3, noi]
    }
}

struct LampShader: CloseSprite {
    static let name = "lamp"
    struct Uniforms {
        var uC: Float
        var uG: Float
        var uS: SIMD2<Float>
        var uZ: SIMD3<Float>
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uC: Float, uG: Float, uS: SIMD2<Float>, uZ: SIMD3<Float>) {
        uniforms = Uniforms(uC: uC, uG: uG, uS: uS, uZ: uZ)
        textures = []
    }
}

struct InkShader: CloseSprite {
    static let name = "ink"
    struct Uniforms {
        var uS: SIMD2<Float>
        var uZ: SIMD3<Float>
        var uC: Float
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uS: SIMD2<Float>, uZ: SIMD3<Float>, uC: Float) {
        uniforms = Uniforms(uS: uS, uZ: uZ, uC: uC)
        textures = []
    }
}

struct BgTrainShader: CloseScreen {
    static let name = "bgTrain"
    struct Uniforms {
        var uC: Float
        var uT: Float
        var uG: Float
        var uD: Float
        var uGlow: Float
        var uSnow: Float
        var uWater: Float
        var uS: SIMD2<Float>
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uC: Float, uT: Float, uG: Float, uD: Float, uGlow: Float, uSnow: Float, uWater: Float, uS: SIMD2<Float>, noi: any MTLTexture) {
        uniforms = Uniforms(uC: uC, uT: uT, uG: uG, uD: uD, uGlow: uGlow, uSnow: uSnow, uWater: uWater, uS: uS)
        textures = [noi]
    }
}

struct BgPlaneShader: CloseScreen {
    static let name = "bgPlane"
    struct Uniforms {
        var uC: Float
        var uT: Float
        var uG: Float
        var uD: Float
        var uK: Float
        var uAu: Float
        var uS: SIMD2<Float>
        var uMo: SIMD3<Float>
        var uSt: SIMD4<Float>
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uC: Float, uT: Float, uG: Float, uD: Float, uK: Float, uAu: Float, uS: SIMD2<Float>, uMo: SIMD3<Float>, uSt: SIMD4<Float>, noi: any MTLTexture) {
        uniforms = Uniforms(uC: uC, uT: uT, uG: uG, uD: uD, uK: uK, uAu: uAu, uS: uS, uMo: uMo, uSt: uSt)
        textures = [noi]
    }
}

struct BgAheadShader: CloseScreen {
    static let name = "bgAhead"
    struct Uniforms {
        var uC: Float
        var uT: Float
        var uG: Float
        var uD: Float
        var uK: Float
        var uAu: Float
        var uS: SIMD2<Float>
        var uMo: SIMD3<Float>
        var uSt: SIMD4<Float>
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uC: Float, uT: Float, uG: Float, uD: Float, uK: Float, uAu: Float, uS: SIMD2<Float>, uMo: SIMD3<Float>, uSt: SIMD4<Float>, noi: any MTLTexture) {
        uniforms = Uniforms(uC: uC, uT: uT, uG: uG, uD: uD, uK: uK, uAu: uAu, uS: uS, uMo: uMo, uSt: uSt)
        textures = [noi]
    }
}

struct BgBelowShader: CloseScreen {
    static let name = "bgBelow"
    struct Uniforms {
        var uC: Float
        var uT: Float
        var uG: Float
        var uD: Float
        var uK: Float
        var uS: SIMD2<Float>
        var uSt: SIMD4<Float>
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uC: Float, uT: Float, uG: Float, uD: Float, uK: Float, uS: SIMD2<Float>, uSt: SIMD4<Float>, noi: any MTLTexture) {
        uniforms = Uniforms(uC: uC, uT: uT, uG: uG, uD: uD, uK: uK, uS: uS, uSt: uSt)
        textures = [noi]
    }
}

struct BgRailsShader: CloseScreen {
    static let name = "bgRails"
    struct Uniforms {
        var uC: Float
        var uT: Float
        var uG: Float
        var uD: Float
        var uGlow: Float
        var uSnow: Float
        var uWater: Float
        var uLead: Float
        var uHill: Float
        var uS: SIMD2<Float>
        var uTu: SIMD2<Float>
        var uTr: SIMD4<Float>
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uC: Float, uT: Float, uG: Float, uD: Float, uGlow: Float, uSnow: Float, uWater: Float, uLead: Float, uHill: Float, uS: SIMD2<Float>, uTu: SIMD2<Float>, uTr: SIMD4<Float>, noi: any MTLTexture) {
        uniforms = Uniforms(uC: uC, uT: uT, uG: uG, uD: uD, uGlow: uGlow, uSnow: uSnow, uWater: uWater, uLead: uLead, uHill: uHill, uS: uS, uTu: uTu, uTr: uTr)
        textures = [noi]
    }
}

struct BgSeaShader: CloseScreen {
    static let name = "bgSea"
    struct Uniforms {
        var uC: Float
        var uT: Float
        var uG: Float
        var uWash: Float
        var uCloud: Float
        var uS: SIMD2<Float>
        var uMo: SIMD3<Float>
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uC: Float, uT: Float, uG: Float, uWash: Float, uCloud: Float, uS: SIMD2<Float>, uMo: SIMD3<Float>, noi: any MTLTexture) {
        uniforms = Uniforms(uC: uC, uT: uT, uG: uG, uWash: uWash, uCloud: uCloud, uS: uS, uMo: uMo)
        textures = [noi]
    }
}

struct BgDarkShader: CloseScreen {
    static let name = "bgDark"
    struct Uniforms {
        var uT: Float
        var uG: Float
        var uFI: Float
        var uE: SIMD4<Float>
        var uFc: SIMD3<Float>
        var uS: SIMD2<Float>
        var uFp: SIMD2<Float>
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uT: Float, uG: Float, uFI: Float, uE: SIMD4<Float>, uFc: SIMD3<Float>, uS: SIMD2<Float>, uFp: SIMD2<Float>, noi: any MTLTexture) {
        uniforms = Uniforms(uT: uT, uG: uG, uFI: uFI, uE: uE, uFc: uFc, uS: uS, uFp: uFp)
        textures = [noi]
    }
}

struct FrameShader: CloseScreen {
    static let name = "frame"
    struct Uniforms {
        var uKd: Float
        var uB: Float
        var uIn: Float
        var uFI: Float
        var uShut: Float
        var uDash: Float
        var uSp: Float
        var uPass: SIMD3<Float>
        var uFc: SIMD3<Float>
        var uFp: SIMD2<Float>
        var uLean: SIMD2<Float>
        var uE: SIMD4<Float>
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uKd: Float, uB: Float, uIn: Float, uFI: Float, uShut: Float, uDash: Float, uSp: Float, uPass: SIMD3<Float>, uFc: SIMD3<Float>, uFp: SIMD2<Float>, uLean: SIMD2<Float>, uE: SIMD4<Float>, noi: any MTLTexture) {
        uniforms = Uniforms(uKd: uKd, uB: uB, uIn: uIn, uFI: uFI, uShut: uShut, uDash: uDash, uSp: uSp, uPass: uPass, uFc: uFc, uFp: uFp, uLean: uLean, uE: uE)
        textures = [noi]
    }
}

struct FilmShader: CloseScreen {
    static let name = "film"
    struct Uniforms {
        var uDt: Float
        var uT: Float
        var uRain: Float
        var uCap: Float
        var uFog: Float
        var uPuff: Float
        var uPc: SIMD2<Float>
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uDt: Float, uT: Float, uRain: Float, uCap: Float, uFog: Float, uPuff: Float, uPc: SIMD2<Float>, wet: any MTLTexture, noi: any MTLTexture) {
        uniforms = Uniforms(uDt: uDt, uT: uT, uRain: uRain, uCap: uCap, uFog: uFog, uPuff: uPuff, uPc: uPc)
        textures = [wet, noi]
    }
}

struct WipeShader: CloseSprite {
    static let name = "wipe"
    struct Uniforms {
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init() {
        uniforms = Uniforms()
        textures = []
    }
}

struct DropShader: CloseSprite {
    static let name = "drop"
    struct Uniforms {
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init() {
        uniforms = Uniforms()
        textures = []
    }
}

struct GlassShader: CloseScreen {
    static let name = "glass"
    struct Uniforms {
        var uC: Float
        var uFlash: Float
        var uFog: SIMD3<Float>
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uC: Float, uFlash: Float, uFog: SIMD3<Float>, src: any MTLTexture, bl1: any MTLTexture, bl2: any MTLTexture, wet: any MTLTexture, drp: any MTLTexture, noi: any MTLTexture) {
        uniforms = Uniforms(uC: uC, uFlash: uFlash, uFog: uFog)
        textures = [src, bl1, bl2, wet, drp, noi]
    }
}

struct GoShader: CloseScreen {
    static let name = "go"
    struct Uniforms {
        var uG: SIMD4<Float>
        var uDt: Float
        var uT: Float
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uG: SIMD4<Float>, uDt: Float, uT: Float, src: any MTLTexture, air: any MTLTexture, noi: any MTLTexture) {
        uniforms = Uniforms(uG: uG, uDt: uDt, uT: uT)
        textures = [src, air, noi]
    }
}

struct FixShader: CloseScreen {
    static let name = "fix"
    struct Uniforms {
        var uG: SIMD4<Float>
        var uDt: Float
        var uT: Float
        var uM: SIMD4<Float>
        var uK: Float
        var uRes: SIMD2<Float>
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uG: SIMD4<Float>, uDt: Float, uT: Float, uM: SIMD4<Float>, uK: Float, uRes: SIMD2<Float>, src: any MTLTexture, fwd: any MTLTexture, bak: any MTLTexture, air: any MTLTexture, noi: any MTLTexture) {
        uniforms = Uniforms(uG: uG, uDt: uDt, uT: uT, uM: uM, uK: uK, uRes: uRes)
        textures = [src, fwd, bak, air, noi]
    }
}

struct LitShader: CloseScreen {
    static let name = "lit"
    struct Uniforms {
        var uE: SIMD4<Float>
        var uFl: SIMD4<Float>
        var uFc: SIMD3<Float>
        var uSm: SIMD3<Float>
        var uSky: SIMD3<Float>
        var uRb: Float
        var uT: Float
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uE: SIMD4<Float>, uFl: SIMD4<Float>, uFc: SIMD3<Float>, uSm: SIMD3<Float>, uSky: SIMD3<Float>, uRb: Float, uT: Float, den: any MTLTexture, bgs: any MTLTexture) {
        uniforms = Uniforms(uE: uE, uFl: uFl, uFc: uFc, uSm: uSm, uSky: uSky, uRb: uRb, uT: uT)
        textures = [den, bgs]
    }
}

struct WispShader: CloseMesh {
    static let name = "wisp"
    static let floatsPerVertex = 4
    struct Uniforms {
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init() {
        uniforms = Uniforms()
        textures = []
    }
}

struct PuffShader: CloseSprite {
    static let name = "puff"
    struct Uniforms {
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(noi: any MTLTexture) {
        uniforms = Uniforms()
        textures = [noi]
    }
}

struct CopyShader: CloseScreen {
    static let name = "copy"
    struct Uniforms {
        var uK: Float
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uK: Float, src: any MTLTexture) {
        uniforms = Uniforms(uK: uK)
        textures = [src]
    }
}

struct CigShader: CloseScreen {
    static let name = "cig"
    struct Uniforms {
        var uTip: SIMD3<Float>
        var uAx: SIMD3<Float>
        var uU: SIMD3<Float>
        var uV: SIMD3<Float>
        var uFl: SIMD3<Float>
        var uFc: SIMD3<Float>
        var uRim: SIMD3<Float>
        var uKey: SIMD3<Float>
        var uFill: SIMD3<Float>
        var uKi: SIMD3<Float>
        var uCap: SIMD2<Float>
        var uR: Float
        var uLen: Float
        var uAsh: Float
        var uDraw: Float
        var uHeat: Float
        var uLit: Float
        var uBase: Float
        var uFI: Float
        var uT: Float
        var uPx: Float
        var uWm: Float
        var uCut: Float
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uTip: SIMD3<Float>, uAx: SIMD3<Float>, uU: SIMD3<Float>, uV: SIMD3<Float>, uFl: SIMD3<Float>, uFc: SIMD3<Float>, uRim: SIMD3<Float>, uKey: SIMD3<Float>, uFill: SIMD3<Float>, uKi: SIMD3<Float>, uCap: SIMD2<Float>, uR: Float, uLen: Float, uAsh: Float, uDraw: Float, uHeat: Float, uLit: Float, uBase: Float, uFI: Float, uT: Float, uPx: Float, uWm: Float, uCut: Float, noi: any MTLTexture, skin: any MTLTexture, mat: any MTLTexture) {
        uniforms = Uniforms(uTip: uTip, uAx: uAx, uU: uU, uV: uV, uFl: uFl, uFc: uFc, uRim: uRim, uKey: uKey, uFill: uFill, uKi: uKi, uCap: uCap, uR: uR, uLen: uLen, uAsh: uAsh, uDraw: uDraw, uHeat: uHeat, uLit: uLit, uBase: uBase, uFI: uFI, uT: uT, uPx: uPx, uWm: uWm, uCut: uCut)
        textures = [noi, skin, mat]
    }
}

struct SoftShader: CloseScreen {
    static let name = "soft"
    struct Uniforms {
        var uA: SIMD3<Float>
        var uB: SIMD3<Float>
        var uFz: Float
        var uK: Float
        var uNear: Float
        var uR: Float
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uA: SIMD3<Float>, uB: SIMD3<Float>, uFz: Float, uK: Float, uNear: Float, uR: Float, src: any MTLTexture) {
        uniforms = Uniforms(uA: uA, uB: uB, uFz: uFz, uK: uK, uNear: uNear, uR: uR)
        textures = [src]
    }
}

struct FlipShader: CloseScreen {
    static let name = "flip"
    struct Uniforms {
        var uO: SIMD3<Float>
        var uFl: SIMD3<Float>
        var uFc: SIMD3<Float>
        var uEnv: SIMD3<Float>
        var uFill: SIMD3<Float>
        var uL0: SIMD3<Float>
        var uL1: SIMD3<Float>
        var uL2: SIMD3<Float>
        var uSk: SIMD4<Float>
        var uBx: SIMD4<Float>
        var uM: simd_float3x3
        var uLid: Float
        var uFI: Float
        var uT: Float
        var uWheel: Float
        var uSc: Float
        var uPx: Float
        var uBurn: Float
        var uWrap: Float
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uO: SIMD3<Float>, uFl: SIMD3<Float>, uFc: SIMD3<Float>, uEnv: SIMD3<Float>, uFill: SIMD3<Float>, uL0: SIMD3<Float>, uL1: SIMD3<Float>, uL2: SIMD3<Float>, uSk: SIMD4<Float>, uBx: SIMD4<Float>, uM: simd_float3x3, uLid: Float, uFI: Float, uT: Float, uWheel: Float, uSc: Float, uPx: Float, uBurn: Float, uWrap: Float, noi: any MTLTexture, skin: any MTLTexture, mat: any MTLTexture) {
        uniforms = Uniforms(uO: uO, uFl: uFl, uFc: uFc, uEnv: uEnv, uFill: uFill, uL0: uL0, uL1: uL1, uL2: uL2, uSk: uSk, uBx: uBx, uM: uM, uLid: uLid, uFI: uFI, uT: uT, uWheel: uWheel, uSc: uSc, uPx: uPx, uBurn: uBurn, uWrap: uWrap)
        textures = [noi, skin, mat]
    }
}

struct PlasticShader: CloseScreen {
    static let name = "plastic"
    struct Uniforms {
        var uO: SIMD3<Float>
        var uFl: SIMD3<Float>
        var uFc: SIMD3<Float>
        var uEnv: SIMD3<Float>
        var uFill: SIMD3<Float>
        var uL0: SIMD3<Float>
        var uL1: SIMD3<Float>
        var uL2: SIMD3<Float>
        var uSk: SIMD4<Float>
        var uBx: SIMD4<Float>
        var uM: simd_float3x3
        var uLid: Float
        var uFI: Float
        var uT: Float
        var uWheel: Float
        var uSc: Float
        var uPx: Float
        var uBurn: Float
        var uWrap: Float
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uO: SIMD3<Float>, uFl: SIMD3<Float>, uFc: SIMD3<Float>, uEnv: SIMD3<Float>, uFill: SIMD3<Float>, uL0: SIMD3<Float>, uL1: SIMD3<Float>, uL2: SIMD3<Float>, uSk: SIMD4<Float>, uBx: SIMD4<Float>, uM: simd_float3x3, uLid: Float, uFI: Float, uT: Float, uWheel: Float, uSc: Float, uPx: Float, uBurn: Float, uWrap: Float, noi: any MTLTexture, skin: any MTLTexture, mat: any MTLTexture, bgs: any MTLTexture) {
        uniforms = Uniforms(uO: uO, uFl: uFl, uFc: uFc, uEnv: uEnv, uFill: uFill, uL0: uL0, uL1: uL1, uL2: uL2, uSk: uSk, uBx: uBx, uM: uM, uLid: uLid, uFI: uFI, uT: uT, uWheel: uWheel, uSc: uSc, uPx: uPx, uBurn: uBurn, uWrap: uWrap)
        textures = [noi, skin, mat, bgs]
    }
}

struct TorchShader: CloseScreen {
    static let name = "torch"
    struct Uniforms {
        var uO: SIMD3<Float>
        var uFl: SIMD3<Float>
        var uFc: SIMD3<Float>
        var uEnv: SIMD3<Float>
        var uFill: SIMD3<Float>
        var uL0: SIMD3<Float>
        var uL1: SIMD3<Float>
        var uL2: SIMD3<Float>
        var uSk: SIMD4<Float>
        var uBx: SIMD4<Float>
        var uM: simd_float3x3
        var uLid: Float
        var uFI: Float
        var uT: Float
        var uWheel: Float
        var uSc: Float
        var uPx: Float
        var uBurn: Float
        var uWrap: Float
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uO: SIMD3<Float>, uFl: SIMD3<Float>, uFc: SIMD3<Float>, uEnv: SIMD3<Float>, uFill: SIMD3<Float>, uL0: SIMD3<Float>, uL1: SIMD3<Float>, uL2: SIMD3<Float>, uSk: SIMD4<Float>, uBx: SIMD4<Float>, uM: simd_float3x3, uLid: Float, uFI: Float, uT: Float, uWheel: Float, uSc: Float, uPx: Float, uBurn: Float, uWrap: Float, noi: any MTLTexture, skin: any MTLTexture, mat: any MTLTexture) {
        uniforms = Uniforms(uO: uO, uFl: uFl, uFc: uFc, uEnv: uEnv, uFill: uFill, uL0: uL0, uL1: uL1, uL2: uL2, uSk: uSk, uBx: uBx, uM: uM, uLid: uLid, uFI: uFI, uT: uT, uWheel: uWheel, uSc: uSc, uPx: uPx, uBurn: uBurn, uWrap: uWrap)
        textures = [noi, skin, mat]
    }
}

struct ArcShader: CloseScreen {
    static let name = "arc"
    struct Uniforms {
        var uO: SIMD3<Float>
        var uFl: SIMD3<Float>
        var uFc: SIMD3<Float>
        var uEnv: SIMD3<Float>
        var uFill: SIMD3<Float>
        var uL0: SIMD3<Float>
        var uL1: SIMD3<Float>
        var uL2: SIMD3<Float>
        var uSk: SIMD4<Float>
        var uBx: SIMD4<Float>
        var uM: simd_float3x3
        var uLid: Float
        var uFI: Float
        var uT: Float
        var uWheel: Float
        var uSc: Float
        var uPx: Float
        var uBurn: Float
        var uWrap: Float
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uO: SIMD3<Float>, uFl: SIMD3<Float>, uFc: SIMD3<Float>, uEnv: SIMD3<Float>, uFill: SIMD3<Float>, uL0: SIMD3<Float>, uL1: SIMD3<Float>, uL2: SIMD3<Float>, uSk: SIMD4<Float>, uBx: SIMD4<Float>, uM: simd_float3x3, uLid: Float, uFI: Float, uT: Float, uWheel: Float, uSc: Float, uPx: Float, uBurn: Float, uWrap: Float, noi: any MTLTexture, skin: any MTLTexture, mat: any MTLTexture) {
        uniforms = Uniforms(uO: uO, uFl: uFl, uFc: uFc, uEnv: uEnv, uFill: uFill, uL0: uL0, uL1: uL1, uL2: uL2, uSk: uSk, uBx: uBx, uM: uM, uLid: uLid, uFI: uFI, uT: uT, uWheel: uWheel, uSc: uSc, uPx: uPx, uBurn: uBurn, uWrap: uWrap)
        textures = [noi, skin, mat]
    }
}

struct MatchShader: CloseScreen {
    static let name = "match"
    struct Uniforms {
        var uO: SIMD3<Float>
        var uFl: SIMD3<Float>
        var uFc: SIMD3<Float>
        var uEnv: SIMD3<Float>
        var uFill: SIMD3<Float>
        var uL0: SIMD3<Float>
        var uL1: SIMD3<Float>
        var uL2: SIMD3<Float>
        var uSk: SIMD4<Float>
        var uBx: SIMD4<Float>
        var uM: simd_float3x3
        var uLid: Float
        var uFI: Float
        var uT: Float
        var uWheel: Float
        var uSc: Float
        var uPx: Float
        var uBurn: Float
        var uWrap: Float
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uO: SIMD3<Float>, uFl: SIMD3<Float>, uFc: SIMD3<Float>, uEnv: SIMD3<Float>, uFill: SIMD3<Float>, uL0: SIMD3<Float>, uL1: SIMD3<Float>, uL2: SIMD3<Float>, uSk: SIMD4<Float>, uBx: SIMD4<Float>, uM: simd_float3x3, uLid: Float, uFI: Float, uT: Float, uWheel: Float, uSc: Float, uPx: Float, uBurn: Float, uWrap: Float, noi: any MTLTexture, skin: any MTLTexture, mat: any MTLTexture) {
        uniforms = Uniforms(uO: uO, uFl: uFl, uFc: uFc, uEnv: uEnv, uFill: uFill, uL0: uL0, uL1: uL1, uL2: uL2, uSk: uSk, uBx: uBx, uM: uM, uLid: uLid, uFI: uFI, uT: uT, uWheel: uWheel, uSc: uSc, uPx: uPx, uBurn: uBurn, uWrap: uWrap)
        textures = [noi, skin, mat]
    }
}

struct MatchboxShader: CloseScreen {
    static let name = "matchbox"
    struct Uniforms {
        var uO: SIMD3<Float>
        var uFl: SIMD3<Float>
        var uFc: SIMD3<Float>
        var uEnv: SIMD3<Float>
        var uFill: SIMD3<Float>
        var uL0: SIMD3<Float>
        var uL1: SIMD3<Float>
        var uL2: SIMD3<Float>
        var uSk: SIMD4<Float>
        var uBx: SIMD4<Float>
        var uM: simd_float3x3
        var uLid: Float
        var uFI: Float
        var uT: Float
        var uWheel: Float
        var uSc: Float
        var uPx: Float
        var uBurn: Float
        var uWrap: Float
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uO: SIMD3<Float>, uFl: SIMD3<Float>, uFc: SIMD3<Float>, uEnv: SIMD3<Float>, uFill: SIMD3<Float>, uL0: SIMD3<Float>, uL1: SIMD3<Float>, uL2: SIMD3<Float>, uSk: SIMD4<Float>, uBx: SIMD4<Float>, uM: simd_float3x3, uLid: Float, uFI: Float, uT: Float, uWheel: Float, uSc: Float, uPx: Float, uBurn: Float, uWrap: Float, noi: any MTLTexture, skin: any MTLTexture, mat: any MTLTexture) {
        uniforms = Uniforms(uO: uO, uFl: uFl, uFc: uFc, uEnv: uEnv, uFill: uFill, uL0: uL0, uL1: uL1, uL2: uL2, uSk: uSk, uBx: uBx, uM: uM, uLid: uLid, uFI: uFI, uT: uT, uWheel: uWheel, uSc: uSc, uPx: uPx, uBurn: uBurn, uWrap: uWrap)
        textures = [noi, skin, mat]
    }
}

struct MixShader: CloseScreen {
    static let name = "mix"
    struct Uniforms {
        var uE: SIMD4<Float>
        var uTipS: SIMD3<Float>
        var uFc: SIMD3<Float>
        var uSm: SIMD3<Float>
        var uSky: SIMD3<Float>
        var uGl: SIMD3<Float>
        var uT: Float
        var uLt: Float
        var uRf: Float
        var uRb: Float
        var uTx: SIMD2<Float>
        var uFs: SIMD4<Float>
        var uBend: Float
        var uFI: Float
        var uFk: Float
        var uFt: Float
        var uF0: SIMD3<Float>
        var uF1: SIMD3<Float>
        var uF2: SIMD3<Float>
        var uAr: SIMD4<Float>
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uE: SIMD4<Float>, uTipS: SIMD3<Float>, uFc: SIMD3<Float>, uSm: SIMD3<Float>, uSky: SIMD3<Float>, uGl: SIMD3<Float>, uT: Float, uLt: Float, uRf: Float, uRb: Float, uTx: SIMD2<Float>, uFs: SIMD4<Float>, uBend: Float, uFI: Float, uFk: Float, uFt: Float, uF0: SIMD3<Float>, uF1: SIMD3<Float>, uF2: SIMD3<Float>, uAr: SIMD4<Float>, noi: any MTLTexture, bg: any MTLTexture, bgs: any MTLTexture, smk: any MTLTexture, wsp: any MTLTexture, litr: any MTLTexture, obj: any MTLTexture) {
        uniforms = Uniforms(uE: uE, uTipS: uTipS, uFc: uFc, uSm: uSm, uSky: uSky, uGl: uGl, uT: uT, uLt: uLt, uRf: uRf, uRb: uRb, uTx: uTx, uFs: uFs, uBend: uBend, uFI: uFI, uFk: uFk, uFt: uFt, uF0: uF0, uF1: uF1, uF2: uF2, uAr: uAr)
        textures = [noi, bg, bgs, smk, wsp, litr, obj]
    }
}

struct SparkShader: CloseSprite {
    static let name = "spark"
    struct Uniforms {
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init() {
        uniforms = Uniforms()
        textures = []
    }
}

struct StillShader: CloseScreen {
    static let name = "still"
    struct Uniforms {
        var uExp: Float
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uExp: Float, src: any MTLTexture) {
        uniforms = Uniforms(uExp: uExp)
        textures = [src]
    }
}

struct DownShader: CloseScreen {
    static let name = "down"
    struct Uniforms {
        var uTx: SIMD2<Float>
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uTx: SIMD2<Float>, src: any MTLTexture) {
        uniforms = Uniforms(uTx: uTx)
        textures = [src]
    }
}

struct UpShader: CloseScreen {
    static let name = "up"
    struct Uniforms {
        var uTx: SIMD2<Float>
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uTx: SIMD2<Float>, src: any MTLTexture) {
        uniforms = Uniforms(uTx: uTx)
        textures = [src]
    }
}

struct OutShader: CloseScreen {
    static let name = "out"
    struct Uniforms {
        var uExp: Float
        var uT: Float
        var uVig: Float
        var uBlm: Float
        var uE2: SIMD3<Float>
        var uW: Float = 390
    }

    var uniforms: Uniforms
    var textures: [any MTLTexture]
    var width: Float {
        get { uniforms.uW }
        set { uniforms.uW = newValue }
    }

    init(uExp: Float, uT: Float, uVig: Float, uBlm: Float, uE2: SIMD3<Float>, src: any MTLTexture, blm: any MTLTexture, noi: any MTLTexture) {
        uniforms = Uniforms(uExp: uExp, uT: uT, uVig: uVig, uBlm: uBlm, uE2: uE2)
        textures = [src, blm, noi]
    }
}

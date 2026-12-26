import Foundation

/// 一款烟（加上点它的打火机）的配方：尺寸、外观，加上全部手感参数。别的款式就是另一份这样的数值
/// （能选的几种在 Catalog.swift 里：在这一份上改几处）。
///
/// 手感参数的名字、单位、默认值跟浏览器原型（prototype/proto.js 里的 SCHEMA / P）一一对应：
/// 原型里调好的数值抄到这里当默认值；测试版的调参面板改的也是这一份，「复制数值」出来的 JSON 键名和原型一样。
/// 改名字、改单位要两边一起改。长度的单位是原型画面里的像素（原型画面宽 390，等于 iPhone 上的点）。
struct Tuning: Codable, Equatable, Sendable {
    // MARK: 这款烟的尺寸（原型里是写死的 TL、FL、CW，不在调参面板里）

    /// 烟丝那一段有多长。
    var tobaccoLength: Double = 214
    /// 滤嘴有多长。
    var filterLength: Double = 78
    /// 烟有多粗。
    var cigaretteWidth: Double = 27

    // MARK: 细烟（烟头自己冒的烟）

    /// 发射密度：每秒冒出多少个点。
    var wispRate: Double = 50
    /// 上升速度。
    var wispRise: Double = 78
    /// 停留时间（秒）。
    var wispLife: Double = 6
    /// 起始粗细。
    var wispWidth0: Double = 1.6
    /// 散开后粗细。
    var wispWidth1: Double = 44
    /// 浓度。
    var wispAlpha: Double = 0.7
    /// 摆动幅度。
    var wispSway: Double = 36
    /// 摆动快慢。
    var wispSwayFreq: Double = 0.9

    // MARK: 吐出的烟

    /// 烟量：吸一秒吐多少团。
    var puffCount: Double = 44
    /// 喷出速度。
    var puffSpeed: Double = 780
    /// 扩散角度（弧度）。
    var puffSpread: Double = 0.44
    /// 停留时间（秒）。
    var puffLife: Double = 5.2
    /// 起始大小。
    var puffSize0: Double = 30
    /// 散开后大小。
    var puffSize1: Double = 240
    /// 浓度。
    var puffAlpha: Double = 0.26
    /// 空气阻力。
    var puffDrag: Double = 1.1
    /// 翻卷强度。
    var turbulence: Double = 34

    // MARK: 燃烧

    /// 点着了不吸，自己烧完一整根要多少秒。
    var burnIdleSec: Double = 300
    /// 吸的时候烧得快几倍。
    var burnInhaleMul: Double = 9
    /// 不吸的时候火头的亮度。
    var emberIdle: Double = 0.34
    /// 吸的时候火头的亮度。可以超过 1，画的时候自己封顶。
    var emberInhale: Double = 1
    /// 松开以后火头暗下去的快慢（秒，越大越慢）。
    var emberDecay: Double = 1.5
    /// 一口最长吸多少秒，吸到这么久算吸满。
    var inhaleMax: Double = 3
    /// 烟灰攒到多长自己掉。
    var ashMax: Double = 62

    // MARK: 外观（原型里只有一款，颜色是写死在画法里的）

    /// 烟的外观：烟纸、滤嘴的样子。
    var look = CigaretteLook()
    /// 打火机外壳的样子。
    var lighterLook = LighterLook()
    /// 打火机是哪一类：样子、怎么打着、出什么样的火（原型里只有翻盖的那一个，默认就是它）。
    var lighter = LighterSpec()
    /// 火的颜色（选款的面板里能换），默认是这一类打火机本来的颜色。
    var flameTint = FlameTint.natural
    /// 烟雾的颜色（选款的面板里能换），默认是原型里的颜色。
    var smokeTint = SmokeTint.natural

    // MARK: 爆珠（原型里还没有）

    /// 滤嘴里有没有爆珠。有的话按一下滤嘴把它捏破，之后的烟带薄荷色；不捏就是普通的烟。
    var capsule: Bool = true

    // MARK: 打火机和火苗

    /// 火苗高度。
    var flameHeight: Double = 62
    /// 火苗宽度。
    var flameWidth: Double = 15
    /// 抖动幅度。
    var flameFlicker: Double = 0.16
    /// 拖动时歪斜：打火机挪得快，火苗往后倒多少。
    var flameLean: Double = 0.6
    /// 一次打着的概率，0...1。
    var igniteChance: Double = 0.7
    /// 点着烟要烤多久（秒）。
    var lightTime: Double = 0.9

    // MARK: 气流和用身体来抽（原型里还没有）

    /// 手指带动空气的劲，0...1：1 是手指周围的空气完全跟上手指。
    var stirGrip: Double = 0.8
    /// 手指周围多远的空气跟着动。
    var stirRadius: Double = 48
    /// 气流多久平息（秒，越大越久）。
    var windSettle: Double = 1.3
    /// 使足了劲吹的时候，嘴边的风有多快。
    var blowSpeed: Double = 520
    /// 麦克风听到多大的气流声才算在吹（分贝，满刻度是 0）。
    var blowFloor: Double = -34
    /// 多大的气流声算使足了劲吹（分贝）。
    var blowCeiling: Double = -12
    /// 含着的那一口吹到一半停了，隔几秒剩下的自己吐完。（一下都没吹的不会自己吐，见 RitualScene.breathe；
    /// 早先这个数是「含着最多等几秒」。）
    var holdBreath: Double = 2.5
    /// 手机甩多猛才算弹了一下（重力加速度的倍数）。
    var flickForce: Double = 1.8
    /// 手机歪了以后，火苗、烟、烟灰跟着重力走几成：1 是照实跟，0 是不管（跟原型一样）。
    var tiltFollow: Double = 1

    // MARK: 环境

    /// 在哪抽：画面的背景和环境声。
    var backdrop = Backdrop.dark
    /// 横向风，正的往右吹。
    var wind: Double = 0
    /// 这个地方自己的风（Air：楼间一阵一阵的、海风、出风口）用几成：1 是照实，0 是哪都没有风（跟原型一样）。
    var breeze: Double = 1
    /// 燃烧快进倍数，只是试的时候用，平时是 1。
    var timeScale: Double = 1

    init() {}

    /// 少了的键用默认值，多出来的键不管：以后加了参数，调参面板存过的那份还读得出来；
    /// 原型「导出参数」的 JSON 也能直接读（它没有尺寸）。
    init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        tobaccoLength = try values.decodeIfPresent(Double.self, forKey: .tobaccoLength) ?? tobaccoLength
        filterLength = try values.decodeIfPresent(Double.self, forKey: .filterLength) ?? filterLength
        cigaretteWidth = try values.decodeIfPresent(Double.self, forKey: .cigaretteWidth) ?? cigaretteWidth
        wispRate = try values.decodeIfPresent(Double.self, forKey: .wispRate) ?? wispRate
        wispRise = try values.decodeIfPresent(Double.self, forKey: .wispRise) ?? wispRise
        wispLife = try values.decodeIfPresent(Double.self, forKey: .wispLife) ?? wispLife
        wispWidth0 = try values.decodeIfPresent(Double.self, forKey: .wispWidth0) ?? wispWidth0
        wispWidth1 = try values.decodeIfPresent(Double.self, forKey: .wispWidth1) ?? wispWidth1
        wispAlpha = try values.decodeIfPresent(Double.self, forKey: .wispAlpha) ?? wispAlpha
        wispSway = try values.decodeIfPresent(Double.self, forKey: .wispSway) ?? wispSway
        wispSwayFreq = try values.decodeIfPresent(Double.self, forKey: .wispSwayFreq) ?? wispSwayFreq
        puffCount = try values.decodeIfPresent(Double.self, forKey: .puffCount) ?? puffCount
        puffSpeed = try values.decodeIfPresent(Double.self, forKey: .puffSpeed) ?? puffSpeed
        puffSpread = try values.decodeIfPresent(Double.self, forKey: .puffSpread) ?? puffSpread
        puffLife = try values.decodeIfPresent(Double.self, forKey: .puffLife) ?? puffLife
        puffSize0 = try values.decodeIfPresent(Double.self, forKey: .puffSize0) ?? puffSize0
        puffSize1 = try values.decodeIfPresent(Double.self, forKey: .puffSize1) ?? puffSize1
        puffAlpha = try values.decodeIfPresent(Double.self, forKey: .puffAlpha) ?? puffAlpha
        puffDrag = try values.decodeIfPresent(Double.self, forKey: .puffDrag) ?? puffDrag
        turbulence = try values.decodeIfPresent(Double.self, forKey: .turbulence) ?? turbulence
        burnIdleSec = try values.decodeIfPresent(Double.self, forKey: .burnIdleSec) ?? burnIdleSec
        burnInhaleMul = try values.decodeIfPresent(Double.self, forKey: .burnInhaleMul) ?? burnInhaleMul
        emberIdle = try values.decodeIfPresent(Double.self, forKey: .emberIdle) ?? emberIdle
        emberInhale = try values.decodeIfPresent(Double.self, forKey: .emberInhale) ?? emberInhale
        emberDecay = try values.decodeIfPresent(Double.self, forKey: .emberDecay) ?? emberDecay
        inhaleMax = try values.decodeIfPresent(Double.self, forKey: .inhaleMax) ?? inhaleMax
        ashMax = try values.decodeIfPresent(Double.self, forKey: .ashMax) ?? ashMax
        // 外观读不懂（以后改了样子）就用默认的，别让整份参数都读不出来
        look = (try? values.decodeIfPresent(CigaretteLook.self, forKey: .look)) ?? look
        lighterLook = (try? values.decodeIfPresent(LighterLook.self, forKey: .lighterLook)) ?? lighterLook
        lighter = (try? values.decodeIfPresent(LighterSpec.self, forKey: .lighter)) ?? lighter
        flameTint = (try? values.decodeIfPresent(FlameTint.self, forKey: .flameTint)) ?? flameTint
        smokeTint = (try? values.decodeIfPresent(SmokeTint.self, forKey: .smokeTint)) ?? smokeTint
        capsule = try values.decodeIfPresent(Bool.self, forKey: .capsule) ?? capsule
        flameHeight = try values.decodeIfPresent(Double.self, forKey: .flameHeight) ?? flameHeight
        flameWidth = try values.decodeIfPresent(Double.self, forKey: .flameWidth) ?? flameWidth
        flameFlicker = try values.decodeIfPresent(Double.self, forKey: .flameFlicker) ?? flameFlicker
        flameLean = try values.decodeIfPresent(Double.self, forKey: .flameLean) ?? flameLean
        igniteChance = try values.decodeIfPresent(Double.self, forKey: .igniteChance) ?? igniteChance
        lightTime = try values.decodeIfPresent(Double.self, forKey: .lightTime) ?? lightTime
        stirGrip = try values.decodeIfPresent(Double.self, forKey: .stirGrip) ?? stirGrip
        stirRadius = try values.decodeIfPresent(Double.self, forKey: .stirRadius) ?? stirRadius
        windSettle = try values.decodeIfPresent(Double.self, forKey: .windSettle) ?? windSettle
        blowSpeed = try values.decodeIfPresent(Double.self, forKey: .blowSpeed) ?? blowSpeed
        blowFloor = try values.decodeIfPresent(Double.self, forKey: .blowFloor) ?? blowFloor
        blowCeiling = try values.decodeIfPresent(Double.self, forKey: .blowCeiling) ?? blowCeiling
        holdBreath = try values.decodeIfPresent(Double.self, forKey: .holdBreath) ?? holdBreath
        flickForce = try values.decodeIfPresent(Double.self, forKey: .flickForce) ?? flickForce
        tiltFollow = try values.decodeIfPresent(Double.self, forKey: .tiltFollow) ?? tiltFollow
        backdrop = (try? values.decodeIfPresent(Backdrop.self, forKey: .backdrop)) ?? backdrop
        wind = try values.decodeIfPresent(Double.self, forKey: .wind) ?? wind
        breeze = try values.decodeIfPresent(Double.self, forKey: .breeze) ?? breeze
        timeScale = try values.decodeIfPresent(Double.self, forKey: .timeScale) ?? timeScale
    }
}

import Foundation

/// 手感参数。名字、单位、默认值跟浏览器原型（prototype/proto.js 里的 P）一一对应：
/// 原型里调好的数值抄到这里当默认值；测试版的调参面板改的也是这一份，「复制数值」出来的 JSON 键名和原型一样。
/// 改名字、改单位要两边一起改。
///
/// 现在只接了原型「燃烧」那一组里管数值的几个。烟雾、火苗、打火机的参数等画面照原型重写时再加，名字照抄。
struct Tuning: Codable, Equatable, Sendable {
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
    /// 烟灰攒到多长自己掉。单位是原型画面里的像素（见 Cigarette 开头的说明）。
    var ashMax: Double = 62
}

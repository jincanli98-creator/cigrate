import CoreGraphics
import Foundation
import ImageIO
import Metal

// 不开模拟器，直接在云端的 Mac 上把「窗边」画成图：几分钟就有结果，改了画面先看这个（App 的截图要排队装模拟器）。
// 编的是 App 里同样的几个文件：core/ 的全部、CloseShaders、CloseGPU、CloseArt、CloseRenderer。界面上的字不在这里头。
//
//     shoot 着色器.metallib 输出的文件夹 [名字里带这几个字的才画]
//
// 要加一张图，就在 Shot.all 里加一行。

/// 照剧本往前走：按住、松手、等着、点一下……到 shoot 就存一张。
enum Move: Sendable {
    case wait(Double)
    /// 让它自己点着（旁白的「点火」就是这么来的）：开盖、打着、送到烟头下面烤着，两秒多点着，
    /// 打火机收走，烟再一秒半落到底下、拿到嘴边。
    case light(Double)
    /// 点一下滤嘴，捏破爆珠。
    case pinch
    /// 点一下打火机，翻开盖子。火柴是点一下盒子（推开抽屉、抽一根），着着的是点一下甩灭。
    case lid
    /// 在火轮上往下搓，搓到打着为止（连着两下没着，第三下一定着）。火柴是顺着盒边往下划。
    case roll
    /// 抓着打火机（火柴），把火拖到烟头下面，不松手。
    case bring(Double)
    /// 按住（抽着的时候就是吸），不松。
    case press(Double)
    case release
    case flick
    /// 手指从一处划到另一处，抬起来。
    case sweep(V2, V2)
    /// 松手的时候往上一划：使劲吐出去。
    case fling
    case ring
    case stub
    case see(Sighting, at: Double, tapped: Double?)
    /// 举起来看（选款、自己做的那一页）；手指拨着转多少。
    case raise(CloseScene.Stand?)
    case drag(Double, Double)
    case shoot(String)
}

struct Shot: Sendable {
    var name: String
    var scenery = Scenery.at(.rooftop)
    /// 没另说的，跟第一次打开 App 看见的一样：普通的烟、雾面钢。
    var kit = Kit.of(.regular, .chrome)
    var moves: [Move]

    /// 点着、烟落下来、吸第一口、吐出来、歇着。
    static let lightUp: [Move] = [
        .wait(2), .shoot("a-waiting"), .light(1.6), .shoot("b-flame"), .wait(0.9), .shoot("c-lit"), .wait(0.8),
        .shoot("d-lowering"), .wait(1.7), .press(2), .shoot("e-draw"), .release, .wait(0.9), .shoot("f-exhale"),
        .wait(4.2), .shoot("g-idle"),
    ]
    /// 自己动手点：捏破爆珠、翻开盖子、搓火轮、把火拖到烟头下面；手指不抬，烟拿到跟前接着就是头一口。
    static let byHand: [Move] = [
        .wait(3), .pinch, .wait(0.5), .shoot("0-capsule"), .lid, .wait(0.6), .shoot("1-lid"), .roll, .shoot("2-flame"),
        .bring(0.5), .shoot("3-bring"), .wait(0.9), .shoot("4-lit"), .wait(2.4), .shoot("5-draw"), .release, .wait(1),
        .shoot("6-exhale"),
    ]
    /// 火柴：推开抽屉、抽一根、顺着盒边划着、拖到烟头下面；点着了甩灭、收走，烟拿到跟前。
    static let byMatch: [Move] = [
        .wait(3), .shoot("0-shut"), .lid, .wait(0.45), .shoot("1-drawer"), .wait(0.25), .shoot("2-out"), .wait(0.8),
        .shoot("3-held"), .roll, .shoot("4-struck"), .wait(0.5), .bring(0.5), .shoot("5-toast"), .wait(0.9),
        .shoot("6-lit"), .wait(0.45), .shoot("7-away"), .wait(2), .shoot("8-draw"), .release, .wait(1), .shoot("9-exhale"),
    ]
    /// 划着了放着不管：烧到头，掉下去，再抽一根；再划着的那根点一下甩灭。
    static let burnOut: [Move] = [
        .wait(3), .lid, .wait(1.6), .roll, .wait(8), .shoot("0-half"), .wait(6), .shoot("1-last"), .wait(1.2),
        .shoot("2-falling"), .wait(1.4), .shoot("3-next"), .roll, .wait(1), .shoot("4-again"), .lid, .wait(0.25),
        .shoot("5-out"), .wait(2), .lid, .wait(1), .shoot("6-shut"),
    ]
    /// 只看窗外。
    static let look: [Move] = [
        .wait(2), .shoot("a-waiting"), .light(6), .wait(3), .shoot("g-idle"),
    ]
    /// 点着，烟拿到跟前。
    static let start: [Move] = [.wait(2), .light(6)]
    /// 抽几口、掐灭，看那扇窗亮起来。
    static let finish: [Move] = [
        .press(2), .release, .wait(4), .press(2), .release, .wait(4), .stub, .wait(3), .shoot("h-end"), .wait(6),
        .shoot("i-window"),
    ]

    /// 抽两口，吐一个烟圈，弹一下灰。
    static let rings: [Move] = [
        .press(2.2), .release, .wait(4), .press(2.2), .release, .wait(0.2), .ring, .wait(1.4), .shoot("ring"), .flick,
        .wait(0.12), .shoot("flick"),
    ]

    static var all: [Shot] {
        var all = [
            Shot(name: "town", moves: lightUp + finish),
            Shot(name: "by-hand", kit: .withCapsule, moves: byHand),
            Shot(name: "town-snow", scenery: .at(.rooftop, christmas: true, festive: [0, 3, 5]), moves: look),
            Shot(name: "rain", scenery: .at(.rain), kit: .of(.regular, .dew), moves: lightUp),
            Shot(name: "train", scenery: .at(.train), kit: .of(.black, .dragon), moves: lightUp),
            Shot(name: "train-near", scenery: .at(.train, progress: 0.9), moves: look),
            Shot(name: "plane", scenery: .at(.plane), kit: .of(.slim, .spectrum), moves: lightUp),
            Shot(name: "plane-near", scenery: .at(.plane, progress: 0.95), moves: look),
            Shot(name: "sea", scenery: .at(.sea), kit: .of(.rolled, .waves), moves: lightUp + finish),
            // 荧光海：浪从远到近的几个时刻（十一秒一排），手指在水上划一道
            Shot(name: "sea-wave", scenery: .at(.sea), moves: start + (0..<5).flatMap { [.wait(2.2), .shoot("\($0)")] }),
            Shot(name: "sea-stir", scenery: .at(.sea),
                 moves: start + [.wait(2), .sweep(V2(-150, 720), V2(20, 640)), .wait(0.1), .shoot("0"), .wait(1), .shoot("1")]),
            Shot(name: "dark", scenery: .at(.dark), kit: .of(.cigar, .brass), moves: lightUp + finish),
            Shot(name: "violet", kit: .of(.superslim, .resin, tint: .violet, smoke: .violet), moves: lightUp),
            Shot(name: "rainbow", kit: .of(.wide, .mended, tint: .rainbow, smoke: .rainbow), moves: lightUp),
            Shot(name: "ring", moves: start + rings),
        ]
        // 高铁、飞机的每个位子：半路上、快到了，抽完在那儿收尾
        for place in [Backdrop.train, .plane] {
            for seat in place.seats {
                let name = "\(place.rawValue)-\(seat.rawValue)"
                all.append(Shot(name: name + "-end", scenery: .at(place, seat), moves: start + finish))
                guard seat != .window else { continue }
                for progress in [0.1, 0.5, 0.97] {
                    all.append(Shot(name: name + "-\(Int(progress * 100))", scenery: .at(place, seat, progress: progress),
                                    moves: look))
                }
            }
        }
        all.append(Shot(name: "fling", moves: start + [.press(2), .fling, .wait(0.7), .shoot("1"), .wait(0.8), .shoot("2")]))
        let sights: [(Sighting, Scenery, Double)] = [
            (.cat, .at(.rooftop), 9), (.shootingStar, .at(.rooftop), 1), (.fireworks, .at(.rooftop), 2.4),
            (.lantern, .at(.rooftop), 8), (.nightFlight, .at(.rooftop), 8),
            (.sleigh, .at(.rooftop, christmas: true), 5), (.lightning, .at(.rain), 0.2), (.boat, .at(.sea), 9),
            (.passingTrain, .at(.train), 1.2), (.tunnel, .at(.train), 5), (.bridge, .at(.train), 5),
            (.storm, .at(.plane), 5), (.aurora, .at(.plane), 8),
            (.passingTrain, .at(.train, .front), 1.7), (.tunnel, .at(.train, .front), 2.4), (.bridge, .at(.train, .front), 5),
            (.passingTrain, .at(.train, .back), 1.2), (.tunnel, .at(.train, .back), 4), (.bridge, .at(.train, .back), 5),
            (.storm, .at(.plane, .front), 5), (.aurora, .at(.plane, .front), 8),
            (.storm, .at(.plane, .below), 6), (.nightFlight, .at(.plane, .below), 8),
        ]
        for (sighting, scenery, second) in sights {
            let from = scenery.seat == .window ? "" : "-\(scenery.place.rawValue)-\(scenery.seat.rawValue)"
            let see: [Move] = [
                .wait(1.4),
                // 先让眼睛看过去，再回到要拍的那一刻
                .see(sighting, at: 0.4, tapped: nil), .wait(min(2.4, sighting.duration - 0.6)),
                .see(sighting, at: second, tapped: nil), .wait(0.1), .shoot("0"),
                .see(sighting, at: second + 0.1, tapped: 0.1), .wait(0.15), .shoot("tap"),
            ]
            all.append(Shot(name: "see-\(sighting.rawValue)\(from)", scenery: scenery, moves: start + see))
        }
        // 举起来看（照「换一款」面板露出来的那么高）：合着、转过去、打着火（冒着烟）、放下去
        func hold(_ item: CloseScene.Stand.Item) -> [Move] {
            [.wait(0.5), .raise(.init(item: item, room: 350)), .wait(1.1), .shoot("0"), .drag(150, 30), .wait(0.1),
             .shoot("1"), .release, .raise(.init(item: item, isBurning: true, room: 350)), .wait(2.4), .shoot("2"),
             .raise(nil), .wait(0.25), .shoot("3"), .wait(0.6), .shoot("4")]
        }
        for skin in [LighterSkin.chrome, .dragon, .moss, .lava, .ice] {
            all.append(Shot(name: "hold-\(skin.rawValue)", kit: .of(.regular, skin), moves: hold(.lighter)))
        }
        // 火柴：自己动手划、放着烧完、举起来看
        all.append(Shot(name: "match", kit: .of(.regular, .match), moves: byMatch))
        all.append(Shot(name: "match-burnout", kit: .of(.regular, .match), moves: burnOut))
        all.append(Shot(name: "hold-match", kit: .of(.regular, .match), moves: hold(.lighter)))
        for kind in [CigaretteKind.regular, .superslim, .cigar] {
            all.append(Shot(name: "hold-\(kind.rawValue)", kit: .of(kind, .chrome, smoke: .violet),
                            moves: hold(.cigarette)))
        }
        // 挑「在哪抽」：什么都不举，烟和打火机都收下去，只看窗外（镜头往下看多少：Outside.glance）
        for place in [Backdrop.rooftop, .rain, .sea, .train, .plane] {
            all.append(Shot(name: "hold-nothing-\(place.rawValue)", scenery: .at(place),
                            moves: [.wait(2), .raise(.init(item: .nothing, room: 350)), .wait(1.5), .shoot("0")]))
        }
        // 自己做的：大理石上印字的打火机、烫金菱格的长烟（字印在滤嘴和烟草相接的那一圈）
        let own = Kit(cigarette: CigaretteShape(length: 9.6, paper: 0x1E2A44,
                                                print: Print(motif: .diamonds, color: 0xD9B866, isFoil: true, text: "NOT TODAY")),
                      lighter: LighterShape(base: 0xE9E6E0, metal: 0, matte: 0.3,
                                            print: Print(motif: .marble, color: 0x55534F, text: "SEE YOU", ink: 0x222222)))
        all.append(Shot(name: "hold-own-lighter", kit: own, moves: hold(.lighter)))
        all.append(Shot(name: "hold-own-cigarette", kit: own, moves: hold(.cigarette)))
        return all
    }
}

extension Scenery {
    /// progress 写了，就停在那一段路上（跟真的在走一程一样）；不写，跟着烟往前走。
    /// 天色总是有月亮的夜里，跟 App 里一样（Journal.scenery）。
    static func at(_ place: Backdrop, _ seat: Seat = .window, progress: Double? = nil, christmas: Bool = false,
                   festive: Set<Int> = []) -> Scenery {
        Scenery(place: place, seat: seat, days: clearNight, progress: progress ?? 0, isOnTrip: progress != nil,
                resisted: 12, isChristmas: christmas, festive: festive)
    }
}

extension Kit {
    /// 有爆珠的那一根。
    static var withCapsule: Kit {
        var kit = Kit.of(.regular, .chrome)
        kit.cigarette.hasCapsule = true
        return kit
    }

    static func of(_ cigarette: CigaretteKind, _ lighter: LighterSkin, tint: FlameTint = .natural,
                   smoke: SmokeTint = .natural) -> Kit {
        Kit(cigarette: cigarette.shape, lighter: lighter.shape, flameTint: tint, smokeTint: smoke,
            isMatch: lighter == .match)
    }
}

@MainActor
struct Studio {
    let gpu: CloseGPU
    let renderer: CloseRenderer
    let folder: URL
    var size = (width: 390, height: 844)

    func save(_ image: CGImage?, _ name: String) {
        let url = folder.appendingPathComponent(name + ".jpg") as CFURL
        guard let image, let file = CGImageDestinationCreateWithURL(url, "public.jpeg" as CFString, 1, nil) else {
            print("存不出来 \(name)")
            return
        }
        CGImageDestinationAddImage(file, image, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
        CGImageDestinationFinalize(file)
    }

    func take(_ shot: Shot) {
        var scene = CloseScene(seed: 7)
        scene.width = K.height * Double(size.width) / Double(size.height)
        scene.kit = shot.kit
        scene.scenery = shot.scenery
        renderer.wear(cigarette: renderer.skins(CloseArt.cigarette(shot.kit.cigarette)),
                      lighter: renderer.shell(shot.kit.lighter, CloseArt.lighter(shot.kit.lighter)),
                      box: shot.kit.isMatch ? renderer.skins(CloseArt.box()) : nil)
        renderer.air()
        scene.open()
        let target = gpu.canvas(Double(size.width), Double(size.height), .rgba8Unorm)
        /// 往前走这么久，一帧一帧画。
        func run(_ seconds: Double) {
            for _ in 0..<Int((seconds * 30).rounded()) {
                scene.advance(1.0 / 60)
                scene.advance(1.0 / 60)
                _ = scene.takeEvents()
                scene.spot = renderer.outside.spot
                gpu.begin()
                renderer.draw(scene, seconds: 1.0 / 30, to: target.texture)
                gpu.end()
            }
        }
        /// 点一下。
        func tap(_ p: V2) {
            scene.touchBegan(at: p)
            run(0.07)
            scene.touchEnded()
        }
        for move in shot.moves {
            var seconds = 0.0
            switch move {
            case let .wait(time):
                seconds = time
            case let .light(time):
                scene.act()
                seconds = time
            case .pinch: tap(scene.capsuleAt)
            case .lid where scene.kit.isMatch:
                tap(scene.flameTo > 0 ? scene.grip().spot(V3(0, -3, 0)) : scene.matchbox().spot(V3(0, -1, 0)))
            case .lid: tap(scene.grip().spot(V3(0, -2, 0)))
            case .roll where scene.kit.isMatch:
                let hand = scene.grip().spot(V3(0, -3, 0)), down = scene.strip.foot - scene.at
                scene.touchBegan(at: hand)
                for i in 1...40 where scene.flame < 0.6 {
                    scene.touchMoved(to: hand + down * min(1, Double(i) / 10))
                    run(1.0 / 30)
                }
                scene.touchEnded()
            case .roll:
                let wheel = scene.grip().spot(Lighter.wheel)
                scene.touchBegan(at: wheel)
                for i in 1...40 where scene.flame < 0.6 {
                    scene.touchMoved(to: V2(wheel.x, wheel.y + Double(i) * 4))
                    run(0.07)
                }
                scene.touchEnded()
            case let .bring(time):
                let body = scene.grip().spot(V3(0, scene.kit.isMatch ? -3 : -2, 0)), by = scene.goal() - scene.at
                scene.touchBegan(at: body)
                scene.touchMoved(to: body + by)
                seconds = time
            case let .press(time):
                if !scene.isTouched {
                    scene.touchBegan(at: V2(0, 500))
                }
                seconds = time
            case .release: scene.touchEnded()
            case .flick: scene.flick()
            case let .sweep(from, to):
                scene.touchBegan(at: from)
                for i in 1...16 {
                    let k = Double(i) / 16
                    scene.touchMoved(to: V2(K.mix(from.x, to.x, k), K.mix(from.y, to.y, k)))
                    run(1.0 / 30)
                }
                scene.touchEnded()
            case .fling:
                for i in 1...6 {
                    scene.touchMoved(to: V2(0, 500 - Double(i) * 32))
                    scene.advance(1.0 / 60)
                }
                scene.touchEnded()
            case .ring: scene.ring()
            case .stub: scene.stub()
            case let .raise(stand): scene.raise(stand)
            case let .drag(x, y):
                scene.touchBegan(at: V2(0, 200))
                scene.advance(0.4)
                scene.touchMoved(to: V2(x, 200 + y))
            case let .see(sighting, second, tapped): scene.preview(sighting, at: second, seed: 3, tapped: tapped)
            case let .shoot(name):
                gpu.begin()
                renderer.draw(scene, seconds: 0, to: target.texture)
                save(gpu.read(target), "\(shot.name)-\(name)")
            }
            run(seconds)
        }
    }

    /// 照手机那么细画（CloseRenderer.most 个点），一帧要几毫秒，写在日志里。这台 Mac 的显卡跟手机的不是一回事，
    /// 只拿来几样之间比、改之前跟改之后比。
    func pace() {
        let phone = Studio(gpu: gpu, renderer: renderer, folder: folder, size: (832, 1802))
        func time(_ what: String, _ kit: Kit, _ moves: [Move], at scenery: Scenery = .at(.rooftop)) {
            gpu.forgetCost()
            phone.take(Shot(name: "pace", scenery: scenery, kit: kit, moves: moves))
            print("一帧 \((gpu.cost * 10000).rounded() / 10) 毫秒：\(what)")
        }
        time("抽着，手上没有打火机", Kit(), [.wait(1), .light(6), .wait(2)])
        for (place, seat) in [(Backdrop.sea, Seat.window), (.rain, .window), (.train, .window), (.plane, .window),
                              (.plane, .front)] {
            time("\(place.rawValue) \(seat.rawValue) 抽着", Kit(), [.wait(1), .light(6), .wait(4)], at: .at(place, seat))
        }
        for skin in [LighterSkin.chrome, .dragon, .moss, .ice] {
            let kit = Kit.of(.regular, skin)
            time("\(skin.rawValue) 摆着", kit, [.wait(2.5)])
            time("\(skin.rawValue) 举着", kit, [.raise(.init(item: .lighter)), .wait(2.5)])
            time("\(skin.rawValue) 举着、打着火", kit, [.raise(.init(item: .lighter, isBurning: true)), .wait(3.5)])
        }
        let match = Kit.of(.regular, .match)
        time("火柴 合着", match, [.wait(3)])
        time("火柴 捏着一根", match, [.wait(2), .lid, .wait(2)])
        time("火柴 着着", match, [.wait(2), .lid, .wait(1.6), .roll, .wait(1.5)])
        time("火柴 举着、着着", match, [.raise(.init(item: .lighter, isBurning: true)), .wait(3.5)])
    }

    /// 好几张小的拼成一大张。
    func sheet(_ name: String, _ images: [CGImage?], columns: Int) {
        let made = images.compactMap { $0 }
        guard let first = made.first else { return }
        let rows = (made.count + columns - 1) / columns, w = first.width, h = first.height
        guard let context = CGContext(data: nil, width: w * columns, height: h * rows, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        context.setFillColor(CGColor(gray: 0.09, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: w * columns, height: h * rows))
        for (i, image) in made.enumerated() {
            context.draw(image, in: CGRect(x: i % columns * w, y: (rows - 1 - i / columns) * h, width: w, height: h))
        }
        save(context.makeImage(), name)
    }

    /// 开着盖子的站远一点，整个装得下。
    func picture(_ shape: LighterShape, isOpen: Bool = false, width: Int = 260, height: Int = 420) async -> CGImage? {
        let look = isOpen ? CloseRenderer.Look(z: 22, lid: 1, zoom: 1.45) : CloseRenderer.Look(zoom: 1.7)
        return await renderer.picture(lighter: renderer.shell(shape, CloseArt.lighter(shape)), look, width: width,
                                      height: height)
    }

    func picture(_ shape: CigaretteShape, width: Int = 120, height: Int = 600) async -> CGImage? {
        await renderer.picture(cigarette: shape, renderer.skins(CloseArt.cigarette(shape)), CloseRenderer.Look(),
                               width: width, height: height)
    }

    func lighters() async {
        var shut: [CGImage?] = [], open: [CGImage?] = []
        for skin in LighterSkin.allCases where skin != .match {
            shut.append(await picture(skin.shape))
            open.append(await picture(skin.shape, isOpen: true))
        }
        sheet("lighters", shut, columns: 6)
        sheet("lighters-open", open, columns: 6)
    }

    /// 火柴盒：合着、推开一截（选款格子里的样子）、推到头、侧过来看擦皮。
    func matches() async {
        let paper = renderer.skins(CloseArt.box())
        var all: [CGImage?] = []
        for (lid, yaw) in [(0.0, 0.40), (0.55, 0.40), (1, 0.40), (1, 1.1)] {
            let look = CloseRenderer.Look(z: 13, yaw: yaw, pitch: 0.12, lid: lid, zoom: 1.35)
            all.append(await renderer.picture(box: paper, look, width: 380, height: 546))
        }
        sheet("matches", all, columns: 4)
    }

    func cigarettes() async {
        var all: [CGImage?] = []
        for kind in CigaretteKind.allCases {
            all.append(await picture(kind.shape))
        }
        sheet("cigarettes", all, columns: 8)
    }

    /// 自己做的：每一种花纹配上字，看看贴图画得对不对。
    func own() async {
        let papers: [UInt32] = [0x243B6B, 0xF3D7DC, 0x16171A, 0xE9E4D6]
        let words = ["再等等", "NOT TODAY", "", "三十天"], names = ["空燃", "HOLD ON", "", "慢慢来"]
        let shells: [UInt32] = [0x243B6B, 0xE8C7CE, 0x1B1C20, 0x2F6B4F], metals = [0, 1, 0.3]
        var cigarettes: [CGImage?] = [], lighters: [CGImage?] = []
        for (i, motif) in Motif.allCases.enumerated() {
            var one = CigaretteShape(paper: papers[i % 4], filter: .paper, filterColor: 0x1B1C20, trim: 0xD9B45F)
            one.print = Print(motif: motif, isFoil: i % 2 == 0, text: words[i % 4], ink: 0xF4EFE2)
            cigarettes.append(await picture(one, width: 160))
            var other = LighterShape(base: shells[i % 4], metal: metals[i % 3], matte: 0.4)
            other.print = Print(motif: motif, color: 0xE9D9A8, isFoil: i % 2 == 1, text: names[i % 4], ink: 0xF4EFE2)
            lighters.append(await picture(other, width: 240, height: 420))
        }
        sheet("own-cigarettes", cigarettes, columns: 8)
        sheet("own-lighters", lighters, columns: 8)
    }
}

@MainActor
func go() async throws {
    let arguments = CommandLine.arguments
    guard arguments.count > 2 else {
        print("shoot 着色器.metallib 输出的文件夹 [名字…]")
        exit(2)
    }
    let folder = URL(fileURLWithPath: arguments[2], isDirectory: true), wanted = arguments.dropFirst(3)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    guard let device = MTLCreateSystemDefaultDevice() else {
        print("这台 Mac 没有能用的显卡")
        exit(3)
    }
    print("显卡：\(device.name)")
    let library = try device.makeLibrary(URL: URL(fileURLWithPath: arguments[1]))
    guard let gpu = CloseGPU(library: library) else { exit(3) }

    let clock = ContinuousClock()
    var started = clock.now
    func lap(_ what: String) {
        let now = clock.now
        print("\(what)：\(started.duration(to: now).formatted(.units(allowed: [.seconds, .milliseconds])))")
        started = now
    }
    let town = Town.shared
    lap("那座城")
    let noise = CloseRenderer.grains()
    lap("噪声")
    await gpu.warm()
    lap("程序")
    let studio = Studio(gpu: gpu, renderer: CloseRenderer(gpu: gpu, town: town, noise: noise), folder: folder)
    func isWanted(_ name: String) -> Bool {
        wanted.isEmpty || wanted.contains { name.contains($0) }
    }
    for shot in Shot.all where isWanted(shot.name) {
        studio.take(shot)
        lap(shot.name)
    }
    if isWanted("lighters") {
        await studio.lighters()
        lap("lighters")
    }
    if isWanted("matches") {
        await studio.matches()
        lap("matches")
    }
    if isWanted("cigarettes") {
        await studio.cigarettes()
        lap("cigarettes")
    }
    if isWanted("own") {
        await studio.own()
        lap("own")
    }
    if isWanted("pace") {
        studio.pace()
        lap("pace")
    }
    print("画到了才建的程序：\(gpu.late)")
}

try await go()

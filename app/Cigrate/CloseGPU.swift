import CoreGraphics
import Foundation
import Metal
import os
import simd

/// 显卡的几样小工具：开画布、一遍一遍地画、画一批小方片。照小样写（prototype/close/gpu.js）。
/// 着色器在 CloseShaders（生成的）。只用 Metal 和 CoreGraphics：云端的命令行小工具也编这个文件（tools/shoot）。
@MainActor
final class CloseGPU {
    enum Blend: Hashable {
        case none
        /// 加上去：灯、光。
        case add
        /// 盖上去（颜色已经乘过不透明度）。
        case over
        /// 擦掉。
        case wipe
    }

    /// 一张画布。
    struct Canvas {
        let texture: any MTLTexture
        /// 边上不起锯齿的那种：先画在这张多取几个点的上面，再并回来。这种只能一口气画完。
        var sampled: (any MTLTexture)?

        var width: Int { texture.width }
        var height: Int { texture.height }
        /// 一个点有多大（贴图的坐标）。
        var texel: SIMD2<Float> { SIMD2(1 / Float(width), 1 / Float(height)) }
    }

    /// 一段程序画到哪种画布上、怎么混：每一种搭配建一份，存着接着用。
    private struct Recipe: Hashable {
        let name: String
        var isScreen = true
        var format = MTLPixelFormat.rgba16Float
        var blend = Blend.none
        var samples = 1

        /// 一帧里用得到的每一种：开头在后台先建好，画的时候就不用等。少写一种不会错，只是头一回画到它要顿一下。
        static let usual: [Recipe] = {
            let dull = MTLPixelFormat.rg11b10Float, one = MTLPixelFormat.r16Float
            var all = [
                Recipe(name: "wall", isScreen: false, samples: 4),
                Recipe(name: "base"),
                Recipe(name: "small", isScreen: false, blend: .add),
                Recipe(name: "streak", isScreen: false, blend: .add),
                Recipe(name: "lamp", isScreen: false, format: dull, blend: .add),
                Recipe(name: "ink", isScreen: false, format: dull, blend: .over),
                Recipe(name: "film", format: .rg16Float),
                Recipe(name: "wipe", isScreen: false, format: .rg16Float, blend: .wipe),
                Recipe(name: "drop", isScreen: false, blend: .over),
                Recipe(name: "frame", format: dull, blend: .over),
                Recipe(name: "puff", isScreen: false, format: one, blend: .add),
                Recipe(name: "wisp", isScreen: false, format: one, blend: .add),
                Recipe(name: "lit"), Recipe(name: "cig"), Recipe(name: "soft"), Recipe(name: "mix"),
                Recipe(name: "spark", isScreen: false, blend: .over),
                Recipe(name: "up", format: dull, blend: .add),
                Recipe(name: "out", format: .bgra8Unorm),
                Recipe(name: "still", format: .rgba8Unorm),
            ]
            all += ["disc", "bgTown", "bgTrain", "bgPlane", "bgSea", "bgDark", "glass", "down", "up"].map {
                Recipe(name: $0, format: dull)
            }
            all += ["go", "fix", "copy"].map { Recipe(name: $0, format: one) }
            all += [Recipe(name: "stuff"), Recipe(name: "relief"), Recipe(name: "flip", blend: .over)]
            all += [Recipe(name: "box", blend: .over), Recipe(name: "stick", blend: .over)]
            return all
        }()
    }

    /// 显卡的这几样在哪个线程上用都行（苹果写明了），包一层好交到后台去。
    private struct Tools: @unchecked Sendable {
        let device: any MTLDevice
        let library: any MTLLibrary
    }

    private struct Made: @unchecked Sendable {
        let recipe: Recipe
        let state: (any MTLRenderPipelineState)?
    }

    let device: any MTLDevice
    private let queue: any MTLCommandQueue
    private let library: any MTLLibrary
    private var recipes: [Recipe: any MTLRenderPipelineState] = [:]
    /// 没有先建好、画到了才建的那几段（查漏用）。
    private(set) var late: [String] = []
    /// 画面这会儿多宽（点）：每一段着色器都要。
    var width = 390.0

    private var commands: (any MTLCommandBuffer)?
    private var encoder: (any MTLRenderCommandEncoder)?
    private var target: (any MTLTexture)?

    /// 每一帧要交给显卡的一大块数：三帧轮着用，前一帧还没画完就不去动它。
    private static let frames = 3
    private let gate = DispatchSemaphore(value: CloseGPU.frames)
    private var pools: [any MTLBuffer] = []
    /// 显卡画一帧花几秒（平滑过的）。它在自己的线程上报告，所以带一把锁。
    private let meter = OSAllocatedUnfairLock(initialState: 0.0)
    private var turn = 0
    private var used = 0

    /// 手机上都有显卡；没有（或者着色器没编进来）的时候是 nil，界面换一种画法。
    init?(library: (any MTLLibrary)? = nil) {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let library = library ?? device.makeDefaultLibrary() else { return nil }
        self.device = device
        self.queue = queue
        self.library = library
        for _ in 0..<Self.frames {
            guard let pool = device.makeBuffer(length: 1 << 20, options: .storageModeShared) else { return nil }
            pools.append(pool)
        }
    }

    /// 把用得到的程序在后台都建好。
    func warm() async {
        let tools = Tools(device: device, library: library)
        await withTaskGroup(of: Made.self) { group in
            for recipe in Recipe.usual where recipes[recipe] == nil {
                group.addTask(priority: .userInitiated) {
                    Made(recipe: recipe, state: Self.build(recipe, tools))
                }
            }
            for await made in group {
                recipes[made.recipe] = made.state
            }
        }
    }

    // MARK: - 画布、贴图

    /// 开一张画布，先擦干净。samples 是一个点里取几个点（1 是不取）。
    func canvas(_ width: Double, _ height: Double, _ format: MTLPixelFormat = .rgba16Float, samples: Int = 1) -> Canvas {
        let w = max(2, Int(width.rounded())), h = max(2, Int(height.rounded()))
        let one = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: w, height: h, mipmapped: false)
        one.usage = [.renderTarget, .shaderRead]
        one.storageMode = .private
        guard let texture = device.makeTexture(descriptor: one) else { fatalError("开不出画布") }  // 原样显示
        var canvas = Canvas(texture: texture)
        if samples > 1 {
            // 多取的那几个点画完就并掉了，手机上不用真的占内存
            one.textureType = .type2DMultisample
            one.sampleCount = samples
            one.usage = .renderTarget
            #if os(iOS) && !targetEnvironment(simulator)
            one.storageMode = .memoryless
            #endif
            canvas.sampled = device.makeTexture(descriptor: one)
        }
        clear(canvas)
        return canvas
    }

    /// 平铺、带多级的画布：打火机的料子算一遍存在这上头。画完要叫一声 shrink，远了斜了看的那几级才有。
    func sheet(_ width: Int, _ height: Int) -> Canvas {
        let one = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: width, height: height,
                                                           mipmapped: true)
        one.usage = [.renderTarget, .shaderRead]
        one.storageMode = .private
        guard let texture = device.makeTexture(descriptor: one) else { fatalError("开不出画布") }  // 原样显示
        return Canvas(texture: texture)
    }

    /// 把画好的这一张（sheet）一级一级缩小，存在它自己里头。
    func shrink(_ canvas: Canvas) {
        rest()
        if let blit = running().makeBlitCommandEncoder() {
            blit.generateMipmaps(for: canvas.texture)
            blit.endEncoding()
        }
    }

    /// 平铺、带多级的贴图：噪声、外皮上画的那一层。bytes 一个点四个字节，头一行在上。
    func image(_ bytes: UnsafeRawPointer, width: Int, height: Int) -> any MTLTexture {
        let one = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: width, height: height,
                                                           mipmapped: true)
        one.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: one) else { fatalError("开不出贴图") }  // 原样显示
        texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: bytes,
                        bytesPerRow: width * 4)
        rest()
        if let blit = running().makeBlitCommandEncoder() {
            blit.generateMipmaps(for: texture)
            blit.endEncoding()
        }
        return texture
    }

    /// 一张小格子（气流）：每格两个数。
    func grid(width: Int, height: Int) -> any MTLTexture {
        let one = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rg16Float, width: width, height: height,
                                                           mipmapped: false)
        one.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: one) else { fatalError("开不出格子") }  // 原样显示
        return texture
    }

    /// 一直不变的一大批顶点。
    func buffer(_ data: [SIMD4<Float>]) -> (any MTLBuffer)? {
        data.withUnsafeBytes { raw in
            raw.baseAddress.flatMap { device.makeBuffer(bytes: $0, length: raw.count, options: .storageModeShared) }
        }
    }

    // MARK: - 一帧

    /// 等上上上帧画完，开始新的一帧。
    func begin() {
        gate.wait()
        turn = (turn + 1) % Self.frames
        used = 0
    }

    /// 这一帧都说完了，交给显卡。drawable 是要摆到屏幕上的那一张。
    func end(presenting drawable: (any MTLDrawable)? = nil) {
        rest()
        let commands = running()
        if let drawable {
            commands.present(drawable)
        }
        let gate = self.gate, meter = self.meter
        commands.addCompletedHandler { @Sendable done in
            let seconds: Double = done.gpuEndTime - done.gpuStartTime
            meter.withLock { $0 += (seconds - $0) * 0.1 }
            gate.signal()
        }
        commands.commit()
        self.commands = nil
    }

    /// 显卡画一帧要几秒：太慢了，外面就少画几个点。
    var cost: Double {
        meter.withLock { $0 }
    }

    /// 换了画多少个点：重新算起。
    func forgetCost() {
        meter.withLock { $0 = 0 }
    }

    /// 把一张画布（rgba8）读回来，会等显卡画完。这一帧就到这儿，不用再 end()。
    func read(_ canvas: Canvas) -> CGImage? {
        let copy = copyOut(canvas)
        finish()
        return image(copy, canvas)
    }

    /// 也是读回来，不卡在这儿等：显卡画完了再回来拿（选款的小样，一张接一张）。
    /// 没画成是 nil：App 在后台的时候，系统不让用显卡。
    func readLater(_ canvas: Canvas) async -> CGImage? {
        let copy = copyOut(canvas)
        rest()
        let commands = running(), gate = self.gate
        self.commands = nil
        let isDrawn = await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            commands.addCompletedHandler { @Sendable finished in
                gate.signal()
                done.resume(returning: finished.status == .completed)
            }
            commands.commit()
        }
        return isDrawn ? image(copy, canvas) : nil
    }

    /// 让显卡把画布抄一份到处理器看得到的地方。
    private func copyOut(_ canvas: Canvas) -> (any MTLBuffer)? {
        rest()
        let w = canvas.width, h = canvas.height, row = w * 4
        let copy = device.makeBuffer(length: row * h, options: .storageModeShared)
        if let copy, let blit = running().makeBlitCommandEncoder() {
            blit.copy(from: canvas.texture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOriginMake(0, 0, 0),
                      sourceSize: MTLSizeMake(w, h, 1), to: copy, destinationOffset: 0, destinationBytesPerRow: row,
                      destinationBytesPerImage: row * h)
            blit.endEncoding()
        }
        return copy
    }

    private func image(_ copy: (any MTLBuffer)?, _ canvas: Canvas) -> CGImage? {
        let w = canvas.width, h = canvas.height, row = w * 4
        guard let copy, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(bytes: copy.contents(), count: row * h) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider,
                       decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// 交给显卡，等它画完（单独出一张图的时候）。
    func finish() {
        rest()
        let commands = running()
        let gate = self.gate
        commands.addCompletedHandler { @Sendable _ in
            gate.signal()
        }
        commands.commit()
        commands.waitUntilCompleted()
        self.commands = nil
    }

    private func running() -> any MTLCommandBuffer {
        if let commands { return commands }
        guard let fresh = queue.makeCommandBuffer() else { fatalError("排不上显卡") }  // 原样显示
        commands = fresh
        return fresh
    }

    /// 手上这一遍画完了。
    private func rest() {
        encoder?.endEncoding()
        encoder = nil
        target = nil
    }

    // MARK: - 画

    /// 把一张画布擦干净。
    func clear(_ canvas: Canvas) {
        _ = open(canvas, load: .clear)
    }

    /// 铺满画面的一遍。
    func screen<S: CloseScreen>(_ shader: S, to canvas: Canvas, _ blend: Blend = .none) {
        let encoder = open(canvas, load: blend == .none ? .dontCare : .load)
        guard use(shader, isScreen: true, on: encoder, canvas: canvas, blend: blend) else { return }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }

    /// 一批小方片，每片三个（着色器里的 l、e、m）。
    func sprites<S: CloseSprite>(_ shader: S, _ data: [SIMD4<Float>], to canvas: Canvas, _ blend: Blend) {
        guard !data.isEmpty else { return }
        let encoder = open(canvas, load: .load)
        guard use(shader, isScreen: false, on: encoder, canvas: canvas, blend: blend) else { return }
        hand(data, to: encoder)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: data.count / 3)
    }

    /// 现成的三角形，一直不变的那一批。
    func mesh<S: CloseMesh>(_ shader: S, _ vertices: any MTLBuffer, count: Int, to canvas: Canvas) {
        let encoder = open(canvas, load: .load)
        guard use(shader, isScreen: false, on: encoder, canvas: canvas, blend: .none) else { return }
        encoder.setVertexBuffer(vertices, offset: 0, index: 1)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: count)
    }

    /// 一条一条接着的三角形（细烟）：断开的地方序号写 0xFFFFFFFF。
    func strips<S: CloseMesh>(_ shader: S, _ vertices: [SIMD4<Float>], _ indices: [UInt32], to canvas: Canvas,
                              _ blend: Blend) {
        guard !indices.isEmpty, !vertices.isEmpty else { return }
        let encoder = open(canvas, load: .load)
        guard use(shader, isScreen: false, on: encoder, canvas: canvas, blend: blend) else { return }
        hand(vertices, to: encoder)
        let (buffer, offset) = store(indices)
        encoder.drawIndexedPrimitives(type: .triangleStrip, indexCount: indices.count, indexType: .uint32,
                                      indexBuffer: buffer, indexBufferOffset: offset)
    }

    /// 接着往这张画布上画：跟上一遍是同一张的话不用收起来再打开。
    private func open(_ canvas: Canvas, load: MTLLoadAction) -> any MTLRenderCommandEncoder {
        if let encoder, let target, target === canvas.texture, load == .load {
            return encoder
        }
        rest()
        let pass = MTLRenderPassDescriptor()
        let color = pass.colorAttachments[0]
        color?.loadAction = load
        color?.clearColor = MTLClearColorMake(0, 0, 0, 0)
        if let sampled = canvas.sampled {
            color?.texture = sampled
            color?.resolveTexture = canvas.texture
            color?.storeAction = .multisampleResolve
        } else {
            color?.texture = canvas.texture
            color?.storeAction = .store
        }
        guard let fresh = running().makeRenderCommandEncoder(descriptor: pass) else { fatalError("打不开画布") }  // 原样显示
        encoder = fresh
        target = canvas.texture
        return fresh
    }

    /// 换上这一段程序，把它要的数和贴图都摆好。
    private func use<S: CloseShader>(_ shader: S, isScreen: Bool, on encoder: any MTLRenderCommandEncoder,
                                     canvas: Canvas, blend: Blend) -> Bool {
        let recipe = Recipe(name: S.name, isScreen: isScreen, format: canvas.texture.pixelFormat, blend: blend,
                            samples: canvas.sampled?.sampleCount ?? 1)
        guard let state = state(recipe) else { return false }
        encoder.setRenderPipelineState(state)
        var shader = shader
        shader.width = Float(width)
        var uniforms = shader.uniforms
        let size = MemoryLayout<S.Uniforms>.stride
        withUnsafeBytes(of: &uniforms) { raw in
            guard let base = raw.baseAddress else { return }
            if !isScreen {
                encoder.setVertexBytes(base, length: size, index: 0)
            }
            encoder.setFragmentBytes(base, length: size, index: 0)
        }
        for (index, texture) in shader.textures.enumerated() {
            encoder.setFragmentTexture(texture, index: index)
        }
        return true
    }

    private func state(_ recipe: Recipe) -> (any MTLRenderPipelineState)? {
        if let made = recipes[recipe] { return made }
        let made = Self.build(recipe, Tools(device: device, library: library))
        recipes[recipe] = made
        late.append(recipe.name)
        return made
    }

    private nonisolated static func build(_ recipe: Recipe, _ tools: Tools) -> (any MTLRenderPipelineState)? {
        let one = MTLRenderPipelineDescriptor()
        one.vertexFunction = tools.library.makeFunction(name: recipe.isScreen ? "screenVertex" : recipe.name + "Vertex")
        one.fragmentFunction = tools.library.makeFunction(name: recipe.name + "Pixel")
        one.rasterSampleCount = recipe.samples
        guard let color = one.colorAttachments[0] else { return nil }
        color.pixelFormat = recipe.format
        if recipe.blend != .none {
            // 新画的乘多少、底下原来的留多少
            var fresh = MTLBlendFactor.one, old = MTLBlendFactor.one
            if recipe.blend == .over {
                old = .oneMinusSourceAlpha
            } else if recipe.blend == .wipe {
                fresh = .zero
                old = .oneMinusSourceColor
            }
            color.isBlendingEnabled = true
            color.sourceRGBBlendFactor = fresh
            color.sourceAlphaBlendFactor = fresh
            color.destinationRGBBlendFactor = old
            color.destinationAlphaBlendFactor = old
        }
        do {
            return try tools.device.makeRenderPipelineState(descriptor: one)
        } catch {
            print("CloseGPU \(recipe.name): \(error)")
            return nil
        }
    }

    // MARK: - 每一帧的数

    private func hand(_ data: [SIMD4<Float>], to encoder: any MTLRenderCommandEncoder) {
        let (buffer, offset) = store(data)
        encoder.setVertexBuffer(buffer, offset: offset, index: 1)
    }

    /// 把一批数放进这一帧的那块里；放不下就单开一块。
    private func store<T>(_ data: [T]) -> (any MTLBuffer, Int) {
        data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { fatalError("没有数") }  // 原样显示
            let pool = pools[turn], start = (used + 255) & ~255
            guard start + raw.count <= pool.length else {
                guard let extra = device.makeBuffer(bytes: base, length: raw.count, options: .storageModeShared) else {
                    fatalError("开不出缓冲")  // 原样显示
                }
                return (extra, 0)
            }
            pool.contents().advanced(by: start).copyMemory(from: base, byteCount: raw.count)
            used = start + raw.count
            return (pool, start)
        }
    }
}

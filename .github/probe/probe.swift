// 在模拟器里问一句：有没有能画的显卡、认哪些格式、一帧要多久。
import Foundation
import Metal

func say(_ text: String) { print(text); fflush(stdout) }

guard let device = MTLCreateSystemDefaultDevice() else { say("device: nil"); exit(1) }
say("device: \(device.name)")
for (name, family) in [("apple2", MTLGPUFamily.apple2), ("apple3", .apple3), ("apple5", .apple5), ("apple7", .apple7), ("common3", .common3), ("metal3", .metal3)] {
    say("family \(name): \(device.supportsFamily(family))")
}
let source = try! String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
let began = Date()
let library = try device.makeLibrary(source: source, options: nil)
say("compile from source: \(Date().timeIntervalSince(began)) s, \(library.functionNames)")
if CommandLine.arguments.count > 2 {
    do {
        let built = try device.makeLibrary(URL: URL(fileURLWithPath: CommandLine.arguments[2]))
        say("load metallib: \(built.functionNames)")
    } catch { say("load metallib failed: \(error)") }
}
let queue = device.makeCommandQueue()!
func texture(_ format: MTLPixelFormat, _ w: Int, _ h: Int, _ usage: MTLTextureUsage, _ mode: MTLStorageMode) -> MTLTexture? {
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: w, height: h, mipmapped: false)
    d.usage = usage; d.storageMode = mode
    return device.makeTexture(descriptor: d)
}
let noise = texture(.rgba8Unorm, 256, 256, [.shaderRead], .shared)!
var bytes = [UInt8](repeating: 0, count: 256 * 256 * 4)
for i in bytes.indices { bytes[i] = UInt8.random(in: 0...255) }
noise.replace(region: MTLRegionMake2D(0, 0, 256, 256), mipmapLevel: 0, withBytes: bytes, bytesPerRow: 1024)
for (name, format) in [("rgba16Float", MTLPixelFormat.rgba16Float), ("r16Float", .r16Float), ("rg16Float", .rg16Float), ("rg11b10Float", .rg11b10Float), ("bgra8Unorm", .bgra8Unorm)] {
    guard let target = texture(format, 780, 1688, [.renderTarget, .shaderRead], .private) else { say("\(name): no texture"); continue }
    let d = MTLRenderPipelineDescriptor()
    d.vertexFunction = library.makeFunction(name: "probeVertex"); d.fragmentFunction = library.makeFunction(name: "probeFragment")
    d.colorAttachments[0].pixelFormat = format
    d.colorAttachments[0].isBlendingEnabled = true
    d.colorAttachments[0].sourceRGBBlendFactor = .one; d.colorAttachments[0].destinationRGBBlendFactor = .one
    do {
        let state = try device.makeRenderPipelineState(descriptor: d)
        var total = 0.0
        for n in 0..<6 {
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = target; pass.colorAttachments[0].loadAction = .clear; pass.colorAttachments[0].storeAction = .store
            let buffer = queue.makeCommandBuffer()!, encoder = buffer.makeRenderCommandEncoder(descriptor: pass)!
            encoder.setRenderPipelineState(state); var time = Float(n)
            encoder.setFragmentBytes(&time, length: 4, index: 0); encoder.setFragmentTexture(noise, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3); encoder.endEncoding()
            let start = Date(); buffer.commit(); buffer.waitUntilCompleted(); if n > 0 { total += Date().timeIntervalSince(start) }
            if let error = buffer.error { say("\(name): \(error)") }
        }
        say("\(name): ok, \(total / 5 * 1000) ms a pass (40 reads a pixel)")
    } catch { say("\(name): \(error)") }
}

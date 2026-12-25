import Metal
import simd

/// Must match `Uniforms` in Body.metal.
struct Uniforms {
    var shape = SIMD4<Float>.zero
    var sweep = SIMD4<Float>.zero
    var bend = SIMD4<Float>.zero
    var turn = SIMD4<Float>(1, 0, 1, 0)
    var bands = SIMD4<Float>.zero
    var size = SIMD2<Float>.zero
    var centre = SIMD2<Float>.zero
    var pointer = SIMD2<Float>.zero
    var edge = SIMD2<Float>(1, 1)
    var radius: Float = 1
    var time: Float = 0
    var noise: Float = 0
    var depth: Float = 0.5
    var grain: Float = 0
    var touch: Float = 0
    var hover: Float = 0
    var playhead: Float = 0
    var focus: Float = 0
    var playing: Float = 0
    var held: Float = 0
    var forming: Float = 0
    var keep: Float = 0
    var linger: Float = 0
    var exposure: Float = 1
    var frame: UInt32 = 0
    var count: UInt32 = 0
    var words: UInt32 = 0
}

/// A word of the prompt, as the dust feels it. Lengths are in figure radii, y up.
struct Word {
    var place = SIMD2<Float>(0, 1)
    var half = SIMD2<Float>(0.4, 0.1)   // half the size of its text
    var stream: Float = 0               // how much dust runs from it into the figure
    var pull: Float = 0                 // how far it draws the figure out, negative to repel it
}

/// Runs Body.metal. Knows nothing about windows, so it can also draw to an image.
final class Painter {
    static let most = 16                    // words the shader is told about

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let dust: MTLComputePipelineState
    private let settle: MTLComputePipelineState
    private let develop: MTLRenderPipelineState
    private let grains: MTLBuffer
    private let grainCount: Int
    private var light: MTLBuffer?
    private var page: MTLTexture?
    private var frame: UInt32 = 0

    /// `grainCount` is how many grains of dust there are. Each frame costs in proportion.
    init(source: String, grainCount: Int = 1 << 21) throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let grains = device.makeBuffer(length: grainCount * MemoryLayout<SIMD2<Float>>.stride, options: .storageModePrivate)
        else { throw CocoaError(.featureUnsupported) }
        let library = try device.makeLibrary(source: source, options: nil)
        func kernel(_ name: String) throws -> MTLComputePipelineState {
            guard let function = library.makeFunction(name: name) else { throw CocoaError(.featureUnsupported) }
            return try device.makeComputePipelineState(function: function)
        }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "body_vertex")
        descriptor.fragmentFunction = library.makeFunction(name: "body_fragment")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        self.device = device
        self.queue = queue
        self.grains = grains
        self.grainCount = grainCount
        dust = try kernel("dust")
        settle = try kernel("settle")
        develop = try device.makeRenderPipelineState(descriptor: descriptor)
    }

    /// Draws one frame. `finish` gets the command buffer before it is committed, to present or wait.
    func paint(_ uniforms: Uniforms, field: [Float], words: [Word], pass: MTLRenderPassDescriptor,
               finish: (MTLCommandBuffer) -> Void) {
        var u = uniforms
        let width = Int(u.size.x), height = Int(u.size.y)
        guard width > 0, height > 0, let buffer = queue.makeCommandBuffer() else { return }
        if page?.width != width || page?.height != height {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: width, height: height, mipmapped: true)
            descriptor.mipmapLevelCount = min(6, descriptor.mipmapLevelCount)
            descriptor.usage = [.shaderRead, .shaderWrite]
            descriptor.storageMode = .private
            page = device.makeTexture(descriptor: descriptor)
            light = device.makeBuffer(length: width * height * 12, options: .storageModePrivate)
            if let light, let blit = buffer.makeBlitCommandEncoder() {
                blit.fill(buffer: light, range: 0..<light.length, value: 0)
                blit.endEncoding()
            }
            u.keep = 0
        }
        guard let page, let light, let compute = buffer.makeComputeCommandEncoder() else { return }
        u.count = UInt32(grainCount)
        u.words = UInt32(min(words.count, Painter.most))
        u.frame = frame
        // Brightness must not depend on the window's size or the number of grains.
        u.exposure = u.radius * u.radius * 1.15 / Float(grainCount) / 64
        frame &+= 1
        if frame == 0 { frame = 1 }

        compute.setComputePipelineState(dust)
        compute.setBuffer(grains, offset: 0, index: 0)
        compute.setBuffer(light, offset: 0, index: 1)
        compute.setBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 2)
        compute.setBytes(field, length: MemoryLayout<Float>.stride * field.count, index: 3)
        let near = words.isEmpty ? [Word()] : Array(words.prefix(Painter.most)), stride = MemoryLayout<SIMD4<Float>>.stride
        compute.setBytes(near.map { SIMD4(lowHalf: $0.place, highHalf: simd_normalize($0.place)) }, length: stride * near.count, index: 4)
        compute.setBytes(near.map { SIMD4(lowHalf: SIMD2($0.stream, $0.pull), highHalf: $0.half) }, length: stride * near.count, index: 5)
        compute.dispatchThreads(MTLSize(width: grainCount, height: 1, depth: 1),
                                threadsPerThreadgroup: MTLSize(width: dust.maxTotalThreadsPerThreadgroup, height: 1, depth: 1))
        compute.setComputePipelineState(settle)
        compute.setBuffer(light, offset: 0, index: 0)
        compute.setBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 1)
        compute.setTexture(page, index: 0)
        compute.dispatchThreads(MTLSize(width: width, height: height, depth: 1), threadsPerThreadgroup: MTLSize(width: 32, height: 16, depth: 1))
        compute.endEncoding()

        if let blit = buffer.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: page)
            blit.endEncoding()
        }
        guard let render = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        render.setRenderPipelineState(develop)
        render.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        render.setFragmentTexture(page, index: 0)
        render.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        render.endEncoding()
        finish(buffer)
        buffer.commit()
    }
}

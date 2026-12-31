import CoreGraphics
import Foundation
import Metal
import RealityKit

enum BookError: Error {
    case noGPU
    case textureNotBaked
}

/// Les images qui habillent une pièce, cuites une fois par `BookShader`.
struct BookSkin: @unchecked Sendable {
    let colour: CGImage
    let normal: CGImage
    let roughness: CGImage
    let metallic: CGImage

    private struct Settings {
        var width: UInt32
        var height: UInt32
        var worldWidth: Float
        var worldHeight: Float
        var seed: Float
        /// 0 : le dos ; 1 : le plat de dessus ; 2 : celui de dessous.
        var cover: Float
    }

    static func leather(_ artwork: CoverArtwork, world: SIMD2<Float>, seed: Float,
                        cover: Float = 0, baker: Baker) throws -> BookSkin {
        try baker.bake("leather", width: artwork.width, height: artwork.height,
                       world: world, seed: seed, cover: cover, inputs: [artwork.blind, artwork.gold])
    }

    static func gilt(width: Int, height: Int, world: SIMD2<Float>, baker: Baker) throws -> BookSkin {
        try baker.bake("gilt", width: width, height: height, world: world, seed: 5, cover: 0, inputs: [])
    }

    struct Baker {
        private let device: MTLDevice
        private let library: MTLLibrary
        private let queue: MTLCommandQueue

        init(device: MTLDevice) throws {
            guard let queue = device.makeCommandQueue() else { throw BookError.noGPU }
            self.device = device
            self.queue = queue
            library = try device.makeLibrary(source: BookShader.source, options: nil)
        }

        fileprivate func bake(_ name: String, width: Int, height: Int, world: SIMD2<Float>,
                              seed: Float, cover: Float, inputs: [[UInt8]]) throws -> BookSkin {
            let pixels = width * height
            var settings = Settings(width: UInt32(width), height: UInt32(height),
                                    worldWidth: world.x, worldHeight: world.y, seed: seed, cover: cover)
            guard let function = library.makeFunction(name: name),
                  let commands = queue.makeCommandBuffer(),
                  let encoder = commands.makeComputeCommandEncoder(),
                  let colour = device.makeBuffer(length: pixels * 4, options: .storageModeShared),
                  let normal = device.makeBuffer(length: pixels * 4, options: .storageModeShared),
                  let roughness = device.makeBuffer(length: pixels, options: .storageModeShared),
                  let metallic = device.makeBuffer(length: pixels, options: .storageModeShared)
            else { throw BookError.noGPU }

            let pipeline = try device.makeComputePipelineState(function: function)
            encoder.setComputePipelineState(pipeline)
            encoder.setBytes(&settings, length: MemoryLayout<Settings>.stride, index: 0)
            for (index, input) in inputs.enumerated() {
                guard let buffer = device.makeBuffer(bytes: input, length: input.count) else {
                    throw BookError.noGPU
                }
                encoder.setBuffer(buffer, offset: 0, index: index + 1)
            }
            for (index, buffer) in [colour, normal, roughness, metallic].enumerated() {
                encoder.setBuffer(buffer, offset: 0, index: index + 3)
            }
            let group = pipeline.threadExecutionWidth
            encoder.dispatchThreads(
                MTLSize(width: width, height: height, depth: 1),
                threadsPerThreadgroup: MTLSize(width: group,
                                               height: pipeline.maxTotalThreadsPerThreadgroup / group,
                                               depth: 1))
            encoder.endEncoding()
            commands.commit()
            commands.waitUntilCompleted()
            if let error = commands.error { throw error }

            func image(_ buffer: MTLBuffer, channels: Int, space: CFString) throws -> CGImage {
                let data = Data(bytes: buffer.contents(), count: pixels * channels)
                let alpha: CGImageAlphaInfo = channels == 4 ? .noneSkipLast : .none
                guard let space = CGColorSpace(name: space),
                      let provider = CGDataProvider(data: data as CFData),
                      let image = CGImage(width: width, height: height, bitsPerComponent: 8,
                                          bitsPerPixel: 8 * channels, bytesPerRow: width * channels,
                                          space: space, bitmapInfo: CGBitmapInfo(rawValue: alpha.rawValue),
                                          provider: provider, decode: nil,
                                          shouldInterpolate: false, intent: .defaultIntent)
                else { throw BookError.textureNotBaked }
                return image
            }
            return BookSkin(colour: try image(colour, channels: 4, space: CGColorSpace.sRGB),
                            normal: try image(normal, channels: 4, space: CGColorSpace.linearSRGB),
                            roughness: try image(roughness, channels: 1, space: CGColorSpace.linearGray),
                            metallic: try image(metallic, channels: 1, space: CGColorSpace.linearGray))
        }
    }

    @MainActor
    func material() async throws -> PhysicallyBasedMaterial {
        async let colour = TextureResource(image: colour, options: .init(semantic: .color))
        async let normal = TextureResource(image: normal, options: .init(semantic: .normal))
        async let roughness = TextureResource(image: roughness, options: .init(semantic: .raw))
        async let metallic = TextureResource(image: metallic, options: .init(semantic: .raw))
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(texture: Self.clamped(try await colour))
        material.normal = .init(texture: Self.clamped(try await normal))
        material.roughness = .init(scale: 1, texture: Self.clamped(try await roughness))
        material.metallic = .init(scale: 1, texture: Self.clamped(try await metallic))
        material.specular = .init(floatLiteral: 0.46)
        return material
    }

    @MainActor
    private static func clamped(_ resource: TextureResource) -> MaterialParameters.Texture {
        let sampler = MTLSamplerDescriptor()
        sampler.sAddressMode = .clampToEdge
        sampler.tAddressMode = .clampToEdge
        sampler.minFilter = .linear
        sampler.magFilter = .linear
        sampler.mipFilter = .linear
        sampler.maxAnisotropy = 8
        return .init(resource, sampler: .init(sampler))
    }
}

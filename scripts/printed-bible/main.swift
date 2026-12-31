// Dessine la Bible imprimée hors écran, avec les sources de l'app.
import CoreGraphics
import Foundation
import ImageIO
import Metal
import UniformTypeIdentifiers
import simd

let arguments = CommandLine.arguments
guard arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: render <output folder>\n".utf8))
    exit(2)
}
let output = URL(fileURLWithPath: arguments[1])

enum RenderError: Error { case noTexture, noImage }

@MainActor
func picture(_ studio: BookStudio, _ pose: BookStudio.Pose, width: Int, height: Int) async throws -> CGImage {
    guard let device = MTLCreateSystemDefaultDevice() else { throw RenderError.noTexture }
    let descriptor = MTLTextureDescriptor.texture2DDescriptor(
        pixelFormat: .bgra8Unorm_srgb, width: width, height: height, mipmapped: false)
    descriptor.usage = [.renderTarget, .shaderRead]
    descriptor.storageMode = .shared
    guard let texture = device.makeTexture(descriptor: descriptor) else { throw RenderError.noTexture }
    // Les premières images sortent avant que toutes les textures soient prêtes.
    for _ in 0..<6 {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            do {
                try studio.draw(pose, into: texture) { done.resume() }
            } catch {
                done.resume(throwing: error)
            }
        }
    }
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    texture.getBytes(&pixels, bytesPerRow: width * 4,
                     from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
    let layout = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
    guard let provider = CGDataProvider(data: Data(pixels) as CFData),
          let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                              bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGBitmapInfo(rawValue: layout), provider: provider,
                              decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    else { throw RenderError.noImage }
    return image
}

/// Posée sur le fond sombre de l'app, comme elle s'y verra.
func onNight(_ image: CGImage) throws -> CGImage {
    guard let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw RenderError.noImage }
    let whole = CGRect(x: 0, y: 0, width: image.width, height: image.height)
    context.setFillColor(red: 0.075, green: 0.072, blue: 0.082, alpha: 1)
    context.fill(whole)
    context.draw(image, in: whole)
    guard let flat = context.makeImage() else { throw RenderError.noImage }
    return flat
}

func save(_ image: CGImage, _ name: String) throws {
    let url = output.appendingPathComponent(name)
    guard let file = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw RenderError.noImage }
    CGImageDestinationAddImage(file, image, nil)
    guard CGImageDestinationFinalize(file) else { throw RenderError.noImage }
    print(url.path)
}

try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
let started = Date()
let studio = try await BookStudio()
print("modèle prêt en", String(format: "%.2f s", Date().timeIntervalSince(started)))
let views: [(String, simd_quatf)] = [
    ("1-face", BookMotion.home), ("2-dos", BookMotion.spine),
    ("3-gouttiere", BookMotion.foreEdge), ("4-arriere", BookMotion.back),
]
for (name, orientation) in views {
    let image = try await picture(studio, .init(orientation: orientation, aspect: 1), width: 1200, height: 1200)
    try save(try onNight(image), name + ".png")
}
// De tout près, pour juger les matières.
let close = try await picture(studio, .init(orientation: BookMotion.home, zoom: 2.7, aspect: 1),
                              width: 1200, height: 1200)
try save(try onNight(close), "5-detail.png")

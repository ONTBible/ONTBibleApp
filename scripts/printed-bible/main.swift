// Dessine la Bible imprimée hors écran, avec les sources de l'app.
import CoreGraphics
import Foundation
import ImageIO
import Metal
import UniformTypeIdentifiers
import simd

let arguments = CommandLine.arguments
let mode = arguments.count == 3 ? arguments[1] : "sides"
guard arguments.count == 2 || ["glyph", "event"].contains(mode) else {
    FileHandle.standardError.write(Data("usage: render <output folder> | glyph <file.png> | event <output folder>\n".utf8))
    exit(2)
}
let output = URL(fileURLWithPath: arguments[arguments.count - 1])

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

/// Le rectangle où quelque chose est dessiné, depuis le coin haut gauche.
func opaqueBox(_ image: CGImage) throws -> CGRect {
    guard let data = image.dataProvider?.data, let bytes = CFDataGetBytePtr(data) else { throw RenderError.noImage }
    var (left, top, right, bottom) = (image.width, image.height, 0, 0)
    for y in 0..<image.height {
        for x in 0..<image.width where bytes[y * image.bytesPerRow + x * 4 + 3] > 8 {
            left = min(left, x)
            right = max(right, x + 1)
            top = min(top, y)
            bottom = max(bottom, y + 1)
        }
    }
    guard right > left else { throw RenderError.noImage }
    return CGRect(x: left, y: top, width: right - left, height: bottom - top)
}

/// La Bible remplissant un carré transparent, pour servir d'icône.
@MainActor
func glyph(_ studio: BookStudio, side: Int) async throws -> CGImage {
    let large = try await picture(studio, .init(orientation: BookMotion.home, zoom: 1.2, aspect: 1),
                                  width: side * 6, height: side * 6)
    let box = try opaqueBox(large)
    let scale = CGFloat(side) * 0.96 / max(box.width, box.height)
    guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw RenderError.noImage }
    context.interpolationQuality = .high
    let half = CGFloat(side) / 2
    context.draw(large, in: CGRect(x: half - box.midX * scale,
                                   y: half - (CGFloat(large.height) - box.midY) * scale,
                                   width: CGFloat(large.width) * scale, height: CGFloat(large.height) * scale))
    guard let small = context.makeImage() else { throw RenderError.noImage }
    return small
}

/// L'événement de l'App Store : la Bible sur la nuit de l'ouverture, plus haut
/// que le milieu — Apple écrit le titre en bas de l'image. Apple refuse la
/// transparence, donc le contexte n'en a pas.
@MainActor
func eventPicture(_ studio: BookStudio, width: Int, height: Int, bookHeight: CGFloat, centreY: CGFloat) async throws -> CGImage {
    let large = try await picture(studio, .init(orientation: BookMotion.home, zoom: 1.2, aspect: 1),
                                  width: 2400, height: 2400)
    let box = try opaqueBox(large)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { throw RenderError.noImage }
    context.interpolationQuality = .high
    let centre = CGPoint(x: CGFloat(width) / 2, y: CGFloat(height) * (1 - centreY))
    // `NuitDeLOuverture` #0B0406, puis le bordeaux des captures.
    func colour(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(colorSpace: space, components: [red / 255, green / 255, blue / 255, alpha])!
    }
    func glow(_ colours: [CGColor], _ stops: [CGFloat], at point: CGPoint, radius: CGFloat) {
        let gradient = CGGradient(colorsSpace: space, colors: colours as CFArray, locations: stops)!
        context.drawRadialGradient(gradient, startCenter: point, startRadius: 0, endCenter: point, endRadius: radius,
                                   options: .drawsAfterEndLocation)
    }
    glow([colour(92, 36, 50), colour(48, 17, 26), colour(11, 4, 6)], [0, 0.45, 1],
         at: centre, radius: bookHeight * 1.25)

    let scale = bookHeight / box.height
    // L'ombre au pied du livre.
    context.saveGState()
    context.translateBy(x: centre.x, y: centre.y - bookHeight * 0.47)
    context.scaleBy(x: 1, y: 0.16)
    glow([colour(0, 0, 0, 0.75), colour(0, 0, 0, 0)], [0, 1], at: .zero, radius: box.width * scale * 0.62)
    context.restoreGState()

    context.draw(large, in: CGRect(x: centre.x - box.midX * scale,
                                   y: centre.y - (CGFloat(large.height) - box.midY) * scale,
                                   width: CGFloat(large.width) * scale, height: CGFloat(large.height) * scale))
    guard let image = context.makeImage() else { throw RenderError.noImage }
    return image
}

func save(_ image: CGImage, to url: URL) throws {
    guard let file = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw RenderError.noImage }
    CGImageDestinationAddImage(file, image, nil)
    guard CGImageDestinationFinalize(file) else { throw RenderError.noImage }
    print(url.path)
}

let folder = mode == "glyph" ? output.deletingLastPathComponent() : output
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
let started = Date()
let studio = try await BookStudio()
print("modèle prêt en", String(format: "%.2f s", Date().timeIntervalSince(started)))
switch mode {
case "glyph":
    try save(try await glyph(studio, side: 240), to: output)
    exit(0)
case "event":
    try save(try await eventPicture(studio, width: 1920, height: 1080, bookHeight: 700, centreY: 0.42),
             to: output.appendingPathComponent("carte.png"))
    try save(try await eventPicture(studio, width: 1080, height: 1920, bookHeight: 900, centreY: 0.39),
             to: output.appendingPathComponent("detail.png"))
    exit(0)
default:
    break
}
let views: [(String, simd_quatf)] = [
    ("1-face", BookMotion.home), ("2-dos", BookMotion.spine),
    ("3-gouttiere", BookMotion.foreEdge), ("4-arriere", BookMotion.back),
]
for (name, orientation) in views {
    let image = try await picture(studio, .init(orientation: orientation, aspect: 1), width: 1200, height: 1200)
    try save(try onNight(image), to: output.appendingPathComponent(name + ".png"))
}
// De tout près, pour juger les matières.
let close = try await picture(studio, .init(orientation: BookMotion.home, zoom: 2.7, aspect: 1),
                              width: 1200, height: 1200)
try save(try onNight(close), to: output.appendingPathComponent("5-detail.png"))

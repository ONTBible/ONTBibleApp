import CoreGraphics
import Foundation
import simd

/// Le studio : de grandes fenêtres douces dans une pièce sombre et chaude.
/// L'or n'a pas de couleur propre, il ne montre que ce qu'il reflète — d'où la
/// fenêtre de droite, qui allume la gouttière.
enum BookLight {
    static let sun: Float = 2100
    static let exposure: Float = -0.25

    private struct Lamp {
        var direction: SIMD3<Float>
        /// Cosinus de la demi-largeur, puis la douceur du bord.
        var reach: Float
        var softness: Float
        var colour: SIMD3<Float>
    }

    /// Les bits d'un flottant sur 16 bits. `Float16` n'existe pas sur les Mac
    /// Intel, que l'app sert encore. Vaut de 2⁻¹⁴ à 65 504 : la lumière y tient.
    private static func halfFloatBits(_ value: Float) -> UInt16 {
        let exponentShift: UInt32 = (127 - 15) << 23
        let rounding: UInt32 = 1 << 12
        return UInt16((value.bitPattern - exponentShift + rounding) >> 13)
    }

    static func surroundings(width: Int = 512) throws -> CGImage {
        let height = width / 2
        let lamps = [
            Lamp(direction: simd_normalize([-0.85, 0.45, 0.65]), reach: 0.90, softness: 0.09,
                 colour: [9, 8.6, 8.0]),
            Lamp(direction: simd_normalize([0.80, 0.20, 0.55]), reach: 0.86, softness: 0.14,
                 colour: [4.6, 3.9, 2.9]),
            Lamp(direction: simd_normalize([0.0, 1.0, 0.15]), reach: 0.82, softness: 0.20,
                 colour: [3.0, 2.8, 2.5]),
            Lamp(direction: simd_normalize([0.95, 0.15, -0.45]), reach: 0.90, softness: 0.08,
                 colour: [5.0, 4.0, 2.8]),
            Lamp(direction: simd_normalize([-0.45, 0.25, -0.85]), reach: 0.91, softness: 0.08,
                 colour: [3.4, 3.1, 2.8]),
        ]
        var pixels = [UInt16](repeating: halfFloatBits(1), count: width * height * 4)
        for row in 0..<height {
            let polar = (Float(row) + 0.5) / Float(height) * .pi
            for column in 0..<width {
                let around = (Float(column) + 0.5) / Float(width) * 2 * .pi
                // La colonne du milieu regarde vers -Z.
                let direction = SIMD3<Float>(-sin(polar) * sin(around), cos(polar), sin(polar) * cos(around))
                let up = direction.y * 0.5 + 0.5
                var light = simd_mix(SIMD3<Float>(0.26, 0.18, 0.18), SIMD3<Float>(0.40, 0.39, 0.42), [up, up, up])
                for lamp in lamps {
                    let edge = (simd_dot(direction, lamp.direction) - lamp.reach) / lamp.softness
                    let share = min(max(edge + 0.5, 0), 1)
                    light += lamp.colour * share * share * (3 - 2 * share)
                }
                let at = (row * width + column) * 4
                pixels[at] = halfFloatBits(light.x)
                pixels[at + 1] = halfFloatBits(light.y)
                pixels[at + 2] = halfFloatBits(light.z)
            }
        }
        let data = pixels.withUnsafeBytes { Data($0) }
        let layout = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue)
            .union(.floatComponents).union(.byteOrder16Little)
        guard let space = CGColorSpace(name: CGColorSpace.extendedLinearSRGB),
              let provider = CGDataProvider(data: data as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 16,
                                  bitsPerPixel: 64, bytesPerRow: width * 8, space: space,
                                  bitmapInfo: layout, provider: provider, decode: nil,
                                  shouldInterpolate: true, intent: .defaultIntent)
        else { throw BookError.textureNotBaked }
        return image
    }
}

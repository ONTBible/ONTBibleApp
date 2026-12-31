import CoreGraphics
import Foundation

/// Ce que le fer marque dans le cuir, dessiné à plat : en creux sans couleur
/// (`blind`), ou à la feuille d'or (`gold`). Un octet par point, ligne du haut
/// en premier.
struct CoverArtwork: Sendable {
    let width: Int
    let height: Int
    let blind: [UInt8]
    let gold: [UInt8]

    /// La face : la montagne frappée à froid, ton sur ton comme le rameau de
    /// la bible de référence, à sa place, et la rainure de la charnière.
    static func front(width: Int, height: Int) throws -> CoverArtwork {
        try draw(width: width, height: height, blind: { context, size in
            // Même surface que le rameau de la référence, à 38 % du haut.
            let mark = size.width * 0.22
            let tall = mark * MountainMark.size.height / MountainMark.size.width
            context.addPath(MountainMark.path(in: CGRect(
                x: size.width * 0.52 - mark / 2, y: size.height * 0.615 - tall / 2,
                width: mark, height: tall)))
            // Le trait fin de la marque, épaissi pour que le fer le prenne.
            context.setStrokeColor(gray: 1, alpha: 1)
            context.setLineWidth(size.width * 0.0032)
            context.setLineJoin(.round)
            context.drawPath(using: .fillStroke)
            hinge(at: 0.050, in: context, size: size)
        }, gold: { _, _ in })
    }

    /// La contre-marque du plat arrière : la charnière seule.
    static func back(width: Int, height: Int) throws -> CoverArtwork {
        try draw(width: width, height: height, blind: { context, size in
            hinge(at: 0.932, in: context, size: size)
        }, gold: { _, _ in })
    }

    /// La rainure où le plat s'ouvre : deux fois moins profonde que la frappe.
    private static func hinge(at place: CGFloat, in context: CGContext, size: CGSize) {
        context.setFillColor(gray: 0.45, alpha: 1)
        context.fill(CGRect(x: size.width * place, y: 0, width: size.width * 0.018, height: size.height))
    }

    /// Le dos : la montagne à l'or, des filets le long des nerfs, sans titre.
    /// `across` et `tall` sont les dimensions réelles du dos, pour que la
    /// montagne n'y soit pas étirée.
    static func spine(width: Int, height: Int, across: CGFloat, tall: CGFloat) throws -> CoverArtwork {
        try draw(width: width, height: height, blind: { _, _ in }, gold: { context, size in
            // On dessine dans les proportions du dos, puis on l'étale sur l'image.
            let unit = size.height / tall
            context.scaleBy(x: size.width / (across * unit), y: 1)
            let wide = across * unit
            let bands = BookShape.spineBands.map(CGFloat.init)
            for band in bands {
                for side in [-1.0, 1.0] {
                    context.fill(CGRect(x: wide * 0.08, y: (band + side * 0.022) * size.height,
                                        width: wide * 0.84, height: size.height * 0.0028))
                }
            }
            let mark = wide * 0.34
            context.addPath(MountainMark.path(in: CGRect(
                x: wide / 2 - mark / 2, y: size.height * 0.106,
                width: mark, height: mark * MountainMark.size.height / MountainMark.size.width)))
            context.fillPath()
        })
    }

    private static func draw(width: Int, height: Int,
                             blind: (CGContext, CGSize) -> Void,
                             gold: (CGContext, CGSize) -> Void) throws -> CoverArtwork {
        func mask(_ paint: (CGContext, CGSize) -> Void) throws -> [UInt8] {
            var pixels = [UInt8](repeating: 0, count: width * height)
            try pixels.withUnsafeMutableBytes { buffer in
                guard let context = CGContext(data: buffer.baseAddress, width: width, height: height,
                                              bitsPerComponent: 8, bytesPerRow: width,
                                              space: CGColorSpaceCreateDeviceGray(),
                                              bitmapInfo: CGImageAlphaInfo.none.rawValue)
                else { throw BookError.textureNotBaked }
                context.setFillColor(gray: 1, alpha: 1)
                paint(context, CGSize(width: width, height: height))
            }
            return pixels
        }
        return CoverArtwork(width: width, height: height, blind: try mask(blind), gold: try mask(gold))
    }
}

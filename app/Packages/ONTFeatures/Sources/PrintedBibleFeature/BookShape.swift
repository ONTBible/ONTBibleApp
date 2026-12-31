import Foundation
import simd

/// Les cotes de la Bible imprimée, en unités du modèle : 1 = 10 cm.
///
/// La largeur et la hauteur viennent de la bible de référence donnée par
/// l'auteur (19,9 × 21,6 cm). L'épaisseur, non : la référence fait 3,5 cm,
/// et le texte de l'ONT est bien plus long — Bereshit 1 porte avec ses gloses
/// environ huit fois le texte d'une Genèse 1.
struct BookShape: Sendable {
    var width: Float = 1.99
    var height: Float = 2.16
    var thickness: Float = 1.10
    /// Épaisseur d'un plat.
    var board: Float = 0.055
    /// Ce dont les plats dépassent du bloc des pages.
    var overhang: Float = 0.055
    var cornerRadius: Float = 0.12
    /// Arrondi du dos, vers l'extérieur.
    var spineBulge: Float = 0.17
    /// Gouttière : le creux de la tranche de devant.
    var foreEdgeHollow: Float = 0.075

    var pageThickness: Float { thickness - 2 * board }
    var ribbonLength: Float { 0.56 }

    /// La section du dos, `(x, z)`, à `angle` : 0 au plat de dessous, π à
    /// celui de dessus.
    func spineSection(_ angle: Float) -> SIMD2<Float> {
        let swell = pow(max(sin(angle), 0), 0.62)
        return [-width / 2 - spineBulge * swell, -(thickness / 2) * cos(angle)]
    }

    /// La longueur du dos d'un plat à l'autre, et l'angle de points espacés
    /// **également le long de cette longueur**. Sans cela, ce qui est marqué
    /// au milieu du dos s'élargit d'un tiers.
    var spineArc: (length: Float, angles: [Float]) {
        let steps = 512
        var lengths: [Float] = [0]
        for step in 1...steps {
            let here = spineSection(Float(step) / Float(steps) * .pi)
            let before = spineSection(Float(step - 1) / Float(steps) * .pi)
            lengths.append(lengths[step - 1] + simd_length(here - before))
        }
        let total = lengths[steps]
        var step = 1
        let angles = (0...steps).map { share -> Float in
            let target = total * Float(share) / Float(steps)
            while step < steps && lengths[step] < target { step += 1 }
            let span = lengths[step] - lengths[step - 1]
            let within = span > 0 ? min(max((target - lengths[step - 1]) / span, 0), 1) : 0
            return (Float(step - 1) + within) / Float(steps) * .pi
        }
        return (total, angles)
    }

    /// Hauteurs des nerfs du dos, en part de la hauteur depuis le bas.
    static let spineBands: [Float] = [0.075, 0.235, 0.585, 0.805, 0.925]
}

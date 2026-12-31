import Foundation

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

    /// Hauteurs des nerfs du dos, en part de la hauteur depuis le bas.
    static let spineBands: [Float] = [0.075, 0.235, 0.585, 0.805, 0.925]
}

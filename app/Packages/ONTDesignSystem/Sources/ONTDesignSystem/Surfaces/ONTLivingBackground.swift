import SwiftUI

/// Un fond vivant : des taches de bordeaux, de vin et de braise qui dérivent
/// lentement et se fondent les unes dans les autres.
///
/// Demande de Gloire, 16 décembre 2026, d'après la pochette animée d'une liste
/// d'Apple Music : « je veux la même pour le fond du verset du jour, en
/// mélange vivant dans ma DA ».
///
/// ## Pourquoi un `MeshGradient`
///
/// Une grille de 3 × 3 points colorés, dont SwiftUI interpole les couleurs.
/// Les quatre coins restent fixes ; les milieux de bord glissent le long de
/// leur bord, et le centre se promène. Les taches changent donc de forme sans
/// jamais laisser apparaître un bord vide — ce qu'un empilement de cercles
/// flous, l'autre façon de faire, ne garantit pas.
///
/// ## Pourquoi pas d'or dans le fond
///
/// La pochette d'Apple Music s'illumine de jaune. Ici, le verset est écrit
/// **en or** : une tache dorée l'avalerait. Chaque couleur de `palette` garde
/// donc l'or au-dessus du seuil AA (4,5:1) — la plus claire, la braise, est à
/// 5,4 —, et l'interpolation ne crée jamais une couleur plus claire que les
/// points qu'elle relie. `ThemeContrastTests` le vérifie.
public struct ONTLivingBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init() {}

    /// Du plus sombre au plus chaud. Chaque couleur, avec son contraste sur
    /// l'or de la marque (#CDBE83) :
    public static let palette: [Color] = [night, aubergine, ONTColors.burgundy, wine, ember]

    /// #18090D — la nuit du site. 10,4:1.
    static let night = Color(red: 0.094, green: 0.035, blue: 0.051)
    /// #3A1630. 8,4:1.
    static let aubergine = Color(red: 0.227, green: 0.086, blue: 0.188)
    /// #5A2232. 6,6:1.
    static let wine = Color(red: 0.353, green: 0.133, blue: 0.196)
    /// #6E2E2A — la plus chaude, et la plus claire. 5,4:1.
    static let ember = Color(red: 0.431, green: 0.180, blue: 0.165)

    public var body: some View {
        if #available(iOS 18.0, macOS 15.0, *) {
            // `paused` : avec « Réduire les animations », le fond se fige sur
            // une image — le mélange reste, le mouvement part.
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { context in
                MeshGradient(
                    width: 3,
                    height: 3,
                    points: Self.points(at: context.date.timeIntervalSinceReferenceDate),
                    colors: Self.colors,
                    smoothsColors: true
                )
            }
        } else {
            ONTColors.burgundy
        }
    }

    /// Les neuf couleurs, ligne par ligne. La braise au centre et le vin en
    /// bas : la chaleur monte du milieu, comme sur la pochette, et les coins
    /// restent sombres pour tenir les bords de la carte.
    static let colors: [Color] = [
        night, ONTColors.burgundy, aubergine,
        wine, ember, ONTColors.burgundy,
        aubergine, wine, night,
    ]

    /// La grille à l'instant `t`, en secondes.
    ///
    /// Des périodes de 8 à 13 secondes, toutes différentes : leurs rapports ne
    /// sont pas simples, donc le dessin ne repasse jamais visiblement par la
    /// même forme. Un premier réglage, à 11–19 s et ±0,15, bougeait si peu
    /// qu'à côté de la pochette d'Apple Music la carte semblait figée.
    ///
    /// Les amplitudes restent sous 0,25 : un milieu de bord ne dépasse jamais
    /// le quart de sa course, et le centre ne rejoint jamais un bord — au-delà,
    /// des points se croisent et le maillage se plie.
    static func points(at t: TimeInterval) -> [SIMD2<Float>] {
        func wave(_ period: Double, _ phase: Double) -> Float {
            Float(sin(t * 2 * .pi / period + phase))
        }
        return [
            [0, 0], [0.5 + 0.24 * wave(9, 0), 0], [1, 0],
            [0, 0.5 + 0.22 * wave(11, 1.3)],
            [0.5 + 0.22 * wave(13, 0.7), 0.5 + 0.2 * wave(8, 2.1)],
            [1, 0.5 + 0.22 * wave(10, 3.4)],
            [0, 1], [0.5 + 0.24 * wave(12, 4.2), 1], [1, 1],
        ]
    }
}

import SwiftUI

/// Un fond vivant : de grandes taches de braise, de vin et d'aubergine qui
/// traversent la carte et se fondent les unes dans les autres.
///
/// Demande de Gloire, 16 décembre 2026, d'après la pochette animée d'une liste
/// d'Apple Music : « je veux la même pour le fond du verset du jour, en
/// mélange vivant dans ma DA ».
///
/// ## Calé sur une mesure, pas à l'œil
///
/// Une première version déplaçait les points d'un `MeshGradient`. Gloire :
/// « bouge pas assez comparé à ici ». Mesuré image par image à 60 i/s, sur sa
/// vidéo et sur la carte filmée :
///
/// | | pochette | `MeshGradient` |
/// |---|---|---|
/// | trajet du centre lumineux | 0,40 largeur/s | 0,013 largeur/s |
/// | étendue parcourue | 60 % de la largeur | 5 % |
///
/// Un maillage ne peut pas balayer 60 % de sa largeur : ses points se
/// croiseraient. La pochette fait autre chose — de grandes taches floues qui
/// traversent l'image —, et c'est ce que fait ce fond.
///
/// ## Pourquoi pas d'or dans le fond
///
/// La pochette d'Apple Music s'illumine de jaune. Ici, le verset est écrit
/// **en or** : une tache dorée l'avalerait. Chaque couleur de `palette` garde
/// donc l'or au-dessus du seuil AA (4,5:1) — la plus claire, la braise, est à
/// 5,4 —, et les taches sont opaques : leur mélange par le flou n'est jamais
/// plus clair que la plus claire d'entre elles. `ThemeContrastTests` le
/// vérifie.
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

    /// Une tache : sa couleur, son diamètre (en largeur de carte) et sa course.
    struct Blob {
        let color: Color
        let diameter: CGFloat
        /// Le rayon de sa course, en largeur et en hauteur de carte.
        let reach: CGSize
        /// Les périodes de sa course, en secondes, sur chaque axe.
        let periods: (x: Double, y: Double)
        let phase: Double

        func center(at t: TimeInterval) -> CGPoint {
            CGPoint(
                x: 0.5 + reach.width * cos(t * 2 * .pi / periods.x + phase),
                y: 0.5 + reach.height * sin(t * 2 * .pi / periods.y + phase * 1.7))
        }
    }

    /// Quatre taches, des périodes de 3,7 à 5,1 s toutes différentes : le
    /// dessin ne repasse jamais visiblement par la même forme. Courses de
    /// ±0,38, taches plus petites que la carte, sur un fond de nuit, pour que
    /// la braise se détache au lieu de se fondre en un lavis uni.
    ///
    /// **30 % moins vite que la pochette.** Calées d'abord sur elle (0,58
    /// largeur/s, 2,6 à 3,6 s), puis ralenties à la demande de Gloire, la
    /// carte en main : « baisse un peu la vitesse ». Périodes × 1/0,7, courses
    /// inchangées : environ 0,40 largeur/s.
    static let blobs: [Blob] = [
        Blob(color: ember, diameter: 0.7, reach: CGSize(width: 0.38, height: 0.34),
             periods: (4.1, 4.9), phase: 0),
        Blob(color: wine, diameter: 0.75, reach: CGSize(width: 0.36, height: 0.38),
             periods: (5.1, 3.9), phase: 2.1),
        Blob(color: aubergine, diameter: 0.65, reach: CGSize(width: 0.38, height: 0.32),
             periods: (3.7, 5.0), phase: 4.0),
        Blob(color: ember, diameter: 0.55, reach: CGSize(width: 0.34, height: 0.38),
             periods: (4.6, 4.3), phase: 5.3),
    ]

    public var body: some View {
        GeometryReader { geometry in
            // `paused` : avec « Réduire les animations », le fond se fige sur
            // une image — le mélange reste, le mouvement part.
            TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: reduceMotion)) { context in
                canvas(size: geometry.size, at: context.date.timeIntervalSinceReferenceDate)
            }
        }
    }

    /// Les taches sur la nuit, sous un flou.
    ///
    /// Le dessin déborde de la carte d'un flou de chaque côté, puis la carte
    /// le rogne : sans débord, le flou ferait entrer du vide par les bords, et
    /// la carte s'éclaircirait en un liseré pâle.
    private func canvas(size: CGSize, at t: TimeInterval) -> some View {
        let width = max(size.width, 1)
        let blur = width * 0.13
        return ZStack {
            Self.night
            ForEach(Self.blobs.indices, id: \.self) { index in
                let blob = Self.blobs[index]
                let center = blob.center(at: t)
                Circle()
                    .fill(blob.color)
                    .frame(width: width * blob.diameter, height: width * blob.diameter)
                    .position(x: center.x * size.width + blur, y: center.y * size.height + blur)
            }
        }
        .frame(width: size.width + 2 * blur, height: size.height + 2 * blur)
        .blur(radius: blur)
        .drawingGroup()
        .frame(width: size.width, height: size.height)
        .clipped()
    }
}

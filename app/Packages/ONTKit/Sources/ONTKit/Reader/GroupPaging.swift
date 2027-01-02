import Foundation

/// **Une page qui se pose, à tout instant connue.**
///
/// Un ressort sans rebond, calculé et non confié au système : on sait à chaque
/// image où en est la page et à quelle vitesse elle va, donc le doigt peut la
/// rattraper en plein vol, et elle repart de là avec son élan. Une animation de
/// SwiftUI, elle, est déjà arrivée aux yeux du code dès qu'elle commence.
public struct PageSpring: Sendable, Equatable {
    public let target: Double
    private let gap: Double
    private let pull: Double
    private let stiffness: Double

    /// `duration` : le temps au bout duquel l'œil la voit posée — la même
    /// mesure que `Animation.spring(duration:bounce: 0)`.
    public init(from position: Double, velocity: Double, to target: Double, duration: Double) {
        self.target = target
        stiffness = 2 * .pi / max(duration, 0.01)
        gap = position - target
        pull = velocity + stiffness * gap
    }

    public func position(after time: Double) -> Double {
        target + (gap + pull * time) * exp(-stiffness * time)
    }

    public func velocity(after time: Double) -> Double {
        (pull - stiffness * (gap + pull * time)) * exp(-stiffness * time)
    }

    /// Posée : ni l'écart ni la vitesse ne se voient plus — un tiers de point
    /// sur la largeur d'un iPhone.
    public func isAtRest(after time: Double) -> Bool {
        abs(position(after: time) - target) < 0.0008 && abs(velocity(after: time)) < 0.01
    }
}

/// **Où se pose la page qu'on lâche**, parmi les groupes rangés côte à côte.
/// Les positions sont des rangs : 2,4, c'est 40 % du chemin entre 2 et 3.
public enum GroupPaging {
    /// Au-delà, le geste est un lancer : il emporte la page même courte.
    /// Environ 280 points par seconde sur un iPhone.
    static let flick: Double = 0.7
    /// Ce que l'élan ajoute au geste avant de juger une création.
    static let carry: Double = 0.2

    /// **Le cran du groupe neuf** : passé 80 % du chemin, il est attiré et
    /// vient de lui-même ; au retour, il ne lâche qu'un rien plus bas, pour
    /// ne pas trembler à la limite. Mesuré sur les allers-retours de Safari filmés
    /// par Gloire (1/01/27) : 0,80 à 0,82 trois fois de suite.
    static let catchingPull = 0.8
    static let lettingGoPull = 0.77

    /// `pull` : 0, le dernier groupe couvre tout ; 1, il est parti.
    public static func isAttracted(at pull: Double, already: Bool) -> Bool {
        pull >= (already ? lettingGoPull : catchingPull)
    }

    /// - Parameters:
    ///   - heading: le rang où la page était, ou allait, quand le doigt l'a
    ///     prise. Deux lancers rapprochés avancent donc de deux groupes.
    ///   - velocity: en pages par seconde, positive vers la suite.
    ///   - isAttracted: le groupe neuf est déjà venu sous le doigt : le lâcher
    ///     le garde.
    ///   - canCreate: tirer après le dernier groupe en crée un ; le rang rendu
    ///     est alors `count`.
    public static func landing(
        heading: Int, position: Double, velocity: Double, count: Int, isAttracted: Bool = false, canCreate: Bool
    ) -> Int {
        let last = max(0, count - 1)
        // Ce qu'on voit décide : attiré, le groupe naît. Un lancer peut aussi
        // l'emporter jusqu'au cran, s'il l'a déjà bien découvert.
        if canCreate, position > Double(last) {
            guard velocity > -flick else { return last }
            let pull = position - Double(last)
            let isThrownThere = pull >= 0.3 && pull + velocity * carry >= catchingPull
            return isAttracted || isThrownThere ? last + 1 : last
        }
        let chosen: Int
        if velocity > flick {
            chosen = max(heading + 1, Int(position.rounded(.up)))
        } else if velocity < -flick {
            chosen = min(heading - 1, Int(position.rounded(.down)))
        } else {
            chosen = Int(position.rounded())
        }
        return min(max(chosen, 0), last)
    }

    /// Au-delà du premier groupe, la page freine au lieu de fuir.
    public static func resisted(_ position: Double) -> Double {
        position < 0 ? position * 0.3 : position
    }
}

import SwiftUI

/// Ce que la liseuse sait de l'endroit où le lecteur en est.
///
/// ## Pourquoi une classe, et pourquoi elle n'est pas observable
///
/// Elle est écrite à chaque verset qui entre ou sort de l'écran, c'est-à-dire
/// des dizaines de fois par seconde pendant un défilement. Observable, elle
/// redéclencherait le corps de la liseuse à chaque fois — pour un
/// renseignement dont l'affichage n'a aucun besoin. C'est une ardoise, pas un
/// état de vue.
///
/// ## Le défaut qu'elle corrige
///
/// La position était écrite **directement** au modèle, sur changement de
/// visibilité. Or la visibilité change aussi quand la vue arrive et quand elle
/// part : pendant qu'une unité se retire, sa liste se défait et les lignes du
/// haut se signalent visibles une dernière fois. La position enregistrée
/// redevenait « verset 1 », et le défaut ne se voyait qu'à la visite suivante —
/// la première marchait, la seconde ramenait en haut du chapitre.
///
/// Relevé sur l'appareil, dans `lecteur.json` : `"verse": 1` après une lecture
/// qui s'était arrêtée bien plus bas.
///
/// Deux gardes s'y sont succédé et n'ont pas tenu : éteindre le suivi pendant
/// la restauration, puis l'éteindre aussi à la disparition. Toutes deux
/// supposaient de connaître l'**ordre** dans lequel SwiftUI émet ses
/// événements. On ne le connaît pas, et il n'est pas garanti.
///
/// ## Le signal qu'on écoute désormais
///
/// Non plus « une ligne est apparue », mais « le lecteur a fait défiler, et il
/// s'est arrêté ». Une apparition ni une disparition ne produisent ce
/// signal-là : le défaut disparaît sans qu'on ait à deviner un ordre.
@MainActor
final class SuiviDeLecture {
    /// Les versets dont une ligne au moins est à l'écran.
    private var visibles: Set<Int> = []
    var page = VisiblePage()
    /// Le cadre de chaque verset déjà monté, dans la page entière — de chaque
    /// paragraphe, dans une introduction. Il ne bouge pas quand on défile.
    var frames: [Int: CGRect] = [:]
    /// Vrai dès que le doigt a touché la page.
    private var aDefile = false

    func entre(_ verset: Int) { visibles.insert(verset) }
    func sort(_ verset: Int) { visibles.remove(verset) }
    func defile() { aDefile = true }

    enum Place: Equatable {
        /// Le début de la page, son titre compris.
        case top
        case verse(Int, depth: Double)
    }

    /// La place à retenir — `nil` tant que le lecteur n'a rien fait défiler.
    ///
    /// **Le verset du milieu de l'écran**, et non celui du haut (Gloire,
    /// 1/01/27, #1277) : c'est là qu'on lit. Avec l'endroit exact où ce milieu
    /// y tombe, la page se rouvre comme on l'a laissée.
    ///
    /// Ouvrir une unité, la lire sans bouger et la quitter ne déplace donc pas
    /// la position : elle reste là où la restauration l'avait posée, ce qui est
    /// exactement ce qu'on veut.
    func aRetenir() -> Place? {
        guard aDefile else { return nil }
        guard page.top > 1 else { return .top }
        let middle = page.top + page.middle
        let nearest = visibles.compactMap { n in frames[n].map { (n: n, frame: $0) } }
            .min { distance(from: middle, to: $0.frame) < distance(from: middle, to: $1.frame) }
        guard let nearest, nearest.frame.height > 0 else { return nil }
        let depth = (middle - nearest.frame.minY) / nearest.frame.height
        return .verse(nearest.n, depth: Double(min(max(depth, 0), 1)))
    }

    private func distance(from line: CGFloat, to frame: CGRect) -> CGFloat {
        max(frame.minY - line, line - frame.maxY, 0)
    }

    /// À l'ouverture d'une autre unité.
    func recommence() {
        visibles.removeAll()
        aDefile = false
    }
}

private struct SuiviDeLectureKey: @preconcurrency EnvironmentKey {
    @MainActor static let defaultValue = SuiviDeLecture()
}

extension EnvironmentValues {
    /// L'ardoise du suivi de lecture.
    ///
    /// Passée par l'environnement pour n'avoir pas à la faire traverser cinq
    /// signatures de vues qui n'en font rien d'autre que la transmettre. Elle
    /// n'est pas observable, donc la lire ne crée aucune dépendance.
    var ontSuivi: SuiviDeLecture {
        get { self[SuiviDeLectureKey.self] }
        set { self[SuiviDeLectureKey.self] = newValue }
    }
}

/// Ce que la page montre, relevé pendant qu'elle défile.
struct VisiblePage: Equatable {
    /// La hauteur visible, entre la barre du haut et celle des onglets.
    var height: CGFloat = 0
    /// Ce que couvre la barre du haut.
    var topInset: CGFloat = 0
    /// Ce qui a déjà défilé sous la barre du haut.
    var top: CGFloat = 0
    /// Le milieu de ce qu'on lit, depuis la barre du haut. Compté sur l'écran
    /// entier, et non sur `height` : la photo d'une carte n'a pas la barre
    /// d'onglets, et doit tomber au même endroit.
    var middle: CGFloat = 0
    /// Ce qu'il reste à défiler avant la fin.
    var distanceToEnd: CGFloat = .infinity
}

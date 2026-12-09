import SwiftUI

#if os(macOS)
    import AppKit
#endif

/// Revenir en arrière d'un balayage à deux doigts, sur le trackpad.
///
/// # Ce que macOS ne donne pas
///
/// Sur iOS, `NavigationStack` pose elle-même le geste de retour : on tire
/// depuis le bord gauche et l'écran précédent revient. Personne n'a à le
/// demander, et personne ne peut l'oublier.
///
/// Sur macOS, **rien**. `NavigationSplitView` et `NavigationStack` n'écoutent
/// aucun balayage, et le seul retour est le chevron de la barre. Safari,
/// Finder et Aperçu le font tous, par un chemin qui leur est propre —
/// `allowsBackForwardNavigationGestures` pour une `WKWebView`, un geste maison
/// ailleurs.
///
/// Demandé par l'auteur le 9 décembre 2026 : *« ajoute les swipe pour naviguer,
/// faire back dans la vue précédente, les swipe avec le trackpad »*.
///
/// # Pourquoi `scrollWheel` et non un `DragGesture`
///
/// Un balayage à deux doigts sur un trackpad **n'est pas un glisser**. macOS
/// l'envoie comme un événement de défilement — `NSEvent.EventType.scrollWheel`
/// — avec `hasPreciseScrollingDeltas` vrai et une `phase` qui dit où en est le
/// geste.
///
/// Un `DragGesture` ne le voit donc jamais : il attend un clic maintenu, que
/// deux doigts posés ne produisent pas.
///
/// > ==Le même mouvement du doigt n'est pas le même événement selon la
/// > surface.== Sur une dalle tactile c'est un glisser ; sur un trackpad c'est
/// > un défilement, parce que le curseur, lui, n'a pas bougé.
///
/// # Ce qui déclenche, et ce qui ne déclenche pas
///
/// | | |
/// |---|---|
/// | balayage **vers la droite**, horizontal, franc | retour |
/// | balayage vers la gauche | rien — « avancer » n'a pas de sens dans une pile |
/// | défilement vertical d'une liste | rien — `abs(y)` domine |
/// | petits mouvements de défilement | rien — sous le seuil |
///
/// Le seuil cumule les deltas d'une même phase plutôt que de relever un
/// instant : un balayage franc fait plusieurs dizaines d'événements, et juger
/// sur le premier déclencherait au moindre frôlement.
public struct ONTRetourAuBalayage: ViewModifier {
    /// Comment la présentation veut être refermée.
    ///
    /// ## Pourquoi `dismiss` ne suffit pas
    ///
    /// `dismiss` parle à ce que **SwiftUI** a poussé. Dès qu'une pile est
    /// tenue par l'app — une feuille du Mac, `ONTPileAnimee` depuis PR #422 —
    /// il n'a personne à qui parler et reste muet.
    ///
    /// Signalé par la session macOS le 9 décembre 2026 : sa pile animée a
    /// remplacé la `NavigationStack` de l'onglet Vous, et mon balayage a cessé
    /// de refermer quoi que ce soit. Elle l'a dit **au lieu de me laisser le
    /// découvrir le lendemain** — le geste compilait toujours, et seul l'essai
    /// à la main l'aurait montré.
    ///
    /// > ==Un geste qui s'adresse au système cesse de fonctionner le jour où
    /// > l'app prend le relais, sans qu'une seule ligne de ce geste change.==
    ///
    /// C'est la convention du dépôt, et `ChapterView:2030` la portait déjà
    /// pour l'éditeur de note : `if let fermer { fermer() } else { dismiss() }`.
    @Environment(\.ontFermer) private var fermer
    @Environment(\.dismiss) private var dismiss

    /// Le mouvement horizontal cumulé, en points, qui vaut un retour.
    ///
    /// 60 points : au-dessous, un défilement légèrement oblique dans une liste
    /// ferait reculer l'écran sous les doigts ; au-dessus, il faut balayer deux
    /// fois. C'est l'ordre de grandeur qu'emploie Safari.
    private static let seuil: CGFloat = 60

    public init() {}

    public func body(content: Content) -> some View {
        #if os(macOS)
            // La fermeture de l'app d'abord, celle du système en repli.
            content.modifier(
                EcouteDuBalayage(fermer: { if let fermer { fermer() } else { dismiss() } })
            )
        #else
            // iOS pose déjà le geste depuis le bord. En ajouter un second
            // ferait deux retours pour un mouvement, et le système gagnerait
            // de toute façon.
            content
        #endif
    }
}

#if os(macOS)
    /// L'écoute elle-même, isolée pour que son cycle de vie soit lisible.
    private struct EcouteDuBalayage: ViewModifier {
        /// Ce qu'il faut appeler pour refermer — résolu par l'appelant, qui
        /// seul voit l'environnement.
        ///
        /// **`@MainActor`, bien que rien ne l'exige aujourd'hui.** La
        /// fermeture est construite dans le `body` d'une vue, donc déjà isolée
        /// au fil principal, et le compilateur ne demande rien.
        ///
        /// L'annotation ne corrige donc pas un défaut : elle **écrit
        /// l'invariant**. Refermer un écran touche l'interface, et une
        /// fermeture construite un jour depuis un acteur — une tâche de
        /// synchronisation, un rappel de réseau — franchirait la frontière
        /// sans que rien ne le dise.
        ///
        /// > ==Une annotation qui ne change rien aujourd'hui garde ce qui
        /// > changera demain.== Son coût est nul ; son absence se paie à
        /// > l'endroit où personne ne la cherchera.
        ///
        /// Signalée par la session macOS, qui l'avait écrite de son côté : nos
        /// deux correctifs étaient identiques aux mots près, et c'est le seul
        /// endroit où ils différaient.
        let fermer: @MainActor () -> Void

        @State private var moniteur: Any?
        @State private var cumul: CGFloat = 0
        @State private var declenche = false

        func body(content: Content) -> some View {
            content
                .onAppear { poser() }
                // **Retiré au démontage, et c'est obligatoire.**
                //
                // Un moniteur local survit à la vue qui l'a posé : sans ce
                // retrait, chaque écran visité en laisserait un, et le
                // dixième balayage dépilerait dix fois.
                .onDisappear { retirer() }
        }

        private func poser() {
            guard moniteur == nil else { return }
            moniteur = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
                juger(event)
                // L'événement est rendu tel quel : un balayage horizontal doit
                // continuer à défiler ce qui défile. On l'observe, on ne le
                // consomme pas.
                return event
            }
        }

        private func retirer() {
            if let moniteur { NSEvent.removeMonitor(moniteur) }
            moniteur = nil
            cumul = 0
            declenche = false
        }

        private func juger(_ event: NSEvent) {
            // **Trackpad seulement.** Une molette de souris rend des deltas
            // grossiers et sans phase ; la confondre avec un balayage ferait
            // reculer l'écran quand on fait défiler une page de travers.
            guard event.hasPreciseScrollingDeltas else { return }

            switch event.phase {
            case .began:
                cumul = 0
                declenche = false
            case .changed:
                guard !declenche else { return }
                // Horizontal franc : la composante verticale doit rester
                // minoritaire, sinon c'est un défilement de liste un peu
                // oblique.
                guard abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) else { return }
                cumul += event.scrollingDeltaX
                if cumul > Self.seuilLocal {
                    declenche = true
                    fermer()
                }
            case .ended, .cancelled:
                cumul = 0
                declenche = false
            default:
                break
            }
        }

        private static let seuilLocal: CGFloat = 60
    }
#endif

extension View {
    /// Pose le retour au balayage sur une vue poussée.
    ///
    /// À appliquer sur ce qu'une `NavigationLink` ouvre, non sur la racine :
    /// `dismiss` n'a de sens que pour une vue qui a été poussée, et l'appeler
    /// depuis une racine ne fait rien — ce qui serait silencieux, donc pire.
    public func ontRetourAuBalayage() -> some View {
        modifier(ONTRetourAuBalayage())
    }
}

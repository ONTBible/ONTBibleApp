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
            content.modifier(EcouteDuBalayage(dismiss: dismiss))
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
        let dismiss: DismissAction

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
                    dismiss()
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

import SwiftUI

extension ONTMouvement {
    /// La poussée et le dépilage d'une vue de navigation.
    ///
    /// Courte et sans rebond : ce n'est pas un effet, c'est un **repère**. Le
    /// glissement dit d'où la vue vient, donc où le retour ramènera — un
    /// rebond n'ajouterait rien à cette information et ferait traîner un geste
    /// qu'on répète vingt fois par session.
    ///
    /// 0,22 s est calé sur `entreeDePage` (0,20 s) : une page qui s'ouvre et
    /// une vue qu'on pousse doivent se ressembler, sans quoi l'app a deux
    /// vitesses pour un même type d'événement.
    public static let navigation = Animation.easeOut(duration: 0.22)
}

extension View {
    /// Rend au Mac la navigation animée que SwiftUI ne lui donne pas.
    ///
    /// ## Le défaut
    ///
    /// Sur le Mac, une `NavigationStack` **bascule** : la vue poussée remplace
    /// la précédente d'une image à l'autre, sans rien entre les deux. Sur iOS
    /// la même pile glisse. Le lecteur perd alors le seul indice qui dit d'où
    /// la vue est venue — et donc où le retour le ramènera.
    ///
    /// ## Ce que le système offre, et ce qu'il n'offre pas
    ///
    /// `navigationTransition(_:)` existe depuis macOS 15, mais **ses deux
    /// transitions utiles n'existent pas sur le Mac** — relevé dans le SDK
    /// 27.2, pas supposé :
    ///
    /// | transition | macOS |
    /// |---|---|
    /// | `.automatic` | disponible — et c'est celle qui ne fait rien |
    /// | `.zoom(sourceID:in:)` | `@available(macOS, unavailable)` |
    /// | `.crossFade` | `@available(macOS, unavailable)` |
    ///
    /// Il n'y a donc **aucune prise** de ce côté-là.
    ///
    /// ## Pourquoi une transaction, et non un `withAnimation` par site
    ///
    /// Le Mac sait animer sa pile ; il ne le demande simplement jamais de
    /// lui-même. Mesuré sur une sonde à deux volets, poussés à la même
    /// seconde, filmés huit fois :
    ///
    /// | ce qui pousse | sous transaction | témoin sans transaction |
    /// |---|---|---|
    /// | `chemin.append(…)` sur `NavigationStack(path:)` | **glisse** | bascule |
    /// | `navigationDestination(isPresented:)` | bascule | bascule |
    /// | `NavigationLink` basé sur une **vue** | bascule | bascule |
    ///
    /// ## La condition, et elle n'est pas facultative
    ///
    ///   **Seule une pile qui porte un chemin s'anime.** Posé sur une pile
    ///   sans chemin, ce geste est inerte — et silencieusement.
    ///
    /// C'est le piège de ce modificateur : il compile partout, ne prévient
    /// jamais, et ne fait quelque chose que là où la pile est déclarée
    /// `NavigationStack(path:)` et poussée par `NavigationLink(value:)`. Une
    /// pile en `NavigationStack { … }` avec des `NavigationLink { … } label:`
    /// le reçoit sans rien en faire.
    ///
    /// Les trois lignes du tableau ont chacune leur témoin négatif : le même
    /// volet, la même seconde, la transaction en moins. Sans ces témoins, la
    /// première ligne seule aurait fait croire que le geste suffit.
    ///
    /// ## Ce qui n'est pas mesuré
    ///
    /// Le **dépilage**. La sonde qui devait le filmer a manqué sa fenêtre et
    /// n'a rien rendu ; je ne sais donc pas si le retour glisse aussi, ni ce
    /// que fait le chevron que le système dessine. À regarder à l'écran.
    ///
    /// ## Ce que ça coûte, et qu'il faut savoir
    ///
    /// `transaction(_:)` s'applique à la vue **et à toute sa descendance** :
    /// tout changement d'état sous cette pile hérite de la courbe. C'est voulu
    /// pour une zone de réglages — une liste qui se réordonne gagne à bouger —
    /// mais ce n'est pas anodin sur une surface qui porte déjà son propre
    /// mouvement. D'où l'application écran par écran, et non à la racine.
    ///
    /// ## Mouvement réduit
    ///
    /// Quand le lecteur l'a demandé, la transaction est laissée **intacte** —
    /// pas forcée à `nil`. La nuance compte : forcer `nil` supprimerait aussi
    /// les fondus, qu'Apple autorise explicitement puisqu'ils ne déplacent
    /// rien dans le champ visuel. Ne rien poser rend exactement le
    /// comportement d'avant, qui est le bon dans ce cas.
    ///
    /// Sans effet sur iOS, dont la pile glisse déjà.
    public func ontNavigationAnimee() -> some View {
        modifier(ONTNavigationAnimee())
    }
}

/// Le modificateur, à part : il lui faut l'environnement, qu'une fonction
/// d'extension ne peut pas lire.
private struct ONTNavigationAnimee: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduireLeMouvement

    func body(content: Content) -> some View {
        #if os(macOS)
        // Un seul type rendu, dans les deux cas : un `if` qui change la forme
        // de la vue changerait son identité au basculement du réglage système,
        // et la pile se reconstruirait — perdant où le lecteur en était.
        content.transaction { transaction in
            guard !reduireLeMouvement else { return }
            transaction.animation = ONTMouvement.navigation
        }
        #else
        content
        #endif
    }
}

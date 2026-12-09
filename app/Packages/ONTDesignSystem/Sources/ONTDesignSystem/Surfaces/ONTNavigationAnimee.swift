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
    /// ## Et pourquoi ce geste ne suffit pas ici
    ///
    /// Il suffirait si la pile était la racine de sa fenêtre. Elle ne l'est
    /// pas : sur le Mac, `RacineMac` monte une `NavigationSplitView`, et la
    /// pile de chaque onglet vit **dans son détail**. Mesuré en deux
    /// lancements comparés, même seconde, courbe ralentie à trois secondes :
    ///
    /// | la pile est… | `withAnimation` | `transaction(_:)` | sans rien |
    /// |---|---|---|---|
    /// | racine de la fenêtre | glisse | glisse | bascule |
    /// | dans un détail de split view | **bascule** | **bascule** | bascule |
    ///
    ///   Le conteneur ne transmet pas la demande. Ce n'est pas qu'on demande
    ///   mal.
    ///
    /// Ce geste reste posé parce qu'il est juste et qu'il redeviendra utile le
    /// jour où Apple ouvre cette prise, ou si une pile de l'app redevient
    /// racine. Il ne fait **rien aujourd'hui** sur les écrans du Mac — c'est
    /// `ontEntreeDeVue()`, plus bas, qui donne le mouvement visible.
    ///
    /// ## Ce qui n'est pas mesuré
    ///
    /// Le **dépilage**, et ce que fait le chevron de retour que le système
    /// dessine.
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


extension View {
    /// Fait **entrer** une vue poussée, là où la pile refuse d'animer.

    ///
    /// ## Pourquoi un second geste
    ///
    /// `ontNavigationAnimee()` demande à la pile de glisser. Dans le détail
    /// d'une `NavigationSplitView`, elle n'écoute pas — c'est mesuré, et c'est
    /// le cas de tous les écrans du Mac.
    ///
    /// Celui-ci ne demande rien à la pile. Il s'applique à la vue **qui
    /// arrive**, et c'est elle qui se déplace : un décalage et une opacité,
    /// ramenés à zéro dès qu'elle paraît. Un changement d'état ordinaire, dans
    /// une vue ordinaire — rien que le conteneur puisse intercepter.
    ///
    ///   Quand l'enveloppe refuse d'animer, c'est au contenu de bouger.
    ///
    /// ## Ce qu'il donne, et ce qu'il ne donne pas
    ///
    /// | | |
    /// |---|---|
    /// | ouverture | la vue entre en glissant depuis la droite, en fondu |
    /// | fermeture | **rien** — la vue sortante n'existe plus quand on voudrait l'animer |
    ///
    /// La fermeture demande de tenir soi-même les deux vues en même temps,
    /// donc un conteneur de navigation à nous. C'est un autre chantier.
    ///
    /// ## Le décalage est petit, délibérément
    ///
    /// 28 points, pas une largeur d'écran. Un glissement de pleine largeur
    /// serait une imitation d'iOS, où il a un sens : le doigt a poussé la vue
    /// depuis le bord. Sur un bureau, rien n'est venu du bord — le mouvement
    /// n'y dit que « ceci est neuf », et il doit donc être bref.
    ///
    /// ## Mouvement réduit
    ///
    /// La vue paraît **à sa place et opaque**, sans transition. Pas un fondu
    /// non plus : un fondu serait permis — il ne déplace rien —, mais il
    /// n'apporte ici aucune information que l'arrivée de la vue ne porte déjà.
    ///
    /// Sans effet sur iOS, dont la pile glisse déjà.
    public func ontEntreeDeVue() -> some View {
        modifier(ONTEntreeDeVue())
    }
}

private struct ONTEntreeDeVue: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduireLeMouvement

    /// Faux au premier rendu, vrai juste après : c'est cet écart qui anime.
    @State private var arrivee = false

    func body(content: Content) -> some View {
        #if os(macOS)
        // `pose` vaut vrai dès le premier rendu quand le mouvement est réduit :
        // la vue n'est alors jamais décalée ni transparente, pas même une image.
        let pose = arrivee || reduireLeMouvement
        content
            .offset(x: pose ? 0 : 28)
            .opacity(pose ? 1 : 0)
            .onAppear {
                ONTMouvement.avec(reduireLeMouvement, ONTMouvement.navigation) {
                    arrivee = true
                }
            }
        #else
        content
        #endif
    }
}

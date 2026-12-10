import SwiftUI

/// Une pile de navigation que l'app tient elle-même — pour que le Mac puisse
/// animer **la fermeture** autant que l'ouverture.
///
/// ## Pourquoi reprendre à SwiftUI quelque chose qu'il sait faire
///
/// Parce qu'ici, il ne le sait pas. Mesuré en deux lancements comparés, courbe
/// ralentie à trois secondes :
///
/// | la pile est… | `withAnimation` | `transaction(_:)` |
/// |---|---|---|
/// | racine de sa fenêtre | glisse | glisse |
/// | dans un détail de `NavigationSplitView` | **bascule** | **bascule** |
///
/// Et toute la racine macOS est une `NavigationSplitView` — délibérément : le
/// Mac dessine déjà sa propre barre latérale, pour des raisons que `RacineMac`
/// expose au long. C'est le même mouvement, un cran plus loin.
///
/// `ontEntreeDeVue()` a donné l'ouverture sans rien reprendre : la vue qui
/// arrive s'anime elle-même. La **fermeture** ne peut pas s'obtenir ainsi —
/// au moment où l'on voudrait faire glisser la vue sortante, SwiftUI l'a déjà
/// retirée de la hiérarchie.
///
///   Pour animer un départ, il faut tenir celui qui part. Personne d'autre ne
///   le tiendra à notre place.
///
/// ## Ce qu'elle tient, et ce qu'elle ne tient pas
///
/// | | |
/// |---|---|
/// | l'ouverture et la fermeture animées | oui, c'est sa raison d'être |
/// | la racine reste montée | oui — son défilement et son état survivent au retour |
/// | le titre de l'écran | fourni par la route, via `titre:` |
/// | le geste de retour pour les enfants | `\.ontFermer`, déjà la convention du dépôt |
/// | une pile à profondeur quelconque | oui — `.id` sur la profondeur |
/// | `navigationTitle` des destinations | **non** — sans effet hors d'une pile SwiftUI |
///
/// ## Pourquoi la racine reste montée sous la vue poussée
///
/// Deux raisons, et la seconde est la vraie.
///
/// 1. Elle garde son défilement et sa sélection : la remonter au retour
///    ramènerait le lecteur en haut d'une liste qu'il venait de parcourir.
/// 2. **Elle doit se voir pendant le glissement.** Une vue qui entre depuis la
///    droite découvre forcément quelque chose derrière elle ; si ce quelque
///    chose est vide, le mouvement montre un trou et se lit comme un défaut.
///
/// ## Mouvement réduit
///
/// Les deux sens deviennent instantanés — c'est `ONTMouvement.avec(_:_:)` qui
/// le décide, en un seul endroit. La vue poussée paraît et disparaît sans se
/// déplacer, ce qui est exactement ce que le réglage demande : pas « aucune
/// animation », **pas de mouvement**.
public struct ONTPileAnimee<Route: Hashable, Racine: View, Destination: View>: View {
    @Binding private var chemin: [Route]
    private let titre: (Route) -> String
    private let racine: () -> Racine
    private let destination: (Route) -> Destination

    public init(
        chemin: Binding<[Route]>,
        titre: @escaping (Route) -> String,
        @ViewBuilder racine: @escaping () -> Racine,
        @ViewBuilder destination: @escaping (Route) -> Destination
    ) {
        self._chemin = chemin
        self.titre = titre
        self.racine = racine
        self.destination = destination
    }

    @Environment(\.accessibilityReduceMotion) private var reduireLeMouvement

    public var body: some View {
        ZStack {
            racine()
                // Montée mais inerte quand quelque chose la couvre : sans ça,
                // un clic traverserait la vue poussée, et le lecteur de
                // VoiceOver parcourrait deux écrans superposés.
                .allowsHitTesting(chemin.isEmpty)
                .accessibilityHidden(!chemin.isEmpty)

            if let haut = chemin.last {
                VStack(spacing: 0) {
                    enTete(titre(haut))
                    destination(haut)
                }
                .ontScreen()
                // La convention du dépôt pour « voici comment te refermer ».
                // Une destination n'a pas à savoir qu'elle est dans une pile.
                .environment(\.ontFermer, ONTFermeture { depiler() })
                // **L'identité suit la profondeur.** Sans elle, pousser un
                // second écran par-dessus un premier laisserait le `if` vrai :
                // SwiftUI remplacerait le contenu sans transition, puisque
                // rien n'est apparu ni disparu de son point de vue.
                .id(chemin.count)
                .transition(
                    .move(edge: .trailing).combined(with: .opacity))
                .zIndex(1)
            }
        }
    }

    /// L'en-tête — un retour et un titre, dessinés par l'app.
    ///
    /// Hors d'une pile SwiftUI, il n'y a ni chevron ni titre fournis. Les
    /// redessiner n'est pas une perte : la barre latérale du Mac est déjà de
    /// la main de l'app, pour que la peau soit d'une seule pièce.
    private func enTete(_ texte: String) -> some View {
        HStack(spacing: 8) {
            Button(action: depiler) {
                Label("Retour", systemImage: "chevron.left")
                    .labelStyle(.iconOnly)
                    .font(ONTUI.headline)
            }
            .buttonStyle(.plain)
            .keyboardShortcut("[", modifiers: .command)
            .accessibilityLabel("Retour")

            Text(texte).font(ONTUI.headline)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func depiler() {
        ONTMouvement.avec(reduireLeMouvement, ONTMouvement.navigation) {
            if !chemin.isEmpty { chemin.removeLast() }
        }
    }
}

/// Le geste de poussée, posé par la pile qui tient le chemin.
///
/// Le pendant de `ONTFermeture` : une ligne qui mène quelque part n'a pas à
/// savoir qui tient la pile, ni même qu'il y en a une.
public struct ONTPoussee: @unchecked Sendable {
    private let geste: @MainActor (AnyHashable) -> Void

    public init(_ geste: @escaping @MainActor (AnyHashable) -> Void) {
        self.geste = geste
    }

    @MainActor public func callAsFunction(_ route: AnyHashable) { geste(route) }
}

private struct ONTPousseeKey: EnvironmentKey {
    static let defaultValue: ONTPoussee? = nil
}

extension EnvironmentValues {
    /// Comment pousser un écran, quand ce n'est pas SwiftUI qui tient la pile.
    public var ontPousser: ONTPoussee? {
        get { self[ONTPousseeKey.self] }
        set { self[ONTPousseeKey.self] = newValue }
    }
}

/// Une ligne qui mène à un écran — `NavigationLink` sur iOS, bouton sur Mac.
///
/// ## Pourquoi un type plutôt qu'un `#if` au site d'appel
///
/// Il y a neuf lignes de ce genre dans l'onglet Vous, et elles seront plus
/// nombreuses. Semés dans les vues, neuf `#if os(macOS)` feraient neuf
/// endroits à retoucher le jour où la pile du Mac change — et neuf occasions
/// d'en oublier un. C'est l'argument qui a fait naître `ONTPlateformes`,
/// appliqué à la navigation.
///
/// Une vue déclare « cette ligne mène à cette route ». Elle n'a pas à savoir
/// qui l'y conduira.
public struct ONTLienDePile<Route: Hashable, Etiquette: View>: View {
    private let route: Route
    private let etiquette: () -> Etiquette

    public init(_ route: Route, @ViewBuilder etiquette: @escaping () -> Etiquette) {
        self.route = route
        self.etiquette = etiquette
    }

    @Environment(\.ontPousser) private var pousser

    public var body: some View {
        #if os(macOS)
            // Pas de `NavigationLink` : il pousserait dans une pile SwiftUI,
            // qui n'existe plus ici. Et un bouton sans habillage garde
            // exactement le rendu de la ligne, que `ontCarteDeLigne()` dessine.
            Button { pousser?(AnyHashable(route)) } label: {
                HStack(spacing: 0) {
                    etiquette()
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(ONTUI.footnote)
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        #else
            NavigationLink(value: route) { etiquette() }
        #endif
    }
}

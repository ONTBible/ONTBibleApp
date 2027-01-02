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
/// ## Une règle pour qui l'emploie : la racine ne déclare pas son titre
///
/// `titreRacine:` est l'unique déclaration. Une racine qui poserait en plus son
/// `navigationTitle` l'emporterait — elle est **plus profonde** que la pile —
/// et la fenêtre garderait son titre pendant qu'on lit l'écran poussé.
///
/// Constaté à l'écran le 9 décembre 2026 : la barre disait « Vous » au-dessus
/// de « Aucun surlignage ». Rien dans le code ne le laissait voir ; les deux
/// déclarations sont justes, c'est leur profondeur relative qui tranche.
///
///   Entre deux déclarations également valides, c'est la hiérarchie qui
///   décide — et elle ne se lit pas dans le fichier où on écrit.
///
/// ## Mouvement réduit
///
/// Les deux sens deviennent instantanés — c'est `ONTMouvement.avec(_:_:)` qui
/// le décide, en un seul endroit. La vue poussée paraît et disparaît sans se
/// déplacer, ce qui est exactement ce que le réglage demande : pas « aucune
/// animation », **pas de mouvement**.
public struct ONTPileAnimee<Route: Hashable, Racine: View, Destination: View>: View {
    @Binding private var chemin: [Route]
    private let titreRacine: String
    private let titre: (Route) -> String
    private let racine: () -> Racine
    private let destination: (Route) -> Destination

    public init(
        chemin: Binding<[Route]>,
        titreRacine: String,
        titre: @escaping (Route) -> String,
        @ViewBuilder racine: @escaping () -> Racine,
        @ViewBuilder destination: @escaping (Route) -> Destination
    ) {
        self._chemin = chemin
        self.titreRacine = titreRacine
        self.titre = titre
        self.racine = racine
        self.destination = destination
    }

    @Environment(\.accessibilityReduceMotion) private var reduireLeMouvement

    /// Ce que l'écran poussé annonce. `nil` tant qu'il n'a rien dit — on
    /// emploie alors ce que l'appelant a fourni.
    @State private var titreAnnonce: String?

    /// Ce que la racine annonce, pour les piles dont le titre est **variable**
    /// — `BookTab` en porte un par livre. `titreRacine:` ne sert plus alors
    /// que de repli, le temps qu'un écran adopte `ontTitreDEcran(_:)`.
    @State private var titreRacineAnnonce: String?

    public var body: some View {
        ZStack {
            racine()
                .onPreferenceChange(ONTTitreDePile.self) { annonce in
                    titreRacineAnnonce = annonce
                }
                // Montée mais inerte quand quelque chose la couvre : sans ça,
                // un clic traverserait la vue poussée, et le lecteur de
                // VoiceOver parcourrait deux écrans superposés.
                .allowsHitTesting(chemin.isEmpty)
                .accessibilityHidden(!chemin.isEmpty)

            if let haut = chemin.last {
                destination(haut)
                .ontScreen()
                // L'écran déclare, la pile lit. Remis à `nil` au changement de
                // profondeur : sans ça, un écran muet garderait le titre du
                // précédent, ce qui se lit comme un bogue et non comme un vide.
                .onPreferenceChange(ONTTitreDePile.self) { annonce in
                    titreAnnonce = annonce
                }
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
        // **Un seul titre, et c'est la fenêtre qui le porte.**
        //
        // Mesuré : la racine et la vue poussée sont des *sœurs* dans la pile,
        // pas une ascendante et sa descendante. Le `navigationTitle` de la vue
        // poussée ne l'emporte donc pas — la fenêtre gardait « Vous » pendant
        // que l'écran disait « Surlignages ». Deux titres, dont un périmé.
        //
        // Posé ici, au-dessus des deux, il tranche : c'est le conteneur qui
        // sait lequel est devant.
        // **L'animation suit le chemin, pas celui qui le change.**
        //
        // Exiger un `withAnimation` à chaque site de poussée marche tant qu'on
        // les connaît tous. On ne les connaît pas : l'onglet Bible est aussi
        // piloté par le routeur — `ont://read/<livre>` arrive du système et
        // écrit dans `biblePath` sans passer par `ontPousser`. Une pile qui
        // n'anime que ses propres gestes laisserait ces poussées-là sèches,
        // et personne ne s'en apercevrait avant de les essayer.
        //
        //   Une règle qu'il faut se rappeler à chaque appel n'est pas une
        //   règle, c'est un pari répété.
        //
        // C'est le mot de `ONTMouvement.avec(_:_:)`, appliqué d'un cran plus
        // haut : ici le chemin **est** l'état, et tout ce qui le change hérite
        // de la courbe — le chevron, le balayage, le routeur, l'app.
        .animation(reduireLeMouvement ? nil : ONTMouvement.navigation, value: chemin)
        .navigationTitle(titreCourant)
        .toolbar {
            // Le chevron vit dans la barre de la fenêtre, et non dans une
            // rangée que l'app dessinerait en dessous : deux barres
            // superposées ne ressemblent à aucune plateforme. Sur iOS, le
            // retour est **dans** la barre — c'est ce qu'on reproduit.
            if !chemin.isEmpty {
                ToolbarItem(placement: ONTPlacement.retour) {
                    Button(action: depiler) {
                        Label("Retour", systemImage: "chevron.left")
                            .labelStyle(.iconOnly)
                    }
                    .keyboardShortcut("[", modifiers: .command)
                    .accessibilityLabel("Retour")
                }
            }
        }
    }

    /// Le titre que la fenêtre doit porter — celui de ce qui est devant.
    ///
    /// L'annonce de l'écran passe avant ce que l'appelant a fourni : c'est
    /// l'écran qui sait comment il s'appelle, et lui seul sait quand il ne
    /// veut **pas** de titre. `ChapterView` en est le cas : il déclare une
    /// chaîne vide la plupart du temps, et ne porte la référence que pendant
    /// une sélection de versets.
    private var titreCourant: String {
        guard let haut = chemin.last else { return titreRacineAnnonce ?? titreRacine }
        return titreAnnonce ?? titre(haut)
    }

    /// Oublie ce que l'écran précédent avait annoncé.
    private func oublierLeTitre() { titreAnnonce = nil }

    private func depiler() {
        oublierLeTitre()
        ONTMouvement.avec(reduireLeMouvement, ONTMouvement.navigation) {
            if !chemin.isEmpty { chemin.removeLast() }
        }
    }
}

/// Le titre qu'un écran poussé annonce à la pile qui le porte.
///
/// ## Pourquoi une préférence, et non une table à côté
///
/// Sur iOS, le titre vient de l'écran : `navigationTitle` le remonte à la
/// barre. La pile du Mac étant à nous, personne ne remonte plus rien — et la
/// tentation est de tenir une table « route → titre » dans le conteneur.
///
/// Elle marche, et elle **dérive** : le jour où un écran change de nom, il
/// reste deux vérités, dont une qu'aucun compilateur ne relit. C'est le défaut
/// que le dépôt nomme ailleurs — deux documents qui décrivent la même chose
/// finissent par se contredire, et personne ne sait lequel croire.
///
///   Un titre qui ne vient pas de l'écran est un titre qui lui survivra.
///
/// Une préférence remonte dans l'autre sens : l'enfant déclare, l'ancêtre lit.
/// C'est exactement ce que fait `navigationTitle`, et `ontTitreDEcran(_:)`
/// pose les deux d'un coup — le `navigationTitle` pour iOS, la préférence pour
/// nous — pour qu'il n'y ait jamais qu'une seule déclaration.
struct ONTTitreDePile: PreferenceKey {
    static let defaultValue: String? = nil

    /// Le plus **profond** gagne : un écran poussé par-dessus un autre annonce
    /// son titre après lui, et c'est le sien qu'on veut lire.
    static func reduce(value: inout String?, nextValue: () -> String?) {
        if let neuf = nextValue() { value = neuf }
    }
}

extension View {
    /// Le titre de cet écran — pour la barre d'iOS **et** pour la pile du Mac.
    ///
    /// Remplace `navigationTitle` sur tout écran qui peut être poussé. Les deux
    /// déclarations partent du même argument : elles ne peuvent pas diverger.
    ///
    /// `isHebrewName` : le titre est un nom ONT translittéré. La barre d'iOS
    /// ne prend pas de fonte par titre ; il y est alors posé en Literata
    /// italique au centre, en titre compact (Gloire, 23/12/26 : toute
    /// translittération en Literata, partout). Le `navigationTitle` reste —
    /// c'est lui que lisent le bouton retour et VoiceOver.
    public func ontTitreDEcran(_ titre: String, isHebrewName: Bool = false) -> some View {
        #if os(macOS)
            // **Pas de `navigationTitle` ici.** La racine et la vue poussée
            // sont des sœurs dans la pile : celle qui déclare un titre
            // l'emporte sur le conteneur, quelle que soit celle qui est
            // devant. La fenêtre gardait « Vous » au-dessus de
            // « Aucun surlignage ». Un seul déclarant, donc : la pile.
            preference(key: ONTTitreDePile.self, value: titre)
        #else
            // iOS garde sa pile, et `navigationTitle` y fait exactement ce
            // qu'il faut. La préférence est posée quand même : elle ne coûte
            // rien, et elle garde les deux plateformes sur une seule
            // déclaration.
            navigationTitle(titre)
                .modifier(HebrewScreenTitle(title: titre, isHebrewName: isHebrewName))
                .preference(key: ONTTitreDePile.self, value: titre)
        #endif
    }
}

#if os(iOS)
    private struct HebrewScreenTitle: ViewModifier {
        let title: String
        let isHebrewName: Bool

        // La branche porte sur `isHebrewName`, fixé par l'écran, et jamais sur
        // le titre, qui change pendant que l'écran vit : une branche qui
        // bascule donne au contenu une autre identité, et SwiftUI le rebâtit.
        // La lecture, dont le titre se remplit à la sélection d'un verset,
        // repartait ainsi en haut du chapitre puis atterrissait au hasard
        // (Gloire, 25/12/26).
        func body(content: Content) -> some View {
            if isHebrewName {
                content
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .principal) {
                            if !title.isEmpty {
                                Text(title)
                                    .font(ONTUI.hebrew(matching: .headline))
                                    .lineLimit(1)
                                    .accessibilityAddTraits(.isHeader)
                            }
                        }
                    }
            } else {
                content
            }
        }
    }
#endif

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
            .buttonStyle(.ontLigne)
        #else
            NavigationLink(value: route) { etiquette() }
        #endif
    }
}

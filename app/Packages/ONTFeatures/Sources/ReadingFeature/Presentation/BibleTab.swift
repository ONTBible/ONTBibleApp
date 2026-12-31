import ONTDesignSystem
import ONTKit
import SwiftUI

/// L'onglet de lecture — la table des matières des 70 slots, puis le texte.
///
/// L'ordre affiché est l'ordre **fonctionnel** du `corpus-order.md`, pas
/// l'alphabétique. Les slots encore vides restent visibles : le corpus est un
/// projet en cours, et les masquer donnerait une fausse idée de sa forme.
/// Un mode **et le corpus qui le porte**.
///
/// ## Pourquoi l'identifiant du mode ne suffit pas
///
/// Un identifiant de mode n'est unique que **dans son corpus** — c'est ainsi que
/// le vault les nomme, et c'est juste : `ketouvim` désigne les Écrits, dans
/// l'un comme dans l'autre. Mais trois d'entre eux existent des deux côtés :
///
///     kenesset       torah · neviim · ketouvim · nistarot
///     berit-hadashah besorot · ketouvim · neviim · nistarot
///
/// Or le sommaire range les deux corpus dans **une seule** `List`, et SwiftUI y
/// identifie les lignes à plat. Deux `DisclosureGroup` portant le même
/// identifiant partagent alors leur état : toucher « Ketouvim » du Kenesset
/// dépliait celui de la Berit Hadashah.
///
/// Le défaut est dans la vue, pas dans le domaine : c'est elle qui aplatit deux
/// espaces de noms en un. Elle doit donc porter l'identité composée.
///
/// C'est la même forme que le défaut des résultats de recherche, réparé le
/// 28 août : **un identifiant local employé là où il faut un identifiant
/// global**. Il ne se voit jamais à la relecture — les deux lignes sont
/// correctes chacune de son côté.
private struct ModeSitue: Identifiable {
    let corpus: String
    let mode: Mode

    var id: String { "\(corpus)/\(mode.id)" }
}

public struct BibleTab: View {
    @Environment(\.ontTheme) private var theme
    @Environment(ReadingModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.ontTabFilter) private var tabFilter

    var spacing = ONTSpacing()

    /// Ce que la barre d'outils propose d'ouvrir — injecté par l'app pour que
    /// la lecture n'ait pas à connaître la feature de recherche.
    private let search: () -> AnyView

    public init<Search: View>(@ViewBuilder search: @escaping () -> Search) {
        self.search = { AnyView(search()) }
    }

    @State private var searching = false

    public var body: some View {
        @Bindable var router = router

        // La racine du sommaire, identique des deux côtés.
        let sommaireMonte = sommaire
            .ontScreen()
            .ontTitreDEcran(String(localized: "La Bible ONT"))
            .macSearchEntry(searching: $searching, search: search)
            .ontDrawerButton()

        #if os(macOS)
            // La pile du Mac est à nous : SwiftUI n'anime pas une
            // `NavigationStack` logée dans un détail de `NavigationSplitView`,
            // et toute la racine macOS en est une. Voir `ONTPileAnimee`.
            return ONTPileAnimee(
                chemin: $router.biblePath,
                titreRacine: String(localized: "La Bible ONT"),
                // Repli seul : chaque écran annonce son titre par
                // `ontTitreDEcran`, et la lecture en veut un **vide** la
                // plupart du temps. Une table le remplirait à tort.
                titre: { _ in "" }
            ) {
                sommaireMonte
            } destination: { destination in
                ecran(destination)
            }
            .environment(
                \.ontPousser,
                ONTPoussee { valeur in
                    guard let cible = valeur as? Router.Destination else { return }
                    ONTMouvement.avec(reduireLeMouvement, ONTMouvement.navigation) {
                        router.biblePath.append(cible)
                    }
                })
            .ontColumn(bornee: !enLecture)
        #else
            return NavigationStack(path: $router.biblePath) {
                sommaireMonte
                    .navigationDestination(for: Router.Destination.self) { destination in
                        ecran(destination)
                    }
            }
            // **Ouvrir un livre depuis le sommaire, c'est ouvrir une carte** dans
            // Récents — décision de Gloire, 11 décembre 2026. On le reconnaît à
            // la pile qui passe de vide à un livre seul : une recherche, une
            // carte ou une reprise posent d'un coup livre ET chapitre. Le
            // chapitre choisi ensuite remplit la carte (`Router.opensInNewTab`) ;
            // changer de chapitre dans la lecture fait suivre la carte en cours.
            // Un premier essai écoutait le toucher de la ligne : il avalait le
            // toucher du lien, et plus aucun livre ne s'ouvrait.
            .onChange(of: router.biblePath) { avant, apres in
                if avant.isEmpty, apres.count == 1, case .book = apres[0] {
                    router.opensInNewTab = true
                }
            }
            .ontColumn(bornee: !enLecture)
        #endif
    }

    @Environment(\.accessibilityReduceMotion) private var reduireLeMouvement

    /// L'écran qu'une destination désigne — en un seul endroit, pour que les
    /// deux plateformes montrent exactement la même chose.
    @ViewBuilder
    private func ecran(_ destination: Router.Destination) -> some View {
        switch destination {
        case .book(let id):
            BookView(bookId: id)
        case .chapter(let book, let chapter):
            ChapterLoader(bookId: book, chapterId: chapter)
        case .verses(let book, let chapter):
            // **Le lecteur choisit où commencer avant d'ouvrir.**
            //
            // La sortie courte — « Tout le chapitre » — est en tête de cet
            // écran, donc lire de bout en bout coûte un geste de plus
            // qu'avant. C'est le prix demandé, et il achète la chose que le
            // sommaire ne savait pas faire : arriver à un verset précis sans
            // traverser la page pour le trouver.
            ChoixDuVerset(book: book, chapter: chapter) { verse in
                router.openWithSpotlight(book: book, chapter: chapter, verse: verse)
            }
        }
    }


    /// Vrai quand c'est une unité qui est ouverte — donc quand la pile doit
    /// prendre toute la largeur.
    ///
    /// Le pli du glissement est le bord de la page qu'on soulève : il ne peut
    /// partir de l'extrémité de l'écran que si la page y arrive. La mesure du
    /// texte, elle, est tenue par `ParchmentPage` et ne bouge pas.
    ///
    /// Le glissement entre unités ne touche pas au chemin — c'est écrit dans
    /// `ChapterSwipe` —, donc cette valeur est stable tant qu'on lit.
    private var enLecture: Bool {
        if case .chapter = router.biblePath.last { return true }
        return false
    }

    /// L'action de « Reprendre » — le verset, explicitement : la promesse est
    /// de rendre l'endroit, pas le chapitre.
    private func reprendre(_ position: ReadingPosition) {
        router.openWithSpotlight(
            book: position.bookId,
            chapter: position.chapterId,
            verse: position.verse
        )
    }

    /// L'en-tête d'un corpus — le titre, et le second nom dans le registre.
    @ViewBuilder
    private func enteteDeCorpus(_ corpus: Corpus) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            let francaisEnTitre = Registre.frenchIsTitle(french: corpus.french, receivedFrench: model.preferences.french)
            Text(Registre.title(ont: corpus.title, french: corpus.french, receivedFrench: model.preferences.french))
                // **L'initiale capitale, le reste en petites capitales**, comme Android : « Kenesset »,
                // « Berit Hadashah » (Gloire, 16 décembre 2026). Literata
                // dessine les siennes (`smcp`) ; l'initiale reste capitale.
                .font(ONTUI.nom(.etiquette, hebreu: !francaisEnTitre).lowercaseSmallCaps())
                .textCase(nil)
                .foregroundStyle(ONTColors.brandInk(theme.mode))
            // Rien ne s'affiche quand il n'y a rien à dire — une section dont
            // la glose redirait le pont n'en porte pas.
            if let second = Registre.subtitle(ont: corpus.title, french: corpus.french, gloss: corpus.glose, receivedFrench: model.preferences.french) {
                Text(second)
                    .font(ONTUI.nom(.legende, hebreu: francaisEnTitre))
                    .textCase(nil)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func situes(_ corpus: Corpus) -> [ModeSitue] {
        corpus.modes
            .sorted(by: { $0.order < $1.order })
            .map { ModeSitue(corpus: corpus.id, mode: $0) }
    }

    #if os(macOS)
        /// Les rayons dépliés — l'état vit ici, pas dans un `DisclosureGroup` :
        /// c'est ce qui permet au **bloc entier** de plier et déplier.
        @State private var rayonsOuverts: Set<String> = []

        /// Le sommaire du Mac — des cartes, pas des lignes de liste.
        ///
        /// **Le bloc entier est la cible.** Le `DisclosureGroup` du système ne
        /// répondait que sur son chevron : viser un triangle de huit points
        /// pour ouvrir un rayon, c'est de la rigidité d'UX avant d'être de
        /// l'UI — relevé par l'auteur, capture à l'appui. Ici la tête du rayon
        /// est un bouton de bord à bord ; le chevron tourne au ressort et les
        /// livres arrivent en cascade.
        private var sommaire: some View {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: spacing.s) {
                    if let position = model.position {
                        CarteDeReprise(position: position) { reprendre(position) }
                    }
                    ForEach(model.corpora) { corpus in
                        enteteDeCorpus(corpus)
                            .padding(.top, spacing.m)
                            .padding(.leading, spacing.xs)
                        ForEach(situes(corpus)) { situe in
                            CarteDeRayon(
                                mode: situe.mode,
                                ouvert: rayonsOuverts.contains(situe.id)
                            ) {
                                ONTHaptique.cran()
                                ONTMouvement.avec(reduireLeMouvement, ONTMouvement.ressort) {
                                    if rayonsOuverts.contains(situe.id) {
                                        rayonsOuverts.remove(situe.id)
                                    } else {
                                        rayonsOuverts.insert(situe.id)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, spacing.page)
                .padding(.vertical, spacing.m)
            }
        }
    #else
        /// Le sommaire d'iOS, ou les livres que filtre le champ de la barre
        /// d'onglets — voir `ONTTabFilter`.
        /// **Le filtre ne vaut qu'à la racine.** Le champ de la barre d'onglets
        /// est un seul champ du système : en quittant la recherche par un
        /// résultat, il garde ce qu'on y a tapé et le réécrit dans le filtre
        /// de la Bible. Le sommaire se vidait alors — « No Results » — et
        /// changeait de vue racine **pendant** qu'on y empilait le passage :
        /// un écran noir, une fois sur deux, relevé par Gloire. Un passage
        /// empilé fige la racine sur le sommaire complet.
        private var activeFilter: String {
            router.biblePath.isEmpty ? tabFilter : ""
        }

        @ViewBuilder
        private var sommaire: some View {
            if ONTTabFilter.isActive(activeFilter) {
                matchingBooks
            } else {
                fullContents
            }
        }

        /// Les livres dont le nom — ONT ou français — contient la requête, à
        /// plat : on cherche un livre, pas une place dans l'arbre des modes.
        private var matchingBooks: some View {
            let books = model.corpora
                .flatMap { $0.modes.sorted { $0.order < $1.order }.flatMap(\.books) }
                .filter { ONTTabFilter.matches(activeFilter, in: $0.searchableNames) }
            return List {
                Section {
                    ForEach(books, id: \.id) { book in
                        BookRow(book: book).ontRow()
                    }
                }
                // Dans la liste, et non par-dessus : voir `ONTEtatVideDeRecherche`.
                if books.isEmpty {
                    Section { ONTEtatVideDeRecherche(texte: activeFilter) }
                }
            }
            .listStyle(ONTPlacement.listeGroupee)
        }

        /// Le sommaire d'iOS — la `List` du système, qui a déjà ses réponses.
        private var fullContents: some View {
            List {
                // **Le sommaire arrive lui aussi.**
                //
                // Les trois `ontApparition` que ce fichier portait déjà sont
                // dans la branche macOS et dans le sélecteur de référence :
                // ==le sommaire de l'iPhone n'en avait aucune==, alors que
                // c'est l'écran le plus visité de l'app. Relevé par l'auteur
                // le 22 septembre 2026, après que les cinq autres onglets
                // l'eurent reçue.
                //
                // « Reprendre » ouvre, puis chaque mode de lecture se suit.
                if let position = model.position {
                    Section {
                        ResumeRow(position: position) { reprendre(position) }
                            // **Ni fond de rangée, ni marges de rangée.**
                            //
                            // `ontRow()` peint la surface d'une ligne de liste
                            // — ce que le hero n'est pas. Il porte son propre
                            // aplat de marque, et le fond de rangée s'y
                            // superposerait en le ternissant.
                            //
                            // Les encarts remis à zéro pour la même raison :
                            // une `List` marge ses rangées pour aligner du
                            // texte, et le hero se marge lui-même.
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                    .ontApparition(0)
                }

                ForEach(Array(model.corpora.enumerated()), id: \.element.id) {
                    rangDeCorpus, corpus in
                    Section {
                        // **Situé, pas seulement nommé.** Voir `ModeSitue` :
                        // trois modes portent le même identifiant dans les deux
                        // corpus, et une `List` les range tous dans la même
                        // suite de lignes.
                        ForEach(Array(situes(corpus).enumerated()), id: \.element.id) {
                            rang, situe in
                            DisclosureGroup {
                                ForEach(disposer(situe.mode)) { element in
                                    switch element.contenu {
                                    case .entete(let groupe):
                                        ConteneurLabel(groupe: groupe)
                                    case .livre(let book):
                                        BookRow(book: book)
                                    }
                                }
                            } label: {
                                ModeLabel(mode: situe.mode)
                                    .accessibilityIdentifier("mode-\(situe.id)")
                            }
                            .ontRow()
                            // Décalé de un : « Reprendre » tient le rang zéro
                            // quand il est là, et le sommaire ne doit pas
                            // partir en même temps que lui.
                            .ontApparition(rangDeCorpus * 4 + rang + 2)
                        }
                    } header: {
                        enteteDeCorpus(corpus)
                            // **Un titre de corpus est un en-tête, pas une
                            // rangée** — « Kenesset », « Berit Hadashah ». Même
                            // oubli qu'au Lexique, pour la même raison : on
                            // pose l'apparition sur ce qu'on voit comme une
                            // ligne, et un en-tête n'en est pas une.
                            //
                            // Son rang est celui de son corpus, décalé par les
                            // modes du précédent : les deux titres sont
                            // visibles ensemble sur un iPhone, et les faire
                            // partir au même instant effacerait l'ordre de
                            // lecture.
                            .ontApparition(rangDeCorpus * 4 + 1)
                    }
                }
            }
            .listStyle(ONTPlacement.listeGroupee)
        }
    #endif
}

#if os(macOS)
    /// La carte « Reprendre » — de bord à bord, elle se lève et s'enfonce.
    private struct CarteDeReprise: View {
        @Environment(ReadingModel.self) private var model
        let position: ReadingPosition
        let open: () -> Void
        private var spacing = ONTSpacing()

        init(position: ReadingPosition, open: @escaping () -> Void) {
            self.position = position
            self.open = open
        }

        // **La DA du hero de prononciation**, décision de l'auteur du
        // 13 septembre 2026.
        //
        // Ce pavé était une variante approximative de celui du Lexique : même
        // intention — le pavé d'appel en tête d'onglet, qui ouvre la porte
        // principale — et onze propriétés différentes, dont aucune n'était une
        // décision. Un fond discret au lieu de l'or, un rayon de 18 au lieu de
        // 16, deux fontes plus petites, une icône au poids par défaut, trois
        // marges, pas de hauteur plancher, et un style de bouton de rangée.
        //
        // `ONTHero` porte la forme ; ce qui reste ici est ce qui ne se
        // factorise pas : ce que le pavé dit, et où il mène.
        var body: some View {
            ONTHero(
                "Reprendre",
                sousTitre: "\(model.unitTitle(book: position.bookId, unit: position.chapterId, recorded: position.chapterTitle)):\(position.verse)",
                subtitleIsHebrewName: model.bookNameIsHebrew(position.bookId),
                icone: "arrow.turn.down.right",
                action: open
            )
        }
    }

    /// Un rayon du sommaire — la carte entière est la cible, le chevron tourne,
    /// les livres arrivent en cascade.
    private struct CarteDeRayon: View {
        @Environment(\.ontTheme) private var theme
        @Environment(ReadingModel.self) private var model
        let mode: Mode
        let ouvert: Bool
        let basculer: () -> Void
        private var spacing = ONTSpacing()

        init(mode: Mode, ouvert: Bool, basculer: @escaping () -> Void) {
            self.mode = mode
            self.ouvert = ouvert
            self.basculer = basculer
        }

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                Button(action: basculer) {
                    HStack(spacing: spacing.s) {
                        ModeLabel(mode: mode)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(theme.ink.opacity(0.55))
                            .rotationEffect(.degrees(ouvert ? 0 : -90))
                    }
                    .padding(spacing.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // De bord à bord : sans forme de contact, seul le dessiné
                    // répond, et le vide entre le compte et le chevron tombait
                    // à côté.
                    .contentShape(.rect)
                    .ontSurvol(dans: RoundedRectangle(cornerRadius: ONTRadius.block))
                }
                .buttonStyle(.ontLigne)
                .focusEffectDisabled()

                if ouvert {
                    Rectangle()
                        .fill(theme.separator.opacity(0.5))
                        .frame(height: 1)
                        .padding(.horizontal, spacing.m)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(disposer(mode).enumerated()), id: \.element.id) { rang, element in
                            switch element.contenu {
                            case .entete(let groupe):
                                ConteneurLabel(groupe: groupe)
                                    .padding(.horizontal, spacing.m)
                                    .padding(.vertical, spacing.s)
                                    .ontApparition(rang)
                            case .livre(let book):
                                BookRow(book: book)
                                    .padding(.horizontal, spacing.m)
                                    .padding(.vertical, spacing.s)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(.rect(cornerRadius: ONTRadius.rangee))
                                    .ontSurvol(dans: RoundedRectangle(cornerRadius: ONTRadius.rangee))
                                    .ontApparition(rang)
                            }
                        }
                    }
                    .padding(.bottom, spacing.xs)
                    .transition(.opacity)
                }
            }
            .background(theme.surface, in: .rect(cornerRadius: ONTRadius.block))
        }
    }
#endif

private struct ResumeRow: View {
    @Environment(ReadingModel.self) private var model
    let position: ReadingPosition
    let open: () -> Void

    // **La DA du hero de prononciation**, décision de l'auteur du
    // 13 septembre 2026 — et sur **les deux** plateformes.
    //
    // Ce pavé existait en deux exemplaires : `CarteDeReprise` pour le Mac,
    // `ResumeRow` pour iOS, chacun dans sa branche du `#if os(macOS)` qui
    // sépare les deux sommaires. Le premier jet n'a converti que celui du Mac,
    // et l'écran d'iPhone n'a pas bougé d'un point.
    //
    // > **Avant de poser quoi que ce soit dans une paire, chercher l'autre
    // > moitié.** Une vue par plateforme est une paire ; le compilateur ne le
    // > dit pas, puisque les deux compilent séparément.
    var body: some View {
        ONTHero(
            "Reprendre",
            sousTitre: "\(model.unitTitle(book: position.bookId, unit: position.chapterId, recorded: position.chapterTitle)):\(position.verse)",
            subtitleIsHebrewName: model.bookNameIsHebrew(position.bookId),
            icone: "arrow.turn.down.right",
            action: open
        )
    }
}

private struct ModeLabel: View {
    @Environment(ReadingModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let mode: Mode

    var body: some View {
        // Aux tailles d'accessibilité, le compte passe dessous : à côté, il
        // coupait « Prophètes » en son milieu (#1154).
        let row = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading))
            : AnyLayout(HStackLayout())
        row {
            VStack(alignment: .leading, spacing: 1) {
                let francaisEnTitre = Registre.frenchIsTitle(french: mode.french, receivedFrench: model.preferences.french)
                Text(Registre.title(ont: mode.title, french: mode.french, receivedFrench: model.preferences.french))
                    .font(ONTUI.nom(.titre, hebreu: !francaisEnTitre))
                if let second = Registre.subtitle(ont: mode.title, french: mode.french, gloss: mode.glose, receivedFrench: model.preferences.french) {
                    Text(second).font(ONTUI.nom(.legende, hebreu: francaisEnTitre)).foregroundStyle(.secondary)
                }
            }
            if !dynamicTypeSize.isAccessibilitySize { Spacer() }
            Text("\(mode.books.filter { !$0.empty }.count)/\(mode.books.count)")
                .font(ONTUI.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }
}

private struct BookRow: View {
    @Environment(ReadingModel.self) private var model
    let book: BookOutline

    @ViewBuilder
    var body: some View {
        // **Le compte reste sur la ligne, à droite ; c'est le nom qui se replie.**
        // Un `LabeledContent` renvoyait la valeur sous le titre dès qu'un nom
        // ou son second nom était long (« les igerot d'avant le Ḥurban — le
        // monde du Bayit vivant ») : la ligne n'avait plus la forme des autres. Gloire, 16
        // décembre 2026. Le compte ne rétrécit jamais (`fixedSize`), le nom
        // prend le reste et passe sur plusieurs lignes.
        if book.empty {
            ligne {
                Text("à venir").font(ONTUI.caption).foregroundStyle(.tertiary)
            }
        } else {
            ONTLienDePile(Router.Destination.book(book.id)) {
                ligne {
                    Text("\(book.verseCount) v.")
                        .font(ONTUI.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("book-\(book.id)")
        }
    }

    /// Le nom à gauche, qui se replie ; la valeur à droite, alignée sur la
    /// première ligne du nom et jamais coupée.
    private func ligne<Valeur: View>(@ViewBuilder valeur: () -> Valeur) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            title
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            valeur()
                .fixedSize()
                .layoutPriority(1)
        }
        .accessibilityElement(children: .combine)
    }

    /// Le rang, puis le nom sur deux lignes — `ONTBookName`, que la recherche
    /// et la pastille de lecture partagent depuis le 11 décembre 2026.
    ///
    /// Le titre suit le registre (allumé, le français reçu passe en titre :
    /// décision du 10 décembre 2026, exception assumée à la §2.6), et le second
    /// nom suit le registre choisi. **C'est ici que le registre comptait le
    /// plus** : les livres sont soixante-dix lignes, et ce sont elles qu'on
    /// parcourt.
    private var title: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(book.slot)")
                .font(ONTUI.caption2.monospacedDigit())
                .foregroundStyle(.tertiary)
                .frame(minWidth: 20, alignment: .trailing)
            ONTBookName(ont: book.ontName(model.preferences.bookNaming), french: book.french, gloss: book.glose, isDimmed: book.empty)
        }
    }
}

/// La liste des unités d'un livre.
struct BookView: View {
    @Environment(ReadingModel.self) private var model
    let bookId: String

    /// L'unité dont on choisit le verset, quand on a touché son nombre.
    @State private var versetsDe: VersetsAChoisir?

    var body: some View {
        if let outline = model.outline(bookId) {
            list(outline)
        } else {
            ContentUnavailableView(
                "Livre introuvable",
                systemImage: "book.closed",
                description: Text("« \(bookId) » n'est pas dans le corpus.")
            )
        }
    }

    @ViewBuilder
    private func list(_ outline: BookOutline) -> some View {
        List {
            if let intro = outline.intro {
                Section(header: Text("Introduction").font(ONTUI.enteteDeListe)) {
                    ONTLienDePile(
                        Router.Destination.chapter(book: outline.id, chapter: intro.id)
                    ) {
                        // **Le nom du livre, en petites capitales**, et non le
                        // titre brut du fichier (« CHANOKH », en capitales et
                        // dans l'ancienne graphie) : « Ḥanokh », l'initiale
                        // capitale. Gloire, 16 décembre 2026.
                        Label {
                            Text(Registre.title(ont: outline.ontName(model.preferences.bookNaming), french: outline.french, receivedFrench: model.preferences.french))
                                .font(ONTUI.nom(.ligne, hebreu: !Registre.frenchIsTitle(french: outline.french, receivedFrench: model.preferences.french)).lowercaseSmallCaps())
                        } icon: {
                            Image(systemName: "text.book.closed")
                        }
                        .ontCarteDeLigne()
                    }
                    .ontLigneDeCarte()
                    .accessibilityIdentifier("chapter-\(intro.id)")
                }
            }

            // **« Unités » est le mot du pipeline**, pas celui du lecteur.
            //
            // Il est juste — une unité ONT se ferme quand une fonction
            // s'accomplit — mais il est interne, et il donnait un troisième nom
            // à ce que les lignes en dessous appellent déjà « Chapitre 3 » ou
            // « Parashah 3 ». Trois mots pour une chose, sur un écran dont tout
            // le propos est de n'en enseigner qu'un.
            // **Le seul libellé des deux registres qui n'a pas de donnée
            // derrière**, donc le seul que `Registre` ne pouvait pas servir :
            // il n'y a ni `french` ni `glose` dans le corpus pour nommer la
            // division elle-même. On lui passe les deux mots à la main, et il
            // applique la même règle qu'au reste de l'écran.
            //
            // ==Les lignes en dessous, elles, ne changent pas== — « Chapitre 1 »,
            // « Chapitre 2 ». Décision de l'auteur du 28 novembre 2026 : le
            // pont se fait une fois, en en-tête, et la liste reste lisible.
            // Chaque ligne porte déjà une pastille et un compteur ; une
            // parenthèse de plus, onze fois, alourdirait sans rien apprendre.
            Section(
                Registre.second(
                    // Le pont de l'en-tête : il suit la langue du pont.
                    french: String(localized: "Chapitres", bundle: Registre.bridgeBundle),
                    glose: "Parashiot",  // ne se traduit pas : glose ONT
                    francaisRecu: model.preferences.french
                ) ?? String(localized: "Chapitres")
            ) {
                ForEach(Array(outline.chapters.enumerated()), id: \.element.id) { rang, chapter in
                    // **Deux gestes, deux intentions.**
                    //
                    // Toucher la ligne ouvre l'unité — c'est ce qu'on veut neuf
                    // fois sur dix, et ça doit rester d'un seul doigt. Toucher
                    // le **nombre de versets** ouvre la grille et mène au
                    // verset choisi.
                    //
                    // Le nombre porte déjà ce sens : il dit combien il y en a.
                    // En faire la porte de « lequel » n'ajoute pas un objet à
                    // la ligne — il donne un office à celui qui y était.
                    //
                    // `.borderless` n'est pas cosmétique : dans une liste, un
                    // bouton de style ordinaire laisse la ligne entière capter
                    // le toucher, et le nombre ne répondrait jamais.
                    ONTLienDePile(
                        Router.Destination.verses(book: outline.id, chapter: chapter.id)
                    ) {
                        ChapterRow(stub: chapter) {
                            versetsDe = VersetsAChoisir(book: outline.id, chapter: chapter.id)
                        }
                        .ontCarteDeLigne()
                    }
                    .ontLigneDeCarte()
                    .accessibilityIdentifier("chapter-\(chapter.id)")
                    .ontApparition(rang)
                }
            }
        }
        .ontListeDeCartes()
        .ontScreen()
        .ontTitreDEcran(
            Registre.title(ont: outline.title, french: outline.french, receivedFrench: model.preferences.french),
            isHebrewName: !Registre.frenchIsTitle(french: outline.french, receivedFrench: model.preferences.french))
        // Le sous-titre de barre est arrivé avec iOS 26. En dessous, on n'a
        // rien à mettre à la place : le nom français figure déjà dans la ligne
        // du livre qu'on vient de toucher, et l'inventer ailleurs — un
        // deuxième titre sous le premier — ferait une barre plus haute pour
        // redire ce qu'on sait déjà. Le lecteur d'iOS 18 perd une redite,
        // pas un renseignement.
        .modifier(
            SousTitreDeBarre(
                texte: Registre.subtitle(ont: outline.title, french: outline.french, gloss: outline.glose, receivedFrench: model.preferences.french)
                    ?? outline.french
            )
        )
        // La grille des versets, ouverte **directement** — le lecteur vient de
        // choisir son livre et son unité dans la page qui est dessous ; les
        // deux premières étapes du sélecteur lui redemanderaient ce qu'il
        // vient de dire.
        .ontFeuille(objet: $versetsDe, titre: String(localized: "Aller au verset")) { cible in
            ReferencePicker(book: cible.book, chapter: cible.chapter)
                .ontTheme(from: model.preferences)
        }
    }
}

/// `navigationSubtitle` quand le système sait le poser, rien sinon.
private struct SousTitreDeBarre: ViewModifier {
    let texte: String

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.navigationSubtitle(texte)
        } else {
            content
        }
    }
}

private struct ChapterRow: View {
    @Environment(ReadingModel.self) private var model
    let stub: ChapterStub

    /// Ce que fait le nombre de versets quand on le touche.
    let choisirUnVerset: () -> Void

    /// Le libellé de l'unité, dans le registre choisi — le calcul vit dans
    /// `ChapterStub` parce que le sélecteur de renvoi le fait aussi.
    private var libelle: String { stub.label(french: model.preferences.french) }

    private var nom: String {
        LibelleDUnite.nom(french: model.preferences.french)
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                // « Parashah 7 » est de l'hébreu ; « Chapitre 7 » non.
                Text(libelle).font(ONTUI.nom(.ligne, hebreu: stub.n > 0 && !model.preferences.french))
                if let reference = stub.reference {
                    Text(reference).font(ONTUI.caption).foregroundStyle(.tertiary)
                }
            }
            Spacer()
            if stub.status.porteUnAvertissement {
                // Le §12 est explicite : ce qui n'est pas verrouillé ne fait pas
                // référence. Le lecteur doit le savoir avant de citer.
                //
                // La question plutôt que `== .brouillon` : la comparaison
                // rendait `false` pour tout statut neuf, et l'unité passait sans
                // pastille. `porteUnAvertissement` est un `switch` exhaustif —
                // un statut qu'on n'a pas classé ne compile pas.
                StatusPill(stub.status.rawValue)
            }
            // Le nombre de versets **devient une porte**.
            //
            // Il disait déjà « combien » ; il dit maintenant aussi « lequel ».
            // C'est le seul endroit de la ligne où un second geste ne coûte
            // aucun objet de plus — et le seul dont le sens y menait déjà.
            //
            // `.borderless` est ce qui le rend touchable : dans une liste, un
            // bouton de style ordinaire laisse la ligne capter tout le
            // toucher, et le nombre ne répondrait jamais.
            Button(action: choisirUnVerset) {
                HStack(spacing: 3) {
                    Text("\(stub.verseCount)").font(ONTUI.caption.monospacedDigit())
                    Image(systemName: "list.number").font(ONTUI.caption2)
                }
                .foregroundStyle(.secondary)
                .padding(.vertical, 6)
                .padding(.leading, 8)
                .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Choisir un verset — \(stub.verseCount) dans ce \(nom)")
        }
    }
}

/// L'unité dont on est en train de choisir le verset.
///
/// Un type à part plutôt qu'un booléen et deux chaînes : la feuille n'a de sens
/// que si les trois sont là ensemble, et `Identifiable` fait que SwiftUI la
/// repose quand on change d'unité sans la refermer.
private struct VersetsAChoisir: Identifiable {
    let book: String
    let chapter: String
    var id: String { "\(book)/\(chapter)" }
}

/// Charge le livre à la demande, puis affiche l'unité voulue.
struct ChapterLoader: View {
    @Environment(ReadingModel.self) private var model
    let bookId: String
    let chapterId: String

    var body: some View {
        if let chapter = model.chapter(book: bookId, id: chapterId) {
            // `.id(chapter.id)` : une unité n'est pas l'autre.
            //
            // Sans ça, SwiftUI réutilise la même `ChapterView` d'un chapitre au
            // suivant et lui **conserve son état**. Le rang du bloc visé était
            // donc celui de l'unité précédente : `.scrollPosition` cherchait un
            // bloc qui n'existe pas ici, le défilement partait au-delà du
            // contenu, et la page s'affichait vide. C'est ce qu'on voyait en
            // arrivant depuis un résultat de recherche.
            // `ChapterSwipe` et non `ChapterView` : c'est lui qui porte le
            // geste horizontal, et qui décide quelle unité est affichée.
            ChapterSwipe(depart: chapter)
                .id(chapter.id)
        } else {
            ContentUnavailableView(
                "\(LibelleDUnite.nom(french: model.preferences.french).localizedCapitalized) introuvable",
                systemImage: "questionmark.text.page",
                description: Text("« \(chapterId) » n'est pas dans ce livre.")
            )
        }
    }
}

// MARK: - Les conteneurs, et la fracture du Ḥurban

/// Ce que la liste d'un mode pose l'un après l'autre.
private struct Element: Identifiable {
    enum Contenu {
        case entete(Conteneur)
        case livre(BookOutline)
    }
    let id: String
    let contenu: Contenu
}

/// Intercale les en-têtes de conteneur dans la suite des livres.
///
/// L'ordre vient des **livres**, jamais de la liste des conteneurs : c'est le
/// corpus qui décide où tombe une coupure. Un identifiant porté par un livre
/// sans déclaration est ignoré — une table des matières qui refuserait de se
/// rendre pour un ornement coûterait plus au lecteur qu'il ne lui apporte.
private func disposer(_ mode: Mode) -> [Element] {
    var sortie: [Element] = []
    var courant: String?
    for livre in mode.books {
        if livre.groupId != courant {
            courant = livre.groupId
            if let id = courant, let g = mode.groups.first(where: { $0.id == id }) {
                sortie.append(Element(id: "entete-\(id)", contenu: .entete(g)))
            }
        }
        sortie.append(Element(id: livre.id, contenu: .livre(livre)))
    }
    return sortie
}

/// L'en-tête d'un conteneur, et sa césure quand il en a une.
///
/// **Deux poids, deux traitements.** Un conteneur qui regroupe reçoit un
/// intertitre discret ; celui qui fracture reçoit d'abord un filet appuyé et la
/// ligne qui dit ce que la fracture change pour lire.
///
/// C'est le *Ḥurban*, et lui seul. `corpus-order.md` le nomme **pivot
/// herméneutique** : les lettres d'avant parlent du Temple au présent —
/// *Igeret HaIvrim* est « le dernier mot du Bayit vivant » ; trois numéros plus
/// loin, il n'existe plus.
private struct ConteneurLabel: View {
    @Environment(\.ontTheme) private var theme
    @Environment(ReadingModel.self) private var model
    let groupe: Conteneur

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let rupture = groupe.rupture {
                // **Le filet est en or, et c'est un revirement.**
                //
                // Il a d'abord été posé en accentuation, au motif que l'or dit
                // l'intraduisible partout ailleurs et qu'une règle horizontale
                // n'en est pas un. L'argument était juste sur le mot, faux sur
                // la page : l'accentuation est une couleur *de texte*, et un
                // filet bordeaux au milieu d'un sommaire se lit comme une
                // alerte — quelque chose ne va pas —, alors qu'il annonce une
                // charnière.
                //
                // L'or est la couleur de direction artistique du projet, celle
                // des filets et des cadres. C'est ce que le lecteur y attend.
                Rectangle()
                    .fill(ONTColors.accent(theme.mode).opacity(0.7))
                    .frame(height: 2)
                    .padding(.top, 8)
                Text(rupture)
                    .font(ONTUI.footnote.italic())
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 6)
            }
            let groupNameIsHebrew = !Registre.frenchIsTitle(french: groupe.french, receivedFrench: model.preferences.french)
            Text(Registre.title(ont: groupe.title, french: groupe.french, receivedFrench: model.preferences.french))
                .font(ONTUI.nom(.legende, hebreu: groupNameIsHebrew).smallCaps())
                .foregroundStyle(.secondary)
            Text(
                Registre.frenchIsTitle(french: groupe.french, receivedFrench: model.preferences.french)
                    ? groupe.title
                    : (model.preferences.french ? groupe.french : (groupe.glose ?? groupe.french)))
                .font(ONTUI.nom(.legendeFine, hebreu: !groupNameIsHebrew))
                .foregroundStyle(.tertiary)
        }
        .listRowSeparator(.hidden)
    }
}

extension View {
    /// **La loupe de la Bible, sur le Mac seulement.** Sur iOS, la recherche est
    /// un onglet du système (`Tab(role: .search)`), qui se change en champ dans
    /// la barre d'onglets — une loupe ici la doublerait.
    @ViewBuilder
    fileprivate func macSearchEntry(
        searching: Binding<Bool>, search: @escaping () -> AnyView
    ) -> some View {
        #if os(macOS)
            toolbar {
                ToolbarItem(placement: ONTPlacement.principale) {
                    Button("Rechercher", systemImage: "magnifyingglass") { searching.wrappedValue = true }
                }
            }
            .ontFeuille(presentee: searching, titre: String(localized: "Rechercher")) { search() }
        #else
            self
        #endif
    }
}

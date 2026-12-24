import ONTDesignSystem
import ONTKit
import SwiftUI

/// Le sélecteur de renvoi — livre, unité, verset.
///
/// Le geste de YouVersion et de Bible Strong : une pastille en haut à gauche
/// qui dit où l'on est, et qu'on touche pour aller ailleurs. Trois étapes,
/// parce qu'il y a trois choses à choisir — mais on peut s'arrêter à la
/// deuxième, et c'est le cas courant.
///
/// Ce qu'il remplace : revenir à la table des matières, replier un livre,
/// en déplier un autre. Quatre gestes pour aller de *Bereshit* 1 à
/// *Bereshit* 18.
public struct ReferencePicker: View {
    @Environment(ReadingModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    /// Comment la présentation veut être refermée, quand ce n'est pas
    /// SwiftUI qui l'a présentée — la carte du Mac, par exemple.
    @Environment(\.ontFermer) private var fermer
    @Environment(\.ontTheme) private var theme

    var spacing = ONTSpacing()
    var echelle = ONTScaled()

    /// L'unité ouverte — le sélecteur s'ouvre là, pas en haut de la liste.
    ///
    /// **Facultative**, parce qu'on entre ici par deux portes. Depuis la
    /// lecture, il y a une unité courante et le sélecteur la marque. Depuis le
    /// sommaire d'un livre, il n'y en a pas : on n'a rien ouvert, on choisit.
    private let current: Chapter?

    /// L'étape en cours. Un chemin, pas des onglets : on avance et on revient.
    private enum Etape: Hashable {
        case unites(book: String)
        case versets(book: String, chapter: String)
    }

    /// Où la feuille s'ouvre.
    private let depart: Etape?

    public init(current: Chapter) {
        self.current = current
        self.depart = nil
    }

    /// Le sélecteur ouvert **directement sur les versets** d'une unité.
    ///
    /// C'est la porte du sommaire : le lecteur y a déjà choisi son livre et son
    /// unité, la seule chose qui lui reste à dire est *où commencer*. Le faire
    /// repasser par les deux étapes précédentes serait lui redemander ce qu'il
    /// vient de répondre.
    public init(book: String, chapter: String) {
        self.current = nil
        self.depart = .versets(book: book, chapter: chapter)
    }

    @State private var chemin: [Etape] = []
    @State private var recherche = ""

    public var body: some View {
        #if os(macOS)
            // **Pas de pile dans la carte — elle tuait l'app.**
            //
            // Un `NavigationStack` qui pousse une étape va inscrire son bouton
            // retour dans la barre d'outils de la **fenêtre** ; dans une
            // surimpression, `NSToolbar` lève une exception en plein layout et
            // AppKit abat le processus — trois crashs identiques au lancement,
            // le rapport nomme `AppKitToolbarStrategy.update` sous
            // `_insertNewItemWithItemIdentifier:`. Le modèle d'étapes reste le
            // même `chemin` ; seul le rendu change : à la main, avec le retour
            // dans la carte et des transitions au ressort.
            etapesDansLaCarte
                .onAppear {
                    chemin = depart.map { [$0] } ?? [.unites(book: current?.bookId ?? "")]
                }
        #else
            NavigationStack(path: $chemin) {
                livres
                    .navigationTitle("Aller à")
                    .ontTitreCompact()
                    .navigationDestination(for: Etape.self) { etape in
                        switch etape {
                        case .unites(let book):
                            unites(of: book)
                        case .versets(let book, let chapter):
                            versets(book: book, chapter: chapter)
                        }
                    }
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Fermer") { dismiss() }
                        }
                    }
            }
            .onAppear {
                // On ouvre sur le livre courant : le lecteur cherche presque
                // toujours à côté de là où il est.
                chemin = depart.map { [$0] } ?? [.unites(book: current?.bookId ?? "")]
            }
        #endif
    }

    #if os(macOS)
        /// Vrai quand on vient d'avancer — la transition part alors du bord
        /// droit ; au retour, du gauche. Sans ça, revenir glisserait dans le
        /// même sens qu'avancer, et la main perdrait le fil.
        @State private var enAvant = true

        private var etapesDansLaCarte: some View {
            VStack(spacing: 0) {
                barreDEtape
                ZStack {
                    switch chemin.last {
                    case nil:
                        VStack(spacing: 0) {
                            ONTChampDeRecherche($recherche, invite: String(localized: "Chercher un livre"))
                                .padding(.horizontal, spacing.m)
                                .padding(.vertical, spacing.s)
                            livresSansRecherche
                        }
                        .transition(glissement)
                    case .unites(let book):
                        unites(of: book).id(book).transition(glissement)
                    case .versets(let book, let chapter):
                        versets(book: book, chapter: chapter).id(chapter).transition(glissement)
                    }
                }
                .animation(ONTMouvement.ressort, value: chemin)
                // Avancer remet la marche avant ; le bouton retour l'a coupée
                // juste avant de retirer son étape, et un `onChange` qui voit
                // le chemin raccourcir la laisse coupée.
                .onChange(of: chemin.count) { avant, apres in
                    if apres > avant { enAvant = true }
                }
            }
        }

        private var glissement: AnyTransition {
            .asymmetric(
                insertion: .move(edge: enAvant ? .trailing : .leading).combined(with: .opacity),
                removal: .move(edge: enAvant ? .leading : .trailing).combined(with: .opacity))
        }

        /// Le retour et le nom de l'étape, dans la carte — à la place de la
        /// barre que la pile aurait donnée.
        @ViewBuilder
        private var barreDEtape: some View {
            if let etape = chemin.last, peutRevenir(de: etape) || titreDEtape(etape) != nil {
                HStack(spacing: spacing.s) {
                    if peutRevenir(de: etape) {
                        Button {
                            enAvant = false
                            if chemin.count > 1 {
                                chemin.removeLast()
                            } else {
                                chemin = []
                            }
                        } label: {
                            Label("Retour", systemImage: "chevron.left")
                                .labelStyle(.iconOnly)
                                .font(.system(size: echelle(12), weight: .semibold))
                                .frame(width: echelle(26), height: echelle(26))
                                .foregroundStyle(theme.ink.opacity(0.7))
                                .background(theme.ink.opacity(0.05), in: .circle)
                                .contentShape(.circle)
                        }
                        .buttonStyle(.ontLigne)
                    }
                    if let titre = titreDEtape(etape) {
                        Text(titre)
                            .font(.custom(ONTFonts.navigation, size: ONTUI.points(13)))
                            .foregroundStyle(theme.ink.opacity(0.7))
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, spacing.m)
                .padding(.top, spacing.s)
            }
        }

        /// Depuis le sommaire, la grille est la seule étape : il n'y a pas de
        /// « retour » vers un choix que le lecteur n'a jamais fait ici.
        private func peutRevenir(de etape: Etape) -> Bool {
            depart == nil
        }

        private func titreDEtape(_ etape: Etape) -> String? {
            switch etape {
            case .unites(let book):
                model.outline(book)?.title
            case .versets(let book, _):
                model.outline(book)?.title
            }
        }
    #endif

    // MARK: - 1. Les livres

    private var livres: some View {
        livresSansRecherche
            .searchable(text: $recherche, prompt: "Chercher un livre")
    }

    private var livresSansRecherche: some View {
        List {
            ForEach(model.corpora) { corpus in
                let livresDuCorpus = corpus.modes
                    .sorted { $0.order < $1.order }
                    .flatMap(\.books)
                    .filter { correspond($0) }

                if !livresDuCorpus.isEmpty {
                    Section {
                        ForEach(livresDuCorpus) { livre in
                            Button {
                                chemin = [.unites(book: livre.id)]
                            } label: {
                                LivreLigne(livre: livre, courant: livre.id == current?.bookId)
                                    // Même défaut que « Reprendre » : le vide à
                                    // droite du titre ne répondait pas.
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.ontLigne)
                            // Un slot vide reste **visible mais éteint** : le
                            // corpus est un chantier, et masquer les vides
                            // donnerait une fausse idée de sa forme.
                            .disabled(livre.empty)
                            .ontRow()
                        }
                    } header: {
                        Text(Registre.title(ont: corpus.title, french: corpus.french, receivedFrench: model.preferences.french))
                            .font(ONTUI.nom(.etiquette, hebreu: !Registre.frenchIsTitle(french: corpus.french, receivedFrench: model.preferences.french)).lowercaseSmallCaps())
                            .textCase(nil)
                            .foregroundStyle(ONTColors.brandInk(theme.mode))
                    }
                }
            }
        }
        .listStyle(ONTPlacement.listeGroupee)
        .ontScreen()
    }

    private func correspond(_ livre: BookOutline) -> Bool {
        guard !recherche.isEmpty else { return true }
        let cherche = SearchEngine.foldQuery(recherche)
        // Les deux seconds noms sont interrogés, quel que soit celui qui est
        // affiché : le lecteur qui tape « actes » doit trouver le livre même
        // s'il lit en glose, et l'inverse.
        // Le nom affiché aussi : « 1 Qorintiyim », en chiffres, n'est dans
        // aucun des noms du corpus.
        return replie(livre.title).contains(cherche)
            || replie(livre.ontName(model.preferences.bookNaming)).contains(cherche)
            || replie(livre.french).contains(cherche)
            || replie(livre.glose ?? "").contains(cherche)
    }

    /// Replie une chaîne pour la comparaison : sans accents, sans casse.
    ///
    /// Sans ça, chercher « berechit » ne trouve pas « Bereshit », et chercher
    /// « genese » ne trouve pas « Genèse » — ce qui est précisément ce qu'un
    /// lecteur tape.
    private func replie(_ texte: String) -> String {
        // Le repli de la recherche, demi-anneaux compris : « malakhi » trouve
        // *Malʾakhi*.
        SearchEngine.fold(texte)
    }

    // MARK: - 2. Les unités

    @ViewBuilder
    private func unites(of bookId: String) -> some View {
        // L'**esquisse** du livre, pas le livre : elle porte déjà le numéro, le
        // titre, le statut et le nombre de versets de chaque unité. Charger
        // `books/bereshit.json` — 750 Ko d'arbre d'inline — pour dessiner une
        // grille de numéros serait payer très cher un renseignement qu'on a.
        let livre = model.outline(bookId)
        ScrollView {
            if let livre, !livre.empty {
                VStack(alignment: .leading, spacing: spacing.m) {
                    if let intro = livre.intro {
                        Button {
                            aller(book: bookId, chapter: intro.id, verse: nil)
                        } label: {
                            Label("Introduction", systemImage: "text.book.closed")
                                .font(ONTUI.callout.weight(.medium))
                                .foregroundStyle(theme.accent)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(spacing.m)
                                .background(
                                    RoundedRectangle(cornerRadius: ONTRadius.card)
                                        .fill(theme.accent.opacity(0.10))
                                )
                                .contentShape(.rect)
                        }
                        .buttonStyle(.ontLigne)
                    }

                    LazyVGrid(columns: grille, spacing: spacing.s) {
                        ForEach(Array(livre.chapters.enumerated()), id: \.element.id) { rang, unite in
                            Case(
                                titre: "\(unite.n)",
                                courant: unite.id == current?.id,
                                brouillon: unite.status.porteUnAvertissement
                            ) {
                                chemin.append(.versets(book: bookId, chapter: unite.id))
                            }
                            // La grille *arrive*, case après case — voir
                            // `ONTApparition`. Le rang est borné dans la
                            // cascade elle-même : les soixante-dix ne font
                            // pas la queue.
                            .ontApparition(rang)
                        }
                    }
                }
                .padding(spacing.m)
            } else {
                Indisponible(message: String(localized: "Ce livre n'est pas encore rédigé."))
            }
        }
        .ontTitreDEcran(
            livre.map { Registre.title(ont: $0.ontName(model.preferences.bookNaming), french: $0.french, receivedFrench: model.preferences.french) } ?? bookId,
            isHebrewName: model.bookNameIsHebrew(bookId))
        .ontTitreCompact()
        .ontScreen()
    }

    // MARK: - 3. Les versets

    @ViewBuilder
    private func versets(book: String, chapter: String) -> some View {
        ChoixDuVerset(book: book, chapter: chapter) { verse in
            aller(book: book, chapter: chapter, verse: verse)
        }
    }

    private func aller(book: String, chapter: String, verse: Int?) {
        router.openWithSpotlight(book: book, chapter: chapter, verse: verse)
        dismiss()
    }

    /// Le minimum suit le curseur, comme la case qu'il accueille — sinon des
    /// chiffres devenus plus larges débordent d'une colonne restée à 54. La
    /// grille étant `.adaptive`, monter le minimum ne casse rien : elle pose
    /// simplement moins de colonnes.
    private var grille: [GridItem] {
        [GridItem(.adaptive(minimum: echelle(54)), spacing: spacing.s)]
    }
}

/// La grille des versets d'une unité, avec la sortie courte en tête.
///
/// **Autonome, parce qu'on y arrive par deux chemins.** Depuis le sélecteur de
/// renvoi, c'est la troisième étape d'une feuille. Depuis le sommaire d'un
/// livre, c'est un écran poussé : le lecteur y a déjà choisi son unité, et la
/// seule chose qui lui reste à dire est *où commencer*.
///
/// Les deux montrent la même chose et mènent au même endroit — d'où une vue et
/// non deux, sans quoi l'une des deux aurait vieilli sans l'autre. C'est le
/// défaut qu'on a payé trois fois aujourd'hui avec le libellé d'unité.
public struct ChoixDuVerset: View {
    @Environment(ReadingModel.self) private var model
    @Environment(\.ontTheme) private var theme

    var spacing = ONTSpacing()
    var echelle = ONTScaled()

    let book: String
    let chapter: String

    /// Ce qu'on fait du choix — `nil` pour l'unité entière.
    ///
    /// Passé du dehors plutôt que décidé ici : la feuille se referme après
    /// avoir navigué, l'écran poussé ne le peut pas. La vue montre ; elle ne
    /// décide pas de ce que la navigation devient.
    let choisir: (Int?) -> Void

    public init(book: String, chapter: String, choisir: @escaping (Int?) -> Void) {
        self.book = book
        self.chapter = chapter
        self.choisir = choisir
    }

    public var body: some View {
        let unite = model.outline(book)?.chapters.first { $0.id == chapter }
        ScrollView {
            VStack(alignment: .leading, spacing: spacing.m) {
                // La sortie courte, en premier : neuf fois sur dix on veut
                // l'unité, pas un verset précis.
                Button { choisir(nil) } label: {
                    Label(
                        LibelleDUnite.toutLe(french: model.preferences.french),
                        systemImage: "text.justify.left"
                    )
                    .font(ONTUI.callout.weight(.medium))
                    .foregroundStyle(theme.accent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(spacing.m)
                    .background(
                        RoundedRectangle(cornerRadius: ONTRadius.card)
                            .fill(theme.accent.opacity(0.10))
                    )
                    .contentShape(.rect)
                }
                .buttonStyle(.ontLigne)
                .accessibilityIdentifier("whole-unit")

                if let unite, unite.verseCount > 0 {
                    // **Le verset où l'on est se marque.**
                    //
                    // Il était câblé à `false` : le lecteur arrivait sur vingt
                    // et une cases identiques sans savoir laquelle il venait de
                    // quitter. VoiceOver ne l'annonçait pas non plus — `courant`
                    // porte aussi le trait `.isSelected`.
                    let courant = versetCourant
                    LazyVGrid(columns: grille, spacing: spacing.s) {
                        ForEach(1...unite.verseCount, id: \.self) { n in
                            Case(titre: "\(n)", courant: n == courant, brouillon: false) {
                                choisir(n)
                            }
                            .ontApparition(n - 1)
                        }
                    }
                }
            }
            .padding(spacing.m)
        }
        // Une unité numérotée s'annonce « Chapitre 5 » ; une unité sans
        // numéro, par son nom ONT.
        .ontTitreDEcran(
            unite?.label(french: model.preferences.french) ?? chapter,
            isHebrewName: unite.map { $0.n <= 0 } ?? false)
        .ontTitreCompact()
        .ontScreen()
    }

    /// Le verset que le lecteur quitte, s'il est dans l'unité qu'on regarde.
    ///
    /// La position mémorisée est **la sienne**, pas celle de l'unité affichée :
    /// on ne la retient que si les deux coïncident. Sans ce garde-fou, ouvrir
    /// une autre unité que celle qu'on lit allumerait une case au hasard —
    /// « verset 12 » de *Bereshit* 2 parce qu'on en était au 12 de *Bereshit*
    /// 18.
    private var versetCourant: Int? {
        guard let position = model.position,
              position.bookId == book,
              position.chapterId == chapter
        else { return nil }
        return position.verse
    }

    private var grille: [GridItem] {
        [GridItem(.adaptive(minimum: echelle(54)), spacing: spacing.s)]
    }
}

// MARK: - Pièces

/// Une case de la grille — une unité ou un verset.
///
/// 54 points de côté au minimum : en dessous, on rate la cible en tenant le
/// téléphone d'une main, qui est la posture de lecture.
private struct Case: View {
    @Environment(\.ontTheme) private var theme
    var echelle = ONTScaled()

    let titre: String
    let courant: Bool
    let brouillon: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(titre)
                .font(.system(size: echelle(17), weight: courant ? .semibold : .regular))
                .monospacedDigit()
                .foregroundStyle(courant ? theme.surface : theme.ink)
                .frame(minWidth: echelle(54), minHeight: echelle(48))
                .background(
                    RoundedRectangle(cornerRadius: ONTRadius.card)
                        .fill(courant ? theme.accent : theme.ink.opacity(0.06))
                )
                // La case se lève sous le curseur et s'enfonce sous le clic —
                // c'est une touche, elle répond comme une touche.
                .ontSurvol(dans: RoundedRectangle(cornerRadius: ONTRadius.card), souleve: true)
                .overlay(alignment: .topTrailing) {
                    // Un brouillon se signale sans se refuser : §12 dit qu'il
                    // ne fait pas référence, pas qu'on ne peut pas le lire.
                    if brouillon {
                        Circle()
                            .fill(ONTColors.accent(theme.mode))
                            .frame(width: 6, height: 6)
                            .padding(6)
                    }
                }
        }
        .buttonStyle(.ontPresse)
        .accessibilityAddTraits(courant ? [.isButton, .isSelected] : .isButton)
    }
}

private struct LivreLigne: View {
    @Environment(ReadingModel.self) private var model
    @Environment(\.ontTheme) private var theme

    let livre: BookOutline
    let courant: Bool

    var body: some View {
        HStack(spacing: 10) {
            Text("\(livre.slot)")
                .font(ONTUI.caption.monospacedDigit())
                .foregroundStyle(theme.ink.opacity(0.35))
                .frame(width: 24, alignment: .trailing)

            VStack(alignment: .leading, spacing: 1) {
                Text(Registre.title(ont: livre.ontName(model.preferences.bookNaming), french: livre.french, receivedFrench: model.preferences.french))
                    .font(ONTUI.nom(.rappel, hebreu: !Registre.frenchIsTitle(french: livre.french, receivedFrench: model.preferences.french)))
                    .foregroundStyle(livre.empty ? theme.ink.opacity(0.35) : theme.ink)
                // Le second nom suit le registre, comme dans la liste de la
                // Bible. Sans ça, le sélecteur restait en français même quand
                // le reste de l'app était passé à la glose.
                if let second = Registre.subtitle(
                    ont: livre.ontName(model.preferences.bookNaming), french: livre.french, gloss: livre.glose,
                    receivedFrench: model.preferences.french
                ) {
                    Text(second)
                        .font(ONTUI.caption)
                        .foregroundStyle(theme.ink.opacity(0.45))
                }
            }
            Spacer(minLength: 8)
            if courant {
                Image(systemName: "checkmark")
                    .font(ONTUI.footnote.weight(.semibold))
                    .foregroundStyle(theme.accent)
            }
        }
        .contentShape(.rect)
    }
}

private struct Indisponible: View {
    @Environment(\.ontTheme) private var theme
    let message: String

    var body: some View {
        Text(message)
            .font(ONTUI.callout)
            .foregroundStyle(theme.ink.opacity(0.55))
            .frame(maxWidth: .infinity)
            .padding(.top, 48)
    }
}

import Foundation
import ONTKit
import Observation

/// Le modèle du lexique.
///
/// La feature n'a aucune raison de pouvoir lire le corpus, et ne le peut donc
/// pas. Il ne lui en faut que les noms des livres, reçus par `bookOutline`.
@MainActor
@Observable
public final class LexiconModel {
    private let glossary: any GlossaryRepository
    private let shemot: any ShemotRepository
    private let feuilles: any PrononciationRepository
    private let sourceLexicon: any SourceLexiconRepository
    private let arrivals: any ArrivalsRepository
    private let now: @Sendable () -> Date
    private let bookOutline: @MainActor (String) -> BookOutline?

    /// Le dépôt du lexique grec, pour la feuille : le corps d'un mot grec se
    /// lit dans sa part, à l'ouverture.
    public var sourceLexiconRepository: any SourceLexiconRepository { sourceLexicon }

    /// Le dépôt lui-même, pour la feuille — elle recharge la fiche entière,
    /// définition comprise, et n'a que faire de la liste allégée.
    public var depotDesNoms: any ShemotRepository { shemot }

    public private(set) var entries: [GlossaryEntry] = []
    private var byLemma: [String: GlossaryEntry] = [:]

    /// Les fiches des noms propres — **273 contre 61 termes**.
    ///
    /// Elles vivent dans `shemot.json`, un port à part et une feuille à part :
    /// un Shem désigne un porteur, un terme désigne un concept. Le Lexique les
    /// montre côte à côte parce qu'un lecteur qui cherche un mot ne sait pas
    /// d'avance dans quelle couche il tombe — mais il ne les mélange pas.
    public private(set) var noms: [ShemEntry] = []

    /// La feuille de prononciation, ou `nil` tant que le vault ne la porte pas.
    ///
    /// Lue une fois comme le reste : elle change quand le corpus change, et
    /// `recharger()` la reprend avec lui.
    public private(set) var prononciation: FeuilleDePrononciation?

    /// Les mots du lexique grec (#1063) — environ 5 000, sans leurs corps.
    public private(set) var sourceWords: [SourceLexiconEntry] = []
    private var sourceWordByKey: [String: SourceLexiconEntry] = [:]

    /// L'index grec a été lu au moins une fois. Avant, un mot introuvable est
    /// un mot **pas encore lu**, et la fiche ne doit pas dire autre chose.
    public private(set) var sourceWordsLoaded = false

    public init(
        glossary: any GlossaryRepository,
        shemot: any ShemotRepository,
        feuilles: any PrononciationRepository,
        sourceLexicon: any SourceLexiconRepository = NoSourceLexicon(),
        arrivals: any ArrivalsRepository = NoArrivals(),
        now: @escaping @Sendable () -> Date = { .now },
        bookOutline: @escaping @MainActor (String) -> BookOutline? = { _ in nil }
    ) {
        self.glossary = glossary
        self.shemot = shemot
        self.feuilles = feuilles
        self.sourceLexicon = sourceLexicon
        self.arrivals = arrivals
        self.now = now
        self.bookOutline = bookOutline
        load()
    }

    @ObservationIgnored private var catalog: LexiconCatalog?
    @ObservationIgnored private var preparation: Task<Void, Never>?

    /// Les rangées que l'écran montre, par lettre.
    public func sections(
        scope: Scope, language: LanguageChoice = .all, theme: WordTheme? = nil, onlyNew: Bool = false,
        search: String
    ) -> [TrancheAlphabetique<LexiconRow>] {
        currentCatalog().sections(
            scope: scope, language: language, theme: theme, onlyNew: onlyNew, search: search)
    }

    public func sections(_ filter: LexiconFilter, search: String) -> [TrancheAlphabetique<LexiconRow>] {
        sections(
            scope: filter.scope, language: filter.language, theme: filter.theme, onlyNew: filter.onlyNew,
            search: search)
    }

    public func counts(_ filter: LexiconFilter, search: String) -> LexiconFilterCounts {
        currentCatalog().counts(filter, search: search)
    }

    /// Les filtres et les thèmes que ce corpus peut remplir (#1109).
    public var availableScopes: [Scope] { currentCatalog().scopes }
    public var availableThemes: [WordTheme] { currentCatalog().themes }
    public var availableLanguages: [LanguageChoice] { currentCatalog().languages }

    private func currentCatalog() -> LexiconCatalog {
        // Lues même quand le catalogue est prêt : c'est ce qui fait redessiner
        // l'écran quand le corpus change.
        let (entries, noms, sourceWords) = (entries, noms, sourceWords)
        let current = catalog ?? LexiconCatalog(entries: entries, names: noms, sourceWords: sourceWords)
        catalog = current
        return current
    }

    /// Hors du fil principal : l'onglet s'ouvre déjà prêt.
    ///
    /// **L'index grec se lit ici aussi**, et non dans `load()` : 1,5 Mo à
    /// décoder et ~168 parts à vérifier retenaient le lancement de l'app.
    /// En attendant, les mots grecs d'avant restent en place.
    private func prepareCatalog() {
        preparation?.cancel()
        catalog = nil
        let (entries, noms, sourceLexicon) = (entries, noms, sourceLexicon)
        let (arrivals, now) = (arrivals, now())
        preparation = Task {
            let (words, byKey, prepared) = await Task.detached {
                let words = (try? sourceLexicon.entries()) ?? []
                let byKey = Dictionary(
                    words.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
                // Un rayon vide n'a pas été lu : le relever ferait de tout le
                // lexique une nouveauté à la lecture suivante.
                let shelves = [
                    "words": entries.map { LexiconRow.term($0).id },
                    "names": noms.map { LexiconRow.name($0).id },
                    "greek": words.map { LexiconRow.sourceWord($0).id },
                ].filter { !$0.value.isEmpty }
                let newRows = arrivals.newAfterRecording(shelves, at: now)
                return (
                    words, byKey,
                    LexiconCatalog(entries: entries, names: noms, sourceWords: words, newRows: newRows)
                )
            }.value
            guard !Task.isCancelled else { return }
            // Même si l'écran a déjà bâti le sien : celui-là n'avait pas les
            // mots grecs. Posé avant `sourceWords`, dont le changement fait
            // redessiner l'écran.
            catalog = prepared
            sourceWordByKey = byKey
            sourceWords = words
            sourceWordsLoaded = true
        }
    }

    /// Attend la fin de la préparation en cours.
    public func prepared() async { await preparation?.value }

    private func load() {
        entries = (try? glossary.entries()) ?? []
        noms = (try? shemot.entries()) ?? []
        prononciation = feuilles.feuille()
        byLemma = Dictionary(entries.map { ($0.lemma, $0) }, uniquingKeysWith: { first, _ in first })
        prepareCatalog()
    }

    /// À appeler quand le lexique sur disque a changé.
    ///
    /// `entries` est chargé une fois, à la construction. Une entrée corrigée en
    /// cours de route restait donc invisible jusqu'au lancement suivant, alors
    /// même qu'elle était déjà écrite sur le disque.
    public func glossaryChanged() {
        load()
    }

    public func entry(_ lemma: String) -> GlossaryEntry? { byLemma[lemma] }

    /// Un mot du lexique grec, par sa clé — `grc-genos`.
    public func sourceWord(_ key: String) -> SourceLexiconEntry? { sourceWordByKey[key] }

    /// Un mot d'or du texte peut porter la clé d'un mot grec (#1176).
    ///
    /// D'après la clé et non l'index : il se lit encore quand la fiche s'ouvre
    /// tôt, et le mot passerait pour non documenté.
    public func isSourceWord(_ lemma: String) -> Bool {
        entry(lemma) == nil && lemma.hasPrefix("grc-")
    }

    /// Le livre d'un passage, pour le nommer.
    public func book(_ bookId: String) -> BookOutline? { bookOutline(bookId) }

    /// Les passages où un intraduisible paraît.
    ///
    /// `bodyOnly` répond à « où ce mot est dans le texte », par opposition à
    /// « où on l'explique » — deux questions distinctes (§2.1), et la fiche
    /// doit pouvoir poser l'une sans l'autre.
    public func occurrences(_ lemma: String, bodyOnly: Bool) -> [Occurrence] {
        let all = glossary.occurrences(of: lemma)
        return bodyOnly ? all.filter { $0.level == .body } : all
    }

    /// Le filtre du catalogue.
    public enum Scope: String, CaseIterable, Sendable {
        case all = "Tout"  // ne se traduit pas : identifiant, le libellé est `label`
        case tagged = "Intraduisibles"  // ne se traduit pas : identifiant, le libellé est `label`
        case fixed = "Vocabulaire fixé"  // ne se traduit pas : identifiant, le libellé est `label`
        case verbs = "Verbes"  // ne se traduit pas : identifiant, le libellé est `label`
        case words = "Mots"  // ne se traduit pas : identifiant, le libellé est `label`
        case shemot = "Shemot"  // ne se traduit pas : identifiant, le libellé est `label`
        case divineNames = "Noms de YHWH"  // ne se traduit pas : identifiant
        case persons = "Personnes"  // ne se traduit pas : identifiant, le libellé est `label`
        case figures = "Figures"  // ne se traduit pas : identifiant, le libellé est `label`
        case places = "Lieux"  // ne se traduit pas : identifiant, le libellé est `label`
        case peoples = "Peuples"  // ne se traduit pas : identifiant, le libellé est `label`
        case messengers = "Messagers"  // ne se traduit pas : identifiant, le libellé est `label`
        case foreignGods = "Dieux des nations"  // ne se traduit pas : identifiant

        /// Le libellé affiché, dans la langue du lecteur.
        public var label: String {
            switch self {
            case .tagged: String(localized: "Intraduisibles")
            case .fixed: String(localized: "Vocabulaire fixé")
            case .all: String(localized: "Tout")
            case .shemot: String(localized: "Shemot")
            case .verbs: String(localized: "Verbes")
            case .words: String(localized: "Mots")
            case .divineNames: String(localized: "Noms de YHWH")
            case .persons: String(localized: "Personnes")
            case .figures: String(localized: "Figures")
            case .places: String(localized: "Lieux")
            case .peoples: String(localized: "Peuples")
            case .messengers: String(localized: "Messagers")
            case .foreignGods: String(localized: "Dieux des nations")
            }
        }

        /// Les filtres d'une même famille, sous un même titre dans la feuille.
        public enum Family: CaseIterable, Sendable {
            case words, names

            public var label: String {
                switch self {
                case .words: String(localized: "Vocabulaire")
                case .names: String(localized: "Noms")
                }
            }
        }

        /// `nil` pour « Tout », qui est l'absence de filtre.
        public var family: Family? {
            switch self {
            case .all: nil
            case .tagged, .fixed, .verbs, .words: .words
            case .shemot, .divineNames, .persons, .figures, .places, .peoples, .messengers,
                .foreignGods:
                .names
            }
        }

        /// Un nom n'a pas de thème.
        public var showsOnlyNames: Bool { family == .names }

        /// Ceux qui dépendent de ce que le vault écrit dans les fiches (#1109).
        var appearsOnlyWhenFilled: Bool { showsOnlyNames && self != .shemot }

        // **L'ordre des segments est celui de `allCases`.** « Tout » avait été
        // retiré, puis rendu à la demande de Gloire : il montre tout le
        // vocabulaire du glossaire, pas les Shemot, qui vivent dans un autre
        // fichier. Le 16/12/26, Gloire a fait passer Shemot en troisième :
        // « ce n'est pas logique de le mettre après Tout ». Le 23/12/26, « Tout »
        // passe en tête, et devient le filtre d'ouverture : « c'est bizarre de
        // devoir aller chercher le tout ». Suivent les trois espèces. Le
        // 25/12/26, « Verbes » et « Mots » après « Shemot » (#1064). Le
        // 30/12/26, les noms se partagent en sortes (#1109) : la feuille
        // les réunit sous leur titre, et les mots sous le leur.
    }

    /// **La langue où le texte écrit la fiche** (#1063, #1064), combinable
    /// avec chaque filtre : « Verbes · Grec ».
    ///
    /// Un choix plutôt qu'un segment « Grec » : la langue n'est pas une espèce
    /// de fiche, et « Verbes » doit pouvoir dire les verbes grecs seuls.
    public enum LanguageChoice: CaseIterable, Sendable {
        case all
        case hebrew
        case aramaic
        case greek
        case slavonic

        public var label: String {
            switch self {
            case .all: String(localized: "Toutes")
            case .hebrew: String(localized: "Hébreu")
            case .aramaic: String(localized: "Araméen")
            case .greek: String(localized: "Grec")
            case .slavonic: String(localized: "Slavon")
            }
        }

        /// Une fiche entre si l'une de ses langues est celle choisie.
        func admits(_ languages: Set<SourceLanguage>) -> Bool {
            switch self {
            case .all: true
            case .hebrew: languages.contains(.hebrew)
            case .aramaic: languages.contains(.aramaic)
            case .greek: languages.contains(.greek)
            case .slavonic: languages.contains(.slavonic)
            }
        }
    }
}

/// Aucun lexique grec : un corpus d'avant #1063, ou une épreuve qui n'en a
/// pas besoin.
public struct NoSourceLexicon: SourceLexiconRepository {
    public init() {}
    public func entries() throws -> [SourceLexiconEntry] { [] }
    public func definition(of key: String) throws -> [Block] {
        throw SourceLexiconFailure.partMissing(key: key)
    }
}

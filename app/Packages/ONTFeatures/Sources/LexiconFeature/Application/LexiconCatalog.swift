import Foundation
import ONTKit

/// Une rangée du Lexique : un terme du glossaire, un nom propre, ou un mot
/// du lexique grec (#1063).
public enum LexiconRow: Identifiable, Sendable {
    case term(GlossaryEntry)
    case name(ShemEntry)
    case sourceWord(SourceLexiconEntry)

    public var id: String {
        switch self {
        case .term(let entry): "terme:" + entry.lemma
        case .name(let name): "nom:" + name.lemma
        case .sourceWord(let entry): "source:" + entry.key
        }
    }
}

/// Le Lexique, trié et découpé **une fois**, quand il change.
///
/// L'écran le refaisait à chaque passage, et plusieurs fois par passage : avec
/// 3 864 fiches, un seul tri de « Tout » prenait 1,7 s, parce que chaque
/// comparaison repliait à nouveau les deux titres (Gloire, 25/12/26).
struct LexiconCatalog: Sendable {
    typealias Section = TrancheAlphabetique<LexiconRow>

    private struct Item: Sendable {
        let row: LexiconRow
        let letter: String
        let sortKey: String
        /// Les champs où la recherche regarde, déjà repliés.
        let searchable: String
        /// Les langues où le texte écrit la fiche — un nom hébreu et grec est
        /// dans les deux.
        let languages: Set<SourceLanguage>
        /// `nil` pour un nom propre : ni verbe ni mot, il a « Shemot ».
        let nature: WordNature?
        let theme: WordTheme?
        /// Ce que désigne un nom — vide pour un mot (#1109).
        let designates: Set<ShemNature>

        /// Un nom de YHWH n'en est plus : il est rangé parmi les Shemot,
        /// à la demande de Gloire (30/12/26). Il garde l'or, que la rangée tient
        /// de `tagged`.
        var isTagged: Bool {
            if case .term(let entry) = row { entry.tagged && nature != .divineName } else { false }
        }

        var isShem: Bool {
            if case .name = row { true } else { designates.contains(.divineName) }
        }

        /// Un terme du vocabulaire fixé : non balisé, **et porté par une
        /// section du document de référence** (§3).
        ///
        /// Non balisé ne suffit plus. Les fiches de mots courants (`bayit`,
        /// `yom`…) partent aussi en entrées non balisées, sans section : elles
        /// n'ont pas de rendu fixé, et « Vocabulaire fixé » mentirait à les
        /// montrer (#967). Elles restent dans « Tout ».
        var isFixed: Bool {
            if case .term(let entry) = row { !entry.tagged && entry.sourceSection != nil } else { false }
        }
    }

    /// Toutes les fiches, triées une fois.
    private let mixed: [Item]
    private let sectionsWithoutSearch: [LexiconModel.Scope: [Section]]
    /// Les thèmes que porte au moins une fiche, dans l'ordre de `WordTheme`.
    let themes: [WordTheme]
    /// Les langues que porte au moins une fiche : « Slavon » ne paraît pas
    /// devant un corpus qui n'en a pas.
    let languages: [LexiconModel.LanguageChoice]

    /// Les filtres qui montrent quelque chose. Un corpus d'avant #1109 ne dit
    /// pas ce que désigne un nom : « Lieux » y ouvrirait une liste vide.
    var scopes: [LexiconModel.Scope] {
        LexiconModel.Scope.allCases.filter {
            !$0.appearsOnlyWhenFilled || sectionsWithoutSearch[$0]?.isEmpty == false
        }
    }

    private let newRows: Set<LexiconRow.ID>

    init(
        entries: [GlossaryEntry], names shemot: [ShemEntry], sourceWords: [SourceLexiconEntry] = [],
        newRows: Set<LexiconRow.ID> = []
    ) {
        self.newRows = newRows
        let mixed = (entries.map(Self.item) + shemot.map(Self.item) + sourceWords.map(Self.item))
            .sorted(by: Self.precedes)
        self.mixed = mixed
        let present = Set(mixed.compactMap(\.theme))
        themes = WordTheme.allCases.filter(present.contains)
        let written = mixed.reduce(into: Set<SourceLanguage>()) { $0.formUnion($1.languages) }
        languages = LexiconModel.LanguageChoice.allCases.filter { $0 != .all && $0.admits(written) }
        sectionsWithoutSearch = Dictionary(
            uniqueKeysWithValues: LexiconModel.Scope.allCases.map { scope in
                (scope, Self.sections(mixed.filter { Self.belongs($0, to: scope) }))
            })
    }

    /// Les rangées d'un filtre, d'une langue et d'un thème, par lettre.
    ///
    /// Seule la liste sans recherche ni langue est gardée toute prête : les
    /// autres filtrent une liste déjà triée, en un passage.
    func sections(
        scope: LexiconModel.Scope, language: LexiconModel.LanguageChoice = .all,
        theme: WordTheme? = nil, onlyNew: Bool = false, search: String
    ) -> [Section] {
        // Un nom n'a pas de thème : gardé d'un filtre précédent, il viderait
        // « Lieux » sans que rien le dise.
        let theme = scope.showsOnlyNames ? nil : theme
        if search.isEmpty, language == .all, theme == nil, !onlyNew {
            return sectionsWithoutSearch[scope] ?? []
        }
        let needle = search.isEmpty ? nil : SearchEngine.foldQuery(search)
        return Self.sections(mixed.filter { item in
            Self.belongs(item, to: scope) && language.admits(item.languages)
                && (theme == nil || item.theme == theme)
                && (!onlyNew || newRows.contains(item.row.id))
                && (needle.map { item.searchable.contains($0) } ?? true)
        })
    }

    /// En un seul passage : la feuille recompte à chaque choix.
    func counts(_ filter: LexiconFilter, search: String) -> LexiconFilterCounts {
        let needle = search.isEmpty ? nil : SearchEngine.foldQuery(search)
        var counts = LexiconFilterCounts()
        for item in mixed where needle.map({ item.searchable.contains($0) }) ?? true {
            let inScope = Self.belongs(item, to: filter.scope)
            let inLanguage = filter.language.admits(item.languages)
            let inTheme = filter.theme == nil || item.theme == filter.theme
            let isNew = newRows.contains(item.row.id)
            if isNew, inScope, inLanguage, inTheme { counts.new += 1 }
            if filter.onlyNew, !isNew { continue }
            if inScope, inLanguage, inTheme { counts.shown += 1 }
            if inLanguage {
                for scope in LexiconModel.Scope.allCases where Self.belongs(item, to: scope) {
                    // Choisir une sorte de nom rend le thème.
                    if inTheme || scope.showsOnlyNames { counts.scopes[scope, default: 0] += 1 }
                }
            }
            if inScope, inTheme {
                for language in LexiconModel.LanguageChoice.allCases where language.admits(item.languages) {
                    counts.languages[language, default: 0] += 1
                }
            }
            if inScope, inLanguage, let theme = item.theme { counts.themes[theme, default: 0] += 1 }
        }
        return counts
    }

    /// Le filtre d'une fiche (#1064). « Verbes » et « Mots » prennent les
    /// fiches de mots, hébreux comme grecs ; *qāhāl*, mot et verbe, est dans
    /// les deux. Jamais un nom propre : il a « Shemot ».
    private static func belongs(_ item: Item, to scope: LexiconModel.Scope) -> Bool {
        switch scope {
        case .all: true
        case .tagged: item.isTagged
        case .fixed: item.isFixed
        case .shemot: item.isShem
        case .divineNames: item.designates.contains(.divineName)
        case .persons: item.designates.contains(.person)
        case .figures: item.designates.contains(.figure)
        case .places: item.designates.contains(.place)
        case .peoples: item.designates.contains(.people)
        case .messengers: item.designates.contains(.messenger)
        case .foreignGods: item.designates.contains(.foreignGod)
        case .verbs: item.nature?.isVerb ?? false
        case .words: item.nature?.isWord ?? false
        }
    }

    /// Un mot qui montre aussi son grec sort sous les deux langues, comme un nom.
    private static func languages(of entry: GlossaryEntry) -> Set<SourceLanguage> {
        var shown = Set([entry.displayedLanguage].compactMap { $0 })
        if !entry.greek.isEmpty { shown.insert(.greek) }
        return shown
    }

    private static func item(_ entry: GlossaryEntry) -> Item {
        let fields = [
            entry.title, entry.lemma, entry.rendering ?? "", entry.hebrew ?? "",
            entry.forms.joined(separator: " "),
            entry.greek.map(\.form).joined(separator: " "),
        ]
        return item(
            .term(entry), title: entry.title,
            searchable: SearchEngine.fold(fields.joined(separator: " ")),
            languages: languages(of: entry), nature: entry.nature,
            theme: entry.theme,
            designates: entry.nature == .divineName ? [.divineName] : [])
    }

    /// Un mot grec se cherche par son titre, sa clé, sa forme grecque et ses
    /// formes fléchies, dans les deux écritures.
    private static func item(_ entry: SourceLexiconEntry) -> Item {
        let fields = [entry.title, entry.key, entry.form]
            + entry.forms + entry.sourceForms
        return item(
            .sourceWord(entry), title: entry.title,
            searchable: SearchEngine.fold(fields.joined(separator: "\n")),
            languages: [entry.language], nature: entry.nature, theme: entry.theme)
    }

    private static func item(_ name: ShemEntry) -> Item {
        // Un saut de ligne, qu'aucune requête repliée ne contient : une
        // recherche ne s'étend pas d'un champ à l'autre.
        // Ses noms grecs aussi : « Πέτρος » trouve *Kefaʾ*.
        item(
            .name(name), title: name.title,
            searchable: ([name.title, name.lemma] + name.greek.map(\.form) + name.slavonic)
                .map(SearchEngine.fold).joined(separator: "\n"),
            languages: Set(name.languages), nature: nil, designates: Set(name.natures))
    }

    private static func item(
        _ row: LexiconRow, title: String, searchable: String,
        languages: Set<SourceLanguage>, nature: WordNature?, theme: WordTheme? = nil,
        designates: Set<ShemNature> = []
    ) -> Item {
        Item(
            row: row,
            letter: IndexAlphabetique.lettre(de: title),
            sortKey: SearchEngine.fold(title)
                .filter { $0.isLetter || $0.isNumber || $0 == " " },
            searchable: searchable,
            languages: languages,
            nature: nature,
            theme: theme,
            designates: designates)
    }

    /// Par lettre d'abord, celle du rail ; `#` ferme la marche.
    private static func precedes(_ a: Item, _ b: Item) -> Bool {
        guard a.letter == b.letter else {
            if a.letter == "#" { return false }
            return b.letter == "#" || a.letter < b.letter
        }
        return a.sortKey < b.sortKey
    }

    private static func sections(_ items: [Item]) -> [Section] {
        var sections: [Section] = []
        var start = items.startIndex
        while start < items.endIndex {
            let letter = items[start].letter
            let end = items[start...].firstIndex { $0.letter != letter } ?? items.endIndex
            sections.append(Section(lettre: letter, entrees: items[start..<end].map(\.row)))
            start = end
        }
        return sections
    }
}

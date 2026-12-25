import Foundation
import ONTKit

/// Une rangée du Lexique : un terme du glossaire, ou un nom propre.
public enum LexiconRow: Identifiable, Sendable {
    case term(GlossaryEntry)
    case name(ShemEntry)

    public var id: String {
        switch self {
        case .term(let entry): "terme:" + entry.lemma
        case .name(let name): "nom:" + name.lemma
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

        var isTagged: Bool {
            if case .term(let entry) = row { entry.tagged } else { false }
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

    private let terms: [Item]
    private let names: [Item]
    private let mixed: [Item]
    private let sectionsWithoutSearch: [LexiconModel.Scope: [Section]]

    init(entries: [GlossaryEntry], names shemot: [ShemEntry]) {
        let terms = entries.map(Self.item)
        let names = shemot.map(Self.item)
        let mixed = (terms + names).sorted(by: Self.precedes)
        self.terms = terms
        self.names = names
        self.mixed = mixed
        sectionsWithoutSearch = Dictionary(
            uniqueKeysWithValues: LexiconModel.Scope.allCases.map { scope in
                (scope, Self.sections(Self.pool(scope, terms: terms, names: names, mixed: mixed)))
            })
    }

    func sections(scope: LexiconModel.Scope, search: String) -> [Section] {
        guard !search.isEmpty else { return sectionsWithoutSearch[scope] ?? [] }
        let needle = SearchEngine.foldQuery(search)
        return Self.sections(
            Self.pool(scope, terms: terms, names: names, mixed: mixed)
                .filter { $0.searchable.contains(needle) })
    }

    private static func pool(
        _ scope: LexiconModel.Scope, terms: [Item], names: [Item], mixed: [Item]
    ) -> [Item] {
        switch scope {
        case .all: mixed
        case .tagged: terms.filter(\.isTagged)
        case .fixed: terms.filter(\.isFixed)
        case .shemot: names
        }
    }

    private static func item(_ entry: GlossaryEntry) -> Item {
        let fields = [
            entry.title, entry.lemma, entry.rendering ?? "", entry.hebrew ?? "",
            entry.forms.joined(separator: " "),
        ]
        return item(
            .term(entry), title: entry.title,
            searchable: SearchEngine.fold(fields.joined(separator: " ")))
    }

    private static func item(_ name: ShemEntry) -> Item {
        // Un saut de ligne, qu'aucune requête repliée ne contient : une
        // recherche ne s'étend pas d'un champ à l'autre.
        item(
            .name(name), title: name.title,
            searchable: SearchEngine.fold(name.title) + "\n" + SearchEngine.fold(name.lemma))
    }

    private static func item(_ row: LexiconRow, title: String, searchable: String) -> Item {
        Item(
            row: row,
            letter: IndexAlphabetique.lettre(de: title),
            sortKey: SearchEngine.fold(title)
                .filter { $0.isLetter || $0.isNumber || $0 == " " },
            searchable: searchable)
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

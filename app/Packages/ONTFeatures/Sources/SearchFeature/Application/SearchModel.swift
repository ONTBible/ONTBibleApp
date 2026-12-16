import Foundation
import ONTKit
import Observation

/// Le modèle de la recherche.
@MainActor
@Observable
public final class SearchModel {
    private let index: any SearchIndex
    private let glossary: any GlossaryRepository
    private let corpus: any CorpusRepository

    public var query = "" { didSet { run() } }
    public var scope = SearchScope.body { didSet { run() } }
    public private(set) var hits: [SearchHit] = []

    /// Les lemmes du glossaire — pour que taper « chesed » trouve aussi les
    /// passages où le terme ne paraît qu'en hébreu. Calculés une fois : le
    /// macro `@Observable` n'admet pas `lazy`.
    @ObservationIgnored private let lemmas: Set<String>

    public init(
        index: any SearchIndex,
        glossary: any GlossaryRepository,
        corpus: any CorpusRepository
    ) {
        self.index = index
        self.glossary = glossary
        self.corpus = corpus
        self.lemmas = Set(((try? glossary.entries()) ?? []).map(\.lemma))
    }

    private func run() {
        hits = SearchEngine.search(query, in: index.records(), scope: scope, lemmas: lemmas)
    }

    /// Le livre d'un résultat — ses deux noms s'affichent comme dans la Bible
    /// (voir `ONTBookName`), et non plus le seul nom ONT.
    public func book(_ bookId: String) -> BookOutline? {
        corpus.allBooks().first { $0.id == bookId }
    }

    /// Les versets qu'ouvrent les titres de section, par unité — calculés une
    /// fois, à la première demande.
    @ObservationIgnored private var openedVerses: [String: [String: Int]] = [:]

    /// **Le verset d'un résultat** — le sien, ou, pour un titre de section,
    /// le premier verset qui le suit dans son unité.
    ///
    /// L'index donne `0` à un titre : il précède un verset sans en être un.
    /// Gloire, le 11 décembre 2026 : « il n'y a pas le verset » — un titre
    /// trouvé doit mener quelque part. Le titre est retrouvé **par son texte**
    /// dans les blocs de l'unité, pas par son rang : un rang se décale dès que
    /// la presse saute un titre. La prose sans versets n'en a pas, et
    /// n'en reçoit pas.
    public func verse(of hit: SearchHit) -> Int? {
        if let verse = hit.record.verse { return verse }
        guard hit.record.k == .heading else { return nil }
        let unit = hit.record.chapterId
        if openedVerses[unit] == nil {
            openedVerses[unit] = Self.versesOpenedByHeadings(
                in: corpus.chapter(book: hit.record.bookId, id: unit))
        }
        return openedVerses[unit]?[hit.record.t]
    }

    /// Chaque titre de l'unité, plié comme l'index le plie, vers le premier
    /// verset qui le suit.
    static func versesOpenedByHeadings(in chapter: Chapter?) -> [String: Int] {
        guard let chapter else { return [:] }
        var opened: [String: Int] = [:]
        var waiting: [String] = []
        for block in chapter.blocks {
            switch block {
            case .heading(_, let nodes):
                waiting.append(SearchEngine.fold(nodes.plainText()))
            case .verses(let verses):
                if let first = verses.first?.n {
                    for heading in waiting where opened[heading] == nil { opened[heading] = first }
                    waiting.removeAll()
                }
            default:
                break
            }
        }
        return opened
    }
}

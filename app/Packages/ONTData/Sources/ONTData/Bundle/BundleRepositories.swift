import Foundation
import ONTKit

/// Le chargement des données produites par le pipeline.
///
/// Toute la connaissance du format — nom des fichiers, sous-dossiers, schéma
/// JSON — est enfermée ici. Si le pipeline change sa sortie, c'est le seul
/// endroit à toucher.
///
/// Le découpage du chargement est délibéré : l'arborescence des 70 slots et
/// le lexique arrivent au lancement (20 Ko + 76 Ko), le contenu d'un livre
/// seulement quand on l'ouvre (*Bereshit* fait 750 Ko à lui seul), l'index de
/// recherche à la première requête (600 Ko).
public enum BundleLoader {
    public enum Failure: LocalizedError {
        case missing(String)

        public var errorDescription: String? {
            switch self {
            case .missing(let name):
                // Sans guillemets, délibérément : le filet d'expurgation de
                // Sentry masque tout texte cité de plus de douze caractères —
                // c'est ainsi qu'une note de lecteur serait interceptée. Un
                // nom de ressource ne doit pas ressembler à une note, sinon
                // le diagnostic part expurgé et ne dit plus rien.
                "Ressource introuvable dans le bundle : \(name)"  // ne se traduit pas : diagnostic interne
            }
        }
    }

    static func decode<T: Decodable>(
        _ name: String,
        as type: T.Type = T.self,
        subdirectory: String? = nil,
        bundle: Foundation.Bundle
    ) throws -> T {
        let directory = ["data", subdirectory].compactMap(\.self).joined(separator: "/")
        guard
            let url = bundle.url(
                forResource: name,
                withExtension: "json",
                subdirectory: directory
            ) ?? bundle.url(forResource: name, withExtension: "json")
        else {
            throw Failure.missing("\(directory)/\(name).json")
        }
        return try JSONDecoder().decode(T.self, from: try Data(contentsOf: url))
    }
}

// MARK: - Corpus

/// Le corpus, lu du bundle de l'app.
///
/// `@unchecked Sendable` assumé : le cache est protégé par un verrou, et le
/// contenu chargé est immuable une fois décodé.
public final class BundleCorpusRepository: CorpusRepository, @unchecked Sendable {
    private let bundle: Foundation.Bundle
    private let lock = NSLock()
    private var cachedCorpora: [Corpus]?
    private var cachedBooks: [String: Book] = [:]

    public init(bundle: Foundation.Bundle = .main) {
        self.bundle = bundle
    }

    public func corpora() throws -> [Corpus] {
        lock.lock()
        defer { lock.unlock() }

        if let cachedCorpora { return cachedCorpora }
        let file: ONTSchema.CorpusFile = try BundleLoader.decode("corpus", bundle: bundle)
        let sorted = file.corpora.map(Corpus.init).sorted { $0.order < $1.order }
        cachedCorpora = sorted
        return sorted
    }

    public func book(_ id: String) throws -> Book {
        lock.lock()
        defer { lock.unlock() }

        if let cached = cachedBooks[id] { return cached }
        let dto: ONTSchema.Book = try BundleLoader.decode(id, subdirectory: "books", bundle: bundle)
        let book = Book(dto)
        cachedBooks[id] = book
        return book
    }
}

// MARK: - Lexique

public final class BundleGlossaryRepository: GlossaryRepository, @unchecked Sendable {
    private let bundle: Foundation.Bundle
    private let lock = NSLock()
    private var cachedEntries: [GlossaryEntry]?
    private var cachedOccurrences: [String: [Occurrence]]?

    public init(bundle: Foundation.Bundle = .main) {
        self.bundle = bundle
    }

    public func entries() throws -> [GlossaryEntry] {
        lock.lock()
        defer { lock.unlock() }

        if let cachedEntries { return cachedEntries }
        let file: ONTSchema.GlossaryFile = try BundleLoader.decode("glossary", bundle: bundle)
        let entries = file.entries.map(GlossaryEntry.init)
        cachedEntries = entries
        return entries
    }

    public func occurrences(of lemma: String) -> [Occurrence] {
        lock.lock()
        defer { lock.unlock() }

        if cachedOccurrences == nil {
            cachedOccurrences = (try? BundleLoader.decode(
                "occurrences",
                as: ONTSchema.OccurrencesFile.self,
                bundle: bundle
            ))?.byLemma.mapValues { $0.map(Occurrence.init) } ?? [:]
        }
        return cachedOccurrences?[lemma] ?? []
    }
}

// MARK: - Recherche

public final class BundleSearchIndex: SearchIndex, @unchecked Sendable {
    private let bundle: Foundation.Bundle
    private let lock = NSLock()
    private var cached: [SearchRecord]?

    public init(bundle: Foundation.Bundle = .main) {
        self.bundle = bundle
    }

    public func records() -> [SearchRecord] {
        lock.lock()
        defer { lock.unlock() }

        if let cached { return cached }
        let loaded = (try? BundleLoader.decode(
            "search",
            as: ONTSchema.SearchFile.self,
            bundle: bundle
        ))?.records.map(SearchRecord.init) ?? []
        cached = loaded
        return loaded
    }
}

// MARK: - Verset du jour

/// Le vivier quotidien, lu du bundle.
///
/// Chargé paresseusement et gardé : le widget est réveillé, lit une fois,
/// puis meurt. L'app, elle, le relit à chaque changement de jour.
public final class BundleDailyVerseRepository: DailyVerseRepository, @unchecked Sendable {
    private let bundle: Foundation.Bundle
    private let lock = NSLock()
    private var cached: [DailyVerse]?

    public init(bundle: Foundation.Bundle = .main) {
        self.bundle = bundle
    }

    public func pool() -> [DailyVerse] {
        lock.lock()
        defer { lock.unlock() }

        if let cached { return cached }
        let loaded = (try? BundleLoader.decode(
            "daily",
            as: ONTSchema.DailyFile.self,
            bundle: bundle
        ))?.verses.map(DailyVerse.init) ?? []
        cached = loaded
        return loaded
    }
}

// `DailyFile` était déclarée ici, à la main. Elle est engendrée maintenant —
// `ONTSchema.DailyFile` — comme les cinq autres enveloppes de fichier.

/// Les fiches des Shemot, embarquées avec l'app.
///
/// **L'index et les parts**, dans le dossier `shemot/` du paquet — une
/// référence de dossier, voir `project.yml` : sans elle, `shemot/index.json`
/// atterrirait à la racine sous le nom `index.json`, et les parts sous `a.json`,
/// `h.json`. Le lancement ne décode que l'index ; une part se lit à
/// l'ouverture d'une fiche de sa lettre.
///
/// `shemot.json` entier reste le repli d'un paquet construit avant les parts.
///
/// **Dans la langue de l'interface**, fiche par fiche : `shemot/<langue>/`
/// recouvre le français là où il traduit. Voir `ShemotShelf`.
public final class BundleShemotRepository: ShemotRepository, @unchecked Sendable {
    private let bundle: Foundation.Bundle
    private let lock = NSLock()
    private let shelf: ShemotShelf
    private var cachedOccurrences: [String: [Occurrence]]?

    public init(bundle: Foundation.Bundle = .main, language: String? = ShemotLanguage.current) {
        self.bundle = bundle
        self.shelf = ShemotShelf(
            read: { [bundle] path in BundleShemotRepository.read(path, in: bundle) },
            exists: { [bundle] path in BundleShemotRepository.url(path, in: bundle) != nil },
            language: language)
    }

    public func entries() throws -> [ShemEntry] {
        lock.lock()
        defer { lock.unlock() }

        guard let entries = shelf.entries() else {
            throw BundleLoader.Failure.missing(ShemotShelf.indexPath)
        }
        return entries
    }

    public func definition(of lemma: String) throws -> [Block] {
        lock.lock()
        defer { lock.unlock() }

        guard let definition = shelf.definition(of: lemma) else {
            throw ShemDefinitionFailure.unavailable(lemma: lemma)
        }
        return definition
    }

    public func translatedTitles() -> [String: String]? {
        lock.lock()
        defer { lock.unlock() }
        return shelf.translatedTitles()
    }

    public func translatedDefinition(of lemma: String) -> [Block]? {
        lock.lock()
        defer { lock.unlock() }
        return shelf.translatedDefinition(of: lemma)
    }

    public func occurrences(of lemma: String) -> [Occurrence] {
        lock.lock()
        defer { lock.unlock() }

        if cachedOccurrences == nil {
            cachedOccurrences = (try? BundleLoader.decode(
                "occurrences",
                as: ONTSchema.OccurrencesFile.self,
                bundle: bundle
            ))?.byShem.mapValues { $0.map(Occurrence.init) } ?? [:]
        }
        return cachedOccurrences?[lemma] ?? []
    }

    /// Un fichier des Shemot dans le paquet.
    ///
    /// **Les parts sans repli à plat**, comme les langues sources : faute de
    /// `shemot/a.json`, un `a.json` à la racine ne serait pas une part.
    /// `shemot.json`, lui, a toujours été aplati avec le reste du corpus.
    static func read(_ path: String, in bundle: Foundation.Bundle) -> Data? {
        url(path, in: bundle).flatMap { try? Data(contentsOf: $0) }
    }

    /// Où ce fichier vit dans le paquet ; `nil` s'il n'y est pas.
    static func url(_ path: String, in bundle: Foundation.Bundle) -> URL? {
        if path == ShemotShelf.wholePath {
            return bundle.url(forResource: "shemot", withExtension: "json", subdirectory: "data")
                ?? bundle.url(forResource: "shemot", withExtension: "json")
        }
        guard let (folder, name) = BundleSourcesRepository.decouper(path) else { return nil }
        return bundle.url(forResource: name, withExtension: "json", subdirectory: folder)
    }
}

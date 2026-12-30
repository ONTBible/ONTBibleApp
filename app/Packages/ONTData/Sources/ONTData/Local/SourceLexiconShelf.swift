import Foundation
import ONTKit

/// Le lexique d'une langue source dans **une** source — un dossier du disque,
/// ou le paquet (#1063).
///
///     lexiques/grc/index.json     toutes les fiches, sans corps
///     lexiques/grc/<part>.json    les corps, sous 200 Kio chacune
///
/// ## Une génération entière, ou rien
///
/// Le nom d'une part change quand une fiche s'ajoute à côté d'elle : `ka_ke`
/// peut devenir `ka` et `ke`. Un index neuf posé à côté de parts anciennes
/// nommerait donc des fichiers absents. `isComplete` dit si l'index **et
/// toutes les parts qu'il nomme** sont là : sinon, la source ne sert pas, et
/// l'on prend l'autre en bloc. Même règle qu'Android.
///
/// ## Qui la protège
///
/// Personne ici : elle est tenue sous le verrou du dépôt qui la possède.
final class SourceLexiconShelf {
    private let read: (String) -> Data?
    private let exists: (String) -> Bool
    let language: String
    private var loaded: Loaded??
    private var parts: [String: [String: [Block]]] = [:]

    private struct Loaded {
        let entries: [SourceLexiconEntry]
        let partOf: [String: String]
    }

    init(
        language: String = "grc",  // ne se traduit pas : code ISO 639
        read: @escaping (String) -> Data?,
        exists: ((String) -> Bool)? = nil
    ) {
        self.language = language
        self.read = read
        self.exists = exists ?? { read($0) != nil }
    }

    static func indexPath(_ language: String) -> String {
        "lexiques/\(language)/index.json"  // ne se traduit pas : chemin de fichier
    }

    static func partPath(_ language: String, _ part: String) -> String {
        "lexiques/\(language)/\(part).json"  // ne se traduit pas : chemin de fichier
    }

    /// Les fiches, sans corps ; `nil` si cette source n'a pas d'index lisible.
    func entries() -> [SourceLexiconEntry]? { load()?.entries }

    /// L'index est là, et chaque part qu'il nomme aussi.
    var isComplete: Bool {
        guard let loaded = load() else { return false }
        return Set(loaded.partOf.values).allSatisfy {
            exists(Self.partPath(language, $0))
        }
    }

    /// Le corps d'une fiche ; `nil` si sa part manque ou ne la porte pas.
    func definition(of key: String) -> [Block]? {
        guard let part = load()?.partOf[key] else { return nil }
        if let cached = parts[part] { return cached[key] }
        guard let data = read(Self.partPath(language, part)),
              let file = try? JSONDecoder().decode(ONTSchema.LexiconPartFile.self, from: data)
        else { return nil }
        let definitions = file.definitions.mapValues { $0.map(Block.init) }
        parts[part] = definitions
        return definitions[key]
    }

    private func load() -> Loaded? {
        if let loaded { return loaded }
        let result: Loaded? = read(Self.indexPath(language)).flatMap { data in
            guard let file = try? JSONDecoder().decode(ONTSchema.LexiconIndexFile.self, from: data)
            else { return nil }
            var partOf: [String: String] = [:]
            // Une clé de part arrive du réseau : jamais `/` ni `.`.
            for entry in file.entries where ShemotShelf.isSafePartKey(entry.part) {
                partOf[entry.key] = entry.part
            }
            return Loaded(entries: file.entries.map(SourceLexiconEntry.init), partOf: partOf)
        }
        loaded = .some(result)
        return result
    }
}

/// Le lexique grec embarqué — `lexiques/grc/` est une référence de dossier du
/// paquet, comme `shemot/` (voir `project.yml`).
public final class BundleSourceLexiconRepository: SourceLexiconRepository, @unchecked Sendable {
    private let lock = NSLock()
    private let shelf: SourceLexiconShelf

    public init(bundle: Foundation.Bundle = .main) {
        shelf = SourceLexiconShelf(
            read: { BundleShemotRepository.read($0, in: bundle) },
            exists: { BundleShemotRepository.url($0, in: bundle) != nil })
    }

    public func entries() throws -> [SourceLexiconEntry] {
        lock.lock()
        defer { lock.unlock() }
        return shelf.entries() ?? []
    }

    public func definition(of key: String) throws -> [Block] {
        lock.lock()
        defer { lock.unlock() }
        guard let definition = shelf.definition(of: key) else {
            throw SourceLexiconFailure.partMissing(key: key)
        }
        return definition
    }
}

/// Le lexique grec du disque quand il y est **entier**, celui du paquet sinon.
///
/// Pas de mélange fichier par fichier, à l'inverse du reste du corpus : voir
/// `SourceLexiconShelf`, « une génération entière, ou rien ».
public final class DiskSourceLexiconRepository: SourceLexiconRepository, @unchecked Sendable {
    private var dossier: URL
    private let socle: any SourceLexiconRepository
    private let lock = NSLock()
    private var shelf: SourceLexiconShelf
    private var diskIsComplete: Bool?

    public init(
        dossier: URL = CorpusUpdater.dossierParDefaut(),
        socle: any SourceLexiconRepository = BundleSourceLexiconRepository()
    ) {
        self.dossier = dossier
        self.socle = socle
        self.shelf = Self.shelf(in: dossier)
    }

    private static func shelf(in folder: URL) -> SourceLexiconShelf {
        SourceLexiconShelf(
            read: { try? Data(contentsOf: folder.appendingPathComponent($0)) },
            exists: { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) })
    }

    /// Le disque, s'il porte une génération entière. Le verrou est tenu.
    private func diskShelf() -> SourceLexiconShelf? {
        if diskIsComplete == nil { diskIsComplete = shelf.isComplete }
        return diskIsComplete == true ? shelf : nil
    }

    public func entries() throws -> [SourceLexiconEntry] {
        lock.lock()
        let fromDisk = diskShelf()?.entries()
        lock.unlock()
        if let fromDisk { return fromDisk }
        return try socle.entries()
    }

    public func definition(of key: String) throws -> [Block] {
        lock.lock()
        let disk = diskShelf()
        let fromDisk = disk?.definition(of: key)
        lock.unlock()
        if let fromDisk { return fromDisk }
        // Le disque est entier mais sa part a disparu depuis : la dire
        // absente plutôt que de servir un corps d'une autre génération.
        if disk != nil { throw SourceLexiconFailure.partMissing(key: key) }
        return try socle.definition(of: key)
    }

    /// Oublie ce qui est en mémoire, après une mise à jour.
    public func oublier() {
        lock.lock()
        defer { lock.unlock() }
        shelf = Self.shelf(in: dossier)
        diskIsComplete = nil
    }

    /// Voir `DiskCorpusRepository.regarder(_:)`.
    public func regarder(_ nouveau: URL) {
        lock.lock()
        defer { lock.unlock() }
        dossier = nouveau
        shelf = Self.shelf(in: nouveau)
        diskIsComplete = nil
    }
}

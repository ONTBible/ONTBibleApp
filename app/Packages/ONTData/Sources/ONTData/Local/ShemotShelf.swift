import Foundation
import ONTKit

/// Les fiches de Shem d'**une** source — un dossier du disque, ou le bundle.
///
/// ## Deux formes, et l'index l'emporte
///
/// Depuis le 24 décembre 2026, le pipeline émet les fiches deux fois :
///
///     shemot/index.json     toutes les fiches, sans corps
///     shemot/<part>.json    les corps, une part par lettre
///     shemot.json           tout, entier — le site et les anciennes versions
///
/// Une source qui porte l'index est lue par lui : la liste se décode en
/// 450 Ko au lieu de 16,8 Mo, et une part ne se lit qu'à l'ouverture d'une
/// fiche de sa lettre. Une source qui ne porte que `shemot.json` est lue
/// entière, comme avant — c'est le disque d'une app servie par un site qui ne
/// publie pas encore les parts, ou un bundle construit avant elles.
///
/// ## Qui la protège
///
/// Personne ici : elle est tenue sous le verrou du dépôt qui la possède.
/// Elle n'en a pas un à elle, pour que le dépôt puisse rendre le sien avant
/// d'interroger son socle.
final class ShemotShelf {
    /// Lit un fichier de la source par son chemin relatif — `shemot/a.json`.
    private let read: (String) -> Data?
    private var loaded: Loaded??
    private var parts: [String: [String: [Block]]] = [:]

    private enum Loaded {
        /// L'index, et pour chaque lemme la part qui porte son corps.
        case split(entries: [ShemEntry], partOf: [String: String])
        /// `shemot.json` entier, corps compris.
        case whole(entries: [ShemEntry], definitions: [String: [Block]])
    }

    init(read: @escaping (String) -> Data?) {
        self.read = read
    }

    static let indexPath = "shemot/index.json"  // ne se traduit pas : chemin de fichier
    static let wholePath = "shemot.json"  // ne se traduit pas : chemin de fichier

    static func partPath(_ part: String) -> String {
        "shemot/\(part).json"  // ne se traduit pas : chemin de fichier
    }

    /// Une clé de part qui ne peut désigner qu'un fichier du dossier `shemot/`.
    ///
    /// Elle arrive du réseau — par l'index, ou par le manifeste publié. Le
    /// pipeline n'écrit que `a`–`z` et `_` ; on tolère chiffres et tiret pour
    /// ne pas lier ce garde-fou à la règle du jour, mais jamais `/` ni `.`.
    static func isSafePartKey(_ key: String) -> Bool {
        !key.isEmpty && key.unicodeScalars.allSatisfy { scalar in
            ("a"..."z").contains(scalar) || ("0"..."9").contains(scalar)
                || scalar == "_" || scalar == "-"
        }
    }

    /// Les fiches de cette source, sans corps ; `nil` si elle n'en porte pas.
    func entries() -> [ShemEntry]? {
        switch load() {
        case .split(let entries, _), .whole(let entries, _): entries
        case nil: nil
        }
    }

    /// Vrai si cette source porte des fiches, sous l'une ou l'autre forme.
    var carriesShemot: Bool { load() != nil }

    /// Le corps d'une fiche ; `nil` si cette source ne peut pas le donner.
    func definition(of lemma: String) -> [Block]? {
        switch load() {
        case .split(_, let partOf):
            guard let part = partOf[lemma] else { return nil }
            return definitions(inPart: part)?[lemma]
        case .whole(_, let definitions):
            return definitions[lemma]
        case nil:
            return nil
        }
    }

    private func load() -> Loaded? {
        if let loaded { return loaded }
        let result = loadIndex() ?? loadWhole()
        loaded = .some(result)
        return result
    }

    private func loadIndex() -> Loaded? {
        guard let file: ONTSchema.ShemotIndexFile = decode(Self.indexPath) else { return nil }
        var partOf: [String: String] = [:]
        for entry in file.entries where Self.isSafePartKey(entry.part) {
            partOf[entry.lemma] = entry.part
        }
        return .split(entries: file.entries.map(ShemEntry.init), partOf: partOf)
    }

    private func loadWhole() -> Loaded? {
        guard let file: ONTSchema.ShemotFile = decode(Self.wholePath) else { return nil }
        let definitions = Dictionary(
            file.entries.map { ($0.lemma, $0.definition.map(Block.init)) },
            uniquingKeysWith: { first, _ in first })
        return .whole(entries: file.entries.map(ShemEntry.init), definitions: definitions)
    }

    /// Une part, lue une fois puis gardée.
    ///
    /// Un échec n'est pas retenu : la part peut arriver par la synchronisation
    /// suivante, et la fiche rouverte doit alors la trouver.
    private func definitions(inPart part: String) -> [String: [Block]]? {
        if let cached = parts[part] { return cached }
        guard let file: ONTSchema.ShemotPartFile = decode(Self.partPath(part)) else { return nil }
        let definitions = file.definitions.mapValues { $0.map(Block.init) }
        parts[part] = definitions
        return definitions
    }

    private func decode<T: Decodable>(_ path: String) -> T? {
        guard let data = read(path) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}

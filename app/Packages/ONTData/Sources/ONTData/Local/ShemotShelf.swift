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
/// ## Les fiches traduites, fiche par fiche
///
/// Depuis la même date, le pipeline émet aussi chaque langue du vault :
///
///     shemot/<langue>/index.json    les titres traduits, des seules fiches traduites
///     shemot/<langue>/<part>.json   leurs corps, sous la clé de part du français
///
/// Une source lue dans une langue rend, **pour chaque fiche**, le titre et le
/// corps traduits s'ils y sont, le français sinon. L'hébreu, le Strong et les
/// formes ne changent pas avec la langue : ils restent ceux de l'index
/// français.
///
/// **Une fiche ne passe à la langue que si son corps traduit est là** — si
/// sa part existe dans la langue. Sinon elle reste entièrement française,
/// titre compris : un titre anglais sur un corps français serait une fiche
/// incohérente. C'est le cas de toute une langue dont le paquet n'embarque
/// que l'index ; une part téléchargée fait basculer ses fiches au prochain
/// chargement de l'étagère.
///
/// ## Qui la protège
///
/// Personne ici : elle est tenue sous le verrou du dépôt qui la possède.
/// Elle n'en a pas un à elle, pour que le dépôt puisse rendre le sien avant
/// d'interroger son socle.
final class ShemotShelf {
    /// Lit un fichier de la source par son chemin relatif — `shemot/a.json`.
    private let read: (String) -> Data?
    /// Vrai si le fichier existe — sans le lire ni le décoder.
    private let exists: (String) -> Bool
    /// La langue des fiches traduites, en code du vault ; `nil` : le français.
    let language: String?
    private var loaded: Loaded??
    private var parts: [String: [String: [Block]]] = [:]
    private var translationIndexCache: [String: String]??
    /// Part → sa présence dans la langue, testée une fois par chargement.
    private var translatedPartPresence: [String: Bool] = [:]
    private var translatedParts: [String: [String: [Block]]] = [:]

    private enum Loaded {
        /// L'index, et pour chaque lemme la part qui porte son corps.
        case split(entries: [ShemEntry], partOf: [String: String])
        /// `shemot.json` entier, corps compris.
        case whole(entries: [ShemEntry], definitions: [String: [Block]])
    }

    init(
        read: @escaping (String) -> Data?,
        exists: ((String) -> Bool)? = nil,
        language: String? = nil
    ) {
        self.read = read
        self.exists = exists ?? { read($0) != nil }
        self.language = language.flatMap { Self.isSafeLanguage($0) ? $0 : nil }
    }

    static let indexPath = "shemot/index.json"  // ne se traduit pas : chemin de fichier
    static let wholePath = "shemot.json"  // ne se traduit pas : chemin de fichier

    static func partPath(_ part: String) -> String {
        "shemot/\(part).json"  // ne se traduit pas : chemin de fichier
    }

    static func translationIndexPath(_ language: String) -> String {
        "shemot/\(language)/index.json"  // ne se traduit pas : chemin de fichier
    }

    static func translationPartPath(_ language: String, _ part: String) -> String {
        "shemot/\(language)/\(part).json"  // ne se traduit pas : chemin de fichier
    }

    /// Un code de langue qui ne peut désigner qu'un dossier de `shemot/` —
    /// `en`, `zh-Hans`. Il arrive du manifeste publié : jamais `/` ni `.`.
    static func isSafeLanguage(_ code: String) -> Bool {
        !code.isEmpty && code.unicodeScalars.allSatisfy { scalar in
            ("a"..."z").contains(scalar) || ("A"..."Z").contains(scalar)
                || ("0"..."9").contains(scalar) || scalar == "-"
        }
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

    // MARK: - Dans la langue, fiche par fiche

    /// Les fiches de cette source, sans corps, titres traduits là où la
    /// langue porte le titre **et** le corps ; `nil` si elle n'a pas de fiches.
    func entries() -> [ShemEntry]? {
        frenchEntries().map { Self.overlay($0, titles: translatedTitles()) }
    }

    /// Le corps d'une fiche, traduit s'il l'est, français sinon ; `nil` si
    /// cette source ne peut donner ni l'un ni l'autre.
    func definition(of lemma: String) -> [Block]? {
        translatedDefinition(of: lemma) ?? frenchDefinition(of: lemma)
    }

    /// Les fiches, chacune sous son titre traduit quand `titles` en porte un.
    static func overlay(_ entries: [ShemEntry], titles: [String: String]?) -> [ShemEntry] {
        guard let titles, !titles.isEmpty else { return entries }
        return entries.map { entry in
            guard let title = titles[entry.lemma] else { return entry }
            return ShemEntry(
                lemma: entry.lemma, title: title, hebrew: entry.hebrew, forms: entry.forms,
                bodyCount: entry.bodyCount, glossCount: entry.glossCount,
                language: entry.language, greek: entry.greek, slavonic: entry.slavonic,
                natures: entry.natures)
        }
    }

    // MARK: - La couche de la langue

    /// L'index de la langue tel qu'il est publié — lemme → titre, corps
    /// présent ou non — ; `nil` si cette source ne porte pas la langue, ou si
    /// elle est lue en français.
    ///
    /// Il dit ce que la langue **traduit**, pas ce qui peut s'afficher : pour
    /// cela, `translatedTitles()`.
    func translationIndex() -> [String: String]? {
        if let translationIndexCache { return translationIndexCache }
        let titles: [String: String]? = language.flatMap { language in
            let file: ONTSchema.ShemotTranslationIndexFile? = decode(
                Self.translationIndexPath(language))
            return file?.titles
        }
        translationIndexCache = .some(titles)
        return titles
    }

    /// Les titres traduits **des seules fiches dont le corps traduit est
    /// là** ; `nil` si cette source ne porte pas la langue.
    ///
    /// La présence se teste sur la part que l'index français nomme, par un
    /// simple test d'existence : rien n'est décodé pour dessiner la liste.
    func translatedTitles() -> [String: String]? {
        guard let index = translationIndex() else { return nil }
        guard let language, case .split(_, let partOf) = load() else { return [:] }
        return index.filter { lemma, _ in
            guard let part = partOf[lemma] else { return false }
            if let known = translatedPartPresence[part] { return known }
            let present = exists(Self.translationPartPath(language, part))
            translatedPartPresence[part] = present
            return present
        }
    }

    /// Le corps traduit d'une fiche ; `nil` si la langue ne la traduit pas,
    /// ou si sa part n'est pas là.
    ///
    /// La part est celle que l'index **français** de cette source nomme : le
    /// pipeline range les deux sous la même clé.
    func translatedDefinition(of lemma: String) -> [Block]? {
        guard let language, translatedTitles()?[lemma] != nil,
              case .split(_, let partOf) = load(), let part = partOf[lemma]
        else { return nil }
        if let cached = translatedParts[part] { return cached[lemma] }
        guard let file: ONTSchema.ShemotPartFile = decode(
            Self.translationPartPath(language, part))
        else { return nil }
        let definitions = file.definitions.mapValues { $0.map(Block.init) }
        translatedParts[part] = definitions
        return definitions[lemma]
    }

    // MARK: - Le français

    /// Les fiches de cette source, sans corps, en français ; `nil` si elle
    /// n'en porte pas.
    func frenchEntries() -> [ShemEntry]? {
        switch load() {
        case .split(let entries, _), .whole(let entries, _): entries
        case nil: nil
        }
    }

    /// Vrai si cette source porte des fiches, sous l'une ou l'autre forme.
    var carriesShemot: Bool { load() != nil }

    /// Le corps français d'une fiche ; `nil` si cette source ne peut pas le
    /// donner.
    func frenchDefinition(of lemma: String) -> [Block]? {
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

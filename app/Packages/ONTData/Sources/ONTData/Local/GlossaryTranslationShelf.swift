import Foundation
import ONTKit

/// Les mots d'or traduits d'**une** source — un dossier du disque, ou le
/// paquet — dans **une** langue.
///
///     glossary/<langue>/index.json    lemme → titre traduit et part du corps
///     glossary/<langue>/<part>.json   les corps, une part par initiale
///
/// Le français n'est pas ici : `glossary.json` le porte entier, avec tout ce
/// qui ne se traduit pas — l'hébreu, les formes, le rendu, les comptes.
///
/// **Une fiche ne passe à la langue que si son corps traduit est là**, comme
/// les fiches de Shem (`ShemotShelf`) : un titre traduit sur un corps
/// français serait une fiche incohérente. Une langue dont le paquet
/// n'embarque que l'index laisse donc toutes ses fiches en français, jusqu'à
/// ce que ses parts descendent.
///
/// Sans verrou à elle : le dépôt qui la possède la tient sous le sien.
final class GlossaryTranslationShelf {
    struct Translation: Equatable {
        let title: String
        let definition: [Block]
    }

    private let read: (String) -> Data?
    let language: String
    private var indexCache: [String: ONTSchema.GlossaryTranslationIndexEntry]??
    private var parts: [String: [String: [Block]]] = [:]

    init(read: @escaping (String) -> Data?, language: String) {
        self.read = read
        self.language = language
    }

    static func indexPath(_ language: String) -> String {
        "glossary/\(language)/index.json"  // ne se traduit pas : chemin de fichier
    }

    static func partPath(_ language: String, _ part: String) -> String {
        "glossary/\(language)/\(part).json"  // ne se traduit pas : chemin de fichier
    }

    /// Ce que la langue **traduit** selon cette source ; `nil` si elle ne
    /// porte pas la langue. Ne dit pas ce qui peut s'afficher : pour cela,
    /// `translation(of:)`.
    func index() -> [String: ONTSchema.GlossaryTranslationIndexEntry]? {
        if let indexCache { return indexCache }
        let file: ONTSchema.GlossaryTranslationIndexFile? =
            ShemotShelf.isSafeLanguage(language) ? decode(Self.indexPath(language)) : nil
        // Une clé de part arrive du réseau : jamais hors du dossier.
        let entries = file?.entries.filter { ShemotShelf.isSafePartKey($0.value.part) }
        indexCache = .some(entries)
        return entries
    }

    /// Le titre et le corps traduits d'un mot d'or ; `nil` si la langue ne le
    /// traduit pas, ou si la part de son corps n'est pas là.
    func translation(of lemma: String) -> Translation? {
        guard let entry = index()?[lemma],
              let definition = definitions(inPart: entry.part)?[lemma]
        else { return nil }
        return Translation(title: entry.title, definition: definition)
    }

    /// Une part, lue une fois puis gardée. Un échec n'est pas retenu : la
    /// part peut arriver par la synchronisation suivante.
    private func definitions(inPart part: String) -> [String: [Block]]? {
        if let cached = parts[part] { return cached }
        guard let file: ONTSchema.ShemotPartFile = decode(Self.partPath(language, part))
        else { return nil }
        let definitions = file.definitions.mapValues { $0.map(Block.init) }
        parts[part] = definitions
        return definitions
    }

    private func decode<T: Decodable>(_ path: String) -> T? {
        guard let data = read(path) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}

/// Les mots d'or dans la langue de l'interface, **variante régionale
/// comprise** : `en-GB`, puis `en`, puis le français — fiche par fiche.
///
/// Un étage par dossier du vault, et dans chaque étage le disque sur le
/// paquet, avec le partage des fiches de Shem : **le disque fait foi quand il
/// porte la langue**. Une fiche que son index ne nomme plus n'est plus
/// traduite, même si le paquet la traduisait ; une fiche qu'il nomme mais dont
/// la part n'est pas descendue se lit dans le paquet.
struct GlossaryTranslations {
    private struct Layer {
        let disk: GlossaryTranslationShelf
        let bundle: GlossaryTranslationShelf

        func translation(of lemma: String) -> GlossaryTranslationShelf.Translation? {
            if let published = disk.index(), published[lemma] == nil { return nil }
            return disk.translation(of: lemma) ?? bundle.translation(of: lemma)
        }
    }

    private let layers: [Layer]

    /// - Parameter languages: les dossiers à lire, du plus particulier au
    ///   plus général ; vide pour le français seul.
    init(folder: URL, bundle: Foundation.Bundle, languages: [String]) {
        layers = languages.filter(ShemotShelf.isSafeLanguage).map { language in
            Layer(
                disk: GlossaryTranslationShelf(
                    read: { path in try? Data(contentsOf: folder.appendingPathComponent(path)) },
                    language: language),
                bundle: GlossaryTranslationShelf(
                    read: { path in BundleShemotRepository.read(path, in: bundle) },
                    language: language))
        }
    }

    /// Chaque entrée sous son titre et son corps traduits quand un étage les
    /// porte tous deux ; la française, intacte, sinon.
    ///
    /// **Seuls le titre et le corps changent.** L'hébreu, les formes, le
    /// rendu et les comptes ne se traduisent pas.
    func overlay(_ entries: [GlossaryEntry]) -> [GlossaryEntry] {
        guard !layers.isEmpty else { return entries }
        return entries.map { entry in
            guard let translation = layers.lazy
                .compactMap({ $0.translation(of: entry.lemma) }).first
            else { return entry }
            return GlossaryEntry(
                lemma: entry.lemma, title: translation.title, tagged: entry.tagged,
                forms: entry.forms, hebrew: entry.hebrew, rendering: entry.rendering,
                definition: translation.definition, taggingNote: entry.taggingNote,
                firstUse: entry.firstUse, sourceSection: entry.sourceSection,
                count: entry.count, bodyCount: entry.bodyCount, glossCount: entry.glossCount,
                nature: entry.nature, language: entry.language, greek: entry.greek,
                theme: entry.theme)
        }
    }
}

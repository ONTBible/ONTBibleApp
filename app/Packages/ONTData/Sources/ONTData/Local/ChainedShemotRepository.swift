import Foundation
import ONTKit

/// Les fiches de Shem dans la langue de l'interface, **variante régionale
/// comprise** : `en-GB`, puis `en`, puis le français — fiche par fiche.
///
/// ## Un étage par dossier du vault
///
/// Chaque code de `ShemotLanguage.chain` reçoit son propre
/// `DiskShemotRepository` sur son propre `BundleShemotRepository`. Un étage ne
/// connaît qu'une langue, et il applique seul la règle de #911 : une fiche ne
/// passe à sa langue que si son corps traduit y est, du disque ou du paquet.
///
/// Ce dépôt-ci ne fait qu'**interroger les étages dans l'ordre**. Le plus
/// particulier répond d'abord ; ce qu'il ne traduit pas descend à l'étage
/// suivant ; le dernier rend le français quand lui non plus ne traduit pas.
///
/// ## Pourquoi pas une liste de langues dans `ShemotShelf`
///
/// Le partage disque / paquet de `DiskShemotRepository` se décide **par
/// langue** : « le disque fait foi quand il porte la langue ». Une étagère à
/// deux langues aurait mêlé les deux questions — un titre `en` du disque sur
/// un corps `en-GB` du paquet. Empiler des dépôts entiers garde chaque langue
/// cohérente, et ne touche à rien de ce que #911 a éprouvé.
public final class ChainedShemotRepository: ShemotRepository, @unchecked Sendable {
    /// Du plus particulier au plus général ; jamais vide.
    private let layers: [DiskShemotRepository]

    /// - Parameter languages: les dossiers du vault à lire, dans l'ordre ;
    ///   vide pour le français seul.
    public init(
        dossier: URL = CorpusUpdater.dossierParDefaut(),
        bundle: Foundation.Bundle = .main,
        languages: [String] = ShemotLanguage.chain
    ) {
        let codes: [String?] = languages.isEmpty ? [nil] : languages
        self.layers = codes.map { code in
            DiskShemotRepository(
                dossier: dossier,
                socle: BundleShemotRepository(bundle: bundle, language: code),
                language: code)
        }
    }

    /// La liste du dernier étage — le français, titres de sa langue posés —,
    /// puis les titres de chaque variante par-dessus, la plus particulière en
    /// dernier pour qu'elle l'emporte.
    public func entries() throws -> [ShemEntry] {
        guard let base = layers.last else { return [] }
        return try layers.dropLast().reversed().reduce(base.entries()) { entries, variant in
            ShemotShelf.overlay(entries, titles: variant.translatedTitles())
        }
    }

    public func definition(of lemma: String) throws -> [Block] {
        guard let base = layers.last else { throw ShemDefinitionFailure.unavailable(lemma: lemma) }
        return try layers.dropLast().lazy.compactMap { $0.translatedDefinition(of: lemma) }.first
            ?? base.definition(of: lemma)
    }

    public func occurrences(of lemma: String) -> [Occurrence] {
        layers.last?.occurrences(of: lemma) ?? []
    }

    /// Les titres affichables, tous étages confondus ; `nil` quand aucun
    /// étage ne porte sa langue.
    public func translatedTitles() -> [String: String]? {
        layers.reversed().reduce(nil as [String: String]?) { merged, layer in
            guard let titles = layer.translatedTitles() else { return merged }
            return (merged ?? [:]).merging(titles) { _, particular in particular }
        }
    }

    public func translatedDefinition(of lemma: String) -> [Block]? {
        layers.lazy.compactMap { $0.translatedDefinition(of: lemma) }.first
    }

    /// Oublie ce qui est en mémoire, après une mise à jour.
    public func oublier() {
        layers.forEach { $0.oublier() }
    }

    /// Chaque étage suit le corpus : voir `DiskShemotRepository.regarder(_:)`.
    public func regarder(_ nouveau: URL) {
        layers.forEach { $0.regarder(nouveau) }
    }
}

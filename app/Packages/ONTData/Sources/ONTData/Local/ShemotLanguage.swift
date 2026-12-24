import Foundation

/// La langue dans laquelle les fiches de Shem s'affichent : celle de
/// l'interface, ramenée aux codes de dossier du vault.
///
/// Le vault range ses traductions sous `traductions/<code>/lexique/`, et le
/// pipeline les émet sous `shemot/<code>/`. Les codes sont ceux des sept
/// langues de l'interface ; le français n'en a pas, puisque `lexique/` le
/// porte. Une langue que le vault ne traduit pas retombe sur le français.
///
/// ## Une variante régionale, par-dessus sa langue
///
/// `traductions/en-GB/lexique/` ne porte que les fiches dont l'orthographe
/// britannique diffère de l'anglais. Un lecteur britannique lit donc **deux**
/// dossiers, dans l'ordre : `en-GB`, puis `en`, puis le français — fiche par
/// fiche. D'où `chain`, une liste, là où `current` ne rend qu'un code.
public enum ShemotLanguage {
    /// Les codes de dossier que le pipeline peut émettre.
    public static let vaultCodes: Set<String> = ["en", "de", "es", "he", "ja", "zh-Hans"]  // ne se traduit pas : codes de langue

    /// La langue de l'interface en cours, ou `nil` pour le français.
    ///
    /// `preferredLocalizations` et non `Locale.current` : c'est la langue
    /// dans laquelle l'app s'affiche réellement — l'une de ses localisations —,
    /// pas la région de l'appareil.
    public static var current: String? {
        vaultCode(for: Foundation.Bundle.main.preferredLocalizations.first)
    }

    /// Les dossiers du vault à lire pour l'interface en cours, du plus
    /// particulier au plus général — `["en-GB", "en"]`, `["de"]`, ou `[]`
    /// pour le français.
    public static var chain: [String] {
        chain(
            for: Foundation.Bundle.main.preferredLocalizations.first,
            region: Locale.current.region?.identifier)
    }

    /// Les variantes régionales que le vault porte : langue → région → dossier.
    static let regionalVariants: [String: [String: String]] = ["en": ["GB": "en-GB"]]  // ne se traduit pas : codes de langue

    /// La chaîne des dossiers pour une localisation et une région d'appareil.
    ///
    /// **La région vient de l'appareil, pas de la localisation.** L'app n'a
    /// qu'une localisation anglaise, `en` : un iPhone réglé sur « English
    /// (UK) » la reçoit telle quelle, et seul `Locale.current.region` dit
    /// qu'il est britannique.
    public static func chain(for localization: String?, region: String?) -> [String] {
        guard let language = vaultCode(for: localization) else { return [] }
        guard let region, let variant = regionalVariants[language]?[region.uppercased()] else {
            return [language]
        }
        return [variant, language]
    }

    /// Le code du vault pour une localisation — `en-GB` → `en`,
    /// `zh-Hans-CN` → `zh-Hans` —, ou `nil` pour le français et toute langue
    /// que le vault ne porte pas.
    public static func vaultCode(for localization: String?) -> String? {
        guard let localization else { return nil }
        let subtags = localization.replacingOccurrences(of: "_", with: "-")
            .lowercased()
            .split(separator: "-")
            .map(String.init)
        guard let language = subtags.first else { return nil }
        switch language {
        case "zh":
            // Le chinois traduit est le simplifié. Le traditionnel n'a pas de
            // fiches : il lit le français plutôt qu'une autre écriture.
            let traditional = subtags.contains { ["hant", "tw", "hk", "mo"].contains($0) }
            return traditional ? nil : "zh-Hans"
        case "iw":
            // L'ancien code de l'hébreu, que certains systèmes rendent encore.
            return "he"
        default:
            return vaultCodes.contains(language) ? language : nil
        }
    }
}

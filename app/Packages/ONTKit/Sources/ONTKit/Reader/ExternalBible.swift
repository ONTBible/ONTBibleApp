import Foundation

/// **Une Bible d'une autre app**, où ouvrir un verset que l'ONT ne porte pas
/// encore — demande de Gloire, 10 décembre 2026. La plupart des renvois du
/// corpus visent des livres pas encore traduits ; plutôt que « pas encore
/// traduit », le lecteur qui le veut lit le verset dans l'app qu'il a choisie.
///
/// Toujours en **Louis Segond 1910** : la traduction française que les deux
/// apps portent, et celle dont la numérotation est la « numérotation reçue »
/// des renvois (`Genèse 9:25`).
///
/// ## Un lien universel, pas le schéma de l'app
///
/// L'adresse est une page `https://` que l'app revendique. Installée, iOS
/// l'ouvre dans l'app, sur le verset ; absente, la même adresse ouvre le
/// verset sur le site de YouVersion — pas sur celui de Bible Strong, voir
/// `showsVersesOnItsWebsite`. Le schéma privé (`youversion://`) n'a pas ce repli,
/// et celui de YouVersion n'est documenté nulle part. Il ne sert ici qu'à
/// savoir si l'app est installée.
public enum ExternalBible: String, Codable, CaseIterable, Identifiable, Sendable {
    case youVersion
    case bibleStrong

    public var id: String { rawValue }

    /// Le nom de l'app, tel que son éditeur l'écrit.
    public var name: String {
        switch self {
        case .youVersion: "YouVersion"
        // ne se traduit pas : nom de l'app, tel que son éditeur l'écrit
        case .bibleStrong: "Bible Strong"
        }
    }

    /// L'adresse d'un chapitre, ou de versets, dans la numérotation reçue.
    ///
    /// `usfm` est le code du livre (`PSA`, `1CO`), posé par le pipeline sur
    /// chaque renvoi qui en a un. Un code mal formé ne forme aucune adresse :
    /// mieux vaut ne rien ouvrir qu'ouvrir un autre livre.
    public func url(usfm: String, chapter: Int, verses: ClosedRange<Int>?) -> URL? {
        guard Self.isWellFormed(usfm), chapter > 0, verses.map({ $0.lowerBound > 0 }) ?? true else { return nil }
        let passage = verses.map { $0.count == 1 ? "\($0.lowerBound)" : "\($0.lowerBound)-\($0.upperBound)" }
        switch self {
        case .youVersion:
            // `PSA.16.7` — https://bible.com/bible/93/jhn.3.16 est Jean 3:16 LSG.
            let reference = [usfm.uppercased(), "\(chapter)", passage].compactMap { $0 }.joined(separator: ".")
            return URL(string: "https://www.bible.com/bible/93/\(reference)")
        case .bibleStrong:
            // `/bible/lsg/psa/16/7` — la forme que leurs épreuves de liens tiennent.
            let path = [usfm.lowercased(), "\(chapter)", passage].compactMap { $0 }.joined(separator: "/")
            return URL(string: "https://bible-strong.app/bible/lsg/\(path)")
        }
    }

    /// Le site de l'app a-t-il une page par verset ?
    ///
    /// Celui de Bible Strong, non : `/bible/lsg/psa/16/7` y répond 404, mesuré
    /// le 30 décembre 2026 (#1145). L'adresse ne sert qu'à l'app installée.
    public var showsVersesOnItsWebsite: Bool {
        switch self {
        case .youVersion: true
        case .bibleStrong: false
        }
    }

    /// Un verset peut-il s'y lire, l'app étant installée ou non ? Sinon,
    /// l'ONT garde son message plutôt que de mener à une page d'erreur.
    public func canShowVerses(installed: Bool) -> Bool {
        installed || showsVersesOnItsWebsite
    }

    /// Sa fiche App Store, pour l'installer.
    public var appStoreURL: URL {
        switch self {
        case .youVersion: URL(string: "https://apps.apple.com/app/id282935706")!
        case .bibleStrong: URL(string: "https://apps.apple.com/app/id1454738221")!
        }
    }

    /// Le schéma que l'app déclare : `canOpenURL` dit par lui si elle est
    /// installée. Il doit figurer dans `LSApplicationQueriesSchemes`.
    /// Celui de Bible Strong est son schéma de production, relevé dans son
    /// code ; `biblestrong://` est aussi pris par ses versions de test.
    public var installationProbe: URL {
        switch self {
        case .youVersion: URL(string: "youversion://")!
        case .bibleStrong: URL(string: "com.smontlouis.biblestrong://")!
        }
    }

    /// Trois caractères ASCII alphanumériques : `GEN`, `1CO`.
    private static func isWellFormed(_ usfm: String) -> Bool {
        usfm.count == 3 && usfm.unicodeScalars.allSatisfy { $0.isASCII && CharacterSet.alphanumerics.contains($0) }
    }
}

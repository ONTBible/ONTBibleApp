import Foundation

/// Une entrée du lexique : un intraduisible, toutes formes confondues.
///
/// C'est l'équivalent ONT d'un numéro Strong, à ceci près qu'il n'a pas fallu
/// l'inventer — le glossaire du `CLAUDE.md` §2.5 et §3 *est* le lexique, et le
/// pipeline le dérive à chaque build.
public struct GlossaryEntry: Hashable, Sendable, Identifiable {
    /// La clé de jointure avec `Inline.term(_:lemma:)`.
    public let lemma: String
    /// La forme d'affichage — `chesed`, `El Elyon`, `She'ol`.
    public let title: String
    /// Vrai si le terme est balisé dans le texte, donc touchable à la lecture.
    /// Faux pour le reste du vocabulaire fixé (§3) — *bara* → « orchestrer » —
    /// traduit dans le corps, donc invisible au toucher mais consultable ici.
    public let tagged: Bool
    public let forms: [String]
    public let hebrew: String?
    /// La traduction ONT arrêtée, quand le terme en a une.
    public let rendering: String?
    /// Le champ sémantique complet — ce que le terme signifie, et ce qu'il
    /// n'est pas.
    public let definition: [Block]?

    /// Vrai quand la fiche n'a **rien à dire** du terme.
    ///
    /// Cinq intraduisibles ont vécu ainsi : déclarés au §2.5, balisés dans tout
    /// le corpus, affichés en or et touchables — et sans aucune entrée au §3.
    /// Les compteurs du pipeline restaient au vert : il vérifie qu'un terme a
    /// une **fiche**, jamais qu'il a une **définition**.
    ///
    /// Le lecteur touchait le mot et recevait un en-tête, des repères, et rien
    /// entre les deux. Un écran qui a l'air complet.
    ///
    /// **On distingue « pas de champ » de « champ vide »** — les deux
    /// arrivent : un terme absent du §3 rend `nil`, un terme dont la section
    /// existe sans prose rend une liste vide. La fiche est creuse dans les deux
    /// cas, et c'est la seule chose qui compte pour qui la lit.
    public var sansDefinition: Bool {
        definition?.isEmpty ?? true
    }
    /// La note de balisage (§2.5) — règles de rendu, formes dérivées.
    public let taggingNote: [Block]?
    /// Le premier emploi déclaré — `Bereshit 15:6`.
    public let firstUse: String?
    public let sourceSection: String?
    public let count: Int
    /// Occurrences dans le corps de la traduction (niveau 1).
    public let bodyCount: Int
    /// Occurrences dans les gloses (niveau 2).
    public let glossCount: Int
    /// « Verbes », « Mots », ou les deux (#1064).
    public let nature: WordNature
    /// La langue où le texte écrit le mot (#1063) — l'hébreu, sauf ligne
    /// `Langue :` dans la fiche.
    public let language: SourceLanguage
    /// Le grec de la fiche, quand sa source en déclare (#1147).
    public let greek: [GreekForm]

    /// La langue à annoncer, ou `nil` quand la fiche n'en montre rien : un mot
    /// latin, sans forme ni langue déclarée, n'est pas un « Mot hébreu ».
    public var displayedLanguage: SourceLanguage? {
        language == .hebrew && hebrew == nil ? nil : language
    }
    /// L'or des intraduisibles. Un nom de YHWH le porte même quand le texte ne
    /// le balise pas encore : ce sont les seuls Shemot de cette couleur (#1212).
    public var isGold: Bool { tagged || nature == .divineName }
    /// Son thème (#1109), quand la fiche en déclare un.
    public let theme: WordTheme?

    public init(
        lemma: String, title: String, tagged: Bool, forms: [String],
        hebrew: String?, rendering: String?, definition: [Block]?,
        taggingNote: [Block]?, firstUse: String?, sourceSection: String?,
        count: Int, bodyCount: Int, glossCount: Int,
        nature: WordNature = .word, language: SourceLanguage = .hebrew, greek: [GreekForm] = [],
        theme: WordTheme? = nil
    ) {
        self.theme = theme
        self.nature = nature
        self.language = language
        self.greek = greek
        self.lemma = lemma
        self.title = DoubledConsonant.displayed(title)
        self.tagged = tagged
        self.forms = forms
        self.hebrew = hebrew
        self.rendering = rendering
        self.definition = definition
        self.taggingNote = taggingNote
        self.firstUse = firstUse
        self.sourceSection = sourceSection
        self.count = count
        self.bodyCount = bodyCount
        self.glossCount = glossCount
    }

    public var id: String { lemma }
}

/// Une occurrence d'un intraduisible.
public struct Occurrence: Hashable, Sendable {
    /// Le niveau où la forme paraît (§2.1).
    ///
    /// La distinction n'est pas cosmétique : « où ce mot est dans le texte »
    /// et « où on l'explique » ne se cherchent pas de la même façon.
    public enum Level: String, Sendable {
        case body
        case gloss
    }

    public let bookId: String
    public let chapterId: String
    public let verse: Int?
    public let form: String
    public let level: Level
    public let snippet: String

    public init(
        bookId: String, chapterId: String, verse: Int?,
        form: String, level: Level, snippet: String
    ) {
        self.bookId = bookId
        self.chapterId = chapterId
        self.verse = verse
        self.form = form
        self.level = level
        self.snippet = snippet
    }
}

// `GlossaryFile` et `OccurrencesFile` vivaient ici — des enveloppes de fichier,
// pas des concepts de l'ONT. `ONTSchema` les porte désormais, engendrées.

extension Sequence where Element == Occurrence {
    /// Une ligne par verset et par niveau : un mot deux fois dans un verset
    /// donnait deux lignes qui ouvrent le même endroit. Une introduction n'a
    /// pas de verset, ses passages restent donc distincts.
    public func onePerVerse() -> [Occurrence] {
        var seen: Set<[String]> = []
        return filter { occurrence in
            let place = occurrence.verse.map(String.init) ?? occurrence.snippet
            return seen.insert([occurrence.chapterId, occurrence.level.rawValue, place]).inserted
        }
    }
}

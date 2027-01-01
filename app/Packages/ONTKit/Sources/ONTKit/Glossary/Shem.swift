import Foundation

/// La fiche d'un **Shem** — un porteur de nom.
///
/// ## Pourquoi ce n'est pas une entrée de glossaire
///
/// Elle en a la tenue sans en être une. Un intraduisible dit **ce qu'un concept
/// est** — `chesed` reste en hébreu parce que « bonté » rate quelque chose. Une
/// fiche de Shem dit **ce qu'un nom met sur les épaules de qui le porte** :
/// *Avraham* est « père d'une multitude », *Peleg* le partage.
///
/// Les mêler ferait promettre une fiche de concept là où il y a un porteur, et
/// remplirait l'onglet Lexique de trois cents noms qui n'y ont rien à faire.
/// C'est la distinction que toute cette couche existe pour tenir.
///
/// D'où un fichier à part — `shemot.json` —, un port à part, et une feuille à
/// part.
public struct ShemEntry: Hashable, Sendable, Identifiable {
    /// La clé de jointure avec `Inline.shem(_:lemma:)`.
    public let lemma: String
    /// La forme d'affichage — `Qayin`, `Tuval-Qayin`, `Na'amah`.
    public let title: String
    // Le corps de la fiche n'est pas ici : il se demande à
    // `ShemotRepository.definition(of:)`, à l'ouverture. Voir ce port.
    /// La forme hébraïque de la fiche, quand le vault la déclare — vocalisée,
    /// ou en consonnes seules quand le témoin n'a pas de voyelles.
    public let hebrew: String?
    /// Les formes sous lesquelles le nom paraît dans le corpus.
    public let forms: [String]
    /// Les passages dans le corps du texte — `nil` quand le corpus publié
    /// est antérieur à la mesure, ce qui n'est pas la même chose que zéro.
    public let bodyCount: Int?
    /// Les passages dans les gloses.
    public let glossCount: Int?

    /// La langue de sa forme principale (#1063) : l'hébreu, l'araméen, ou le
    /// grec pour un nom qui ne vient que du Nouveau Testament.
    public let language: SourceLanguage
    /// Ses noms dans le grec du Nouveau Testament — Πέτρος, Σίμων… pour
    /// *Kefaʾ*.
    public let greek: [GreekForm]
    /// Ses formes slavonnes — `ꙁухе` pour *Zucheus* (#1215).
    public let slavonic: [String]
    /// Ce qu'il désigne (#1109) — vide quand sa fiche ne le dit pas.
    public let natures: [ShemNature]

    public var id: String { lemma }

    /// Les langues où le texte écrit ce nom, dans l'ordre de l'étiquette :
    /// « Nom en hébreu et en grec ».
    ///
    /// Vide quand la fiche ne porte aucune forme : « L'aveugle de naissance »
    /// n'est pas un « Nom en hébreu » (#1147).
    public var languages: [SourceLanguage] {
        let own: [SourceLanguage] = language == .hebrew && hebrew == nil ? [] : [language]
        return greek.isEmpty || own == [.greek] ? own : own + [.greek]
    }

    public init(
        lemma: String,
        title: String,
        hebrew: String? = nil,
        forms: [String] = [],
        bodyCount: Int? = nil,
        glossCount: Int? = nil,
        language: SourceLanguage = .hebrew,
        greek: [GreekForm] = [],
        slavonic: [String] = [],
        natures: [ShemNature] = []
    ) {
        self.natures = natures
        self.language = language
        self.greek = greek
        self.slavonic = slavonic
        self.lemma = lemma
        self.title = DoubledConsonant.displayed(title)
        self.hebrew = hebrew
        self.forms = forms
        self.bodyCount = bodyCount
        self.glossCount = glossCount
    }
}

import Foundation

/// **La langue dans laquelle le texte écrit une fiche** (#1063).
///
/// Pas l'origine du mot : *Parʿoh* est un nom égyptien que le texte écrit en
/// hébreu, *Gilgamesh* un nom mésopotamien que Qumrân écrit en araméen. La
/// fiche dit ce que le lecteur a sous les yeux.
///
/// Sur le fil, un code ISO 639 — `arc`, `grc` — ou rien : l'hébreu est la
/// langue par défaut du corpus et sort comme une absence.
public enum SourceLanguage: String, CaseIterable, Hashable, Sendable {
    case hebrew
    case aramaic
    case greek
    /// Le vieux slave, seul témoin du *Ḥăzōn ʾAvřāhām* (#1215).
    case slavonic

    /// Le code du fil ; un code inconnu retombe sur l'hébreu plutôt que de
    /// faire disparaître la fiche d'une version qui ne le connaîtrait pas.
    public init(code: String?) {
        switch code {
        case "arc": self = .aramaic  // ne se traduit pas : code ISO 639
        case "grc": self = .greek  // ne se traduit pas : code ISO 639
        case "cu": self = .slavonic  // ne se traduit pas : code ISO 639
        default: self = .hebrew
        }
    }
}

/// **La nature d'un mot** (#1064) — ce qui le range sous « Verbes », sous
/// « Mots », ou sous les deux.
public enum WordNature: Hashable, Sendable {
    case word
    case verb
    /// *qāhāl* : le nom et le verbe.
    case wordAndVerb
    /// *YHWH*, *ʾĔlohīm*… : un nom de YHWH. Il est rangé parmi les Shemot
    /// et non parmi les intraduisibles, dont il garde l'or (#1109).
    case divineName

    /// Le texte du fil — `verbe`, `mot et verbe`, `nom divin`, ou rien. Une valeur
    /// inconnue est un mot : c'est la nature par défaut.
    public init(code: String?) {
        switch code {
        case "verbe": self = .verb  // ne se traduit pas : valeur du fil
        case "mot et verbe": self = .wordAndVerb  // ne se traduit pas : valeur du fil
        case "nom divin": self = .divineName  // ne se traduit pas : valeur du fil
        default: self = .word
        }
    }

    public var isVerb: Bool { self == .verb || self == .wordAndVerb }
    public var isWord: Bool { self == .word || self == .wordAndVerb }
}

/// **Ce qu'un Shem désigne** (#1109). *Kənaʿan* est un homme, un peuple et un
/// pays : une fiche en porte autant qu'il en faut, dans l'ordre du vault.
public enum ShemNature: Hashable, Sendable {
    case person
    /// Qui n'existe que dans une parabole, un poème ou une vision : le semeur.
    case figure
    case place
    case people
    /// *MīkhāʾÉl*, *GavřīʾÉl* : un envoyé.
    case messenger
    /// Un dieu des nations : *Baʿal*, *Dāgōn*.
    case foreignGod
    case divineName

    /// `nil` pour une valeur que cette version ne connaît pas : la fiche reste
    /// dans « Shemot », sans filtre plus fin.
    public init?(code: String) {
        switch code {
        case "personne": self = .person  // ne se traduit pas : valeur du fil
        case "figure": self = .figure  // ne se traduit pas : valeur du fil
        case "lieu": self = .place  // ne se traduit pas : valeur du fil
        case "peuple": self = .people  // ne se traduit pas : valeur du fil
        case "messager": self = .messenger  // ne se traduit pas : valeur du fil
        case "dieu": self = .foreignGod  // ne se traduit pas : valeur du fil
        case "nom divin": self = .divineName  // ne se traduit pas : valeur du fil
        default: return nil
        }
    }
}

/// **Le thème d'un mot** (#1064, #1109) — dix-sept, la liste fermée du vault,
/// commune à l'hébreu et au grec. La valeur est le texte du fil.
public enum WordTheme: String, CaseIterable, Hashable, Sendable {
    case animalsAndPlants = "bêtes et plantes"  // ne se traduit pas : valeur du fil
    case body = "corps"  // ne se traduit pas : valeur du fil
    case family = "famille"  // ne se traduit pas : valeur du fil
    case justiceAndFault = "justice et faute"  // ne se traduit pas : valeur du fil
    case houseAndObjects = "maison et objets"  // ne se traduit pas : valeur du fil
    case craftsAndTrade = "métiers et commerce"  // ne se traduit pas : valeur du fil
    case movementAndGesture = "mouvement et geste"  // ne se traduit pas : valeur du fil
    case food = "nourriture"  // ne se traduit pas : valeur du fil
    case speech = "parole"  // ne se traduit pas : valeur du fil
    case thoughtAndDesire = "pensée et désir"  // ne se traduit pas : valeur du fil
    case smallWords = "petits mots"  // ne se traduit pas : valeur du fil
    case kingshipAndWar = "royauté et guerre"  // ne se traduit pas : valeur du fil
    case sizeAndQuality = "taille et qualité"  // ne se traduit pas : valeur du fil
    case timeAndNumbers = "temps et nombres"  // ne se traduit pas : valeur du fil
    case templeAndOffering = "Temple et offrande"  // ne se traduit pas : valeur du fil
    case earthAndSky = "terre et ciel"  // ne se traduit pas : valeur du fil
    case lifeAndDeath = "vie et mort"  // ne se traduit pas : valeur du fil
}

/// Un nom grec d'un porteur et son numéro — `G4074 · Πέτρος`.
public struct GreekForm: Hashable, Sendable {
    /// `G4074`, ou `nil` quand la fiche écrit `—`.
    public let strong: String?
    public let form: String

    public init(strong: String?, form: String) {
        self.strong = strong
        self.form = form
    }
}

/// **Une fiche du lexique d'une langue source** — le grec du Nouveau
/// Testament aujourd'hui (#1063).
///
/// Sans son corps : il se demande à `SourceLexiconRepository.definition(of:)`,
/// qui le lit dans une part à l'ouverture de la fiche.
public struct SourceLexiconEntry: Hashable, Sendable, Identifiable {
    /// L'adresse publique — `grc-genos`.
    public let key: String
    /// Le titre, translittéré. **Pas unique** (`pou`, `tis`) : la liste se clé
    /// sur `key`.
    public let title: String
    /// La forme du lemme dans son écriture, accentuée — `γένος`.
    public let form: String
    public let language: SourceLanguage
    public let nature: WordNature
    public let theme: WordTheme?
    /// Le numéro de Strong — `G1085` —, absent quand la fiche n'en a pas.
    public let strong: String?
    /// Les formes fléchies, translittérées, puis dans leur écriture.
    public let forms: [String]
    public let sourceForms: [String]

    public var id: String { key }

    public init(
        key: String, title: String, form: String, language: SourceLanguage,
        nature: WordNature, strong: String?, forms: [String], sourceForms: [String],
        theme: WordTheme? = nil
    ) {
        self.key = key
        self.title = title
        self.form = form
        self.language = language
        self.nature = nature
        self.theme = theme
        self.strong = strong
        self.forms = forms
        self.sourceForms = sourceForms
    }
}

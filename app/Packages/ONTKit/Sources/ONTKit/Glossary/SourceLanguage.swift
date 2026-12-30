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

    /// Le code du fil ; un code inconnu retombe sur l'hébreu plutôt que de
    /// faire disparaître la fiche d'une version qui ne le connaîtrait pas.
    public init(code: String?) {
        switch code {
        case "arc": self = .aramaic  // ne se traduit pas : code ISO 639
        case "grc": self = .greek  // ne se traduit pas : code ISO 639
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

    /// Le texte du fil — `verbe`, `mot et verbe`, ou rien. Une valeur
    /// inconnue est un mot : c'est la nature par défaut.
    public init(code: String?) {
        switch code {
        case "verbe": self = .verb  // ne se traduit pas : valeur du fil
        case "mot et verbe": self = .wordAndVerb  // ne se traduit pas : valeur du fil
        default: self = .word
        }
    }

    public var isVerb: Bool { self != .word }
    public var isWord: Bool { self != .verb }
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
    /// Le numéro de Strong — `G1085` —, absent quand la fiche n'en a pas.
    public let strong: String?
    /// Les formes fléchies, translittérées, puis dans leur écriture.
    public let forms: [String]
    public let sourceForms: [String]

    public var id: String { key }

    public init(
        key: String, title: String, form: String, language: SourceLanguage,
        nature: WordNature, strong: String?, forms: [String], sourceForms: [String]
    ) {
        self.key = key
        self.title = title
        self.form = form
        self.language = language
        self.nature = nature
        self.strong = strong
        self.forms = forms
        self.sourceForms = sourceForms
    }
}

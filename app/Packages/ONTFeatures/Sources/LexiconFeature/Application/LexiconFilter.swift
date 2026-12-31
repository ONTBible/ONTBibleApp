import ONTKit

/// Ce que le lecteur garde du Lexique : les nouvelles fiches, une sorte, une
/// langue et un thème, qui se combinent.
public struct LexiconFilter: Equatable, Sendable {
    public private(set) var scope: LexiconModel.Scope = .all
    public private(set) var language: LexiconModel.LanguageChoice = .all
    public private(set) var theme: WordTheme?
    /// Seulement les fiches arrivées depuis un mois. Voir `Arrivals`.
    public private(set) var onlyNew = false

    public init() {}

    public var isActive: Bool { self != LexiconFilter() }

    public mutating func toggleNew() { onlyNew.toggle() }

    /// Toucher un choix le prend ; le toucher encore le rend.
    public mutating func toggle(_ scope: LexiconModel.Scope) {
        self.scope = self.scope == scope ? .all : scope
        // Un nom n'a pas de thème : gardé en silence, celui des mots revenait
        // plus tard filtrer une liste, sans qu'on l'ait remis.
        if self.scope.showsOnlyNames { theme = nil }
    }

    public mutating func toggle(_ language: LexiconModel.LanguageChoice) {
        self.language = self.language == language ? .all : language
    }

    public mutating func toggle(_ theme: WordTheme) {
        self.theme = self.theme == theme ? nil : theme
    }
}

/// Ce que donnerait chaque choix, les autres restant tels quels.
public struct LexiconFilterCounts: Equatable, Sendable {
    public internal(set) var shown = 0
    public internal(set) var new = 0
    var scopes: [LexiconModel.Scope: Int] = [:]
    var languages: [LexiconModel.LanguageChoice: Int] = [:]
    var themes: [WordTheme: Int] = [:]

    public subscript(_ scope: LexiconModel.Scope) -> Int { scopes[scope] ?? 0 }
    public subscript(_ language: LexiconModel.LanguageChoice) -> Int { languages[language] ?? 0 }
    public subscript(_ theme: WordTheme) -> Int { themes[theme] ?? 0 }
}

import ONTDesignSystem
import ONTKit
import SwiftUI

/// **La ligne qui dit la langue d'une fiche**, sous son titre (#1063).
///
/// Des phrases entières, une par cas, jamais « Mot » + « hébreu » assemblés :
/// l'accord et l'ordre changent selon la langue de l'interface (*palabra
/// hebrea*, *ヘブライ語の単語*). Le mot est écrit, et VoiceOver le lit — jamais
/// une couleur ou une icône seule.
///
/// Un nom dit la langue **où le texte l'écrit**, pas son origine : *Parʿoh*
/// est un « Nom en hébreu ». Les mots gardent les termes de Gloire.
enum FicheLanguageLabel {
    static func word(_ nature: WordNature, _ language: SourceLanguage) -> String {
        switch (nature, language) {
        case (.word, .hebrew): String(localized: "Mot hébreu")
        case (.verb, .hebrew): String(localized: "Verbe hébreu")
        case (.wordAndVerb, .hebrew): String(localized: "Mot et verbe hébreu")
        case (.word, .aramaic): String(localized: "Mot araméen")
        case (.verb, .aramaic): String(localized: "Verbe araméen")
        case (.wordAndVerb, .aramaic): String(localized: "Mot et verbe araméen")
        case (.word, .greek): String(localized: "Mot grec")
        case (.verb, .greek): String(localized: "Verbe grec")
        case (.wordAndVerb, .greek): String(localized: "Mot et verbe grec")
        }
    }

    static func name(_ languages: [SourceLanguage]) -> String {
        switch languages {
        case [.hebrew, .greek]: String(localized: "Nom en hébreu et en grec")
        case [.aramaic, .greek]: String(localized: "Nom en araméen et en grec")
        case [.aramaic]: String(localized: "Nom en araméen")
        case [.greek]: String(localized: "Nom en grec")
        default: String(localized: "Nom en hébreu")
        }
    }
}

/// La même ligne sur les trois fiches, à l'encre pleine : en `caption` gris,
/// c'était le texte le moins lisible de la carte sur les thèmes sombres.
struct FicheLanguageLine: View {
    @Environment(\.ontTheme) private var theme

    let text: String

    var body: some View {
        Text(text)
            .font(ONTUI.callout)
            .foregroundStyle(theme.ink)
    }
}

/// L'écriture d'origine d'une fiche, dans la fonte qui la dessine.
///
/// L'hébreu carré prend la fonte hébraïque de l'interface (Ezra SIL par
/// défaut) ; le grec, Literata droite, qui dessine le grec polytonique.
@MainActor
enum OriginalScriptFont {
    static func font(
        _ language: SourceLanguage, size: CGFloat, theme: ONTTheme,
        relativeTo style: Font.TextStyle = .title
    ) -> Font {
        switch language {
        case .greek: .custom(ONTFonts.names, size: ONTUI.points(size), relativeTo: style)
        case .hebrew, .aramaic: theme.hebreuDInterface(ONTUI.points(size))
        }
    }
}

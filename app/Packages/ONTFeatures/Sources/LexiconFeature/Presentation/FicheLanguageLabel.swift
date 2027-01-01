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
    /// `nil` quand la fiche ne montre aucune forme d'origine : mieux vaut ne
    /// rien dire que « Mot hébreu » sous un mot latin (#1147).
    static func word(_ nature: WordNature, _ language: SourceLanguage?) -> String? {
        switch (nature, language) {
        case (.divineName, nil): String(localized: "Nom de YHWH")
        case (.divineName, .hebrew): String(localized: "Nom de YHWH en hébreu")
        case (.divineName, .aramaic): String(localized: "Nom de YHWH en araméen")
        case (.divineName, .greek): String(localized: "Nom de YHWH en grec")
        case (.divineName, .slavonic): String(localized: "Nom de YHWH en slavon")
        // Aucun verbe slavon : seuls des noms nous viennent par lui.
        case (_, .slavonic): String(localized: "Mot slavon")
        case (_, nil): nil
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

    /// « Personne · Peuple · Lieu » : ce qu'un Shem désigne (#1109), ou `nil`
    /// quand sa fiche ne le dit pas.
    static func natures(_ natures: [ShemNature]) -> String? {
        guard !natures.isEmpty else { return nil }
        return natures.map { nature in
            switch nature {
            case .person: String(localized: "Personne")
            case .figure: String(localized: "Figure")
            case .place: String(localized: "Lieu")
            case .people: String(localized: "Peuple")
            case .messenger: String(localized: "Messager")
            case .foreignGod: String(localized: "Dieu des nations")
            case .divineName: String(localized: "Nom de YHWH")
            }
        }.joined(separator: " · ")
    }

    static func theme(_ theme: WordTheme) -> String {
        switch theme {
        case .animalsAndPlants: String(localized: "Bêtes et plantes")
        // « Corps » seul est déjà pris : c'est le corps du texte.
        case .body: String(localized: "Parties du corps")
        case .family: String(localized: "Famille")
        case .justiceAndFault: String(localized: "Justice et faute")
        case .houseAndObjects: String(localized: "Maison et objets")
        case .craftsAndTrade: String(localized: "Métiers et commerce")
        case .movementAndGesture: String(localized: "Mouvement et geste")
        case .food: String(localized: "Nourriture")
        case .speech: String(localized: "Parole")
        case .thoughtAndDesire: String(localized: "Pensée et désir")
        case .smallWords: String(localized: "Petits mots")
        case .kingshipAndWar: String(localized: "Royauté et guerre")
        case .sizeAndQuality: String(localized: "Taille et qualité")
        case .timeAndNumbers: String(localized: "Temps et nombres")
        case .templeAndOffering: String(localized: "Temple et offrande")
        case .earthAndSky: String(localized: "Terre et ciel")
        case .lifeAndDeath: String(localized: "Vie et mort")
        }
    }

    /// « Verbes · Grec · Parole », ou « Tout » sans filtre.
    static func filter(_ filter: LexiconFilter) -> String {
        guard filter.isActive else { return LexiconModel.Scope.all.label }
        return [
            filter.onlyNew ? String(localized: "Nouvelles fiches") : nil,
            filter.scope == .all ? nil : filter.scope.label,
            filter.language == .all ? nil : filter.language.label,
            filter.theme.map(theme),
        ]
        .compactMap { $0 }.joined(separator: " · ")  // ne se traduit pas : séparateur
    }

    static func name(_ languages: [SourceLanguage]) -> String? {
        switch languages {
        case []: nil
        case [.hebrew, .greek]: String(localized: "Nom en hébreu et en grec")
        case [.aramaic, .greek]: String(localized: "Nom en araméen et en grec")
        case [.aramaic]: String(localized: "Nom en araméen")
        case [.greek]: String(localized: "Nom en grec")
        case [.slavonic]: String(localized: "Nom en slavon")
        default: String(localized: "Nom en hébreu")
        }
    }
}

/// La même ligne sur les trois fiches, à l'encre pleine : en `caption` gris,
/// c'était le texte le moins lisible de la carte sur les thèmes sombres.
struct FicheLanguageLine: View {
    @Environment(\.ontTheme) private var theme

    let text: String?

    var body: some View {
        if let text {
            Text(text)
                .font(ONTUI.callout)
                .foregroundStyle(theme.ink)
        }
    }
}

extension ONTColors {
    /// La couleur d'un nom : la terre brûlée des Shemot, et l'or pour un nom de
    /// YHWH — « les seuls Shemot qui soient de la couleur intra » (Gloire,
    /// 30/12/26).
    static func name(_ natures: [ShemNature], _ mode: ReadingTheme) -> Color {
        natures.contains(.divineName) ? brandInk(mode) : shem(mode)
    }
}

/// L'écriture d'origine d'une fiche, dans la fonte qui la dessine.
///
/// L'hébreu carré prend la fonte hébraïque de l'interface (Ezra SIL par
/// défaut) ; le grec, Literata droite, qui dessine le grec polytonique ; le
/// slavon, Monomakh.
@MainActor
enum OriginalScriptFont {
    static func font(
        _ language: SourceLanguage, size: CGFloat, theme: ONTTheme,
        relativeTo style: Font.TextStyle = .title
    ) -> Font {
        switch language {
        case .greek: .custom(ONTFonts.names, size: ONTUI.points(size), relativeTo: style)
        case .slavonic: .custom(ONTFonts.slavonic, size: ONTUI.points(size), relativeTo: style)
        case .hebrew, .aramaic: theme.hebreuDInterface(ONTUI.points(size))
        }
    }
}

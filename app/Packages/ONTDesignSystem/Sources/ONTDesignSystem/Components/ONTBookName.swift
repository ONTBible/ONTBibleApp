import ONTKit
import SwiftUI

extension EnvironmentValues {
    /// Le réglage « français reçu » du lecteur, posé à la racine : chaque nom de
    /// livre le lit ici, même dans un module qui ne connaît pas ses préférences
    /// — la recherche, par exemple.
    @Entry public var ontReceivedFrench: Bool = false
    /// Le nom court ou complet des livres, et l'écriture de leur numéro —
    /// posé à la racine avec le registre, pour la même raison.
    @Entry public var ontBookNaming: BookNaming = .standard
}

/// **Le nom d'un livre sur deux lignes, comme dans la Bible.**
///
/// Le titre selon le registre du lecteur, et le second nom dessous — le pont,
/// traduit dans la langue choisie, ou le nom ONT quand le français est en
/// titre. Gloire, le 11 décembre 2026 : il voulait le pont dans la recherche et
/// pendant la lecture, « comme dans la view Bible, avec la même typo ». Un seul
/// composant pour les trois : trois copies de la même règle finiraient par
/// diverger.
public struct ONTBookName<TitleAccessory: View>: View {
    /// Le rang du nom dans l'écran qui le porte.
    public enum Style: Sendable {
        /// Le nom *est* le contenu — une ligne du sommaire de la Bible.
        case row
        /// Le nom n'est que l'adresse d'un autre contenu — un résultat de
        /// recherche, dont l'extrait doit dominer. En Jost, la voix des
        /// en-têtes : dans la même typo que l'extrait, le nom lui disputait
        /// l'œil (« ça casse la hiérarchie d'info », Gloire, 11/12/26) ; et
        /// dans la couleur de l'adresse qui le suit, pour se lire d'un trait.
        case label
    }

    @Environment(\.ontReceivedFrench) private var receivedFrench
    @Environment(\.ontTheme) private var theme

    private let ont: String
    private let french: String
    private let gloss: String?
    private let isDimmed: Bool
    private let style: Style
    /// Ce qui suit le titre sur sa ligne — l'adresse et la pastille d'un
    /// résultat de recherche, par exemple.
    private let titleAccessory: TitleAccessory

    public init(
        ont: String, french: String, gloss: String?, isDimmed: Bool = false, style: Style = .row,
        @ViewBuilder titleAccessory: () -> TitleAccessory
    ) {
        self.ont = ont
        self.french = french
        self.gloss = gloss
        self.isDimmed = isDimmed
        self.style = style
        self.titleAccessory = titleAccessory()
    }

    private var titleColor: Color {
        switch style {
        case .row: isDimmed ? Color.secondary : Color.primary
        case .label: ONTColors.accent(theme.mode)
        }
    }

    private func titleFont(hebreu: Bool) -> Font {
        switch style {
        case .row: ONTUI.nom(.ligne, hebreu: hebreu)
        case .label: ONTUI.nom(.etiquette, hebreu: hebreu)
        }
    }

    public var body: some View {
        let frenchIsTitle = Registre.frenchIsTitle(french: french, receivedFrench: receivedFrench)
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Registre.title(ont: ont, french: french, receivedFrench: receivedFrench))
                    .font(titleFont(hebreu: !frenchIsTitle))
                    .foregroundStyle(titleColor)
                    // **En étiquette, une seule ligne, toujours** : un titre long
                    // — un nom de plusieurs mots en anglais, par exemple — se coupe
                    // par « … » avant l'adresse, à taille fixe. Demandé par
                    // Gloire le 11 décembre 2026 ; un premier essai le faisait
                    // rétrécir, et des titres courts sortaient plus petits que
                    // leurs voisins.
                    .lineLimit(style == .label ? 1 : nil)
                    .truncationMode(.tail)
                // L'adresse et la pastille ne rétrécissent jamais : c'est le
                // titre qui leur cède la place.
                titleAccessory
                    .fixedSize()
                    .layoutPriority(1)
            }
            if let second = Registre.subtitle(
                ont: ont, french: french, gloss: gloss, receivedFrench: receivedFrench)
            {
                ONTSecondName.line(second, italic: frenchIsTitle)
            }
        }
    }
}

extension ONTBookName where TitleAccessory == EmptyView {
    public init(
        ont: String, french: String, gloss: String?, isDimmed: Bool = false, style: Style = .row
    ) {
        self.init(
            ont: ont, french: french, gloss: gloss, isDimmed: isDimmed, style: style,
            titleAccessory: { EmptyView() })
    }
}

/// Le second nom d'un livre seul, à la typo du sommaire — pour qui compose sa
/// propre première ligne.
@MainActor
enum ONTSecondName {
    static func line(_ text: String, italic: Bool) -> some View {
        Text(text)
            .font(ONTUI.nom(.legende, hebreu: italic))
            .foregroundStyle(.tertiary)
    }
}

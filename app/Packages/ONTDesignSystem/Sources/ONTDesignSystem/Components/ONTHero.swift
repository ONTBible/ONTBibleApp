import ONTKit
import SwiftUI

/// **Le pavé d'appel en tête d'onglet** — un titre, une ligne qui l'explique,
/// une icône, et tout le pavé se touche.
///
/// ## Ce qu'il est, et ce qu'il n'est pas
///
/// Un hero ouvre **une seule porte**, la principale de son onglet : la feuille
/// de prononciation dans le Lexique, la reprise de lecture dans la Bible. Il
/// est doré et plein parce qu'il doit se voir d'un coup d'œil en arrivant.
///
/// Ce n'est ni une carte de contenu — qui se lit, ne se touche pas, et vit dans
/// `BurgundyCard` —, ni une rangée de liste, qui en porte des dizaines et doit
/// donc rester discrète. Un onglet a un hero ou n'en a pas ; il n'en a jamais
/// deux.
///
/// ## Pourquoi il est ici et non recopié
///
/// Il existait en un seul exemplaire, dans `HeroDePrononciation`, et le pavé
/// « Reprendre » de l'onglet Bible en était une **variante approximative** :
/// même intention, onze propriétés différentes — le fond, le rayon, les deux
/// fontes, la couleur du texte, le poids de l'icône, trois marges, la hauteur
/// plancher et le style de bouton.
///
/// Aucune de ces onze différences n'était une décision. Elles sont le résidu de
/// deux écritures séparées, et c'est exactement ce qu'un composant nommé
/// supprime.
///
/// > **Deux vues qui font la même chose finissent par ne plus la faire pareil.
/// > Ce n'est pas une question de rigueur : c'est ce que produit la recopie,
/// > par construction.**
///
/// Décision de l'auteur du 13 septembre 2026 : la DA du hero de prononciation
/// vaut pour les deux.
///
/// ## Ce que ses fontes ont coûté d'apprendre
///
/// `ONTUI.headline` et non la fonte d'affichage de la marque : celle-ci porte
/// un interligne large, fait pour un titre d'écran qui tient sur une ligne. Dès
/// que le libellé passe à deux lignes — et il y passe au premier cran
/// d'accessibilité — le blanc entre les deux fait le double de celui du
/// sous-titre, et le pavé se lit comme deux fragments au lieu d'un titre.
///
/// Mesuré, avec une hypothèse écartée en chemin : `relativeTo: .headline` n'y
/// change rien. La courbe d'échelle n'était pas en cause, l'interligne l'était.
public struct ONTHero: View {
    @Environment(\.ontTheme) private var theme
    private let spacing = ONTSpacing()

    private let titre: LocalizedStringResource
    private let sousTitre: LocalizedStringResource?
    private let icone: String
    /// Le sous-titre est un nom ONT — « Bə-řéʾshīth 6:1 » — et se compose en
    /// Literata italique ; un nom français reste droit.
    private let subtitleIsHebrewName: Bool
    private let action: () -> Void

    /// - Parameters:
    ///   - titre: ce que le hero ouvre, en deux ou trois mots.
    ///   - sousTitre: la ligne qui le précise, jamais un second titre.
    ///   - icone: un symbole SF, tracé **léger** — il accompagne, il n'annonce
    ///     pas. L'annonce est le titre.
    public init(
        _ titre: LocalizedStringResource,
        sousTitre: LocalizedStringResource,
        subtitleIsHebrewName: Bool = false,
        icone: String,
        action: @escaping () -> Void
    ) {
        self.titre = titre
        self.sousTitre = sousTitre
        self.subtitleIsHebrewName = subtitleIsHebrewName
        self.icone = icone
        self.action = action
    }

    /// **Sans sous-titre, la forme courte : un mot, une ligne.** Pour l'onglet dont la liste doit
    /// rester visible au plus grand texte, où le hero entier prend la moitié de
    /// l'écran (#1119). Le corps est celui du filtre replié, son voisin.
    public init(_ titre: LocalizedStringResource, icone: String, action: @escaping () -> Void) {
        self.titre = titre
        self.sousTitre = nil
        self.subtitleIsHebrewName = false
        self.icone = icone
        self.action = action
    }

    private var isShort: Bool { sousTitre == nil }

    public var body: some View {
        Button(action: action) {
            // ## Un mot ne se coupe jamais
            //
            // À la plus grande taille, la colonne du titre devenait plus étroite
            // que son mot le plus long, et le texte se cassait au caractère :
            // « Comme / nt ça se », « Pro- / nounced » (#1067).
            //
            // Chaque forme ci-dessous ne se dit « tenue » que si le mot le plus
            // long de chaque ligne y tient entier (voir `WholeWords`). Dans
            // l'ordre : l'icône à côté ; l'icône dessous, pour rendre au titre
            // toute la largeur ; puis le titre à des tailles plafonnées, en
            // dernier recours seulement — le gros texte reste la règle.
            Group {
                if isShort {
                    // Le mot sans son icône plutôt qu'un mot plus petit.
                    ViewThatFits(in: .horizontal) {
                        beside(cappedAt: nil)
                        texts(cappedAt: nil)
                        texts(cappedAt: .accessibility4)
                        texts(cappedAt: .accessibility3)
                        texts(cappedAt: .accessibility1)
                    }
                } else {
                    ViewThatFits(in: .horizontal) {
                        beside(cappedAt: nil)
                        stacked(cappedAt: nil)
                        stacked(cappedAt: .accessibility3)
                        stacked(cappedAt: .accessibility1)
                        stacked(cappedAt: .xxxLarge)
                    }
                }
            }
            .padding(.horizontal, isShort ? spacing.m : spacing.l)
            // **Une marge verticale, et non la hauteur minimale qui en tenait
            // lieu.** `minHeight` seul laisse le contenu coller aux bords dès
            // qu'il dépasse le plancher — ce qui arrive au deuxième cran
            // d'accessibilité. La marge tient dans tous les cas ; le plancher
            // ne sert plus qu'à donner sa présence au pavé quand le texte est
            // court.
            .padding(.vertical, isShort ? spacing.s : spacing.m)
            .frame(minHeight: isShort ? 44 : ONTUI.points(76))
            .background(
                RoundedRectangle(cornerRadius: ONTRadius.hero, style: .continuous)
                    .fill(ONTColors.brandInk(theme.mode))
            )
            .ontSurvol(
                dans: RoundedRectangle(cornerRadius: ONTRadius.hero, style: .continuous),
                souleve: true
            )
            .contentShape(.rect(cornerRadius: ONTRadius.hero))
        }
        .buttonStyle(.ontPresse)
    }

    private func beside(cappedAt cap: DynamicTypeSize?) -> some View {
        HStack(alignment: .center, spacing: spacing.m) {
            texts(cappedAt: cap)
            icon
        }
    }

    private func stacked(cappedAt cap: DynamicTypeSize?) -> some View {
        VStack(alignment: .leading, spacing: spacing.s) {
            texts(cappedAt: cap)
            icon
        }
    }

    private func texts(cappedAt cap: DynamicTypeSize?) -> some View {
        VStack(alignment: .leading, spacing: spacing.xs) {
            WholeWords(
                String(localized: titre),
                font: isShort ? ONTUI.subheadline.weight(.semibold) : ONTUI.headline)
            if let sousTitre {
                WholeWords(
                    String(localized: sousTitre),
                    font: subtitleIsHebrewName ? ONTUI.hebrew(matching: .footnote) : ONTUI.footnote
                )
                // **0,85 et non `.secondary`.** Sur un aplat doré, la
                // hiérarchie sémantique du système part du fond de
                // l'écran, pas de celui du pavé : elle rend un gris qui
                // n'a rien à voir avec l'or. Une opacité de la même
                // encre garde le rapport voulu sur les quatre thèmes.
                .opacity(0.85)
            }
        }
        .foregroundStyle(ONTColors.onBrandAccent(theme.mode))
        .frame(maxWidth: .infinity, alignment: .leading)
        .dynamicTypeSize(cap.map { ...$0 } ?? ...DynamicTypeSize.accessibility5)
    }

    private var icon: some View {
        Image(systemName: icone)
            .font(.system(size: ONTUI.points(22), weight: .light))
            .foregroundStyle(ONTColors.onBrandAccent(theme.mode))
    }
}

/// Un texte qui passe à la ligne entre ses mots, jamais dans un mot.
///
/// Sa largeur idéale est celle de son **mot le plus long**, et non celle de la
/// phrase sur une ligne : c'est ce que `ViewThatFits` doit comparer à la place
/// offerte. Proposé plus étroit — dernier recours, plus rien ne tient —, il se
/// casse comme un `Text` ordinaire plutôt que de déborder du pavé.
struct WholeWords: View {
    let text: String
    let font: Font

    init(_ text: String, font: Font) {
        self.text = text
        self.font = font
    }

    /// Les morceaux qu'une ligne ne doit pas couper.
    ///
    /// Entre deux espaces, sauf là où l'écriture n'en met pas : le japonais et
    /// le chinois passent à la ligne entre deux mots sans espace, et un titre
    /// comme « 発音のしかた » serait sinon pris pour un seul mot, trop long
    /// pour tout — mesuré, il retombait à la plus petite taille.
    static func unbreakable(in text: String) -> [String] {
        text.split(whereSeparator: \.isWhitespace).flatMap { token -> [String] in
            let spaceless = token.unicodeScalars.contains { scalar in
                switch scalar.value {
                case 0x3040...0x30FF, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF: true
                default: false
                }
            }
            guard spaceless else { return [String(token)] }
            var words: [String] = []
            let string = String(token)
            string.enumerateSubstrings(in: string.startIndex..., options: .byWords) { word, _, _, _ in
                if let word { words.append(word) }
            }
            return words.isEmpty ? [string] : words
        }
    }

    var body: some View {
        WholeWordsLayout {
            ZStack {
                ForEach(Array(Self.unbreakable(in: text).enumerated()), id: \.offset) { _, word in
                    Text(word).font(font).fixedSize()
                }
            }
            .hidden()
            .accessibilityHidden(true)
            Text(text).font(font)
        }
    }
}

/// Deux enfants : la sonde des mots, cachée, puis le texte.
private struct WholeWordsLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let widestWord = subviews[0].sizeThatFits(.unspecified).width
        let width = proposal.width ?? widestWord
        let text = subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil))
        return CGSize(width: proposal.width == nil ? widestWord : text.width, height: text.height)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        guard subviews.count == 2 else { return }
        subviews[0].place(at: bounds.origin, proposal: .zero)
        subviews[1].place(
            at: bounds.origin, anchor: .topLeading,
            proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

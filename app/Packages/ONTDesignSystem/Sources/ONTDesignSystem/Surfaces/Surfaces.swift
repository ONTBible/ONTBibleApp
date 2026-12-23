import ONTKit
import SwiftUI

/// La colonne de lecture — largeur bornée, marges d'aération. Sans fond : il
/// vient de l'écran (`ontReadingScreen`), grain compris.
///
/// Au-delà d'une certaine largeur, l'œil ne retrouve plus le début de la ligne
/// suivante. La borne vaut surtout sur iPad, où rien ne limiterait sinon.
public struct ParchmentPage<Content: View>: View {
    var spacing = ONTSpacing()

    let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        content
            .padding(.horizontal, spacing.page)
            .padding(.vertical, spacing.l)
            .frame(maxWidth: ONTLayout.readingWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
            // **Pas de fond ici**, et c'est le point : `ParchmentPage` est la
            // colonne de lecture, pas la page. Le fond et son grain vivent dans
            // `ONTScreenModifier`, qui couvre l'écran entier. Un aplat posé ici
            // les cachait sur toute la hauteur du texte : la page sortait lisse
            // et plus sombre que la bande au-dessus d'elle — (24, 9, 13) contre
            // (27, 13, 17), relevé par Gloire le 16/12/26 (#653).
    }
}

/// La carte bordeaux — le verset du jour, les mises en exergue.
public struct BurgundyCard<Content: View>: View {
    var spacing = ONTSpacing()
    let content: Content
    /// Un fond vivant (`ONTLivingBackground`) plutôt que l'aplat bordeaux.
    /// Réservé au verset du jour : une carte qui bouge attire l'œil, et deux
    /// le disperseraient.
    let living: Bool

    public init(living: Bool = false, @ViewBuilder content: () -> Content) {
        self.living = living
        self.content = content()
    }

    public var body: some View {
        content
            .padding(spacing.page)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if living {
                    ONTLivingBackground()
                        .clipShape(RoundedRectangle(cornerRadius: ONTRadius.card))
                } else {
                    RoundedRectangle(cornerRadius: ONTRadius.card).fill(ONTColors.burgundy)
                }
            }
            .foregroundStyle(ONTColors.gold)
    }
}

/// Un bloc secondaire, en retrait.
public struct QuietBlock<Content: View>: View {
    var spacing = ONTSpacing()
    let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        content
            .padding(spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                .quaternary.opacity(0.35),
                in: RoundedRectangle(cornerRadius: ONTRadius.block)
            )
    }
}

/// Une pastille d'état — « brouillon », « glose ».
public struct StatusPill: View {
    let label: String
    var tint: Color

    public init(_ label: String, tint: Color = ONTColors.gold) {
        self.label = label
        self.tint = tint
    }

    public var body: some View {
        Text(label)
            .font(ONTUI.caption2)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(tint.opacity(0.3), in: Capsule())
    }
}

/// Un titre de section, dans le registre du projet.
public struct SectionCaption: View {
    let label: String
    var tint: Color

    public init(_ label: String, tint: Color = .secondary) {
        self.label = label
        self.tint = tint
    }

    public var body: some View {
        Text(label)
            .font(ONTUI.caption.smallCaps())
            .foregroundStyle(tint)
            // **Un en-tête s'annonce.**
            //
            // VoiceOver propose de sauter d'en-tête en en-tête — un geste, et
            // le lecteur passe à la section suivante. Sans cette marque, le
            // rotor ne trouve rien et un chapitre de quatre cents versets se
            // traverse **linéairement**, verset après verset.
            //
            // Le petit corps en petites capitales dit « titre » à l'œil ; il ne
            // dit rien à qui n'a pas l'œil. C'est toute la différence entre une
            // apparence et une structure.
            .accessibilityAddTraits(.isHeader)
    }
}

/// Le filet doré qui sépare l'en-tête d'une unité de son corps.
public struct GoldRule: View {
    var opacity: Double

    public init(opacity: Double = 1) {
        self.opacity = opacity
    }

    public var body: some View {
        Divider().overlay(ONTColors.gold.opacity(opacity))
    }
}

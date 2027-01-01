import ONTKit
import SwiftUI

/// **Un passage du corpus dans une liste** — son livre, son adresse, son
/// extrait, le mot cherché mis en évidence.
///
/// Une seule vue pour la recherche et pour les fiches. Les fiches avaient gardé
/// la leur, et elle montrait l'identifiant du livre en police de code :
/// « igeret al ha adam 17 : 45 » (Gloire, 1er janvier 2027).
public struct ONTPassageRow: View {
    @Environment(\.ontTheme) private var theme
    @Environment(\.ontBookNaming) private var naming

    private let book: BookOutline?
    private let bookId: String
    private let chapterId: String
    private let verse: Int?
    private let isGloss: Bool
    private let excerpt: String
    private let match: String

    /// - Parameter match: ce que l'extrait met en évidence.
    public init(
        book: BookOutline?, bookId: String, chapterId: String, verse: Int?,
        isGloss: Bool, excerpt: String, match: String
    ) {
        self.book = book
        self.bookId = bookId
        self.chapterId = chapterId
        self.verse = verse
        self.isGloss = isGloss
        self.excerpt = excerpt
        self.match = match
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            // **Le livre comme dans la Bible** — ses deux noms, le pont
            // compris, à la même typo ; l'adresse dans le livre à droite, en
            // doré. Demandé par Gloire le 11 décembre 2026 : le nom ONT seul ne
            // disait pas de quel livre on parlait.
            // Le titre, l'adresse et la pastille se suivent sur une ligne, dans
            // la même couleur : ils se lisent d'un trait, « Genèse 4:25 ».
            if let book {
                ONTBookName(ont: book.ontName(naming), french: book.french, gloss: book.glose, style: .label) {
                    locatorAndPill
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(bookId).font(ONTUI.body)
                    locatorAndPill
                }
            }
            Text(highlighted).font(ONTUI.callout).lineLimit(3)
        }
        .padding(.vertical, 3)
        .contentShape(.rect)
    }

    @ViewBuilder
    private var locatorAndPill: some View {
        // Dans la typo et la graisse du titre : « Genèse 4:25 » se lit d'un
        // seul trait — demandé par Gloire le 11 décembre 2026.
        Text(
            ReferenceStyle.withinBook(
                bookId, chapterId: chapterId, verse: verse,
                introduction: String(localized: "Introduction"))
        )
        .font(ONTUI.nomHebreuEtiquette)
        .monospacedDigit()
        .foregroundStyle(ONTColors.accent(theme.mode))
        if isGloss {
            StatusPill("glose", tint: .gray)
        }
    }

    /// Le repli efface ʾ et ʿ : en tête de mot, ils restaient hors de la
    /// surbrillance — « ʿ » puis « Ādāh » allumé.
    private func startOfWord(_ start: String.Index) -> String.Index {
        guard start > excerpt.startIndex else { return start }
        let before = excerpt.index(before: start)
        return "ʾʿ".contains(excerpt[before]) ? before : start
    }

    /// Met la correspondance en évidence dans l'extrait.
    ///
    /// Par `SearchEngine.rangeOfMatch`, qui plie l'extrait caractère par
    /// caractère en gardant l'origine de chacun : la règle est celle de la
    /// recherche, demi-anneaux compris. `range(of:options:)` ignorait casse et
    /// accents mais pas ʾ ni ʿ — « malakhi » trouvait *Malʾakhi* sans le
    /// surligner (16/12/26).
    private var highlighted: AttributedString {
        var text = AttributedString(excerpt)
        let needle = match.trimmingCharacters(in: .whitespaces)
        guard needle.count >= 2 else { return text }

        guard
            let found = SearchEngine.rangeOfMatch(needle, in: excerpt),
            let lower = AttributedString.Index(startOfWord(found.lowerBound), within: text),
            let upper = AttributedString.Index(found.upperBound, within: text)
        else { return text }

        // L'or **voilé** et non plein : à 45 % sur un fond clair il surligne,
        // mais sur la nuit il devient un aplat lumineux sous une encre claire,
        // c'est-à-dire un trou blanc. Sur fond sombre on marque par l'encre —
        // l'accent doré sur le texte lui-même — plutôt que par un fond.
        if theme.mode.isDark {
            text[lower..<upper].foregroundColor = ONTColors.accent(theme.mode)
        } else {
            text[lower..<upper].backgroundColor = ONTColors.gold.opacity(0.45)
        }
        text[lower..<upper].font = ONTUI.callout.bold()
        return text
    }
}

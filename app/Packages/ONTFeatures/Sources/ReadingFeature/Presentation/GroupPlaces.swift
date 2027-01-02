import Foundation

/// **Où chaque groupe a été laissé** (Gloire, 1/01/27) : y revenir rouvre sa
/// page au même défilement, que le système l'ait gardée dessinée ou non.
///
/// Le temps de la séance seulement : relancée, l'app commence en haut.
@MainActor
final class GroupPlaces {
    /// Le corpus et les ḥuqqot d'un groupe sont deux pages.
    struct Page: Hashable {
        let group: UUID
        let shelf: RecentsShelf
    }

    private var offsets: [Page: CGFloat] = [:]
    private var firstCards: [Page: UUID?] = [:]

    func offset(of page: Page) -> CGFloat { offsets[page] ?? 0 }
    func leave(_ page: Page, at offset: CGFloat) { offsets[page] = max(0, offset) }

    /// Une autre carte est-elle passée en tête depuis qu'on a vu cette page ?
    /// Une page jamais vue n'a rien à comparer.
    func hasNewFirstCard(_ card: UUID?, on page: Page) -> Bool {
        guard let known = firstCards.updateValue(card, forKey: page) else { return false }
        return known != card
    }
}

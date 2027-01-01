import Foundation
import ONTKit

/// Ce que Récents montre : les passages du corpus, ou les ḥuqqot (Gloire,
/// 1/01/27). Les deux partagent les mêmes groupes ; on n'en voit qu'un à la
/// fois.
enum RecentsShelf: String, CaseIterable {
    case corpus, chuqqot

    init(of tab: ReadingTab) { self = tab.chuqqahId == nil ? .corpus : .chuqqot }

    var label: String {
        switch self {
        case .corpus: String(localized: "Corpus")
        case .chuqqot: String(localized: "Ḥuqqot")
        }
    }

    func holds(_ tab: ReadingTab) -> Bool { RecentsShelf(of: tab) == self }
}

import ONTDesignSystem
import ONTKit

extension BriefMessage {
    /// « Onglet fermé », « 3 onglets fermés » ou « Groupe supprimé », avec de
    /// quoi revenir en arrière (#1123).
    static func closed(_ removal: ReadingTabsRemoval, undo: @escaping @MainActor () -> Void) -> BriefMessage {
        if removal.deletesAGroup {
            return BriefMessage(String(localized: "Groupe supprimé"), systemImage: "trash", undo: undo)
        }
        let count = removal.closedTabCount
        return BriefMessage(
            count == 1 ? String(localized: "Lecture retirée") : String(localized: "\(count) lectures retirées"),
            systemImage: "xmark", undo: undo)
    }
}

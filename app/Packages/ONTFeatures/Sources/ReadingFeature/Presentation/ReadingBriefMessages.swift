import ONTDesignSystem
import ONTKit

extension BriefMessage {
    static var copied: BriefMessage { BriefMessage(String(localized: "Copié"), systemImage: "doc.on.doc") }

    static func moved(to group: String, undo: @escaping @MainActor () -> Void) -> BriefMessage {
        BriefMessage(String(localized: "Déplacé vers \(group)"), systemImage: "arrow.right.square", undo: undo)
    }

    static func note(_ change: HighlightChange, undo: @escaping @MainActor () -> Void) -> BriefMessage {
        change.leavesANote
            ? BriefMessage(String(localized: "Note enregistrée"), systemImage: "square.and.pencil", undo: undo)
            : BriefMessage(String(localized: "Note supprimée"), systemImage: "trash", undo: undo)
    }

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

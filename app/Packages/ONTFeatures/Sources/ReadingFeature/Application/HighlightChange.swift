import ONTKit

/// Ce qu'un geste a changé aux surlignages d'un chapitre : de quoi le nommer,
/// et le défaire (#1102).
public struct HighlightChange: Sendable {
    let chapterId: String
    let before: [Int: Highlight]
    let after: [Int: Highlight]

    /// `nil` quand rien n'a changé : on ne confirme pas un geste sans effet.
    init?(chapter: Chapter, before: [Int: Highlight], after: [Int: Highlight]) {
        guard before != after else { return nil }
        chapterId = chapter.id
        self.before = before
        self.after = after
    }

    var verses: Set<Int> { Set(before.keys).union(after.keys) }

    public var isRemoval: Bool { after.count < before.count }

    var leavesANote: Bool { after.values.contains { $0.note != nil } }
}

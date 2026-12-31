import Foundation

/// Ce qu'un geste vient de fermer dans Récents : de quoi le nommer, et le
/// rouvrir.
///
/// **La liste de ce qui est parti, pas une copie de tout l'état.** Le message
/// reste quelques secondes, et la lecture continue d'écrire dans l'onglet
/// actif pendant ce temps : remettre l'état d'avant effacerait ce qui s'est
/// passé depuis.
public struct ReadingTabsRemoval: Sendable {
    let before: ReadingTabs
    let after: ReadingTabs
    let closedTabIds: Set<UUID>
    let deletedGroupIds: Set<UUID>

    /// `nil` quand rien n'est parti : on ne confirme pas un geste sans effet.
    public init?(before: ReadingTabs, after: ReadingTabs) {
        closedTabIds = before.tabIds.subtracting(after.tabIds)
        deletedGroupIds = Set(before.groups.map(\.id)).subtracting(after.groups.map(\.id))
        guard !closedTabIds.isEmpty || !deletedGroupIds.isEmpty else { return nil }
        self.before = before
        self.after = after
    }

    public var closedTabCount: Int { closedTabIds.count }
    public var deletesAGroup: Bool { !deletedGroupIds.isEmpty }
}

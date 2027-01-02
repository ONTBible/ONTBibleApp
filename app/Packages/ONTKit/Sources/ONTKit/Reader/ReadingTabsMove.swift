import Foundation

/// **Ce qu'un déplacement a changé de groupe**, pour pouvoir le défaire.
///
/// Comme `ReadingTabsRemoval` : la liste de ce qui a bougé, pas une copie de
/// tout l'état. La lecture continue d'écrire dans les onglets pendant que le
/// message est là.
public struct ReadingTabsMove: Sendable {
    let before: ReadingTabs
    let after: ReadingTabs
    let movedTabIds: Set<UUID>
    public let destinationId: UUID
    /// Le groupe est né de ce déplacement : le défaire l'emporte aussi.
    let createsItsGroup: Bool

    /// `nil` quand rien n'a changé de groupe : on ne confirme pas un geste sans
    /// effet.
    public init?(before: ReadingTabs, after: ReadingTabs, toGroup destinationId: UUID) {
        guard let destination = after.groups.first(where: { $0.id == destinationId }) else { return nil }
        let alreadyThere = before.groups.first { $0.id == destinationId }?.tabs.map(\.id)
        movedTabIds = Set(destination.tabs.map(\.id)).subtracting(alreadyThere ?? [])
        guard !movedTabIds.isEmpty else { return nil }
        createsItsGroup = alreadyThere == nil
        self.before = before
        self.after = after
        self.destinationId = destinationId
    }
}

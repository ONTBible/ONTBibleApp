import Foundation
import ONTKit
import Observation

/// **Les onglets de lecture de l'app** — porte `ReadingTabs` et l'enregistre à
/// chaque changement. Voir `ReadingTabs` pour les règles.
@MainActor
@Observable
public final class RecentsModel {
    public private(set) var tabs: ReadingTabs
    @ObservationIgnored private let store: any ReadingTabsRepository

    /// La place de chaque livre dans le corpus, pour garder l'ordre du canon.
    @ObservationIgnored public var bookRank: [String: Int] = [:] {
        didSet { if bookRank != oldValue { change { _ in } } }
    }

    public init(store: any ReadingTabsRepository) {
        self.store = store
        var tabs = store.tabs
        tabs.keepSorted(bookRank: [:])
        self.tabs = tabs
    }

    public var current: ReadingTabGroup { tabs.current }

    private func change(_ mutation: (inout ReadingTabs) -> Void) {
        var next = tabs
        mutation(&next)
        next.keepSorted(bookRank: bookRank)
        guard next != tabs else { return }
        tabs = next
        store.save(next)
    }

    /// Un changement qui ferme : rend ce qui est parti, pour l'annoncer et
    /// pouvoir le rouvrir.
    private func remove(_ mutation: (inout ReadingTabs) -> Void) -> ReadingTabsRemoval? {
        let before = tabs
        change(mutation)
        return ReadingTabsRemoval(before: before, after: tabs)
    }

    public func reopen(_ removal: ReadingTabsRemoval) { change { $0.reopen(removal) } }

    public func open(bookId: String, chapterId: String, verse: Int?, depth: Double? = nil) {
        change { $0.open(bookId: bookId, chapterId: chapterId, verse: verse, depth: depth) }
    }

    public func follow(bookId: String, chapterId: String, verse: Int?, depth: Double? = nil) {
        change { $0.follow(bookId: bookId, chapterId: chapterId, verse: verse, depth: depth) }
    }

    public func follow(chuqqah id: String, block: Int?) {
        change { $0.follow(chuqqah: id, block: block) }
    }

    public func activate(_ tabId: UUID) { change { $0.activate(tabId) } }
    public func enterActiveTab() { change { $0.enterActiveTab() } }
    @discardableResult
    public func close(_ tabId: UUID) -> ReadingTabsRemoval? { remove { $0.close(tabId) } }
    public func addGroup(named name: String) { change { $0.addGroup(named: name) } }

    /// Un groupe neuf qui **reçoit** des onglets — « Déplacer vers › Nouveau
    /// groupe… ». On reste où l'on était : les onglets partent, pas le lecteur.
    /// `andOpen` : on suit les onglets dans leur groupe neuf — « Nouveau groupe
    /// avec les onglets ouverts » de Safari.
    @discardableResult
    public func addGroup(named name: String, moving tabIds: Set<UUID>, andOpen: Bool = false) -> ReadingTabsMove? {
        let before = tabs
        var destination: UUID?
        change { tabs in
            let from = tabs.currentGroupId
            guard let created = tabs.addGroup(named: name) else { return }
            destination = created
            guard !tabIds.isEmpty else { return }
            tabs.select(group: from)
            tabs.move(tabIds, toGroup: created)
            if andOpen { tabs.select(group: created) }
        }
        return destination.flatMap { ReadingTabsMove(before: before, after: tabs, toGroup: $0) }
    }
    public func select(group groupId: UUID) { change { $0.select(group: groupId) } }
    @discardableResult
    public func delete(group groupId: UUID) -> ReadingTabsRemoval? { remove { $0.delete(group: groupId) } }
    public func rename(group groupId: UUID, to name: String) { change { $0.rename(group: groupId, to: name) } }
    public func moveGroups(fromOffsets source: IndexSet, toOffset destination: Int) {
        change { $0.moveGroups(fromOffsets: source, toOffset: destination) }
    }

    // Les gestes de Safari (#629).
    @discardableResult
    public func close(_ tabIds: Set<UUID>) -> ReadingTabsRemoval? { remove { $0.close(tabIds) } }
    @discardableResult
    public func closeOthers(than tabId: UUID, among shown: Set<UUID>) -> ReadingTabsRemoval? {
        remove { $0.closeOthers(than: tabId, among: shown) }
    }
    public func setPinned(_ tabId: UUID, _ isPinned: Bool) { change { $0.setPinned(tabId, isPinned) } }
    public func duplicate(_ tabId: UUID) { change { $0.duplicate(tabId) } }
    public func move(_ tabId: UUID, to destination: Int) { change { $0.move(tabId, to: destination) } }
    @discardableResult
    public func move(_ tabIds: Set<UUID>, toGroup groupId: UUID) -> ReadingTabsMove? {
        let before = tabs
        change { $0.move(tabIds, toGroup: groupId) }
        return ReadingTabsMove(before: before, after: tabs, toGroup: groupId)
    }
    public func undo(_ move: ReadingTabsMove) { change { $0.undo(move) } }
    public func arrange(by order: ReadingTabOrder) {
        change { $0.arrange(by: order, bookRank: bookRank) }
    }
}

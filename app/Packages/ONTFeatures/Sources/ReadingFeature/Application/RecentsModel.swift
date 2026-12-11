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

    public init(store: any ReadingTabsRepository) {
        self.store = store
        self.tabs = store.tabs
    }

    public var current: ReadingTabGroup { tabs.current }

    private func change(_ mutation: (inout ReadingTabs) -> Void) {
        var next = tabs
        mutation(&next)
        guard next != tabs else { return }
        tabs = next
        store.save(next)
    }

    public func open(bookId: String, chapterId: String, verse: Int?) {
        change { $0.open(bookId: bookId, chapterId: chapterId, verse: verse) }
    }

    public func follow(bookId: String, chapterId: String, verse: Int?) {
        change { $0.follow(bookId: bookId, chapterId: chapterId, verse: verse) }
    }

    public func activate(_ tabId: UUID) { change { $0.activate(tabId) } }
    public func close(_ tabId: UUID) { change { $0.close(tabId) } }
    public func closeAll() { change { $0.closeAll() } }
    public func addGroup(named name: String) { change { $0.addGroup(named: name) } }
    public func select(group groupId: UUID) { change { $0.select(group: groupId) } }
    public func delete(group groupId: UUID) { change { $0.delete(group: groupId) } }
}

import Foundation
import Testing

@testable import ONTKit

@Suite("Rouvrir ce qu'on vient de fermer dans Récents (#1123)")
struct ReadingTabsRemovalTests {
    private let t0 = Date(timeIntervalSince1970: 0)

    /// Trois onglets, celui du milieu en lecture.
    private func threeTabs() -> (tabs: ReadingTabs, ids: [UUID]) {
        var tabs = ReadingTabs.initial(now: t0)
        let ids = (1...3).map { tabs.open(bookId: "b", chapterId: "b-\($0)", verse: $0, now: t0) }
        tabs.activate(ids[1])
        return (tabs, ids)
    }

    private func removal(_ tabs: inout ReadingTabs, _ mutation: (inout ReadingTabs) -> Void) throws
        -> ReadingTabsRemoval
    {
        let before = tabs
        mutation(&tabs)
        return try #require(ReadingTabsRemoval(before: before, after: tabs))
    }

    @Test("un onglet fermé revient à sa place, et en lecture s'il l'était")
    func aClosedTabComesBack() throws {
        var (tabs, ids) = threeTabs()
        let before = tabs
        let closed = try removal(&tabs) { $0.close(ids[1]) }
        #expect(closed.closedTabCount == 1)
        tabs.reopen(closed)
        #expect(tabs == before)
    }

    @Test("tout fermer se défait en entier")
    func closingEverythingComesBack() throws {
        var (tabs, _) = threeTabs()
        let before = tabs
        let closed = try removal(&tabs) { $0.closeAll() }
        #expect(closed.closedTabCount == 3)
        tabs.reopen(closed)
        #expect(tabs == before)
    }

    @Test("une sélection prise dans deux groupes revient dans chacun")
    func aSelectionAcrossGroupsComesBack() throws {
        var (tabs, ids) = threeTabs()
        tabs.addGroup(named: "Étude", now: t0)
        let other = tabs.open(bookId: "c", chapterId: "c-1", verse: nil, now: t0)
        let before = tabs
        let closed = try removal(&tabs) { $0.close([ids[0], ids[2], other]) }
        #expect(closed.closedTabCount == 3)
        tabs.reopen(closed)
        #expect(tabs == before)
    }

    @Test("un groupe supprimé revient à son rang, avec ses onglets, et redevient le courant")
    func aDeletedGroupComesBack() throws {
        var (tabs, _) = threeTabs()
        let added = tabs.addGroup(named: "Étude", now: t0)
        let study = try #require(added)
        tabs.open(bookId: "c", chapterId: "c-1", verse: nil, now: t0)
        tabs.addGroup(named: "Autre", now: t0)
        tabs.select(group: study)
        let before = tabs
        let deleted = try removal(&tabs) { $0.delete(group: study) }
        #expect(deleted.deletesAGroup)
        tabs.reopen(deleted)
        #expect(tabs == before)
    }

    @Test("ce que le lecteur a fait entre-temps reste")
    func whatHappenedSinceIsKept() throws {
        var (tabs, ids) = threeTabs()
        let closed = try removal(&tabs) { $0.close(ids[1]) }
        tabs.follow(bookId: "b", chapterId: "b-9", verse: 4)
        let opened = tabs.open(bookId: "d", chapterId: "d-1", verse: nil, now: t0)
        tabs.reopen(closed)
        #expect(tabs.current.tabs.map(\.id) == [ids[0], ids[1], ids[2], opened])
        #expect(tabs.current.tabs[2].chapterId == "b-9")
        #expect(tabs.current.activeTabId == opened)
    }

    @Test("une ḥuqqah relue entre-temps ne prend pas une seconde carte")
    func aChuqqahKeepsOneCard() throws {
        var tabs = ReadingTabs.initial(now: t0)
        tabs.follow(chuqqah: "x", block: 3, now: t0)
        let id = tabs.current.tabs[0].id
        let closed = try removal(&tabs) { $0.close(id) }
        tabs.follow(chuqqah: "x", block: 8, now: t0)
        tabs.reopen(closed)
        #expect(tabs.current.tabs.map(\.verse) == [8])
    }

    @Test("un geste sans effet n'a rien à annoncer")
    func nothingClosedIsNothingToSay() {
        let (tabs, _) = threeTabs()
        #expect(ReadingTabsRemoval(before: tabs, after: tabs) == nil)
    }
}

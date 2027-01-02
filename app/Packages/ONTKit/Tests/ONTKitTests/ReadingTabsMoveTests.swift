import Foundation
import Testing

@testable import ONTKit

@Suite("Défaire un déplacement de lectures (#1351)")
struct ReadingTabsMoveTests {
    private let t0 = Date(timeIntervalSince1970: 0)

    /// Trois onglets dans le principal, celui du milieu en lecture ; un groupe
    /// « Étude » qui en tient un.
    private func twoGroups() throws -> (tabs: ReadingTabs, ids: [UUID], study: UUID) {
        var tabs = ReadingTabs.initial(now: t0)
        let main = tabs.currentGroupId
        let ids = (1...3).map { tabs.open(bookId: "b", chapterId: "b-\($0)", verse: $0, now: t0) }
        tabs.activate(ids[1])
        let added = tabs.addGroup(named: "Étude", now: t0)
        let study = try #require(added)
        tabs.open(bookId: "c", chapterId: "c-1", verse: nil, now: t0)
        tabs.select(group: main)
        return (tabs, ids, study)
    }

    @Test("les onglets reviennent à leur place, et en lecture s'ils l'étaient")
    func movedTabsComeBack() throws {
        var (tabs, ids, study) = try twoGroups()
        let before = tabs
        tabs.move([ids[0], ids[1]], toGroup: study)
        let move = try #require(ReadingTabsMove(before: before, after: tabs, toGroup: study))
        tabs.undo(move)
        #expect(tabs == before)
    }

    @Test("un groupe né du déplacement disparaît avec lui")
    func aGroupBornOfTheMoveLeaves() throws {
        var (tabs, ids, _) = try twoGroups()
        let before = tabs
        let added = tabs.addGroup(named: "Neuf", now: t0)
        let created = try #require(added)
        tabs.select(group: before.currentGroupId)
        tabs.move([ids[2]], toGroup: created)
        let move = try #require(ReadingTabsMove(before: before, after: tabs, toGroup: created))
        tabs.undo(move)
        #expect(tabs == before)
    }

    @Test("un onglet fermé depuis ne ressuscite pas")
    func aTabClosedSinceStaysClosed() throws {
        var (tabs, ids, study) = try twoGroups()
        let before = tabs
        tabs.move([ids[0], ids[2]], toGroup: study)
        let move = try #require(ReadingTabsMove(before: before, after: tabs, toGroup: study))
        tabs.close([ids[0]])
        tabs.undo(move)
        #expect(tabs.groups.first(where: \.isMain)?.tabs.map(\.id) == [ids[1], ids[2]])
        #expect(!tabs.tabIds.contains(ids[0]))
    }

    @Test("déplacer là où l'on est déjà ne s'annonce pas")
    func movingNowhereSaysNothing() throws {
        var (tabs, ids, _) = try twoGroups()
        let before = tabs
        tabs.move([ids[0]], toGroup: before.currentGroupId)
        #expect(ReadingTabsMove(before: before, after: tabs, toGroup: before.currentGroupId) == nil)
    }
}

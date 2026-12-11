import Foundation
import Testing

@testable import ONTKit

@Suite("Les onglets de lecture — Récents")
struct ReadingTabsTests {
    private let t0 = Date(timeIntervalSince1970: 0)

    @Test("un résultat ouvre toujours un nouvel onglet, qui devient l'actif")
    func openAlwaysAddsATab() {
        var tabs = ReadingTabs.initial(now: t0)
        let a = tabs.open(bookId: "bereshit", chapterId: "bereshit-1", verse: 1, now: t0)
        let b = tabs.open(bookId: "bereshit", chapterId: "bereshit-1", verse: 1, now: t0)
        #expect(tabs.current.tabs.map(\.id) == [a, b])
        #expect(tabs.current.activeTabId == b)
    }

    @Test("la lecture fait suivre l'onglet actif, sans en créer un autre")
    func followMovesTheActiveTab() {
        var tabs = ReadingTabs.initial(now: t0)
        let a = tabs.open(bookId: "bereshit", chapterId: "bereshit-1", verse: 1, now: t0)
        tabs.follow(bookId: "bereshit", chapterId: "bereshit-2", verse: 7)
        #expect(tabs.current.tabs.count == 1)
        #expect(tabs.current.activeTab?.id == a)
        #expect(tabs.current.activeTab?.chapterId == "bereshit-2")
        #expect(tabs.current.activeTab?.verse == 7)
    }

    @Test("sans onglet actif, la lecture en devient un")
    func followWithoutATabOpensOne() {
        var tabs = ReadingTabs.initial(now: t0)
        tabs.follow(bookId: "shemot", chapterId: "shemot-3", verse: nil)
        #expect(tabs.current.tabs.count == 1)
        #expect(tabs.current.activeTab?.chapterId == "shemot-3")
    }

    @Test("fermer l'actif désigne le suivant, puis le précédent, puis rien")
    func closingTheActivePicksANeighbour() {
        var tabs = ReadingTabs.initial(now: t0)
        let a = tabs.open(bookId: "b", chapterId: "b-1", verse: nil, now: t0)
        let b = tabs.open(bookId: "b", chapterId: "b-2", verse: nil, now: t0)
        let c = tabs.open(bookId: "b", chapterId: "b-3", verse: nil, now: t0)
        tabs.activate(b)
        tabs.close(b)
        #expect(tabs.current.activeTabId == c)
        tabs.close(c)
        #expect(tabs.current.activeTabId == a)
        tabs.close(a)
        #expect(tabs.current.activeTabId == nil)
        #expect(tabs.current.tabs.isEmpty)
    }

    @Test("fermer un autre onglet ne change pas l'actif")
    func closingAnotherKeepsTheActive() {
        var tabs = ReadingTabs.initial(now: t0)
        let a = tabs.open(bookId: "b", chapterId: "b-1", verse: nil, now: t0)
        let b = tabs.open(bookId: "b", chapterId: "b-2", verse: nil, now: t0)
        tabs.close(a)
        #expect(tabs.current.activeTabId == b)
    }

    @Test("un groupe neuf devient le courant, et les résultats y arrivent")
    func aNewGroupReceivesTheResults() {
        var tabs = ReadingTabs.initial(now: t0)
        tabs.open(bookId: "b", chapterId: "b-1", verse: nil, now: t0)
        let g = tabs.addGroup(named: "  Le sheol  ", now: t0)
        #expect(tabs.current.id == g)
        #expect(tabs.current.name == "Le sheol")
        #expect(tabs.current.tabs.isEmpty)
        tabs.open(bookId: "b", chapterId: "b-9", verse: nil, now: t0)
        #expect(tabs.current.tabs.count == 1)
        #expect(tabs.groups.first(where: \.isMain)?.tabs.count == 1)
    }

    @Test("un nom vide est réservé au groupe principal")
    func anEmptyNameIsRefused() {
        var tabs = ReadingTabs.initial(now: t0)
        #expect(tabs.addGroup(named: "   ", now: t0) == nil)
        #expect(tabs.groups.count == 1)
    }

    @Test("le groupe principal ne se supprime pas ; supprimer le courant y ramène")
    func theMainGroupStays() {
        var tabs = ReadingTabs.initial(now: t0)
        let main = tabs.current.id
        tabs.delete(group: main)
        #expect(tabs.groups.count == 1)
        let g = tabs.addGroup(named: "Etude", now: t0)!
        tabs.delete(group: g)
        #expect(tabs.current.id == main)
        #expect(tabs.groups.count == 1)
    }

    @Test("un fichier dont le groupe courant a disparu se répare à la lecture")
    func aBrokenFileIsRepaired() throws {
        let json = #"{"groups":[{"id":"00000000-0000-0000-0000-000000000001","name":"","tabs":[],"createdAt":0}],"currentGroupId":"00000000-0000-0000-0000-0000000000FF"}"#
        let tabs = try JSONDecoder().decode(ReadingTabs.self, from: Data(json.utf8))
        #expect(tabs.current.id.uuidString == "00000000-0000-0000-0000-000000000001")
    }

    @Test("un fichier sans groupe retombe sur un principal neuf")
    func aFileWithoutGroupsGetsAMainOne() throws {
        let tabs = try JSONDecoder().decode(ReadingTabs.self, from: Data(#"{"groups":[]}"#.utf8))
        #expect(tabs.groups.count == 1)
        #expect(tabs.current.isMain)
    }

    @Test("aller-retour par JSON")
    func roundTrip() throws {
        var tabs = ReadingTabs.initial(now: t0)
        tabs.open(bookId: "b", chapterId: "b-1", verse: 4, now: t0)
        tabs.addGroup(named: "Etude", now: t0)
        let back = try JSONDecoder().decode(ReadingTabs.self, from: JSONEncoder().encode(tabs))
        #expect(back == tabs)
    }
}

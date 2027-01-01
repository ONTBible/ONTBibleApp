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

    @Test("un groupe qui a des onglets en a un actif, et c'est l'un des siens — réparé à la lecture")
    func aGroupWithTabsAlwaysHasAnActiveOne() throws {
        var (tabs, a, _, _) = three()
        let added = tabs.addGroup(named: "Étude", now: t0)
        let study = try #require(added)
        let d = tabs.open(bookId: "shemot", chapterId: "shemot-20", verse: 2, now: t0)
        // Le principal désigne un onglet qui n'existe plus ; « Étude » n'en
        // désigne aucun.
        var json = try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(tabs)) as? [String: Any])
        var groups = try #require(json["groups"] as? [[String: Any]])
        groups[0]["activeTabId"] = "00000000-0000-0000-0000-0000000000FF"
        groups[1].removeValue(forKey: "activeTabId")
        json["groups"] = groups
        let repaired = try JSONDecoder().decode(
            ReadingTabs.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(repaired.groups[0].activeTabId == a)
        #expect(repaired.groups.first { $0.id == study }?.activeTabId == d)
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

    // MARK: - À la Safari (#629)

    private func three() -> (ReadingTabs, UUID, UUID, UUID) {
        var tabs = ReadingTabs.initial(now: t0)
        let a = tabs.open(bookId: "shemot", chapterId: "shemot-2", verse: 1, now: t0)
        let b = tabs.open(bookId: "bereshit", chapterId: "bereshit-10", verse: 4, now: t0.addingTimeInterval(20))
        let c = tabs.open(bookId: "bereshit", chapterId: "bereshit-2", verse: 9, now: t0.addingTimeInterval(10))
        return (tabs, a, b, c)
    }

    @Test("fermer une sélection garde le reste, et l'actif fermé passe la main au premier")
    func closeASelection() {
        var (tabs, a, b, c) = three()
        tabs.close([b, c])
        #expect(tabs.current.tabs.map(\.id) == [a])
        #expect(tabs.current.activeTabId == a)
    }

    @Test("fermer les autres épargne les épinglés")
    func closeOthersSparesThePinned() {
        var (tabs, a, b, c) = three()
        tabs.setPinned(a, true)
        tabs.closeOthers(than: b, among: Set(tabs.current.tabs.map(\.id)))
        #expect(tabs.current.tabs.map(\.id) == [a, b])
        #expect(tabs.current.activeTabId == b)
        _ = c
    }

    @Test("dupliquer range la copie juste après, sans changer l'actif")
    func duplicateLandsRightAfter() throws {
        var (tabs, a, b, c) = three()
        let duplicated = tabs.duplicate(a, now: t0)
        let copy = try #require(duplicated)
        #expect(tabs.current.tabs.map(\.id) == [a, copy, b, c])
        #expect(tabs.current.tabs[1].chapterId == "shemot-2")
        #expect(tabs.current.activeTabId == c)
    }

    @Test("glisser-déposer : la destination se compte après le retrait")
    func moveWithinTheGroup() {
        var (tabs, a, b, c) = three()
        tabs.move(a, to: 2)
        #expect(tabs.current.tabs.map(\.id) == [b, c, a])
        tabs.move(a, to: 0)
        #expect(tabs.current.tabs.map(\.id) == [a, b, c])
        tabs.move(c, to: 99)
        #expect(tabs.current.tabs.map(\.id) == [a, b, c])
    }

    @Test("déplacer vers un groupe : ils partent, dans leur ordre, et le courant ne change pas")
    func moveToAnotherGroup() throws {
        var (tabs, a, b, c) = three()
        let main = tabs.currentGroupId
        let added = tabs.addGroup(named: "Étude", now: t0)
        let study = try #require(added)
        tabs.select(group: main)
        tabs.move([c, a], toGroup: study)
        #expect(tabs.current.tabs.map(\.id) == [b])
        #expect(tabs.current.activeTabId == b)
        #expect(tabs.currentGroupId == main)
        let arrived = try #require(tabs.groups.first { $0.id == study })
        #expect(arrived.tabs.map(\.id) == [a, c])
        #expect(arrived.activeTabId == a)
    }

    // MARK: - Une sélection sur plusieurs groupes

    /// Le principal porte a, b, c ; « Étude » porte d (son actif) puis e ;
    /// « Lecture » porte f. On revient au principal.
    private func threeGroups() throws -> (ReadingTabs, [UUID], study: UUID, reading: UUID) {
        var (tabs, a, b, c) = three()
        let main = tabs.currentGroupId
        let addedÉ = tabs.addGroup(named: "Étude", now: t0)
        let study = try #require(addedÉ)
        let d = tabs.open(bookId: "shemot", chapterId: "shemot-20", verse: 2, now: t0)
        let e = tabs.open(bookId: "bemidbar", chapterId: "bemidbar-6", verse: 24, now: t0)
        tabs.activate(d)
        let addedL = tabs.addGroup(named: "Lecture", now: t0)
        let reading = try #require(addedL)
        let f = tabs.open(bookId: "devarim", chapterId: "devarim-6", verse: 4, now: t0)
        tabs.select(group: main)
        return (tabs, [a, b, c, d, e, f], study, reading)
    }

    @Test("fermer une sélection la cherche dans tous les groupes, pas seulement le courant")
    func closeASelectionAcrossGroups() throws {
        var (tabs, ids, study, _) = try threeGroups()
        let (a, b, c, d, e) = (ids[0], ids[1], ids[2], ids[3], ids[4])
        tabs.close([b, d])
        #expect(tabs.current.tabs.map(\.id) == [a, c])
        let studied = try #require(tabs.groups.first { $0.id == study })
        #expect(studied.tabs.map(\.id) == [e])
        #expect(studied.activeTabId == e)
    }

    @Test("déplacer une sélection prise dans plusieurs groupes, jusque dans le courant")
    func moveASelectionAcrossGroups() throws {
        var (tabs, ids, study, reading) = try threeGroups()
        let (a, b, c, d, e, f) = (ids[0], ids[1], ids[2], ids[3], ids[4], ids[5])
        let main = tabs.currentGroupId
        // a est déjà au principal : il ne bouge pas. d et f y arrivent, dans
        // l'ordre des groupes.
        tabs.move([f, a, d], toGroup: main)
        #expect(tabs.current.tabs.map(\.id) == [a, b, c, d, f])
        #expect(tabs.currentGroupId == main)
        let studied = try #require(tabs.groups.first { $0.id == study })
        #expect(studied.tabs.map(\.id) == [e])
        #expect(studied.activeTabId == e)
        let read = try #require(tabs.groups.first { $0.id == reading })
        #expect(read.tabs.isEmpty)
        #expect(read.activeTabId == nil)
    }

    @Test("épingler un onglet d'un autre groupe que le courant")
    func pinATabOfAnotherGroup() throws {
        var (tabs, ids, study, _) = try threeGroups()
        tabs.setPinned(ids[3], true)
        let studied = try #require(tabs.groups.first { $0.id == study })
        #expect(studied.tabs.first?.isPinned == true)
    }

    @Test("trier par canon : le livre, puis l'unité en ordre naturel, puis le verset")
    func arrangeByCanon() {
        var (tabs, a, b, c) = three()
        tabs.arrange(by: .canon, bookRank: ["bereshit": 0, "shemot": 1])
        #expect(tabs.current.tabs.map(\.id) == [c, b, a])
    }

    // MARK: - Dernière ouverture (#1270)

    private func at(_ seconds: TimeInterval) -> Date { Date(timeIntervalSince1970: seconds) }

    /// Trois cartes ouvertes dans l'ordre a, b, c, et rendues par identifiant.
    private func threeInOrder() -> (ReadingTabs, a: UUID, b: UUID, c: UUID) {
        var tabs = ReadingTabs.initial(now: t0)
        let a = tabs.open(bookId: "bereshit", chapterId: "bereshit-1", verse: 1, now: at(1))
        let b = tabs.open(bookId: "bereshit", chapterId: "bereshit-2", verse: 1, now: at(2))
        let c = tabs.open(bookId: "shemot", chapterId: "shemot-3", verse: 1, now: at(3))
        return (tabs, a, b, c)
    }

    @Test("la dernière carte où l'on est entré passe en tête, pas la dernière créée")
    func arrangeByLastOpened() {
        var (tabs, a, b, c) = threeInOrder()
        tabs.activate(a)
        tabs.enterActiveTab(now: at(10))
        tabs.arrange(by: .lastOpened)
        #expect(tabs.current.tabs.map(\.id) == [a, c, b])
    }

    @Test("trier par date d'ajout : rouvrir une carte ne la fait pas avancer")
    func arrangeByDateAdded() {
        var (tabs, a, b, c) = threeInOrder()
        tabs.arrange(by: .dateAdded)
        tabs.activate(a)
        tabs.enterActiveTab(now: at(10))
        tabs.keepSorted(bookRank: [:])
        #expect(tabs.current.tabs.map(\.id) == [c, b, a])
    }

    @Test("le tri choisi survit au redémarrage")
    func theOrderIsSaved() throws {
        var (tabs, _, _, _) = threeInOrder()
        tabs.arrange(by: .canon)
        let read = try JSONDecoder().decode(ReadingTabs.self, from: JSONEncoder().encode(tabs))
        #expect(read.current.order == .canon)
    }

    @Test("le tri se garde : la carte ouverte ensuite passe devant")
    func theOrderIsKept() {
        var (tabs, a, b, c) = threeInOrder()
        tabs.arrange(by: .lastOpened)
        tabs.activate(b)
        tabs.enterActiveTab(now: at(10))
        tabs.keepSorted(bookRank: [:])
        #expect(tabs.current.tabs.map(\.id) == [b, c, a])
    }

    @Test("une ḥuqqah relue passe devant aussi")
    func aChuqqahComesFirst() throws {
        var (tabs, _, _, _) = threeInOrder()
        tabs.follow(chuqqah: "x", block: nil, now: at(4))
        tabs.arrange(by: .lastOpened)
        tabs.enterActiveTab(now: at(5))
        tabs.follow(bookId: "shemot", chapterId: "shemot-4", verse: 1, now: at(5))
        tabs.keepSorted(bookRank: [:])
        #expect(tabs.current.tabs.first?.chapterId == "shemot-4")
        tabs.follow(chuqqah: "x", block: 2, now: at(6))
        tabs.keepSorted(bookRank: [:])
        #expect(tabs.current.tabs.first?.chuqqahId == "x")
    }

    @Test("fermer les autres épargne les cartes qu'on ne voit pas")
    func closeOthersSparesTheHidden() {
        var (tabs, a, b, c) = threeInOrder()
        tabs.closeOthers(than: a, among: [a, b])
        #expect(tabs.current.tabs.map(\.id) == [a, c])
    }

    @Test("la ḥuqqah en lecture est la dernière ouverte ; la fermer désigne la précédente")
    func theChuqqahInReadingIsTheLastOpened() throws {
        var tabs = ReadingTabs.initial(now: t0)
        #expect(tabs.current.chuqqahInReading == nil)
        tabs.follow(chuqqah: "a", block: 1, now: t0)
        tabs.follow(chuqqah: "b", block: 1, now: t0.addingTimeInterval(60))
        #expect(tabs.current.chuqqahInReading?.chuqqahId == "b")
        tabs.follow(chuqqah: "a", block: nil, now: t0.addingTimeInterval(120))
        #expect(tabs.current.chuqqahInReading?.chuqqahId == "a")
        tabs.close(try #require(tabs.current.chuqqahInReading).id)
        #expect(tabs.current.chuqqahInReading?.chuqqahId == "b")
        #expect(tabs.current.activeTab == nil)
    }

    @Test("une ḥuqqah ne se duplique pas : elle a une seule carte par groupe")
    func aChuqqahIsNotDuplicated() throws {
        var tabs = ReadingTabs.initial(now: t0)
        tabs.follow(chuqqah: "x", block: 1, now: t0)
        #expect(tabs.duplicate(try #require(tabs.current.tabs.first).id, now: t0) == nil)
        #expect(tabs.current.tabs.count == 1)
    }

    @Test("préparer une page sans la montrer ne fait pas avancer sa carte")
    func preparingAPageIsNotOpeningIt() {
        var (tabs, a, b, c) = threeInOrder()
        tabs.activate(a)
        tabs.follow(bookId: "bereshit", chapterId: "bereshit-1", verse: 1, now: at(10))
        tabs.keepSorted(bookRank: [:])
        #expect(tabs.current.tabs.map(\.id) == [c, b, a])
    }

    @Test("lire la carte déjà en tête ne change pas sa date : rien de plus à enregistrer")
    func readingOnDoesNotTouchTheDate() {
        var (tabs, _, _, _) = threeInOrder()
        let before = tabs
        tabs.enterActiveTab(now: at(50))
        #expect(tabs == before)
    }

    @Test("sans rien choisir, un groupe est trié par dernière ouverture")
    func lastOpenedIsTheDefault() {
        var (tabs, a, b, c) = threeInOrder()
        tabs.keepSorted(bookRank: [:])
        #expect(tabs.current.tabs.map(\.id) == [c, b, a])
        tabs.addGroup(named: "Étude")
        #expect(tabs.current.order == .lastOpened)
    }

    @Test("ranger une carte à la main met fin au tri")
    func movingByHandEndsTheOrder() {
        var (tabs, a, b, c) = threeInOrder()
        tabs.arrange(by: .lastOpened)
        tabs.move(a, to: 0)
        tabs.keepSorted(bookRank: [:])
        #expect(tabs.current.order == .manual)
        #expect(tabs.current.tabs.map(\.id) == [a, c, b])
    }

    @Test("reposer une carte à sa place ne met pas fin au tri")
    func puttingACardBackKeepsTheOrder() {
        var (tabs, a, _, _) = threeInOrder()
        tabs.arrange(by: .lastOpened)
        tabs.move(a, to: 2)
        #expect(tabs.current.order == .lastOpened)
    }

    @Test("choisir « Manuel » laisse les cartes où elles sont")
    func manualFreezesTheCards() {
        var (tabs, a, b, c) = threeInOrder()
        tabs.arrange(by: .lastOpened)
        tabs.arrange(by: .manual)
        tabs.activate(a)
        tabs.enterActiveTab(now: at(10))
        tabs.keepSorted(bookRank: [:])
        #expect(tabs.current.tabs.map(\.id) == [c, b, a])
    }

    @Test("sans la place des livres, l'ordre du canon attend au lieu de mélanger")
    func canonWaitsForTheBooks() {
        var (tabs, a, b, c) = threeInOrder()
        tabs.arrange(by: .canon)
        #expect(tabs.current.tabs.map(\.id) == [a, b, c])
        tabs.keepSorted(bookRank: ["shemot": 0, "bereshit": 1])
        #expect(tabs.current.tabs.map(\.id) == [c, a, b])
    }

    @Test("un fichier d'avant le tri se lit : « Dernière ouverture », la date d'ouverture fait foi")
    func decodesAFileWithoutAnOrder() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000002","name":"","createdAt":0,"tabs":[{"id":"00000000-0000-0000-0000-000000000001","bookId":"bereshit","chapterId":"bereshit-1","openedAt":7}]}"#
        let group = try JSONDecoder().decode(ReadingTabGroup.self, from: Data(json.utf8))
        #expect(group.order == .lastOpened)
        #expect(group.tabs.first?.lastOpenedAt == group.tabs.first?.openedAt)
    }

    @Test("un fichier d'avant l'épinglage se lit, rien n'y est épinglé")
    func decodesAFileWithoutPins() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","bookId":"bereshit","chapterId":"bereshit-1","openedAt":0}"#
        let tab = try JSONDecoder().decode(ReadingTab.self, from: Data(json.utf8))
        #expect(!tab.isPinned)
        #expect(tab.verse == nil)
    }

    // MARK: - Les ḥuqqot (#1098)

    @Test("une ḥuqqah lue a une seule carte, qui retient le bloc où l'on en est")
    func aChuqqahKeepsOneCardAndItsPlace() {
        var tabs = ReadingTabs.initial(now: t0)
        let chapter = tabs.open(bookId: "bereshit", chapterId: "bereshit-1", verse: 1, now: t0)
        tabs.follow(chuqqah: "exemple", block: nil, now: t0)
        tabs.follow(chuqqah: "exemple", block: 7, now: t0)
        // Rouverte depuis sa liste, elle n'a encore rien défilé.
        tabs.follow(chuqqah: "exemple", block: nil, now: t0)
        #expect(tabs.current.tabs.map(\.chuqqahId) == [nil, "exemple"])
        #expect(tabs.current.tabs.last?.verse == 7)
        #expect(tabs.current.activeTabId == chapter)
    }

    @Test("la Bible ne reprend jamais une ḥuqqah, même quand sa carte se ferme")
    func aChuqqahIsNeverActive() throws {
        var tabs = ReadingTabs.initial(now: t0)
        let first = tabs.open(bookId: "bereshit", chapterId: "bereshit-1", verse: 1, now: t0)
        tabs.follow(chuqqah: "exemple", block: 3, now: t0)
        let second = tabs.open(bookId: "bereshit", chapterId: "bereshit-2", verse: 1, now: t0)
        let chuqqah = try #require(tabs.current.tabs.first { $0.chuqqahId != nil }?.id)

        tabs.activate(chuqqah)
        #expect(tabs.current.activeTabId == second)
        tabs.close(second)
        #expect(tabs.current.activeTabId == first)
        tabs.close(first)
        #expect(tabs.current.activeTabId == nil)

        // Et relu du disque, le groupe reste sans onglet actif.
        let reread = try JSONDecoder().decode(ReadingTabs.self, from: JSONEncoder().encode(tabs))
        #expect(reread.current.activeTabId == nil)
        #expect(reread.current.tabs.first?.verse == 3)
    }

    @Test("lire un chapitre après une ḥuqqah ne remplace pas sa carte")
    func aChapterDoesNotOverwriteAChuqqah() {
        var tabs = ReadingTabs.initial(now: t0)
        tabs.follow(chuqqah: "exemple", block: 3, now: t0)
        tabs.follow(bookId: "bereshit", chapterId: "bereshit-1", verse: 2, now: t0)
        #expect(tabs.current.tabs.map(\.chapterId) == ["exemple", "bereshit-1"])
        #expect(tabs.current.activeTab?.chapterId == "bereshit-1")
    }

    @Test("réordonner les groupes garde le principal en tête")
    func moveGroupsKeepsTheMainFirst() throws {
        var tabs = ReadingTabs.initial(now: t0)
        let main = tabs.currentGroupId
        let a = tabs.addGroup(named: "A", now: t0)
        let b = tabs.addGroup(named: "B", now: t0)
        tabs.moveGroups(fromOffsets: [2], toOffset: 1)
        #expect(tabs.groups.map(\.id) == [main, b, a])
        tabs.moveGroups(fromOffsets: [2], toOffset: 0)
        #expect(tabs.groups.first?.id == main)
    }

    @Test("la place exacte dans le verset suit la lecture, et un vieux fichier n'en a pas")
    func depthFollowsTheReading() throws {
        var tabs = ReadingTabs.initial(now: t0)
        tabs.follow(bookId: "shemot", chapterId: "shemot-3", verse: 4, depth: 0.5)
        #expect(tabs.current.tabs[0].depth == 0.5)
        tabs.follow(bookId: "shemot", chapterId: "shemot-4", verse: 1)
        #expect(tabs.current.tabs[0].depth == nil)

        let old = #"{"id":"6F1B2C9E-0000-4000-8000-000000000000","bookId":"shemot","chapterId":"shemot-3","verse":4,"openedAt":0}"#
        #expect(try JSONDecoder().decode(ReadingTab.self, from: Data(old.utf8)).depth == nil)
    }
}

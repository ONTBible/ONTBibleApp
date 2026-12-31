import Foundation
import ONTData
import ONTKit
import Testing

@testable import ChuqqotFeature
@testable import LexiconFeature

/// Ce qui est nouveau l'est un mois, à partir du jour où ce lecteur le reçoit.
@MainActor
@Suite("Nouvelles fiches et nouvelles ḥuqqot")
struct ArrivalsTests {
    private let installed = Date(timeIntervalSince1970: 1_798_000_000)
    private func after(days: Double) -> Date { installed.addingTimeInterval(days * 86_400) }

    private func settled(with ids: [String]) -> Arrivals {
        var arrivals = Arrivals(startedAt: installed)
        arrivals.record(ids, on: "words", at: installed)
        return arrivals
    }

    @Test("une installation neuve ne trouve rien nouveau, téléchargement compris")
    func freshInstallAnnouncesNothing() {
        var arrivals = settled(with: ["a"])
        arrivals.record(["a", "b"], on: "words", at: installed.addingTimeInterval(600))
        #expect(arrivals.new(at: after(days: 1)).isEmpty)
    }

    @Test("une fiche reçue plus tard est nouvelle un mois, puis ne l'est plus")
    func newForAMonth() {
        var arrivals = settled(with: ["a"])
        arrivals.record(["a", "b"], on: "words", at: after(days: 90))
        #expect(arrivals.new(at: after(days: 90)) == ["b"])
        #expect(arrivals.new(at: after(days: 117)) == ["b"])
        #expect(arrivals.new(at: after(days: 122)).isEmpty)
    }

    @Test("la relire ne prolonge pas son mois, la perdre de vue ne le recommence pas")
    func theMonthStartsOnce() {
        var arrivals = settled(with: ["a"])
        arrivals.record(["a", "b"], on: "words", at: after(days: 10))
        arrivals.record(["a"], on: "words", at: after(days: 20))
        arrivals.record(["a", "b"], on: "words", at: after(days: 35))
        #expect(arrivals.new(at: after(days: 45)).isEmpty)
    }

    @Test("un rayon lu pour la première fois n'est pas une nouveauté")
    func aFirstShelfIsNotNew() {
        var arrivals = settled(with: ["a"])
        arrivals.record(["grc"], on: "greek", at: after(days: 10))
        #expect(arrivals.new(at: after(days: 10)).isEmpty)
    }

    @Test("le relevé traverse le disque")
    func survivesTheDisk() {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = FileArrivalsStore(directory: directory, name: "arrivals.json")
        _ = store.newAfterRecording(["words": ["a"]], at: installed)
        _ = store.newAfterRecording(["words": ["a", "b"]], at: after(days: 2))
        #expect(store.newAfterRecording(["words": ["a", "b"]], at: after(days: 3)) == ["b"])
    }

    // MARK: - Les deux onglets

    private final class Memory: ArrivalsRepository, @unchecked Sendable {
        var stored: Arrivals?
        init(_ stored: Arrivals?) { self.stored = stored }
        func load() -> Arrivals? { stored }
        func save(_ arrivals: Arrivals) { stored = arrivals }
    }

    private struct Glossary: GlossaryRepository {
        func entries() throws -> [GlossaryEntry] {
            ["shalom", "davar"].map {
                GlossaryEntry(
                    lemma: $0, title: $0, tagged: $0 == "shalom", forms: [], hebrew: nil, rendering: nil,
                    definition: nil, taggingNote: nil, firstUse: nil, sourceSection: "2.5", count: 0,
                    bodyCount: 0, glossCount: 0)
            }
        }
        func occurrences(of lemma: String) -> [Occurrence] { [] }
    }
    private struct NoNames: ShemotRepository {
        func entries() throws -> [ShemEntry] { [] }
        func definition(of lemma: String) throws -> [Block] { [] }
    }
    private struct NoPronunciation: PrononciationRepository {
        func feuille() -> FeuilleDePrononciation? { nil }
    }

    @Test("le filtre garde les nouvelles fiches et se combine avec les autres")
    func lexiconFilter() async {
        let now = after(days: 10)
        let model = LexiconModel(
            glossary: Glossary(), shemot: NoNames(), feuilles: NoPronunciation(),
            arrivals: Memory(settled(with: ["terme:shalom"])), now: { now })
        await model.prepared()

        var filter = LexiconFilter()
        #expect(model.counts(filter, search: "").new == 1)
        filter.toggleNew()
        #expect(filter.isActive)
        #expect(model.sections(filter, search: "").flatMap(\.entrees).map(\.id) == ["terme:davar"])
        #expect(model.counts(filter, search: "").shown == 1)
        #expect(model.counts(filter, search: "")[.tagged] == 0)
        filter.toggle(.tagged)
        #expect(model.sections(filter, search: "").isEmpty)
    }

    private final class Shelf: ChuqqotRepository, @unchecked Sendable {
        var stored: [Chuqqah] = []
        func chuqqot() -> [Chuqqah] { stored }
    }

    /// Les lecteurs d'aujourd'hui n'ont aucune ḥuqqah : la toute première doit
    /// porter sa pastille, donc un onglet vide compte comme un relevé.
    @Test("la première ḥuqqah parue porte la pastille")
    func firstChuqqahIsNew() {
        let shelf = Shelf()
        let memory = Memory(nil)
        let start = installed
        _ = ChuqqotModel(depot: shelf, arrivals: memory, now: { start })
        shelf.stored = [Chuqqah(id: "une", titre: "Une", rang: 1, blocs: [])]
        let later = after(days: 5)
        let model = ChuqqotModel(depot: shelf, arrivals: memory, now: { later })
        #expect(model.isNew("une"))
        let muchLater = after(days: 40)
        #expect(!ChuqqotModel(depot: shelf, arrivals: memory, now: { muchLater }).isNew("une"))
    }
}

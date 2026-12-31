import Foundation
import ONTKit
import Testing

@testable import ONTData

/// Un livre dont le témoin n'a que des chapitres, et qui garde sa phrase.
///
/// Les exemples sont inventés : le vault n'a encore rien écrit de cette forme,
/// et ce que ces épreuves gardent est le décodage, pas l'état d'un livre.
@Suite("Un témoin découpé en chapitres")
struct ChapterWitnessTests {
    private struct SilentBase: SourcesRepository {
        func sources(livre: String) -> SourcesDuLivre { .aucune(nil) }
        func unite(livre: String, temoin: String, unite: String) -> UniteSource? { nil }
        func witnessesInUse() -> [Temoin] { [] }
    }

    private static let manifest = """
        {"schema":1,"genere":"2026-12-24T00:00:00Z",
         "temoins":{"grc-example":{"nom":"Example Apocalypse","langue":"grc","attribution":"Example edition, 1866."},
                    "lat-unused":{"nom":"Unused","langue":"lat","attribution":"Never shipped."}},
         "livres":{
           "example-book":{"temoins":{"grc-example":{"chemin":"sources/grc-example/example-book.json","octets":1,"sha256":"00"}},
                           "transmission":"Only medieval witnesses carry it.","cause":"témoin"},
           "silent-book":{"temoins":{},"transmission":"Lost.","cause":"témoin"}}}
        """

    private static let book = """
        {"temoin":"grc-example","unites":{"example-book-1":[
          {"n":1,"t":"alpha beta gamma","bloc":"12"},
          {"n":2,"t":""},
          {"n":3,"t":"alpha beta gamma","bloc":"12"},
          {"n":4,"t":"delta"}]}}
        """

    private func repository() throws -> DiskSourcesRepository {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("chapter-witness-\(UUID().uuidString)")
        let folder = root.appendingPathComponent("sources/grc-example")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(Self.manifest.utf8).write(to: root.appendingPathComponent("sources/manifeste.json"))
        try Data(Self.book.utf8).write(to: folder.appendingPathComponent("example-book.json"))
        return DiskSourcesRepository(dossier: root, socle: SilentBase())
    }

    @Test("un livre qui a un témoin garde la phrase du vault et sa cause")
    func theSentenceTravelsWithTheWitness() throws {
        let sources = try repository().sources(livre: "example-book")

        #expect(sources.temoinsDisponibles.map(\.cle) == ["grc-example"])
        let transmission = try #require(sources.transmission)
        #expect(transmission.explication == "Only medieval witnesses carry it.")
        #expect(transmission.cause == .temoin)
    }

    @Test("on crédite les témoins qu'un livre porte, et eux seuls")
    func onlyWitnessesInUseAreCredited() throws {
        let credited = try repository().witnessesInUse()

        #expect(credited.map(\.attribution) == ["Example edition, 1866."])
    }

    @Test("un livre sans témoin garde la sienne, comme avant")
    func aBookWithoutWitnessKeepsItsSentence() throws {
        let sources = try repository().sources(livre: "silent-book")

        #expect(sources.temoinsDisponibles.isEmpty)
        #expect(sources.transmission?.explication == "Lost.")
    }

    @Test("chaque verset dit ce qu'il a en face : un bloc, rien, ou son verset")
    func eachVerseNamesItsCounterpart() throws {
        let unit = try #require(
            try repository().unite(livre: "example-book", temoin: "grc-example", unite: "example-book-1"))

        #expect(unit.versets.map(\.counterpart) == [.block("12"), .none, .block("12"), .verse])
        #expect(unit.versets.map(\.numero) == [1, 2, 3, 4])
        #expect(unit.versets[0].texte == "alpha beta gamma")
    }

    @Test("un verset vide garde son rang : ceux qui le suivent ne glissent pas")
    func anEmptyVerseKeepsItsRank() throws {
        let unit = try #require(
            try repository().unite(livre: "example-book", temoin: "grc-example", unite: "example-book-1"))

        #expect(unit.verset(rang: 1)?.texte == "")
        #expect(unit.verset(rang: 3)?.texte == "delta")
    }
}

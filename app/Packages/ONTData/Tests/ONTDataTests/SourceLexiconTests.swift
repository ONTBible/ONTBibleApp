import Foundation
import ONTKit
import Testing

@testable import ONTData

/// Le lexique grec (#1063) : un index au lancement, une part à l'ouverture
/// d'une fiche, et **une génération entière, ou rien**.
///
/// Les exemples sont des mots publics du Nouveau Testament.
struct SourceLexiconTests {
    static let index = #"""
        {"schema":1,"entries":[
          {"key":"grc-genos","title":"genos","greek":"γένος","language":"grc","strong":"G1085",
           "theme":"famille","forms":["genos","genous"],"greekForms":["γένους"],"part":"ge"},
          {"key":"grc-lambano","title":"lambanō","greek":"λαμβάνω","language":"grc","nature":"verbe",
           "part":"la"}
        ]}
        """#

    static let partGe = #"""
        {"schema":1,"definitions":{"grc-genos":[{"t":"para","nodes":[{"t":"text","v":"Ce à quoi l'on appartient."}]}]}}
        """#

    static let partLa = #"""
        {"schema":1,"definitions":{"grc-lambano":[{"t":"para","nodes":[{"t":"text","v":"Prendre."}]}]}}
        """#

    static func folder(_ files: [String: String]) -> URL {
        ShemotPartsTests.folder(files)
    }

    /// Ce que porterait le paquet : une seule fiche, reconnaissable.
    private struct BundleLike: SourceLexiconRepository {
        func entries() throws -> [SourceLexiconEntry] {
            [SourceLexiconEntry(
                key: "grc-logos", title: "logos", form: "λόγος", language: .greek,
                nature: .word, strong: "G3056", forms: [], sourceForms: [])]
        }
        func definition(of key: String) throws -> [Block] {
            guard key == "grc-logos" else { throw SourceLexiconFailure.partMissing(key: key) }
            return [.paragraph([.text("du paquet")])]
        }
    }

    @Test func uneGenerationEntiereSeLitDuDisque() throws {
        let dossier = Self.folder([
            "lexiques/grc/index.json": Self.index,
            "lexiques/grc/ge.json": Self.partGe,
            "lexiques/grc/la.json": Self.partLa,
        ])
        defer { try? FileManager.default.removeItem(at: dossier) }
        let repo = DiskSourceLexiconRepository(dossier: dossier, socle: BundleLike())

        let entries = try repo.entries()
        #expect(entries.map(\.key) == ["grc-genos", "grc-lambano"])
        let genos = try #require(entries.first)
        #expect(genos.form == "γένος")
        #expect(genos.language == .greek)
        #expect(genos.nature == .word)
        #expect(genos.sourceForms == ["γένους"])
        #expect(entries.last?.nature == .verb)
        #expect(try repo.definition(of: "grc-lambano") == [.paragraph([.text("Prendre.")])])
    }

    /// Un index neuf à côté d'une part manquante : le disque ne sert pas,
    /// le paquet répond **en bloc** — jamais un index qui nomme une part absente.
    @Test func unePartManquanteRendLaMainAuPaquet() throws {
        let dossier = Self.folder([
            "lexiques/grc/index.json": Self.index,
            "lexiques/grc/ge.json": Self.partGe,
        ])
        defer { try? FileManager.default.removeItem(at: dossier) }
        let repo = DiskSourceLexiconRepository(dossier: dossier, socle: BundleLike())

        #expect(try repo.entries().map(\.key) == ["grc-logos"])
        #expect(try repo.definition(of: "grc-logos") == [.paragraph([.text("du paquet")])])
    }

    /// La part disparue **après** que le disque a été jugé entier : la fiche
    /// le dit, plutôt que de servir un corps d'une autre génération.
    @Test func unePartDisparueSeDit() throws {
        let dossier = Self.folder([
            "lexiques/grc/index.json": Self.index,
            "lexiques/grc/ge.json": Self.partGe,
            "lexiques/grc/la.json": Self.partLa,
        ])
        defer { try? FileManager.default.removeItem(at: dossier) }
        let repo = DiskSourceLexiconRepository(dossier: dossier, socle: BundleLike())
        _ = try repo.entries()
        try FileManager.default.removeItem(at: dossier.appendingPathComponent("lexiques/grc/la.json"))

        #expect(throws: SourceLexiconFailure.partMissing(key: "grc-lambano")) {
            try repo.definition(of: "grc-lambano")
        }
    }

    @Test func sansLexiqueAucuneFiche() throws {
        let dossier = Self.folder([:])
        let repo = DiskSourceLexiconRepository(dossier: dossier, socle: BundleSourceLexiconRepository(bundle: .main))
        #expect(try repo.entries().isEmpty)
    }

    /// Le manifeste publié par le site (site #489) : l'index et toutes les
    /// parts descendent, quelle que soit la langue de l'interface ; une clé
    /// qui sortirait du dossier est écartée.
    @Test func leManifestePorteLeLexique() throws {
        let manifeste = #"""
            {"schema":2,"genere":"2026-12-25","fichiers":{},"livres":{},
             "lexiques":{"grc":{"index":{"chemin":"lexiques/grc/index.a1.json","empreinte":"a1","octets":10},
               "parts":{"ge":{"chemin":"lexiques/grc/ge.b2.json","empreinte":"b2","octets":5},
                        "../x":{"chemin":"x","empreinte":"c3","octets":1}}}}}
            """#
        let decoded = try JSONDecoder().decode(CorpusUpdater.Manifest.self, from: Data(manifeste.utf8))
        let locaux = decoded.tout(languages: []).map(\.local)
        #expect(locaux == ["lexiques/grc/index.json", "lexiques/grc/ge.json"])
    }

    /// Les épreuves de lecture posent elles-mêmes leurs dossiers : aucune ne
    /// voyait que le téléchargeur ne créait pas celui-ci.
    @Test("le lexique téléchargé s'écrit sur un disque neuf, et se lit")
    func downloadedLexiconIsWrittenOnAFreshDisk() async throws {
        let site = ShemotDownloadTests.Site()
        defer { site.forget() }
        let files = [
            "index": Data(Self.index.utf8), "ge": Data(Self.partGe.utf8), "la": Data(Self.partLa.utf8),
        ]
        var published: [String: Data] = [:]
        var entries: [String: [String: Any]] = [:]
        for (key, data) in files {
            let path = "lexiques/grc/\(key).\(CorpusUpdater.empreinte(data)).json"
            published[path] = data
            entries[key] = ShemotDownloadTests.entry(path, data)
        }
        let index = entries.removeValue(forKey: "index")
        published["manifeste.json"] = try JSONSerialization.data(withJSONObject: [
            "schema": CorpusUpdater.schema, "genere": "2026-12-30T00:00:00Z",
            "fichiers": [String: Any](), "livres": [String: Any](),
            "lexiques": ["grc": ["index": index as Any, "parts": entries]],
        ])
        site.publish(published)
        let folder = ShemotPartsTests.folder([:])

        #expect(try await ShemotDownloadTests.updater(site, folder).synchroniser() == 3)

        for (key, data) in files {
            let written = folder.appendingPathComponent("lexiques/grc/\(key).json")
            #expect(try Data(contentsOf: written) == data)
        }
        #expect(try await ShemotDownloadTests.updater(site, folder).synchroniser() == 0)
    }
}

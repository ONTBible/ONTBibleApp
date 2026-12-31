import Foundation
import ONTKit
import Testing

@testable import ONTData

/// Les fiches de Shem partagées : l'index au lancement, une part à l'ouverture.
///
/// ## Le défaut que ces épreuves gardent
///
/// À ~3 300 fiches, `shemot.json` pèse 16,8 Mo. L'app le retéléchargeait entier
/// à chaque publication et le décodait entier au lancement, pour dessiner une
/// liste de noms. Le pipeline émet maintenant `shemot/index.json`, sans corps,
/// et une part de corps par lettre.
///
/// Les exemples sont des noms publics de Bereshit.
struct ShemotPartsTests {
    // MARK: - Les fixtures

    static let index = #"""
        {"schema":1,"entries":[
          {"lemma":"ʾavram","title":"ʾAvram","part":"a","hebrew":"אַבְרָם","forms":["ʾAvram"],"bodyCount":61},
          {"lemma":"ḥanokh","title":"Ḥanokh","part":"h"},
          {"lemma":"hevel","title":"Hevel","part":"h"}
        ]}
        """#

    static let partA = #"""
        {"schema":1,"definitions":{"ʾavram":[{"t":"para","nodes":[{"t":"text","v":"Père élevé."}]}]}}
        """#

    static let partH = #"""
        {"schema":1,"definitions":{"hevel":[],"ḥanokh":[{"t":"para","nodes":[{"t":"text","v":"Dédié."}]}]}}
        """#

    static let whole = #"""
        {"schema":1,"entries":[{"lemma":"qayin","title":"Qayin","definition":[{"t":"para","nodes":[{"t":"text","v":"Acquis."}]}]}]}
        """#

    static func folder(_ files: [String: String]) -> URL {
        let d = FileManager.default.temporaryDirectory
            .appendingPathComponent("shemot-\(UUID().uuidString)", isDirectory: true)
        for (path, content) in files {
            let url = d.appendingPathComponent(path)
            try? FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? Data(content.utf8).write(to: url)
        }
        return d
    }

    /// Ce que porterait le bundle : une seule fiche, reconnaissable.
    private struct BundleLike: ShemotRepository {
        func entries() throws -> [ShemEntry] { [ShemEntry(lemma: "noach", title: "Noach")] }
        func definition(of lemma: String) throws -> [Block] {
            guard lemma == "ʾavram" || lemma == "noach" else {
                throw ShemDefinitionFailure.unavailable(lemma: lemma)
            }
            return [.paragraph([.text("du bundle")])]
        }
    }

    private static func text(_ blocks: [Block]) -> String {
        blocks.map { block in
            guard case .paragraph(let nodes) = block else { return "" }
            return nodes.map { node in
                if case .text(let v) = node { v } else { "" }
            }.joined()
        }.joined()
    }

    // MARK: - Le disque

    @Test("l'index du disque donne la liste, sans lire aucune part")
    func indexGivesTheList() throws {
        // Aucune part sur le disque : si la liste en dépendait, elle tomberait.
        let d = Self.folder(["shemot/index.json": Self.index])
        let repository = DiskShemotRepository(dossier: d, socle: BundleLike())
        let entries = try repository.entries()
        #expect(entries.map(\.lemma) == ["ʾavram", "ḥanokh", "hevel"])
        #expect(entries.first?.bodyCount == 61)
        #expect(entries.first?.forms == ["ʾAvram"])
    }

    @Test("le corps se lit dans la part que l'index nomme")
    func definitionComesFromItsPart() throws {
        let d = Self.folder([
            "shemot/index.json": Self.index,
            "shemot/a.json": Self.partA,
            "shemot/h.json": Self.partH,
        ])
        let repository = DiskShemotRepository(dossier: d, socle: BundleLike())
        #expect(Self.text(try repository.definition(of: "ʾavram")) == "Père élevé.")
        #expect(Self.text(try repository.definition(of: "ḥanokh")) == "Dédié.")
        // Une fiche pas encore écrite rend un corps vide, et ne lève pas.
        #expect(try repository.definition(of: "hevel").isEmpty)
    }

    @Test("une part absente du disque laisse répondre le bundle")
    func missingPartFallsBackToTheBundle() throws {
        let d = Self.folder(["shemot/index.json": Self.index])
        let repository = DiskShemotRepository(dossier: d, socle: BundleLike())
        #expect(Self.text(try repository.definition(of: "ʾavram")) == "du bundle")
        // Ni le disque ni le bundle : une panne, pas une fiche à écrire.
        #expect(throws: ShemDefinitionFailure.unavailable(lemma: "ḥanokh")) {
            try repository.definition(of: "ḥanokh")
        }
    }

    @Test("l'index l'emporte sur un shemot.json entier laissé sur le disque")
    func indexWinsOverWholeFile() throws {
        let d = Self.folder([
            "shemot/index.json": Self.index,
            "shemot.json": Self.whole,
        ])
        let repository = DiskShemotRepository(dossier: d, socle: BundleLike())
        #expect(try repository.entries().map(\.lemma) == ["ʾavram", "ḥanokh", "hevel"])
    }

    /// Le disque d'une app servie par un site qui ne publie pas encore les
    /// parts : il ne porte que le fichier entier, et il doit rester lu.
    @Test("sans index, shemot.json entier reste lu, corps compris")
    func wholeFileStillReads() throws {
        let d = Self.folder(["shemot.json": Self.whole])
        let repository = DiskShemotRepository(dossier: d, socle: BundleLike())
        #expect(try repository.entries().map(\.lemma) == ["qayin"])
        #expect(Self.text(try repository.definition(of: "qayin")) == "Acquis.")
    }

    @Test("un disque vide laisse répondre le bundle, liste et corps")
    func emptyDiskUsesTheBundle() throws {
        let d = Self.folder([:])
        let repository = DiskShemotRepository(dossier: d, socle: BundleLike())
        #expect(try repository.entries().map(\.lemma) == ["noach"])
        #expect(Self.text(try repository.definition(of: "noach")) == "du bundle")
    }

    @Test("une clé de part qui sortirait du dossier n'est pas suivie")
    func unsafePartKeyIsIgnored() throws {
        let d = Self.folder([
            "shemot/index.json":
                #"{"schema":1,"entries":[{"lemma":"ʾavram","title":"ʾAvram","part":"../a"}]}"#,
            "a.json": Self.partA,
        ])
        let repository = DiskShemotRepository(dossier: d, socle: BundleLike())
        #expect(Self.text(try repository.definition(of: "ʾavram")) == "du bundle")
    }

    // MARK: - Le bundle

    /// Un paquet fait d'un dossier : `Bundle(url:)` y cherche ses ressources
    /// comme dans celui de l'app, référence de dossier `shemot/` comprise.
    static func bundle(_ files: [String: String]) throws -> Foundation.Bundle {
        let bundle = Foundation.Bundle(url: folder(files))
        return try #require(bundle)
    }

    @Test("le bundle lit l'index et ses parts dans son dossier shemot/")
    func bundleReadsTheSplit() throws {
        let repository = BundleShemotRepository(bundle: try Self.bundle([
            "shemot/index.json": Self.index,
            "shemot/h.json": Self.partH,
        ]))
        #expect(try repository.entries().count == 3)
        #expect(Self.text(try repository.definition(of: "ḥanokh")) == "Dédié.")
        // La part `a` manque au paquet : une panne, dite comme telle.
        #expect(throws: ShemDefinitionFailure.unavailable(lemma: "ʾavram")) {
            try repository.definition(of: "ʾavram")
        }
    }

    /// Un paquet construit avant les parts — ou sans que `corpus.sh` ait
    /// tourné — ne porte que `shemot.json`, aplati à la racine.
    @Test("un bundle sans index relit shemot.json entier")
    func bundleWithoutIndexReadsTheWholeFile() throws {
        let repository = BundleShemotRepository(bundle: try Self.bundle([
            "shemot.json": Self.whole,
        ]))
        #expect(try repository.entries().map(\.lemma) == ["qayin"])
        #expect(Self.text(try repository.definition(of: "qayin")) == "Acquis.")
    }

    @Test("la clé de part n'accepte qu'un nom de fichier simple")
    func safePartKeys() {
        #expect(ShemotShelf.isSafePartKey("a"))
        #expect(ShemotShelf.isSafePartKey("_"))
        #expect(!ShemotShelf.isSafePartKey(""))
        #expect(!ShemotShelf.isSafePartKey("../a"))
        #expect(!ShemotShelf.isSafePartKey("a/b"))
        #expect(!ShemotShelf.isSafePartKey("a.json"))
    }
}

// MARK: - Le téléchargement

/// `CorpusUpdater` face à un manifeste qui porte les parts.
///
/// Un faux réseau **par hôte** : chaque épreuve prend le sien, pour que deux
/// épreuves parallèles ne se volent ni réponses ni relevé de requêtes.
@Suite("Le téléchargement des fiches partagées")
struct ShemotDownloadTests {
    static let embarquee = CorpusUpdater.Estampille("2026-12-01T00:00:00Z")

    struct Site {
        let host = "corpus-\(UUID().uuidString.lowercased()).invalid"
        var origin: URL { URL(string: "https://\(host)/corpus/")! }

        func publish(_ files: [String: Data]) { FakeCorpusSite.publish(files, on: host) }
        var requested: [String] { FakeCorpusSite.requested(on: host) }
        func forget() { FakeCorpusSite.forget(host) }
    }

    static func entry(_ path: String, _ data: Data) -> [String: Any] {
        ["chemin": path, "empreinte": CorpusUpdater.empreinte(data), "octets": data.count]
    }

    /// Publie un corpus réduit aux fiches, et rend son manifeste.
    static func manifest(
        genere: String = "2026-12-24T00:00:00Z",
        whole: Data,
        index: Data?,
        parts: [String: Data]
    ) -> (manifest: Data, files: [String: Data]) {
        var files: [String: Data] = ["shemot.\(CorpusUpdater.empreinte(whole)).json": whole]
        var root: [String: Any] = [
            "schema": CorpusUpdater.schema,
            "genere": genere,
            "fichiers": ["shemot": entry("shemot.\(CorpusUpdater.empreinte(whole)).json", whole)],
            "livres": [String: Any](),
        ]
        if let index {
            let indexPath = "shemot/index.\(CorpusUpdater.empreinte(index)).json"
            files[indexPath] = index
            var partEntries: [String: Any] = [:]
            for (key, data) in parts {
                let path = "shemot/\(key).\(CorpusUpdater.empreinte(data)).json"
                files[path] = data
                partEntries[key] = entry(path, data)
            }
            root["shemot"] = ["index": entry(indexPath, index), "parts": partEntries]
        }
        // swiftlint:disable:next force_try
        let manifest = try! JSONSerialization.data(withJSONObject: root)
        return (manifest, files)
    }

    static func updater(_ site: Site, _ folder: URL) -> CorpusUpdater {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeCorpusSite.self]
        return CorpusUpdater(
            origine: site.origin, dossier: folder,
            session: URLSession(configuration: configuration),
            estampilleEmbarquee: embarquee)
    }

    static func publish(_ site: Site, _ published: (manifest: Data, files: [String: Data])) {
        var files = published.files
        files["manifeste.json"] = published.manifest
        site.publish(files)
    }

    @Test("l'index et les parts descendent, le fichier entier non")
    func partsReplaceTheWholeFile() async throws {
        let site = Site()
        defer { site.forget() }
        let folder = ShemotPartsTests.folder([:])
        Self.publish(site, Self.manifest(
            whole: Data(ShemotPartsTests.whole.utf8),
            index: Data(ShemotPartsTests.index.utf8),
            parts: ["a": Data(ShemotPartsTests.partA.utf8), "h": Data(ShemotPartsTests.partH.utf8)]))

        let replaced = try await Self.updater(site, folder).synchroniser()

        #expect(replaced == 3)
        let fm = FileManager.default
        #expect(fm.fileExists(atPath: folder.appendingPathComponent("shemot/index.json").path))
        #expect(fm.fileExists(atPath: folder.appendingPathComponent("shemot/a.json").path))
        #expect(fm.fileExists(atPath: folder.appendingPathComponent("shemot/h.json").path))
        #expect(!fm.fileExists(atPath: folder.appendingPathComponent("shemot.json").path))
        #expect(!site.requested.contains { $0.contains("corpus/shemot.") })
        // Et ce qui est posé se lit.
        let repository = DiskShemotRepository(dossier: folder, socle: NoShemot())
        #expect(try repository.definition(of: "ḥanokh").count == 1)
    }

    @Test("une part corrigée est la seule à redescendre")
    func onlyTheChangedPartIsDownloadedAgain() async throws {
        let site = Site()
        defer { site.forget() }
        let folder = ShemotPartsTests.folder([:])
        let whole = Data(ShemotPartsTests.whole.utf8)
        let index = Data(ShemotPartsTests.index.utf8)
        let partA = Data(ShemotPartsTests.partA.utf8)
        Self.publish(site, Self.manifest(
            whole: whole, index: index, parts: ["a": partA, "h": Data(ShemotPartsTests.partH.utf8)]))
        _ = try await Self.updater(site, folder).synchroniser()

        let corrected = Data(ShemotPartsTests.partH.replacingOccurrences(of: "Dédié.", with: "Consacré.").utf8)
        Self.publish(site, Self.manifest(
            genere: "2026-12-25T00:00:00Z",
            whole: whole, index: index, parts: ["a": partA, "h": corrected]))
        let before = site.requested.count

        let replaced = try await Self.updater(site, folder).synchroniser()

        #expect(replaced == 1)
        let downloaded = site.requested.dropFirst(before).filter { $0 != "/corpus/manifeste.json" }
        #expect(downloaded.count == 1)
        #expect(downloaded.first?.hasPrefix("/corpus/shemot/h.") == true)
    }

    @Test("un manifeste sans parts fait descendre shemot.json, comme avant")
    func manifestWithoutPartsKeepsTheWholeFile() async throws {
        let site = Site()
        defer { site.forget() }
        let folder = ShemotPartsTests.folder([:])
        Self.publish(site, Self.manifest(
            whole: Data(ShemotPartsTests.whole.utf8), index: nil, parts: [:]))

        #expect(try await Self.updater(site, folder).synchroniser() == 1)
        #expect(FileManager.default.fileExists(
            atPath: folder.appendingPathComponent("shemot.json").path))
    }

    @Test("le fichier entier d'avant les parts quitte le disque")
    func wholeFileIsRemovedOnceThePartsAreIn() async throws {
        let site = Site()
        defer { site.forget() }
        let folder = ShemotPartsTests.folder([:])
        let whole = Data(ShemotPartsTests.whole.utf8)
        Self.publish(site, Self.manifest(whole: whole, index: nil, parts: [:]))
        _ = try await Self.updater(site, folder).synchroniser()

        Self.publish(site, Self.manifest(
            genere: "2026-12-25T00:00:00Z",
            whole: whole,
            index: Data(ShemotPartsTests.index.utf8),
            parts: ["a": Data(ShemotPartsTests.partA.utf8), "h": Data(ShemotPartsTests.partH.utf8)]))
        _ = try await Self.updater(site, folder).synchroniser()

        #expect(!FileManager.default.fileExists(
            atPath: folder.appendingPathComponent("shemot.json").path))
    }

    @Test("une clé de part qui sortirait du dossier n'est pas écrite")
    func unsafePartKeyIsNotWritten() async throws {
        let site = Site()
        defer { site.forget() }
        let folder = ShemotPartsTests.folder([:])
        Self.publish(site, Self.manifest(
            whole: Data(ShemotPartsTests.whole.utf8),
            index: Data(ShemotPartsTests.index.utf8),
            parts: ["../evade": Data(ShemotPartsTests.partA.utf8)]))

        _ = try await Self.updater(site, folder).synchroniser()

        #expect(!FileManager.default.fileExists(
            atPath: folder.appendingPathComponent("evade.json").path))
        #expect(!site.requested.contains { $0.contains("evade") })
    }

    /// **Ce qui protège les versions installées.** Elles décodent le manifeste
    /// avec le type d'avant, qui ne déclare pas `shemot` : la clé doit être
    /// ignorée, pas refusée. Le type ci-dessous est celui de la 1.0.10, recopié.
    @Test("un manifeste qui porte les parts se décode avec le type d'avant")
    func previousVersionsIgnoreTheParts() throws {
        struct PreviousManifest: Decodable {
            struct Entry: Decodable {
                let chemin: String
                let empreinte: String
                let octets: Int
            }
            let schema: Int
            let genere: String
            let fichiers: [String: Entry]
            let livres: [String: Entry]
        }
        let published = Self.manifest(
            whole: Data(ShemotPartsTests.whole.utf8),
            index: Data(ShemotPartsTests.index.utf8),
            parts: ["a": Data(ShemotPartsTests.partA.utf8)])
        let previous = try JSONDecoder().decode(PreviousManifest.self, from: published.manifest)
        #expect(previous.schema == CorpusUpdater.schema)
        #expect(previous.fichiers["shemot"] != nil)
    }
}

private struct NoShemot: ShemotRepository {
    func entries() throws -> [ShemEntry] { [] }
    func definition(of lemma: String) throws -> [Block] {
        throw ShemDefinitionFailure.unavailable(lemma: lemma)
    }
}

/// Un site qui sert, pour chaque hôte, les fichiers qu'on lui a confiés.
final class FakeCorpusSite: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var files: [String: [String: Data]] = [:]
    nonisolated(unsafe) private static var log: [String: [String]] = [:]

    static func publish(_ published: [String: Data], on host: String) {
        lock.lock()
        defer { lock.unlock() }
        files[host] = Dictionary(
            uniqueKeysWithValues: published.map { ("/corpus/\($0.key)", $0.value) })
    }

    static func requested(on host: String) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return log[host] ?? []
    }

    static func forget(_ host: String) {
        lock.lock()
        defer { lock.unlock() }
        files[host] = nil
        log[host] = nil
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url, let host = url.host else { return }
        Self.lock.lock()
        Self.log[host, default: []].append(url.path)
        let data = Self.files[host]?[url.path]
        Self.lock.unlock()
        client?.urlProtocol(
            self,
            didReceive: HTTPURLResponse(
                url: url, statusCode: data == nil ? 404 : 200, httpVersion: nil,
                headerFields: nil)!,
            cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data ?? Data())
        client?.urlProtocolDidFinishLoading(self)
    }
}

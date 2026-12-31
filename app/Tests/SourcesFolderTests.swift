import Foundation
import ONTData
import Testing

@testable import ONT

/// Où l'app lit ses langues sources. Jusqu'au 24/12/26 elle lisait le dossier
/// du corpus, où rien n'écrit `sources/` : le téléchargeur tournait à vide.
struct SourcesFolderTests {
    private let published = SourcesUpdater.dossierParDefaut()
        .appendingPathComponent("actif", isDirectory: true)

    @Test func publishedCorpusReadsTheDownloadedSources() {
        let corpus = CorpusUpdater.dossierParDefaut()
        #expect(Composition.sourcesFolder(corpusFolder: corpus, readsWorkshop: false) == published)
    }

    @Test func workshopWithItsOwnSourcesKeepsThem() throws {
        let workshop = FileManager.default.temporaryDirectory
            .appendingPathComponent("sources-folder-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: workshop) }
        let manifest = workshop.appendingPathComponent("sources/manifeste.json")
        try FileManager.default.createDirectory(
            at: manifest.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: manifest)

        #expect(Composition.sourcesFolder(corpusFolder: workshop, readsWorkshop: true) == workshop)
    }

    @Test func workshopWithoutSourcesReadsThePublishedOnes() {
        let workshop = FileManager.default.temporaryDirectory
            .appendingPathComponent("sources-folder-\(UUID().uuidString)", isDirectory: true)
        #expect(Composition.sourcesFolder(corpusFolder: workshop, readsWorkshop: true) == published)
    }
}

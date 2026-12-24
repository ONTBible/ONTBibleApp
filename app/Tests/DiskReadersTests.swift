import Foundation
import ONTData
import Testing

@testable import ONT

/// Après une mise à jour du corpus, `forgetAll()` fait relire le disque à
/// chaque lecteur, y compris à la feuille de prononciation, qu'aucun oubli
/// n'atteignait jusqu'au 24/12/26.
struct DiskReadersTests {
    private static func pronunciationFile(_ title: String) -> Data {
        Data(#"{"schema":1,"title":"\#(title)","blocks":[]}"#.utf8)
    }

    @Test func forgetAllRereadsThePronunciationSheet() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("disk-readers-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let sheetFile = folder.appendingPathComponent("prononciation.json")
        try Self.pronunciationFile("before the update").write(to: sheetFile)

        let readers = DiskReaders(
            corpus: DiskCorpusRepository(dossier: folder),
            glossary: DiskGlossaryRepository(dossier: folder),
            shemot: ChainedShemotRepository(dossier: folder),
            search: DiskSearchIndex(dossier: folder),
            chuqqot: DiskChuqqotRepository(dossier: folder),
            sources: DiskSourcesRepository(dossier: folder),
            pronunciation: DiskPrononciationRepository(dossier: folder, languages: []))
        #expect(readers.pronunciation.feuille()?.titre == "before the update")

        try Self.pronunciationFile("after the update").write(to: sheetFile)
        readers.forgetAll()

        #expect(readers.pronunciation.feuille()?.titre == "after the update")
    }
}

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

    private static func readers(on folder: URL) -> DiskReaders {
        DiskReaders(
            corpus: DiskCorpusRepository(dossier: folder),
            glossary: DiskGlossaryRepository(dossier: folder),
            shemot: ChainedShemotRepository(dossier: folder),
            search: DiskSearchIndex(dossier: folder),
            chuqqot: DiskChuqqotRepository(dossier: folder),
            sources: DiskSourcesRepository(dossier: folder),
            pronunciation: DiskPrononciationRepository(dossier: folder, languages: []))
    }

    private static func searchIndex(records: Int) -> Data {
        let record =
            #"{"b":"bereshit","c":"bereshit-1","v":1,"k":"verse","t":"","g":"","h":"","l":[],"x":""}"#
        let all = Array(repeating: record, count: records).joined(separator: ",")
        return Data(#"{"schema":1,"records":[\#(all)]}"#.utf8)
    }

    private static func folder(sheet: String, searchRecords: Int) throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("disk-readers-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Self.pronunciationFile(sheet).write(to: folder.appendingPathComponent("prononciation.json"))
        try Self.searchIndex(records: searchRecords)
            .write(to: folder.appendingPathComponent("search.json"))
        return folder
    }

    /// L'aperçu du mode développeur du Mac : la feuille et l'index suivent le
    /// corpus reconstruit, comme le texte. Jusqu'au 24/12/26, ils restaient
    /// ceux du publié.
    @Test func watchAllMovesThePronunciationAndTheSearchIndex() throws {
        let published = try Self.folder(sheet: "published", searchRecords: 1)
        let preview = try Self.folder(sheet: "preview", searchRecords: 2)
        defer {
            try? FileManager.default.removeItem(at: published)
            try? FileManager.default.removeItem(at: preview)
        }
        let readers = Self.readers(on: published)
        #expect(readers.pronunciation.feuille()?.titre == "published")
        #expect(readers.search.records().count == 1)

        readers.watchAll(preview, sources: preview)

        #expect(readers.pronunciation.feuille()?.titre == "preview")
        #expect(readers.search.records().count == 2)
    }

    @Test func forgetAllRereadsThePronunciationSheet() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("disk-readers-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let sheetFile = folder.appendingPathComponent("prononciation.json")
        try Self.pronunciationFile("before the update").write(to: sheetFile)

        let readers = Self.readers(on: folder)
        #expect(readers.pronunciation.feuille()?.titre == "before the update")

        try Self.pronunciationFile("after the update").write(to: sheetFile)
        readers.forgetAll()

        #expect(readers.pronunciation.feuille()?.titre == "after the update")
    }
}

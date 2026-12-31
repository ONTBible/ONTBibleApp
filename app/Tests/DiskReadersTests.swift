import Foundation
import ONTData
import Testing

@testable import ONT

/// Après une mise à jour du corpus, `forgetAll()` fait relire le disque à
/// chaque lecteur, y compris à la feuille de prononciation, qu'aucun oubli
/// n'atteignait jusqu'au 24/12/26.
struct DiskReadersTests {
    private final class Marker {}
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
            pronunciation: DiskPrononciationRepository(dossier: folder, languages: []),
            daily: DiskDailyVerseRepository(folder: folder),
            sourceLexicon: DiskSourceLexiconRepository(
                dossier: folder, socle: BundleSourceLexiconRepository(bundle: Bundle(for: Marker.self))))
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

    private static func dailyFile(_ text: String) -> Data {
        Data(#"{"schema":1,"verses":[{"b":"bereshit","c":"bereshit-3","n":1,"r":"Bə-řéʾshīth 3:1","t":"\#(text)"}]}"#.utf8)
    }

    /// Le vivier téléchargé à chaque parution n'était lu par personne : l'app
    /// et le widget gardaient celui du paquet (25/12/26).
    @Test func forgetAllRereadsTheDownloadedDailyPool() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("disk-readers-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let dailyFile = folder.appendingPathComponent(DiskDailyVerseRepository.fileName)
        try Self.dailyFile("ʾElohim").write(to: dailyFile)

        let readers = Self.readers(on: folder)
        #expect(readers.daily.pool().map(\.t) == ["ʾElohim"])
        #expect(readers.daily.downloadedFile == dailyFile)

        try Self.dailyFile("ʾĔlohīm").write(to: dailyFile)
        readers.forgetAll()

        #expect(readers.daily.pool().map(\.t) == ["ʾĔlohīm"])
    }

    /// Qui lit l'atelier reçoit son vivier ; sans lui, celui du publié — et
    /// le widget reçoit le même (Gloire, 25/12/26).
    @Test func theWorkshopPoolComesFirstThenThePublishedOne() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("daily-\(UUID().uuidString)", isDirectory: true)
        let workshop = root.appendingPathComponent("workshop", isDirectory: true)
        let published = root.appendingPathComponent("published", isDirectory: true)
        try FileManager.default.createDirectory(at: workshop, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: published, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let publishedFile = published.appendingPathComponent(DiskDailyVerseRepository.fileName)
        try Self.dailyFile("published").write(to: publishedFile)

        let daily = DiskDailyVerseRepository(
            folder: workshop, fallback: DiskDailyVerseRepository(folder: published))
        #expect(daily.pool().map(\.t) == ["published"])
        #expect(daily.downloadedFile == publishedFile)

        let workshopFile = workshop.appendingPathComponent(DiskDailyVerseRepository.fileName)
        try Self.dailyFile("workshop").write(to: workshopFile)
        daily.forget()
        #expect(daily.pool().map(\.t) == ["workshop"])
        #expect(daily.downloadedFile == workshopFile)
    }
}

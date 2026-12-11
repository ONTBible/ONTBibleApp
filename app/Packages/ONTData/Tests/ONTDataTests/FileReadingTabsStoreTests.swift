import Foundation
import ONTKit
import Testing

@testable import ONTData

@Suite("Les onglets de lecture sur le disque")
struct FileReadingTabsStoreTests {
    private static func freshDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("ont-onglets-\(UUID().uuidString)", isDirectory: true)
    }

    @Test("ce qui est enregistré se relit au lancement suivant")
    func survivesARelaunch() {
        let d = Self.freshDirectory()
        defer { try? FileManager.default.removeItem(at: d) }
        let first = FileReadingTabsStore(directory: d)
        var tabs = first.tabs
        tabs.open(bookId: "bereshit", chapterId: "bereshit-4", verse: 25)
        tabs.addGroup(named: "Etude")
        first.save(tabs)
        #expect(FileReadingTabsStore(directory: d).tabs == tabs)
    }

    @Test("un fichier illisible est mis de côté, pas écrasé")
    func anUnreadableFileIsSetAside() throws {
        let d = Self.freshDirectory()
        defer { try? FileManager.default.removeItem(at: d) }
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        try Data("pas du json".utf8).write(to: d.appending(path: "onglets.json"))
        let store = FileReadingTabsStore(directory: d)
        #expect(store.tabs.groups.count == 1)
        #expect(FileManager.default.fileExists(atPath: d.appending(path: "onglets.illisible.json").path))
    }
}

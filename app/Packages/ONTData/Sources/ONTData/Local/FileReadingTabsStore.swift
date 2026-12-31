import Foundation
import ONTKit

/// **Les onglets de lecture sur le disque** — un fichier à part, `onglets.json`.
///
/// À part de `lecteur.json` : la position et les surlignages ne doivent rien
/// risquer d'un format qui commence sa vie. Mêmes règles que `FileReaderStore` :
/// écriture atomique, et un fichier illisible est mis de côté plutôt
/// qu'écrasé par la première écriture qui suit.
public final class FileReadingTabsStore: ReadingTabsRepository {
    private let url: URL
    public private(set) var tabs: ReadingTabs

    public init(directory: URL = .applicationSupportDirectory, name: String = "onglets.json") {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        url = directory.appending(path: name)
        guard let data = try? Data(contentsOf: url) else {
            tabs = .initial()
            return
        }
        do {
            tabs = try JSONDecoder().decode(ReadingTabs.self, from: data)
        } catch {
            try? FileManager.default.moveItem(
                at: url,
                to: url.deletingPathExtension()
                    .appendingPathExtension("illisible")
                    .appendingPathExtension("json"))
            tabs = .initial()
        }
    }

    public func save(_ tabs: ReadingTabs) {
        self.tabs = tabs
        guard let data = try? JSONEncoder().encode(tabs) else { return }
        try? data.write(to: url, options: .atomic)
    }
}

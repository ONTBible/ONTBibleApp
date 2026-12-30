import Foundation
import ONTKit

/// Les arrivées sur le disque, un fichier par onglet. Illisible, il repart de
/// zéro : on y perd des pastilles, jamais un texte.
public struct FileArrivalsStore: ArrivalsRepository {
    private let url: URL

    public init(directory: URL = .applicationSupportDirectory, name: String) {
        url = directory.appending(path: name)
    }

    public func load() -> Arrivals? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(Arrivals.self, from: $0) }
    }

    public func save(_ arrivals: Arrivals) {
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(arrivals).write(to: url, options: .atomic)
    }
}

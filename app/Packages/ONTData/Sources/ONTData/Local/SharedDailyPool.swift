import Foundation

/// **Le vivier du verset du jour, partagé avec le widget.**
///
/// Le widget est un processus à part : il ne voit pas le corpus que l'app
/// télécharge. L'app recopie donc le vivier qu'elle lit dans le groupe d'apps,
/// et le widget le lit là, ou retombe sur son propre paquet. Les deux montrent
/// ainsi le même verset, aux mêmes translittérations (Gloire, 25/12/26).
public enum SharedDailyPool {
    /// The folder the widget reads `daily.json` from; `nil` without the app group.
    public static var folder: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: SharedDailyReferences.suiteName)?
            .appendingPathComponent("daily-verse", isDirectory: true)  // ne se traduit pas : nom de dossier
    }

    /// Copies the pool the app reads; with `nil`, removes the copy so the
    /// widget falls back to its bundle, as the app does.
    public static func share(_ downloadedPool: URL?) {
        guard let folder else { return }
        let destination = folder.appendingPathComponent(DiskDailyVerseRepository.fileName)
        guard let downloadedPool, let bytes = try? Data(contentsOf: downloadedPool) else {
            try? FileManager.default.removeItem(at: destination)
            return
        }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Atomique : le widget peut lire au même instant, et un fichier à
        // moitié écrit le ferait retomber sur le paquet sans rien dire.
        try? bytes.write(to: destination, options: .atomic)
    }
}

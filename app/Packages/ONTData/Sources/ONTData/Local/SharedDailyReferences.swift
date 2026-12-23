import Foundation

/// **Les références du verset du jour, partagées avec le widget.**
///
/// Le widget est un processus à part : il ne voit ni les réglages du lecteur
/// ni les noms reçus des livres. L'app compose donc les références du vivier
/// selon le registre — le pont quand il est allumé — et les dépose dans le
/// groupe d'apps ; le widget les lit, et retombe sur la référence du vivier,
/// au nom ONT, quand il n'y trouve rien (Gloire, 11 décembre 2026).
public enum SharedDailyReferences {
    public static let suiteName = "group.com.labibleont.ONT"
    private static let key = "dailyVerseReferences"

    /// `id` du verset → sa référence, telle qu'on l'affiche.
    public static func write(_ references: [String: String]) {
        UserDefaults(suiteName: suiteName)?.set(references, forKey: key)
    }

    public static func read() -> [String: String] {
        UserDefaults(suiteName: suiteName)?.dictionary(forKey: key) as? [String: String] ?? [:]
    }
}

import Foundation
import ONTData
import ONTKit

extension ReaderSpace {
    /// Le dossier de ce que le lecteur écrit. Une démonstration a le sien,
    /// neuf à chaque fois : elle ne peut ni lire ni écrire les vraies données.
    func makeDirectory() -> URL {
        switch self {
        case .mine: .applicationSupportDirectory
        case .demo, .empty:
            FileManager.default.temporaryDirectory.appending(path: "ont-\(rawValue)-\(UUID().uuidString)")
        }
    }
}

/// **Une session qui ne s'ouvre jamais** : une démonstration n'a pas de compte,
/// donc rien ne part vers le serveur.
final class SealedSessionStore: SessionStore {
    var session: Session? { get { nil } set {} }
    var consent: SyncConsent { get { .none } set {} }
    var expectsSession: Bool { get { false } set {} }
    var sessionIsLost: Bool { false }
    var proprietaire: String? { get { nil } set {} }
}

/// Le lecteur inventé de la démonstration, pour filmer et pour les captures.
enum DemoReader {
    private static let book = "bereshit"

    static func fill(_ store: FileReaderStore, tabs tabsStore: FileReadingTabsStore) {
        let marks: [(chapter: Int, verse: Int, color: HighlightColor, note: String?)] = [
            (1, 1, .gold, "Relire avec le chapitre suivant."),  // ne se traduit pas : note inventée du lecteur
            (1, 3, .sky, nil),
            (1, 27, .rose, "À partager ce soir."),  // ne se traduit pas : note inventée du lecteur
            (2, 7, .olive, nil),
            (3, 9, .violet, "La question reste ouverte."),  // ne se traduit pas : note inventée du lecteur
            (6, 8, .gold, nil),
        ]
        for mark in marks {
            var highlight = Highlight(
                bookId: book, chapterId: "\(book)-\(mark.chapter)", verse: mark.verse, color: mark.color)
            highlight.note = mark.note
            store.save(highlight)
        }

        var tabs = ReadingTabs.initial()
        let main = tabs.currentGroupId
        for (chapter, verse) in [(3, 9), (2, 7), (1, 1)] { open(chapter, verse, in: &tabs) }
        tabs.addGroup(named: "Étude du soir")  // ne se traduit pas : groupe inventé du lecteur
        for (chapter, verse) in [(6, 8), (4, 1)] { open(chapter, verse, in: &tabs) }
        tabs.select(group: main)
        tabsStore.save(tabs)
    }

    private static func open(_ chapter: Int, _ verse: Int, in tabs: inout ReadingTabs) {
        tabs.open(bookId: book, chapterId: "\(book)-\(chapter)", verse: verse)
    }
}

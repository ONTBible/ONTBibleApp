import Foundation
import ONTKit
import Observation

/// Le modèle du Qahal.
@MainActor
@Observable
public final class QahalModel {
    private let corpus: any CorpusRepository
    private let daily: any DailyVerseRepository

    public private(set) var verseOfTheDay: (chapter: Chapter, verse: Verse)?

    public init(corpus: any CorpusRepository, daily: any DailyVerseRepository) {
        self.corpus = corpus
        self.daily = daily
    }

    /// Le verset du jour.
    ///
    /// ## Une seule source de vérité
    ///
    /// Le choix appartient à `DailySelection`, sur le vivier `daily.json` que
    /// produit le pipeline. Cette vue, le widget de l'écran d'accueil et la
    /// notification quotidienne interrogent tous les trois la **même**
    /// fonction sur le **même** vivier — c'est la seule façon qu'ils
    /// s'accordent, puisqu'ils vivent dans des processus différents et n'ont
    /// aucun moyen de se parler.
    ///
    /// Ce modèle tirait autrefois son propre verset, avec sa propre fenêtre de
    /// longueur et son propre modulo. Résultat : la carte du Qahal et le
    /// widget affichaient deux versets différents le même jour.
    ///
    /// Ce qui reste ici, c'est la **résolution** : le vivier est plat, adapté
    /// à un widget qui n'a ni le temps ni la mémoire de charger un livre. La
    /// carte du Qahal, elle, dispose du corpus et peut rendre le verset avec
    /// ses intraduisibles en or. Même verset, rendu plus riche.
    /// **La référence du verset, selon le registre du lecteur** — le pont
    /// quand il est allumé (« Life of Adam and Eve 8 : 5 »), le nom ONT sinon,
    /// et l'adresse à la typographie de la liseuse. Demandé par Gloire le
    /// 11 décembre 2026 : la carte écrivait toujours le nom ONT.
    public func reference(
        for chapter: Chapter, verse: Int, receivedFrench: Bool, naming: BookNaming = .standard
    ) -> String {
        let book = corpus.allBooks().first { $0.id == chapter.bookId }
        let name = book.map {
            Registre.title(ont: $0.ontName(naming), french: $0.french, receivedFrench: receivedFrench)
        } ?? chapter.title
        let address = chapter.n > 0 ? ReferenceStyle.chapterVerse("\(chapter.n)", "\(verse)") : "\(verse)"
        return book == nil ? "\(chapter.title)\(ReferenceStyle.chapterVerseSeparator)\(verse)" : "\(name) \(address)"
    }

    public func pick(on date: Date = Date()) {
        guard let choisi = DailySelection.verse(for: date, in: daily.pool()) else { return }
        guard
            let chapter = corpus.chapter(book: choisi.bookId, id: choisi.chapterId),
            let verse = chapter.versesWithQuotes.first(where: { $0.n == choisi.verse })
        else {
            // Le vivier nomme un verset que le corpus ne contient plus : le
            // pipeline et le bundle ont divergé. On préfère ne rien afficher
            // qu'afficher autre chose que ce qu'annonce le widget.
            verseOfTheDay = nil
            return
        }
        verseOfTheDay = (chapter, verse)
    }
}

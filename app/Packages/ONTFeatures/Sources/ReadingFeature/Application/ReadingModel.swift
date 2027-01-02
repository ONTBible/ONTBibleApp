import Foundation
import ONTKit
import Observation

/// Le modèle de la feature de lecture.
///
/// Il orchestre des **protocoles**, jamais des types concrets : c'est ce qui
/// permet à un test de le construire avec des doublures en mémoire, sans
/// bundle ni simulateur. L'app, elle, lui passe les dépôts qui lisent le
/// bundle et le disque.
@MainActor
@Observable
public final class ReadingModel {
    private let corpus: any CorpusRepository
    private let highlights: any HighlightRepository
    private let positions: any PositionRepository
    private let preferencesStore: any PreferencesRepository

    /// **Les langues sources, tendues telles quelles à la feuille du verset
    /// d'origine.**
    ///
    /// Le seul port de ce modèle qui ne soit pas orchestré ici, et il vaut
    /// mieux dire pourquoi que de laisser croire à un oubli.
    ///
    /// La feuille n'a rien à demander au modèle : elle veut les témoins d'un
    /// livre et le texte d'une unité, c'est-à-dire exactement les deux méthodes
    /// du port. Un passe-plat par le modèle n'ajouterait qu'une signature de
    /// plus à tenir d'accord.
    ///
    /// Reste la question de la route. L'environnement de SwiftUI aurait été le
    /// chemin court — c'est celui de `ontFicheDunMot` —, mais une clé
    /// d'environnement exige une valeur par défaut, et celle d'un dépôt de
    /// sources ne peut être que « aucun témoin » : la réponse normale pour six
    /// livres sur sept. L'oubli se lirait alors comme un état ordinaire. Ici,
    /// il ne compile pas.
    public let sources: any SourcesRepository

    /// Les réglages de lecture, observables.
    ///
    /// Doublés en mémoire parce que SwiftUI doit voir le changement : le dépôt
    /// persiste, cette propriété notifie.
    public var preferences: ReadingPreferences {
        didSet {
            preferencesStore.preferences = preferences
            // Avant que SwiftUI redessine : les vues relisent `preferences`
            // (elles en dépendent par `french`), et `Registre` doit déjà
            // parler la nouvelle langue quand elles le font.
            Registre.bridgeLanguage = preferences.bridgeLanguage
        }
    }

    /// Incrémenté à chaque changement de surlignage, pour que les vues qui en
    /// dépendent se rafraîchissent — les dépôts ne sont pas observables, et
    /// c'est très bien ainsi : ils appartiennent au domaine.
    public private(set) var revision = 0

    /// Même chose pour le **corpus**, et pour la même raison.
    ///
    /// Un livre publié un mardi arrive sur le disque sans que personne ne
    /// rouvre l'app : `CorpusUpdater` l'écrit, et le dépôt vide son cache. Mais
    /// vider un cache ne change aucune propriété observée — les vues gardaient
    /// donc la liste d'avant, et le livre n'apparaissait qu'au lancement
    /// suivant. Ce compteur est le seul lien entre « le disque a changé » et
    /// « redessine ».
    public private(set) var corpusRevision = 0

    public init(
        corpus: any CorpusRepository,
        highlights: any HighlightRepository,
        positions: any PositionRepository,
        preferences: any PreferencesRepository,
        sources: any SourcesRepository
    ) {
        self.corpus = corpus
        self.highlights = highlights
        self.positions = positions
        self.preferencesStore = preferences
        self.preferences = preferences.preferences
        self.sources = sources
        Registre.bridgeLanguage = self.preferences.bridgeLanguage
    }

    // MARK: - Surlignages

    /// Tout ce que le lecteur a marqué, par livre, dans l'ordre du corpus.
    ///
    /// **Le texte ne vient pas du dépôt** — le dépôt ne garde qu'une adresse.
    /// Il se recompose ici depuis le corpus embarqué, pour la raison qui
    /// interdit au serveur de le garder : un surlignage rattaché à une identité
    /// révèle des convictions religieuses.
    ///
    /// Le `_ = revision` inscrit la vue comme dépendante des surlignages, comme
    /// `corpusRevision` le fait pour le corpus. Sans lui, marquer un verset ne
    /// redessinerait pas cette liste.
    public func surlignagesParLivre() -> [LivreSurligne] {
        _ = revision
        _ = corpusRevision

        // Un livre chargé une fois, pas une fois par surlignage. `Surlignages`
        // prend une fermeture précisément pour laisser ce choix ici : il ne
        // sait pas ce qu'un chargement coûte, et n'a pas à le savoir.
        var charges: [String: Book?] = [:]
        func livre(_ id: String) -> Book? {
            if let connu = charges[id] { return connu }
            let lu = book(id)
            charges[id] = lu
            return lu
        }

        return Surlignages.parLivre(
            highlights.all(),
            livres: corpus.allBooks(),
            texte: { marque in
                guard
                    let unite = livre(marque.bookId)?
                        .chapters.first(where: { $0.id == marque.chapterId }),
                    let verset = unite.versesWithQuotes.first(where: { $0.n == marque.verse })
                else { return nil }

                return (
                    corps: verset.nodes.plainText(),
                    renvoi: VerseRange.reference([verset.n], chapterTitle: unite.title)
                )
            }
        )
    }

    // MARK: - Corpus

    /// Le `_ = corpusRevision` n'est pas décoratif : c'est **lui** qui inscrit
    /// la vue comme dépendante. Sans cette lecture, `@Observable` n'a rien à
    /// suivre — l'appel au dépôt lui est invisible.
    public var corpora: [Corpus] {
        _ = corpusRevision
        return (try? corpus.corpora()) ?? []
    }

    public var allBooks: [BookOutline] {
        _ = corpusRevision
        return corpus.allBooks()
    }

    public var writtenBooks: [BookOutline] {
        _ = corpusRevision
        return corpus.writtenBooks()
    }

    /// À appeler quand le corpus sur disque a changé sous nos pieds.
    ///
    /// Le modèle ne télécharge rien et ne connaît pas le disque — c'est la
    /// composition qui sait quand un fichier neuf est arrivé. Elle le dit ici,
    /// et les vues suivent.
    public func corpusChanged() {
        corpusRevision += 1
    }

    /// **Une référence selon le registre du lecteur** — le pont quand il est
    /// allumé, le nom ONT sinon, et l'adresse à la typographie de la liseuse.
    /// `nil` pour une introduction, ou une unité que le corpus ne porte plus.
    public func displayReference(book bookId: String, chapter chapterId: String, verse: Int) -> String? {
        guard let book = outline(bookId),
            let unit = book.chapters.first(where: { $0.id == chapterId }), unit.n > 0
        else { return nil }
        let name = Registre.title(ont: book.ontName(preferences.bookNaming), french: book.french, receivedFrench: preferences.french)
        return "\(name) \(ReferenceStyle.chapterVerse("\(unit.n)", "\(verse)"))"
    }

    /// Les références d'un vivier de versets du jour, selon le registre.
    public func displayReferences(_ pool: [DailyVerse]) -> [String: String] {
        var result: [String: String] = [:]
        for verse in pool {
            result[verse.id] = displayReference(book: verse.bookId, chapter: verse.chapterId, verse: verse.verse)
        }
        return result
    }

    public func outline(_ bookId: String) -> BookOutline? {
        allBooks.first { $0.id == bookId }
    }

    /// Le titre d'une unité tel qu'on l'affiche — « Bereshit 2 », ou « Genèse 2 »
    /// quand le français reçu est en titre (voir `Registre.title`).
    ///
    /// Une position **enregistre** son titre en texte, au moment où on la pose :
    /// le relire tel quel figerait le registre du jour de la lecture. On le
    /// recompose donc ici. Une introduction, ou une unité que le corpus ne
    /// porte plus, garde le titre enregistré.
    /// Le nom du livre s'affiche-t-il en nom ONT, donc en Literata italique ?
    /// Sans livre connu, le titre enregistré est celui du corpus : un nom ONT.
    public func bookNameIsHebrew(_ bookId: String) -> Bool {
        guard let book = outline(bookId) else { return true }
        return !Registre.frenchIsTitle(french: book.french, receivedFrench: preferences.french)
    }

    public func unitTitle(book bookId: String, unit chapterId: String, recorded: String) -> String {
        guard let book = outline(bookId),
            let unit = book.chapters.first(where: { $0.id == chapterId }), unit.n > 0
        else { return recorded }
        let title = Registre.title(ont: book.ontName(preferences.bookNaming), french: book.french, receivedFrench: preferences.french)
        return "\(title) \(unit.n)"
    }

    /// L'adresse d'une position. Une introduction n'a pas de versets : sa
    /// place, comptée en paragraphes, ne s'écrit pas.
    public func title(of position: ReadingPosition) -> String {
        let unit = unitTitle(book: position.bookId, unit: position.chapterId, recorded: position.chapterTitle)
        return isIntroduction(book: position.bookId, unit: position.chapterId) ? unit : "\(unit):\(position.verse)"
    }

    public func isIntroduction(book bookId: String, unit chapterId: String) -> Bool {
        chapter(book: bookId, id: chapterId)?.n == 0
    }

    public func book(_ bookId: String) -> Book? {
        _ = corpusRevision
        return try? corpus.book(bookId)
    }

    public func chapter(book bookId: String, id chapterId: String) -> Chapter? {
        _ = corpusRevision
        return corpus.chapter(book: bookId, id: chapterId)
    }

    // MARK: - Surlignage

    public func highlight(chapterId: String, verse: Int) -> Highlight? {
        _ = revision
        return highlights.highlight(chapterId: chapterId, verse: verse)
    }

    /// Pose, change ou retire un surlignage.
    ///
    /// Reposer la même couleur le retire — c'est le geste qu'on attend, et ça
    /// évite un bouton « effacer » de plus dans le menu.
    public func toggleHighlight(_ verse: Int, in chapter: Chapter, color: HighlightColor) {
        if let existing = highlights.highlight(chapterId: chapter.id, verse: verse) {
            if existing.color == color, existing.note == nil {
                highlights.remove(existing)
            } else {
                var updated = existing
                updated.color = color
                updated.updatedAt = Date()
                highlights.save(updated)
            }
        } else {
            highlights.save(
                Highlight(
                    bookId: chapter.bookId,
                    chapterId: chapter.id,
                    verse: verse,
                    color: color
                )
            )
        }
        revision += 1
    }

    /// Applique une couleur à une sélection de versets.
    ///
    /// La règle du geste unique vaut encore, mais à l'échelle de la sélection :
    /// si **tous** les versets portent déjà cette couleur, on la retire ;
    /// sinon on l'applique à tous. Sans ça, choisir « or » sur trois versets
    /// dont un seul est déjà en or en retirerait un et en peindrait deux — un
    /// résultat que personne n'a demandé.
    ///
    /// Rend ce qui a changé, pour le dire et pour le défaire — `nil` si rien
    /// n'a bougé.
    @discardableResult
    public func apply(
        _ color: HighlightColor,
        to verses: Set<Int>,
        in chapter: Chapter
    ) -> HighlightChange? {
        guard !verses.isEmpty else { return nil }
        let before = highlightsByVerse(verses, in: chapter)

        let uniform = verses.allSatisfy {
            highlights.highlight(chapterId: chapter.id, verse: $0)?.color == color
        }

        for verse in verses.sorted() {
            let existing = highlights.highlight(chapterId: chapter.id, verse: verse)
            if uniform {
                // Une note vaut plus qu'une couleur : on dépose le surlignage,
                // on ne détruit pas ce que le lecteur a écrit.
                guard let existing else { continue }
                if existing.note == nil {
                    highlights.remove(existing)
                }
            } else if var existing {
                existing.color = color
                existing.updatedAt = Date()
                highlights.save(existing)
            } else {
                highlights.save(
                    Highlight(
                        bookId: chapter.bookId,
                        chapterId: chapter.id,
                        verse: verse,
                        color: color
                    )
                )
            }
        }
        revision += 1
        return HighlightChange(
            chapter: chapter, before: before, after: highlightsByVerse(verses, in: chapter))
    }

    /// Retire le surlignage — et la note avec — d'une sélection.
    @discardableResult
    public func clearHighlights(_ verses: Set<Int>, in chapter: Chapter) -> HighlightChange? {
        let before = highlightsByVerse(verses, in: chapter)
        for verse in verses {
            if let existing = highlights.highlight(chapterId: chapter.id, verse: verse) {
                highlights.remove(existing)
            }
        }
        revision += 1
        return HighlightChange(
            chapter: chapter, before: before, after: highlightsByVerse(verses, in: chapter))
    }

    /// Remet les versets comme ils étaient avant `change`, notes comprises.
    ///
    /// Un verset retouché depuis — une note écrite, une autre couleur — garde
    /// ce que le lecteur vient d'y mettre.
    public func undo(_ change: HighlightChange) {
        for verse in change.verses {
            let current = highlights.highlight(chapterId: change.chapterId, verse: verse)
            guard current == change.after[verse] else { continue }
            if var previous = change.before[verse] {
                // Horodaté maintenant : la synchronisation garde le plus
                // récent, et l'ancienne date perdrait contre le retrait.
                previous.updatedAt = Date()
                highlights.save(previous)
            } else if let current {
                highlights.remove(current)
            }
        }
        revision += 1
    }

    private func highlightsByVerse(_ verses: Set<Int>, in chapter: Chapter) -> [Int: Highlight] {
        verses.reduce(into: [:]) { found, verse in
            found[verse] = highlights.highlight(chapterId: chapter.id, verse: verse)
        }
    }

    /// Vrai si au moins un verset de la sélection porte un surlignage.
    public func hasHighlight(_ verses: Set<Int>, in chapter: Chapter) -> Bool {
        _ = revision
        return verses.contains { highlights.highlight(chapterId: chapter.id, verse: $0) != nil }
    }

    /// Rend ce qui a changé, pour le dire et pour le défaire — `nil` si la note
    /// est restée la même.
    @discardableResult
    public func setNote(_ text: String, verse: Int, in chapter: Chapter) -> HighlightChange? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let before = highlightsByVerse([verse], in: chapter)
        guard trimmed != before[verse]?.note ?? "" else { return nil }

        if var existing = highlights.highlight(chapterId: chapter.id, verse: verse) {
            existing.note = trimmed.isEmpty ? nil : trimmed
            existing.updatedAt = Date()
            highlights.save(existing)
        } else if !trimmed.isEmpty {
            var new = Highlight(
                bookId: chapter.bookId,
                chapterId: chapter.id,
                verse: verse,
                color: .gold
            )
            new.note = trimmed
            highlights.save(new)
        }
        revision += 1
        return HighlightChange(
            chapter: chapter, before: before, after: highlightsByVerse([verse], in: chapter))
    }

    public func remove(_ highlight: Highlight) {
        highlights.remove(highlight)
        revision += 1
    }

    public var allHighlights: [Highlight] {
        _ = revision
        return highlights.all().sorted { $0.updatedAt > $1.updatedAt }
    }

    // MARK: - Reprise

    public var position: ReadingPosition? {
        _ = revision
        return positions.position
    }

    public func remember(chapter: Chapter, verse: Int, depth: Double? = nil) {
        positions.remember(
            ReadingPosition(
                bookId: chapter.bookId,
                chapterId: chapter.id,
                chapterTitle: chapter.title,
                verse: verse,
                depth: depth
            )
        )
        // **La révision doit bouger, sinon personne n'apprend que la position
        // a changé.**
        //
        // `position` lit `revision` pour s'y abonner : c'est ce qui fait
        // qu'`@Observable` la surveille, puisque la valeur vient d'un dépôt
        // qu'il ne voit pas. Écrire sans toucher `revision`, c'est écrire dans
        // le dépôt sans le dire — toute vue déjà à l'écran qui affiche la
        // position garde l'ancienne, indéfiniment.
        //
        // Ça ne se voyait pas encore : les deux seules vues qui la lisent —
        // l'écran d'accueil et le sélecteur de renvoi — sont construites à
        // neuf au moment où on les ouvre, donc elles lisent la valeur fraîche
        // par accident. Le sélecteur s'appuie désormais dessus pour marquer le
        // verset courant, et il restera correct même s'il vient à s'observer.
        revision += 1
    }
}

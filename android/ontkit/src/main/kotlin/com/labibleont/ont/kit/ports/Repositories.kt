package com.labibleont.ont.kit.ports

import com.labibleont.ont.kit.corpus.Block
import com.labibleont.ont.kit.corpus.Book
import com.labibleont.ont.kit.corpus.BookOutline
import com.labibleont.ont.kit.corpus.Chapter
import com.labibleont.ont.kit.corpus.ShemEntry
import com.labibleont.ont.kit.corpus.Corpus
import com.labibleont.ont.kit.glossary.GlossaryEntry
import com.labibleont.ont.kit.glossary.Occurrence
import com.labibleont.ont.kit.glossary.SourceLexiconEntry
import com.labibleont.ont.kit.reader.DailyVerse
import com.labibleont.ont.kit.reader.Highlight
import com.labibleont.ont.kit.reader.ReadingPosition
import com.labibleont.ont.kit.reader.ReadingPreferences
import com.labibleont.ont.kit.search.SearchRecord
import com.labibleont.ont.kit.sources.BookSources
import com.labibleont.ont.kit.sources.SourceUnit
import com.labibleont.ont.kit.sources.Witness
import com.labibleont.ont.kit.sources.VerseAtWitness

/*
 * Les ports — ce que le domaine attend du monde extérieur.
 *
 * Une interface par responsabilité, et non un gros objet qui saurait tout
 * faire. C'est la ségrégation des interfaces, et ce qu'elle achète est concret :
 * un écran déclare exactement ce dont il a besoin, et un test fournit une
 * doublure de trois lignes plutôt qu'un corpus complet.
 *
 * Aucune de ces interfaces ne mentionne un fichier, une URL, une base ou un
 * `Context`. Le module ne peut d'ailleurs pas : il est en JVM pure, le SDK
 * Android n'y est pas.
 */

/** L'accès au texte. */
public interface CorpusRepository {
    /** L'arborescence des 70 slots — assez légère pour le lancement. */
    public fun corpora(): kotlin.collections.List<Corpus>

    /** Le contenu complet d'un livre, chargé à la demande. */
    public fun book(id: String): Book

    /** Tous les livres, dans l'ordre canonique des slots. */
    public fun allBooks(): kotlin.collections.List<BookOutline> =
        runCatching { corpora() }.getOrDefault(emptyList())
            .flatMap { corpus -> corpus.modes.sortedBy { it.order }.flatMap { it.books } }

    /** Les seuls livres qui portent du texte aujourd'hui. */
    public fun writtenBooks(): kotlin.collections.List<BookOutline> =
        allBooks().filterNot { it.empty }

    /** Une unité précise, introduction comprise. */
    public fun chapter(bookId: String, chapterId: String): Chapter? {
        val livre = runCatching { book(bookId) }.getOrNull() ?: return null
        if (livre.intro?.id == chapterId) return livre.intro
        return livre.chapters.firstOrNull { it.id == chapterId }
    }
}

/** L'accès au glossaire des intraduisibles. */
public interface GlossaryRepository {
    public fun entries(): kotlin.collections.List<GlossaryEntry>

    /** Les passages où un lemme paraît. */
    public fun occurrences(lemma: String): kotlin.collections.List<Occurrence>
}

/**
 * L'accès au lexique d'une langue source — le grec (#1063).
 *
 * La liste sans les corps, le corps à l'ouverture d'une fiche : l'index pèse
 * quelques centaines de Ko, les corps une vingtaine de Mo.
 */
public interface SourceLexiconRepository {
    /** Toutes les fiches, sans leur corps, dans l'ordre de l'index. */
    public fun all(): kotlin.collections.List<SourceLexiconEntry>

    /** Le corps d'une fiche ; `null` s'il ne peut pas être lu. */
    public fun definition(key: String): kotlin.collections.List<Block>?
}

/**
 * L'accès aux fiches des noms propres.
 *
 * Un port distinct du glossaire, comme le fichier est distinct : les Shemot ne
 * sont pas des intraduisibles, et les mêler ferait promettre une fiche de
 * concept là où il y a un porteur.
 */
public interface ShemotRepository {
    public fun fiche(lemma: String): ShemEntry?

    /**
     * Toutes les fiches, **sans leur corps** et sans ordre garanti : le segment
     * Shemot du lexique.
     *
     * ## La liste d'un côté, le corps de l'autre (24 décembre 2026, iOS #903)
     *
     * À ~3 300 fiches, le corps fait presque tout le poids — 16,8 Mo sur 17 —,
     * et le décoder entier pour dessiner une liste de noms faisait payer à
     * chaque lancement ce que seule une fiche ouverte demande.
     */
    public fun all(): kotlin.collections.List<ShemEntry>

    /**
     * Le corps de la fiche d'un nom, titres de section compris.
     *
     * Rend une liste vide pour une fiche **pas encore écrite**, et `null` quand
     * le corps ne peut pas être lu — fichier absent ou illisible, lemme que sa
     * part ne porte pas. Les deux états ne se confondent pas : le premier est
     * une fiche à écrire, le second une panne.
     */
    public fun definition(lemma: String): kotlin.collections.List<Block>?

    /**
     * Les passages où un nom paraît — `occurrences.json`, table `byShem`.
     *
     * **Une table à part de celle des intraduisibles** : un même lemme peut
     * nommer un concept et un porteur — `moreh` est les deux —, et une table
     * commune verserait les passages de l'un dans la fiche de l'autre.
     */
    public fun occurrences(lemma: String): kotlin.collections.List<Occurrence> = emptyList()
}

/**
 * **Les langues sources** — le texte de chaque livre dans sa langue, joint aux
 * unités ONT (iOS `SourcesRepository`, même contrat).
 *
 * Deux questions et pas une : savoir **si** un livre a des sources ne lit que
 * le manifeste (2 Ko) ; le texte d'un témoin (476 Ko pour *Bereshit*) ne se
 * charge que quand on demande à le voir.
 */
public interface SourcesRepository {
    /** Les témoins d'un livre, ou ce qu'on dit quand il n'y en a pas. */
    public fun sources(book: String): BookSources

    /**
     * Le texte d'une unité chez un témoin, chargé à la demande. `null` quand ce
     * témoin ne porte pas ce livre, quand son fichier n'est ni sur le disque ni
     * dans le paquet, ou quand l'unité n'y figure pas.
     */
    public fun unit(book: String, witness: String, unit: String): SourceUnit?

    /**
     * Les témoins qu'au moins un livre emploie, pour les créditer : plusieurs
     * éditions sont sous CC BY, qui demande l'attribution là où le texte est
     * distribué (#1222).
     */
    public fun witnessesInUse(): kotlin.collections.List<Witness>

    /**
     * Le texte d'une unité chez **tous** ses témoins, dans l'ordre du manifeste.
     * Un témoin annoncé mais absent — le grec, le guèze, que le paquet ne porte
     * pas — est omis, jamais rendu vide.
     */
    public fun units(book: String, unit: String): kotlin.collections.List<SourceUnit> =
        sources(book).availableWitnesses.mapNotNull { unit(book, it.key, unit) }

    /**
     * **La question que cette couche existe pour répondre** : pour telle unité et
     * telle **position**, le verset de chaque témoin disponible. Un témoin qui
     * n'a pas de verset à ce rang est absent du résultat — les témoins ne
     * comptent pas toujours pareil.
     */
    public fun verse(book: String, unit: String, rank: Int): kotlin.collections.List<VerseAtWitness> =
        units(book, unit).mapNotNull { source -> source.verse(rank)?.let { VerseAtWitness(source.witness, it) } }
}

/** L'index de recherche. */
public interface SearchIndex {
    public fun records(): kotlin.collections.List<SearchRecord>
}

/** Les surlignages et les notes. */
public interface HighlightRepository {
    /** Ce qui se **montre** — les pierres tombales en sont exclues. */
    public fun all(): kotlin.collections.List<Highlight>

    /**
     * Ce qui se **synchronise** — pierres tombales comprises.
     *
     * Deux méthodes et non une, parce que les deux besoins sont opposés : une
     * liste d'annotations ne doit pas afficher ce qui est supprimé, et un envoi
     * qui omettrait les suppressions les perdrait.
     */
    public fun allForSync(): kotlin.collections.List<Highlight>

    public fun highlight(chapterId: String, verse: Int): Highlight?
    public fun save(highlight: Highlight)
    public fun remove(highlight: Highlight)
}

/** La position de lecture. */
public interface PositionRepository {
    public val position: ReadingPosition?
    public fun remember(position: ReadingPosition)
}

/** Les réglages de lecture. */
public interface PreferencesRepository {
    public var preferences: ReadingPreferences
}

/**
 * Le vivier du verset du jour.
 *
 * Un port à part et non une méthode de [CorpusRepository] : le widget n'a
 * besoin que de celui-ci, et lui donner accès au corpus entier l'obligerait à
 * charger un arbre de 750 Ko pour afficher trois lignes. Sur Android la
 * contrainte est encore plus rude qu'ailleurs — un widget qui dépasse son
 * budget mémoire n'affiche pas une erreur, il affiche du vide.
 */
public interface DailyVerseRepository {
    public fun pool(): kotlin.collections.List<DailyVerse>
}

/**
 * La feuille de prononciation — comment se lisent les mots hébreux du corpus.
 *
 * ## Pourquoi un port et non une constante
 *
 * Le texte vit dans le vault — `lexique/prononciation.md` — et se relit comme le
 * reste du corpus. L'écrire dans l'app en ferait une **seconde source**, qui
 * divergerait à la première correction et que personne ne penserait à remettre
 * à jour.
 *
 * Elle peut être **absente** : le pipeline n'écrit rien quand le vault ne la
 * porte pas, et l'écran dit alors ce qu'il attend au lieu de faire croire à une
 * panne. Le `null` est donc un état déclaré, pas un échec.
 *
 * Le contrat est celui d'iOS, mot pour mot — `PrononciationRepository` dans
 * `ONTKit/Ports/Repositories.swift`. Ce fichier-là faisait autorité depuis le
 * début ; Android ne l'avait simplement jamais lu, et `prononciation.json`
 * partait exclu du paquet faute de lecteur (#263).
 */
public interface PrononciationRepository {
    public fun feuille(): FeuilleDePrononciation?
}

/**
 * Le titre et le corps de la feuille.
 *
 * Des [Block], jamais du markdown : la feuille cite `chokhmah`, `malʾakh` et
 * `Chanokh`, et c'est le rendu du corpus qui les pose en or et en terre brûlée,
 * touchables, sans une ligne de code de plus.
 */
public data class FeuilleDePrononciation(
    public val titre: String,
    public val blocs: kotlin.collections.List<Block>,
)

/**
 * Les ḥuqqot publiées, **dans l'ordre de lecture**.
 *
 * Un port à part, comme le fichier est à part : l'écran des ḥuqqot n'a aucune
 * raison de pouvoir lire le corpus ou le lexique (iOS `ChuqqotRepository`).
 * Vide est la réponse normale tant qu'aucune n'est validée.
 */
public interface ChuqqotRepository {
    public fun chuqqot(): kotlin.collections.List<com.labibleont.ont.kit.corpus.Chuqqah>
}

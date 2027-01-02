package com.labibleont.ont.features.reading

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.labibleont.ont.kit.corpus.Book
import com.labibleont.ont.kit.corpus.BookOutline
import com.labibleont.ont.kit.corpus.Chapter
import com.labibleont.ont.kit.corpus.Corpus
import com.labibleont.ont.kit.corpus.Registre
import com.labibleont.ont.kit.corpus.ontName
import com.labibleont.ont.kit.corpus.plainText
import com.labibleont.ont.kit.ports.CorpusRepository
import com.labibleont.ont.kit.ports.HighlightRepository
import com.labibleont.ont.kit.ports.PositionRepository
import com.labibleont.ont.kit.ports.PreferencesRepository
import com.labibleont.ont.kit.reader.Highlight
import com.labibleont.ont.kit.reader.HighlightColor
import com.labibleont.ont.kit.reader.ReadingPosition
import com.labibleont.ont.kit.reader.ReadingPreferences
import com.labibleont.ont.kit.reader.ReferenceStyle
import com.labibleont.ont.kit.reader.VerseRange
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.Instant

/**
 * L'état de la lecture.
 *
 * ## Il ne connaît que des ports
 *
 * `CorpusRepository`, `PreferencesRepository` — des interfaces, jamais une
 * implémentation. Ce module n'a d'ailleurs pas `ontdata` sur son chemin de
 * classes : l'appeler ne compilerait pas. C'est `app` qui décide, au moment de
 * câbler, que derrière le port il y a des assets.
 *
 * Ce que ça achète : ce modèle se teste sans émulateur, avec une doublure de
 * trois lignes.
 *
 * ## Le chargement va sur un autre fil
 *
 * *Bereshit* fait 750 Ko de JSON. Le décoder sur le fil principal ferait sauter
 * l'animation d'ouverture — visiblement, et sur tout téléphone d'entrée de
 * gamme. On charge donc en arrière-plan et on publie l'état ensuite.
 */
public class ReadingModel(
    private val corpusRepository: CorpusRepository,
    private val preferencesRepository: PreferencesRepository,
    private val highlightRepository: HighlightRepository,
    private val positionRepository: PositionRepository,
) : ViewModel() {

    public var corpora: kotlin.collections.List<Corpus> by mutableStateOf(emptyList())
        private set

    public var livre: Book? by mutableStateOf(null)
        private set

    public var chapitre: Chapter? by mutableStateOf(null)
        private set

    public var chargement: Boolean by mutableStateOf(false)
        private set

    /** L'échec du chargement, à montrer plutôt qu'à taire. */
    public var echec: String? by mutableStateOf(null)
        private set

    /**
     * Les réglages de lecture, **en état Compose**.
     *
     * La première version rendait directement `preferencesRepository.preferences`
     * et forçait la recomposition en republiant `chapitre`. Ça tenait tant que
     * la vue du chapitre était le seul consommateur : elle lit `chapitre`, donc
     * elle se redessinait. `BibleTab` ne le lit pas — et « Le français reçu » n'a
     * donc rien changé à l'arborescence tant que le champ n'a pas été un vrai
     * état.
     *
     * Le dépôt reste la persistance ; l'état, lui, appartient au modèle. Écrire
     * dans les deux au même endroit est ce qui garantit qu'ils ne divergent pas.
     */
    public var preferences: ReadingPreferences by mutableStateOf(preferencesRepository.preferences)
        private set

    init {
        Registre.bridgeLanguage = preferences.bridgeLanguage
    }

    /** Enregistre et publie — les deux, toujours ensemble. */
    public fun changerLesPreferences(valeur: ReadingPreferences) {
        preferencesRepository.preferences = valeur
        // Avant de publier : les vues relisent `Registre` en se recomposant, et
        // il doit déjà parler la nouvelle langue quand elles le font.
        Registre.bridgeLanguage = valeur.bridgeLanguage
        preferences = valeur
    }

    public fun chargerLArborescence() {
        if (corpora.isNotEmpty()) return
        viewModelScope.launch {
            runCatching { withContext(Dispatchers.IO) { corpusRepository.corpora() } }
                .onSuccess { corpora = it }
                .onFailure { echec = it.message }
        }
    }

    /**
     * À appeler quand le corpus sur disque a changé sous nos pieds (iOS
     * `corpusChanged()`).
     *
     * Le modèle ne télécharge rien et ne connaît pas le disque — c'est la
     * composition qui sait quand un fichier neuf est arrivé, et qui a fait
     * oublier ses caches au dépôt avant de le dire ici.
     *
     * **Seule l'arborescence se relit** : un livre qui paraît entre dans la
     * table des matières. Le livre et l'unité ouverts ne bougent pas, comme
     * sur iOS, où seul `corpusRevision` avance — recharger ce que le lecteur a
     * sous les yeux déplacerait le texte pendant qu'il lit. Un échec garde
     * l'arborescence d'avant et ne pose pas [echec] : ce message parle de
     * l'ouverture d'un livre, pas d'une mise à jour que personne n'a demandée.
     */
    public fun corpusChanged() {
        viewModelScope.launch {
            runCatching { withContext(Dispatchers.IO) { corpusRepository.corpora() } }
                .onSuccess { corpora = it }
        }
    }

    /** Le travail rendu finit quand le livre est lu, ou qu'il ne peut pas l'être. */
    public fun ouvrir(bookId: String, chapterId: String? = null): Job {
        // Dans le livre déjà ouvert, la page reste : le rond de chargement la
        // démontait, et un verset visé perdait sa place à l'écran.
        chargement = livre?.id != bookId
        echec = null
        return viewModelScope.launch {
            runCatching { withContext(Dispatchers.IO) { corpusRepository.book(bookId) } }
                .onSuccess { ouvert ->
                    livre = ouvert
                    chapitre = when {
                        chapterId != null ->
                            ouvert.chapters.firstOrNull { it.id == chapterId }
                                ?: ouvert.intro.takeIf { it?.id == chapterId }
                        // Sans unité désignée, on ouvre l'introduction quand il
                        // y en a une : c'est elle qui dit comment lire le livre.
                        else -> ouvert.intro ?: ouvert.chapters.firstOrNull()
                    }
                }
                .onFailure { echec = it.message }
            chargement = false
        }
    }

    /** L'unité suivante dans le livre ouvert, s'il y en a une. */
    public fun suivante(): Chapter? {
        val ouvert = livre ?: return null
        val courante = chapitre ?: return ouvert.chapters.firstOrNull()
        if (courante.id == ouvert.intro?.id) return ouvert.chapters.firstOrNull()
        val i = ouvert.chapters.indexOfFirst { it.id == courante.id }
        return ouvert.chapters.getOrNull(i + 1)
    }

    /** L'unité précédente, l'introduction comprise. */
    public fun precedente(): Chapter? {
        val ouvert = livre ?: return null
        val courante = chapitre ?: return null
        val i = ouvert.chapters.indexOfFirst { it.id == courante.id }
        if (i <= 0) return ouvert.intro.takeIf { courante.id != it?.id }
        return ouvert.chapters.getOrNull(i - 1)
    }

    public fun aller(vers: Chapter) {
        chapitre = vers
        selection = emptySet()
    }

    // ── La sélection ────────────────────────────────────────────────────

    /**
     * Les versets désignés.
     *
     * Un ensemble et non un seul verset : on cite « 1-3, 7 », on surligne un
     * passage. C'est aussi ce qui justifie que `VerseRange` vive dans le
     * domaine — la forme est lue **et** écrite, par l'écran et par le routeur.
     */
    public var selection: Set<Int> by mutableStateOf(emptySet())
        private set

    public fun basculer(verset: Int) {
        selection = if (verset in selection) selection - verset else selection + verset
    }

    public fun deselectionner() {
        selection = emptySet()
    }

    /** Le renvoi de la sélection — « Bereshit 1:1-3, 7 ». */
    public fun renvoi(): String =
        VerseRange.reference(selection, chapitre?.title.orEmpty())

    /** Le même renvoi **à l'écran** — « Bereshit 1 : 1-3, 7 » (`ReferenceStyle`). */
    public fun renvoiAffiche(): String {
        val titre = chapitre?.title.orEmpty()
        val plage = VerseRange.label(selection)
        return if (plage.isEmpty()) titre else ReferenceStyle.chapterVerse(titre, plage)
    }

    // ── Les surlignages ─────────────────────────────────────────────────

    /**
     * Un compteur qui ne sert qu'à faire recomposer.
     *
     * Le dépôt de surlignages n'est pas observable — c'est un port, et un port
     * qui rendrait un flux imposerait la coroutine à toutes ses
     * implémentations, y compris aux doublures de test. On publie donc un
     * jeton que l'écran lit : il change à chaque écriture, la recomposition
     * suit, et le port reste une interface de trois méthodes.
     */
    private var revisionDesMarques: Int by mutableStateOf(0)

    /**
     * Lit le jeton elle-même : l'écran parent le lisait à sa place, mais la page,
     * dont les paramètres n'avaient pas changé, n'était pas recomposée, et
     * « Annuler » laissait la couleur à l'écran.
     */
    public fun surlignage(verset: Int): Highlight? {
        revisionDesMarques
        val id = chapitre?.id ?: return null
        return highlightRepository.highlight(id, verset)
    }

    /** Rend ce qui a changé, pour le dire et pour le défaire ; `null` si rien n'a bougé. */
    public fun surligner(couleur: HighlightColor): HighlightChange? = changingHighlights { unite ->
        for (verset in selection) {
            val existant = highlightRepository.highlight(unite.id, verset)
            highlightRepository.save(
                Highlight(
                    // On réemploie l'identité quand elle existe : changer la
                    // couleur d'un surlignage n'en crée pas un second, sinon la
                    // synchronisation en verrait deux pour un même verset.
                    id = existant?.id ?: java.util.UUID.randomUUID().toString(),
                    bookId = unite.bookId,
                    chapterId = unite.id,
                    verse = verset,
                    color = couleur,
                    note = existant?.note,
                ),
            )
        }
    }

    public fun effacerLesMarques(): HighlightChange? = changingHighlights { unite ->
        for (verset in selection) {
            highlightRepository.highlight(unite.id, verset)?.let(highlightRepository::remove)
        }
    }

    private fun changingHighlights(change: (Chapter) -> Unit): HighlightChange? {
        val unite = chapitre ?: return null
        val verses = selection
        val before = highlightsOf(unite.id, verses)
        change(unite)
        revisionDesMarques += 1
        selection = emptySet()
        return HighlightChange.between(unite.id, before, highlightsOf(unite.id, verses))
    }

    private fun highlightsOf(chapterId: String, verses: Set<Int>): Map<Int, Highlight> = buildMap {
        for (verse in verses) highlightRepository.highlight(chapterId, verse)?.let { put(verse, it) }
    }

    /**
     * Remet les versets comme ils étaient avant [change], notes comprises.
     *
     * Un verset retouché depuis — une note écrite, une autre couleur — garde
     * ce que le lecteur vient d'y mettre.
     */
    public fun undo(change: HighlightChange) {
        for (verse in change.verses) {
            val current = highlightRepository.highlight(change.chapterId, verse)
            if (current != change.after[verse]) continue
            val previous = change.before[verse]
            if (previous != null) {
                // Horodaté maintenant : la synchronisation garde le plus récent,
                // et l'ancienne date perdrait contre le retrait.
                highlightRepository.save(previous.copy(updatedAt = Instant.now()))
            } else if (current != null) {
                highlightRepository.remove(current)
            }
        }
        revisionDesMarques += 1
    }

    /** Vrai si au moins un verset désigné porte déjà une marque. */
    public fun selectionEstMarquee(): Boolean {
        val unite = chapitre ?: return false
        return selection.any { highlightRepository.highlight(unite.id, it) != null }
    }

    // ── La position ─────────────────────────────────────────────────────

    /**
     * Retenir où l'on en est.
     *
     * Le dépôt n'écrit que si la position a réellement bougé — ce fichier est
     * touché à chaque défilement.
     */
    public fun retenir(verset: Int, depth: Double? = null) {
        // **Pendant un chargement, la page à l'écran est l'ancienne** : sa
        // position ne doit s'écrire nulle part. Sans cette garde, revenir à la
        // Bible après un changement de groupe recopiait l'ancienne page dans
        // l'onglet actif du nouveau groupe (iOS `Router.admits`, #699).
        if (chargement) return
        val unite = chapitre ?: return
        val position = ReadingPosition(
            bookId = unite.bookId,
            chapterId = unite.id,
            chapterTitle = unite.title,
            verse = verset,
            depth = depth,
        )
        positionRepository.remember(position)
        noterLaLecture(position)
    }

    public fun reprendre(): ReadingPosition? = positionRepository.position

    /**
     * L'**esquisse** d'un livre — son titre, ses unités, leurs numéros.
     *
     * Prise dans l'arborescence déjà chargée, jamais en ouvrant le livre :
     * `books/bereshit.json` fait 750 Ko d'arbre d'inline, et le sélecteur n'a
     * besoin que de numéros et de statuts. L'esquisse les porte déjà.
     */
    public fun esquisse(bookId: String): BookOutline? =
        corpora.asSequence()
            .flatMap { it.modes.asSequence() }
            .flatMap { it.books.asSequence() }
            .firstOrNull { it.id == bookId }

    /** Le nom d'un livre tel que le registre du lecteur le titre — voir [Registre.title]. */
    public fun bookTitle(book: Book): String =
        Registre.title(book.ontName(preferences.bookNaming), book.french, preferences.french)

    /**
     * Le nom du livre s'affiche-t-il en nom ONT, donc en Literata italique
     * (iOS #854) ? Sans livre connu, le titre enregistré est celui du corpus :
     * un nom ONT.
     */
    public fun bookNameIsHebrew(bookId: String): Boolean {
        val book = tousLesLivres().firstOrNull { it.id == bookId } ?: return true
        return !Registre.frenchIsTitle(book.french, preferences.french)
    }

    /**
     * Le titre d'une unité retenue — « Genèse 9 » en français reçu.
     *
     * La position garde le titre écrit au moment où on l'a quittée : le relire
     * tel quel figerait le registre d'alors. On le recompose depuis l'esquisse,
     * et l'on rend l'enregistré quand on ne peut pas (introduction, livre absent).
     */
    public fun unitTitle(bookId: String, chapterId: String, recorded: String): String {
        val book = esquisse(bookId) ?: return recorded
        val unit = book.chapters.firstOrNull { it.id == chapterId }?.takeIf { it.n > 0 } ?: return recorded
        return "${Registre.title(book.ontName(preferences.bookNaming), book.french, preferences.french)} ${unit.n}"
    }

    /** Tous les livres, dans l'ordre canonique des slots. */
    public fun tousLesLivres(): kotlin.collections.List<BookOutline> =
        corpora.sortedBy { it.order }
            .flatMap { c -> c.modes.sortedBy { it.order }.flatMap { it.books } }

    // ── L'état du corpus ────────────────────────────────────────────────

    /**
     * Ce que l'onglet Vous affiche du corpus.
     *
     * Calculé depuis l'arborescence déjà chargée, et non lu d'un fichier de
     * rapport : `dist/manifest.json` existe, mais c'est un rapport de **build**
     * — il dit ce que le pipeline a produit, pas ce que cette app porte. Les
     * deux coïncident aujourd'hui et n'ont aucune raison de le rester quand
     * l'app téléchargera ses mises à jour de corpus.
     */
    public val slotsTotal: Int
        get() = corpora.sumOf { c -> c.modes.sumOf { it.books.size } }

    public val slotsRediges: Int
        get() = corpora.sumOf { c -> c.modes.sumOf { m -> m.books.count { !it.empty } } }

    public val versets: Int
        get() = corpora.sumOf { c -> c.modes.sumOf { m -> m.books.sumOf { it.verseCount } } }

    // ── Récents (iOS #608) ──────────────────────────────────────────────

    /** La dernière position retenue : Récents fait suivre sa carte active. */
    public var derniereLue: ReadingPosition? by mutableStateOf(positionRepository.position)
        private set

    internal fun noterLaLecture(position: ReadingPosition) {
        derniereLue = position
    }

    /** Les extraits des cartes de Récents, par unité — lus hors du fil principal, une fois. */
    private val unitesLues = mutableStateMapOf<String, Chapter?>()
    private val unitesEnCours = mutableSetOf<String>()

    /** L'unité d'une carte, lue hors du fil principal — `null` tant qu'elle n'est pas lue. */
    public fun unite(bookId: String, chapterId: String): Chapter? {
        if (!unitesLues.containsKey(chapterId)) {
            extrait(bookId, chapterId, null)
            return null
        }
        return unitesLues[chapterId]
    }

    /**
     * L'extrait d'une carte : le verset de l'onglet, ou le premier de l'unité,
     * en texte nu. `null` tant que l'unité n'est pas lue — l'écran se recompose
     * quand elle arrive.
     */
    public fun extrait(bookId: String, chapterId: String, verse: Int?): String? {
        if (!unitesLues.containsKey(chapterId)) {
            if (unitesEnCours.add(chapterId)) {
                viewModelScope.launch {
                    unitesLues[chapterId] = withContext(Dispatchers.IO) {
                        runCatching {
                            val livre = corpusRepository.book(bookId)
                            (listOfNotNull(livre.intro) + livre.chapters).firstOrNull { it.id == chapterId }
                        }.getOrNull()
                    }
                }
            }
            return null
        }
        val unite = unitesLues[chapterId] ?: return null
        val v = unite.verses.firstOrNull { it.n == verse } ?: unite.verses.firstOrNull()
        return v?.nodes?.plainText() ?: unite.title
    }
}

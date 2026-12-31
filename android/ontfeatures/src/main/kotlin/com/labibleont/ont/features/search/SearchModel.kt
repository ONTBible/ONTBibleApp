package com.labibleont.ont.features.search

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.labibleont.ont.kit.corpus.BookOutline
import com.labibleont.ont.kit.ports.CorpusRepository
import com.labibleont.ont.kit.ports.GlossaryRepository
import com.labibleont.ont.kit.ports.SearchIndex
import com.labibleont.ont.kit.search.HeadingVerses
import com.labibleont.ont.kit.search.SearchEngine
import com.labibleont.ont.kit.search.SearchHit
import com.labibleont.ont.kit.search.SearchKind
import com.labibleont.ont.kit.search.SearchScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * La recherche dans le corpus.
 *
 * ## Chargé à la première requête, pas au lancement
 *
 * `search.json` fait 640 Ko. Le décoder au démarrage retarderait l'ouverture
 * pour une fonction qu'on n'emploie pas à chaque session.
 *
 * ## Le délai avant de chercher n'est pas un confort
 *
 * Sans lui, taper « chesed » lance six balayages du corpus, dont cinq dont on
 * jette le résultat. À l'échelle actuelle chacun prend quelques millisecondes ;
 * à soixante-dix livres rédigés, ils se verront. Le poser maintenant coûte
 * quatre lignes, le poser plus tard demandera de comprendre pourquoi la saisie
 * saccade.
 */
public class SearchModel(
    private val index: SearchIndex,
    private val glossaire: GlossaryRepository,
    /** Pour les noms d'un livre et les versets qu'ouvrent les titres (iOS #608). */
    private val corpus: CorpusRepository? = null,
) : ViewModel() {

    public var requete: String by mutableStateOf("")
        private set

    public var portee: SearchScope by mutableStateOf(SearchScope.ALL)
        private set

    public var resultats: kotlin.collections.List<SearchHit> by mutableStateOf(emptyList())
        private set

    public var cherche: Boolean by mutableStateOf(false)
        private set

    private var lemmes: Set<String> = emptySet()
    private var enCours: Job? = null

    public fun saisir(texte: String) {
        requete = texte
        relancer()
    }

    public fun changerPortee(nouvelle: SearchScope) {
        portee = nouvelle
        relancer()
    }

    private fun relancer() {
        enCours?.cancel()
        val q = requete.trim()
        if (q.length < 2) {
            resultats = emptyList()
            cherche = false
            return
        }
        cherche = true
        enCours = viewModelScope.launch {
            delay(220)
            val trouves = withContext(Dispatchers.IO) {
                if (lemmes.isEmpty()) {
                    // Les lemmes rattrapent les passages où le terme ne paraît
                    // qu'en hébreu : taper « chesed » doit les trouver aussi.
                    lemmes = glossaire.entries().map { it.lemma }.toSet()
                }
                SearchEngine.search(q, index.records(), portee, lemmes)
            }
            resultats = trouves
            cherche = false
        }
    }

    // ── Ce qu'un résultat affiche et ouvre (iOS #608) ─────────────────────

    private val livres: Map<String, BookOutline> by lazy {
        corpus?.allBooks().orEmpty().associateBy { it.id }
    }

    /** Le livre d'un résultat : ses deux noms s'affichent comme dans la Bible. */
    public fun book(bookId: String): BookOutline? = livres[bookId]

    /** Par unité, les versets qu'ouvrent ses titres — voir [HeadingVerses]. */
    private val versetsOuverts = mutableStateMapOf<String, Map<String, Int>>()
    private val enChargement = mutableSetOf<String>()

    /**
     * **Le verset d'un résultat** — le sien, ou pour un titre de section le
     * premier verset qui le suit.
     *
     * L'unité se lit hors du fil principal, une fois ; tant qu'elle n'est pas
     * lue, le titre n'a pas de verset, et l'écran se recompose quand il arrive.
     */
    public fun verseOf(hit: SearchHit): Int? {
        hit.record.verse?.let { return it }
        if (hit.record.k != SearchKind.HEADING) return null
        val unite = hit.record.chapterId
        versetsOuverts[unite]?.let { return it[hit.record.t] }
        val source = corpus ?: return null
        if (enChargement.add(unite)) {
            viewModelScope.launch {
                val ouverts = withContext(Dispatchers.IO) {
                    runCatching {
                        val livre = source.book(hit.record.bookId)
                        (listOfNotNull(livre.intro) + livre.chapters).firstOrNull { it.id == unite }
                    }.getOrNull()?.let(HeadingVerses::openedBy).orEmpty()
                }
                versetsOuverts[unite] = ouverts
            }
        }
        return null
    }
}

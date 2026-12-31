package com.labibleont.ont.features

import com.labibleont.ont.features.chuqqot.ChuqqotModel
import com.labibleont.ont.features.reading.ReadingModel
import com.labibleont.ont.kit.corpus.Book
import com.labibleont.ont.kit.corpus.Chapter
import com.labibleont.ont.kit.corpus.ChapterKind
import com.labibleont.ont.kit.corpus.Chuqqah
import com.labibleont.ont.kit.corpus.Corpus
import com.labibleont.ont.kit.ports.ChuqqotRepository
import com.labibleont.ont.kit.reader.Arrivals
import com.labibleont.ont.kit.reader.ArrivalsRepository
import com.labibleont.ont.kit.ports.CorpusRepository
import com.labibleont.ont.kit.ports.HighlightRepository
import com.labibleont.ont.kit.ports.PositionRepository
import com.labibleont.ont.kit.ports.PreferencesRepository
import com.labibleont.ont.kit.reader.Highlight
import com.labibleont.ont.kit.reader.ReadingPosition
import com.labibleont.ont.kit.reader.ReadingPreferences
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Before
import org.junit.Test

/**
 * **Le signal du disque relit la liste, et ne touche pas à la page ouverte**
 * (iOS `corpusChanged()`).
 *
 * La composition fait oublier les dépôts, puis prévient les modèles. Sans ce
 * second geste, l'oubli ne se voit pas : un cache vidé ne change aucun état
 * observé. Et le signal ne doit pas aller plus loin que la liste — relire le
 * livre ouvert déplacerait le texte sous les yeux de quelqu'un qui lit.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class CorpusChangedTest {

    @Before
    fun mainDispatcher() {
        Dispatchers.setMain(UnconfinedTestDispatcher())
    }

    @After
    fun resetMainDispatcher() {
        Dispatchers.resetMain()
    }

    /** Le chargement passe par `Dispatchers.IO`, un vrai fil : on attend qu'il rende. */
    private fun waitUntil(condition: () -> Boolean) {
        val deadline = System.currentTimeMillis() + 5_000
        while (!condition()) {
            check(System.currentTimeMillis() < deadline) { "le modèle n'a pas relu à temps" }
            Thread.sleep(10)
        }
    }

    private class ChangingCorpus : CorpusRepository {
        @Volatile var title = "ancien"
        override fun corpora(): List<Corpus> = listOf(Corpus(id = "tanakh", title = title, order = 0, modes = emptyList()))
        override fun book(id: String): Book = Book(
            id = id, slot = 1, title = title, french = "", hebrew = null, corpusId = "tanakh",
            modeId = "torah", groupId = null,
            chapters = listOf(Chapter(id = "$id-1", bookId = id, kind = ChapterKind.CHAPTER, n = 1, title = title)),
            intro = null, empty = false,
        )
    }

    private object NoPreferences : PreferencesRepository {
        override var preferences: ReadingPreferences = ReadingPreferences()
    }

    private object NoHighlights : HighlightRepository {
        override fun all(): List<Highlight> = emptyList()
        override fun allForSync(): List<Highlight> = emptyList()
        override fun highlight(chapterId: String, verse: Int): Highlight? = null
        override fun save(highlight: Highlight) {}
        override fun remove(highlight: Highlight) {}
    }

    private object NoPosition : PositionRepository {
        override val position: ReadingPosition? = null
        override fun remember(position: ReadingPosition) {}
    }

    @Test
    fun `the reading model rereads the tree and keeps the open book`() {
        val corpus = ChangingCorpus()
        val model = ReadingModel(corpus, NoPreferences, NoHighlights, NoPosition)
        model.chargerLArborescence()
        waitUntil { model.corpora.isNotEmpty() }
        model.ouvrir("bereshit")
        waitUntil { model.livre != null && !model.chargement }
        val openBook = model.livre
        val openChapter = model.chapitre

        corpus.title = "neuf"
        model.chargerLArborescence()
        assertEquals("sans signal, l'arborescence ne se relit pas", "ancien", model.corpora.single().title)

        model.corpusChanged()
        waitUntil { model.corpora.single().title == "neuf" }
        assertSame("le livre ouvert ne bouge pas", openBook, model.livre)
        assertSame("l'unité ouverte ne bouge pas", openChapter, model.chapitre)
    }

    @Test
    fun `the chuqqot model rereads its repository and keeps the open one`() {
        var title = "ancienne"
        val repository = object : ChuqqotRepository {
            override fun chuqqot(): List<Chuqqah> = listOf(Chuqqah(id = "c", title = title, rank = 1, blocks = emptyList()))
        }
        val model = ChuqqotModel(repository)
        model.charger()
        waitUntil { model.chuqqot.isNotEmpty() }
        val open = model.chuqqot.single()
        model.ouverte = open

        title = "neuve"
        model.corpusChanged()
        waitUntil { model.chuqqot.single().title == "neuve" }
        assertSame("celle qui est ouverte reste ouverte", open, model.ouverte)
    }

    /**
     * Les lecteurs d'aujourd'hui n'ont aucune ḥuqqah : la toute première doit
     * porter sa pastille, donc un onglet vide compte comme un relevé (#1190).
     */
    @Test
    fun `the first chuqqah to arrive carries the badge, for a month`() {
        var published = emptyList<Chuqqah>()
        val repository = object : ChuqqotRepository {
            override fun chuqqot(): List<Chuqqah> = published
        }
        val memory = object : ArrivalsRepository {
            @Volatile var stored: Arrivals? = null
            override fun load() = stored
            override fun save(arrivals: Arrivals) { stored = arrivals }
        }
        var day = 0L
        val model = ChuqqotModel(repository, memory, now = { day * 86_400_000L })
        model.charger()
        waitUntil { memory.stored?.known?.containsKey("chuqqot") == true }

        published = listOf(Chuqqah(id = "une", title = "Une", rank = 1, blocks = emptyList()))
        day = 5
        model.corpusChanged()
        waitUntil { model.isNew("une") }

        day = 40
        model.corpusChanged()
        waitUntil { !model.isNew("une") }
    }
}

package com.labibleont.ont.features.reading

import androidx.compose.runtime.snapshots.Snapshot
import com.labibleont.ont.kit.corpus.Book
import com.labibleont.ont.kit.corpus.Chapter
import com.labibleont.ont.kit.corpus.ChapterKind
import com.labibleont.ont.kit.corpus.Corpus
import com.labibleont.ont.kit.ports.CorpusRepository
import com.labibleont.ont.kit.ports.HighlightRepository
import com.labibleont.ont.kit.ports.PositionRepository
import com.labibleont.ont.kit.ports.PreferencesRepository
import com.labibleont.ont.kit.reader.Highlight
import com.labibleont.ont.kit.reader.HighlightColor
import com.labibleont.ont.kit.reader.ReadingPosition
import com.labibleont.ont.kit.reader.ReadingPreferences
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant

/** Défaire un surlignage ou son retrait (#1102, iOS `ReadingModelTests`). */
class HighlightUndoTest {

    private class MemoryHighlights : HighlightRepository {
        val stored = mutableMapOf<Int, Highlight>()
        override fun all(): List<Highlight> = stored.values.toList()
        override fun allForSync(): List<Highlight> = all()
        override fun highlight(chapterId: String, verse: Int): Highlight? = stored[verse]
        override fun save(highlight: Highlight) { stored[highlight.verse] = highlight }
        override fun remove(highlight: Highlight) { stored.remove(highlight.verse) }
    }

    private object NoCorpus : CorpusRepository {
        override fun corpora(): List<Corpus> = emptyList()
        override fun book(id: String): Book = error("jamais ouvert ici")
    }

    private object NoPreferences : PreferencesRepository {
        override var preferences: ReadingPreferences = ReadingPreferences()
    }

    private object NoPosition : PositionRepository {
        override val position: ReadingPosition? = null
        override fun remember(position: ReadingPosition) {}
    }

    private val highlights = MemoryHighlights()
    private val model = ReadingModel(NoCorpus, NoPreferences, highlights, NoPosition).apply {
        aller(Chapter(id = "bereshit-18", bookId = "bereshit", kind = ChapterKind.CHAPTER, n = 18, title = "18"))
    }

    private fun apply(color: HighlightColor, vararg verses: Int): HighlightChange? {
        verses.forEach(model::basculer)
        return model.surligner(color)
    }

    private fun erase(verse: Int): HighlightChange? {
        model.basculer(verse)
        return model.effacerLesMarques()
    }

    /**
     * L'écran ne se redessine que pour un état lu en composant sa page : un
     * surlignage lu sans rien observer gardait sa couleur après « Annuler ».
     */
    @Test
    fun `a page that reads a highlight sees the undo`() {
        val change = apply(HighlightColor.GOLD, 18)!!
        val read = mutableSetOf<Any>()
        Snapshot.observe(readObserver = { read += it }) { model.surlignage(18) }
        val written = mutableSetOf<Any>()
        Snapshot.observe(writeObserver = { written += it }) { model.undo(change) }
        assertTrue("rien de ce que la page a lu n'a changé", read.any { it in written })
    }

    @Test
    fun `undoing a new highlight removes it`() {
        val change = apply(HighlightColor.GOLD, 18, 19)!!
        assertFalse(change.isRemoval)
        assertTrue(model.selection.isEmpty())
        model.undo(change)
        assertTrue(highlights.stored.isEmpty())
    }

    @Test
    fun `undoing the eraser gives back the colour and the note, dated after the removal`() {
        val old = Instant.parse("2026-01-01T00:00:00Z")
        highlights.save(Highlight("h", "bereshit", "bereshit-18", 19, HighlightColor.SKY, note = "tsedaqah umishpat", updatedAt = old))
        val change = erase(19)!!
        assertTrue(change.isRemoval)
        val removedAt = Instant.now()
        model.undo(change)
        val restored = highlights.stored.getValue(19)
        assertEquals("tsedaqah umishpat", restored.note)
        assertEquals(HighlightColor.SKY, restored.color)
        assertFalse("sinon la synchronisation garderait le retrait", restored.updatedAt.isBefore(removedAt))
    }

    @Test
    fun `undoing a change of colour gives back the former one`() {
        apply(HighlightColor.GOLD, 19)
        val change = apply(HighlightColor.SKY, 19)!!
        assertFalse(change.isRemoval)
        model.undo(change)
        assertEquals(HighlightColor.GOLD, highlights.stored.getValue(19).color)
    }

    @Test
    fun `undo leaves a verse touched since`() {
        val change = apply(HighlightColor.GOLD, 19)!!
        highlights.save(highlights.stored.getValue(19).copy(note = "écrite après"))
        model.undo(change)
        assertEquals("écrite après", highlights.stored.getValue(19).note)
    }

    @Test
    fun `a gesture without effect is not confirmed`() {
        assertNull(erase(19))
    }
}

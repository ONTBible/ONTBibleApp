package com.labibleont.ont.kit

import com.labibleont.ont.kit.corpus.Block
import com.labibleont.ont.kit.corpus.Chapter
import com.labibleont.ont.kit.corpus.ChapterKind
import com.labibleont.ont.kit.corpus.Inline
import com.labibleont.ont.kit.corpus.Verse
import com.labibleont.ont.kit.corpus.continuousReadingBlocks
import com.labibleont.ont.kit.ports.SourcesRepository
import com.labibleont.ont.kit.sources.BookSources
import com.labibleont.ont.kit.sources.SourceLanguage
import com.labibleont.ont.kit.sources.SourceUnit
import com.labibleont.ont.kit.sources.SourceVerse
import com.labibleont.ont.kit.sources.Witness
import com.labibleont.ont.kit.sources.positionOf
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** La couche des langues sources, côté domaine (iOS `Temoins.swift`, `SourcesRepository`). */
class SourcesTest {

    private fun verset(n: Int, texte: String) = Verse(n, listOf(Inline.Text(texte)))

    /**
     * Une unité à deux chapitres reçus : la numérotation repart à 1 après le
     * titre, comme *Bereshit* 7.
     */
    private val unite = Chapter(
        id = "bereshit-7",
        bookId = "bereshit",
        kind = ChapterKind.CHAPTER,
        n = 7,
        title = "Noaḥ",
        blocks = listOf(
            Block.Verses(listOf(verset(1, "premier un"), verset(2, "premier deux"))),
            Block.Heading(2, listOf(Inline.Text("Chapitre suivant"))),
            Block.Verses(listOf(verset(1, "second un"))),
            Block.Verses(listOf(verset(2, "second deux"))),
        ),
    )

    @Test
    fun laPositionTraverseLesBlocsEtNeSeFieJamaisAuNumero() {
        val secondUn = unite.verses[2]
        assertEquals(1, secondUn.n)
        assertEquals(2, unite.positionOf(secondUn)?.position)
        assertEquals(0, unite.positionOf(unite.verses[0])?.position)
        assertEquals(3, unite.positionOf(unite.verses[3])?.position)
        assertEquals("bereshit", unite.positionOf(secondUn)?.book)
        assertEquals("bereshit-7", unite.positionOf(secondUn)?.unit)
    }

    @Test
    fun laProseContinueRendLaMemePosition() {
        // Les blocs réunis portent les mêmes versets : la position se lit
        // toujours dans l'unité, jamais dans la réunion.
        val reunis = unite.blocks.continuousReadingBlocks().filterIsInstance<Block.Verses>().flatMap { it.verses }
        assertEquals(listOf(0, 1, 2, 3), reunis.map { unite.positionOf(it)?.position })
    }

    @Test
    fun unVersetEtrangerNaPasDePosition() {
        assertNull(unite.positionOf(verset(1, "ailleurs")))
    }

    @Test
    fun leSensDeLEcritureEstUneProprieteDeLaLangue() {
        assertTrue(SourceLanguage("he").rightToLeft)
        assertTrue(SourceLanguage("arc").rightToLeft)
        // Le guèze s'écrit de gauche à droite, comme le grec et le latin.
        assertFalse(SourceLanguage("gez").rightToLeft)
        assertFalse(SourceLanguage("grc").rightToLeft)
    }

    @Test
    fun aucunTemoinNeSeConfondPasAvecUneListe() {
        assertEquals(emptyList<Witness>(), BookSources.None(null).availableWitnesses)
    }

    @Test
    fun leVersetDUnTemoinSeDemandeParLeRang() {
        val wlc = Witness("he-wlc", "WLC", SourceLanguage("he"), "crédit")
        val depot = object : SourcesRepository {
            override fun witnessesInUse() = emptyList<Witness>()
            override fun sources(book: String) = BookSources.Witnesses(
                listOf(wlc, Witness("grc-x", "absent", SourceLanguage("grc"), "crédit")),
            )
            override fun unit(book: String, witness: String, unit: String): SourceUnit? =
                if (witness == "he-wlc") {
                    SourceUnit(wlc, unit, listOf(SourceVerse(0, 1, "א"), SourceVerse(1, 1, "ב")))
                } else {
                    null
                }
        }
        // Le témoin annoncé sans fichier est omis, jamais rendu vide.
        val ligne = depot.verse("bereshit", "bereshit-7", 1).single()
        assertEquals("ב", ligne.verse.text)
        assertEquals("he-wlc#1", ligne.id)
        assertTrue(depot.verse("bereshit", "bereshit-7", 2).isEmpty())
    }
}

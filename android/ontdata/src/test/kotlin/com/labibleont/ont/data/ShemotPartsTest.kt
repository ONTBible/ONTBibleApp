package com.labibleont.ont.data

import com.labibleont.ont.data.bundle.ShemotShelf
import com.labibleont.ont.data.remote.CorpusUpdater
import com.labibleont.ont.kit.corpus.Block
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Les fiches de Shem en index et en parts — le pendant de `ShemotPartsTests`
 * d'iOS (#903). Les noms sont **fictifs**.
 */
class ShemotPartsTest {

    /** Une source en mémoire, qui compte ce qu'on lui demande. */
    private class Source(val fichiers: MutableMap<String, String>) {
        val demandes = mutableListOf<String>()
        val etagere = ShemotShelf { chemin -> demandes += chemin; fichiers[chemin] }
    }

    private fun corps(texte: String) =
        """[{"t":"para","nodes":[{"t":"text","v":"$texte"}]}]"""

    private val index = """{"schema":1,"entries":[
        {"lemma":"alpha","title":"Alpha","part":"a"},
        {"lemma":"beta","title":"Beta","part":"b"},
        {"lemma":"vide","title":"Vide","part":"b"},
        {"lemma":"evade","title":"Évadé","part":"../a"}
    ]}"""
    private val partA = """{"schema":1,"definitions":{"alpha":${corps("de la part a")},"evade":${corps("hors du dossier")}}}"""
    private val partB = """{"schema":1,"definitions":{"beta":${corps("de la part b")},"vide":[]}}"""
    private val entier = """{"schema":1,"entries":[
        {"lemma":"alpha","title":"Alpha entier","definition":${corps("du fichier entier")}}
    ]}"""

    private fun texte(blocs: List<Block>?): String? =
        (blocs?.firstOrNull() as? Block.Paragraph)?.nodes?.toString()

    @Test
    fun `l index l emporte sur le fichier entier`() {
        val s = Source(mutableMapOf(ShemotShelf.INDEX to index, "shemot/a.json" to partA, ShemotShelf.ENTIER to entier))

        assertEquals(listOf("Alpha", "Beta", "Vide", "Évadé"), s.etagere.entrees()?.map { it.title })
        assertTrue(texte(s.etagere.definition("alpha"))!!.contains("de la part a"))
        assertFalse("le fichier entier a été lu", ShemotShelf.ENTIER in s.demandes)
    }

    @Test
    fun `une part ne se lit qu a l ouverture et une seule fois`() {
        val s = Source(mutableMapOf(ShemotShelf.INDEX to index, "shemot/a.json" to partA, "shemot/b.json" to partB))

        s.etagere.entrees()
        assertEquals(listOf(ShemotShelf.INDEX), s.demandes)

        s.etagere.definition("beta")
        s.etagere.definition("vide")
        assertEquals(listOf(ShemotShelf.INDEX, "shemot/b.json"), s.demandes)
    }

    @Test
    fun `sans index le fichier entier est lu comme avant`() {
        val s = Source(mutableMapOf(ShemotShelf.ENTIER to entier))

        assertEquals(listOf("Alpha entier"), s.etagere.entrees()?.map { it.title })
        assertTrue(texte(s.etagere.definition("alpha"))!!.contains("du fichier entier"))
    }

    @Test
    fun `une fiche a ecrire et une fiche illisible ne se confondent pas`() {
        val s = Source(mutableMapOf(ShemotShelf.INDEX to index, "shemot/b.json" to partB))

        assertEquals(emptyList<Block>(), s.etagere.definition("vide"))
        // La part `a` manque : le corps d'`alpha` ne peut pas être lu.
        assertNull(s.etagere.definition("alpha"))
        assertNull(s.etagere.definition("inconnu"))
    }

    @Test
    fun `une cle de part qui sortirait du dossier est ecartee`() {
        val s = Source(mutableMapOf(ShemotShelf.INDEX to index, "shemot/a.json" to partA))

        assertNull(s.etagere.definition("evade"))
        assertFalse(s.demandes.any { ".." in it })
        assertFalse(ShemotShelf.cleDePartSure("a/b"))
        assertFalse(ShemotShelf.cleDePartSure(""))
        assertTrue(ShemotShelf.cleDePartSure("_"))
    }

    @Test
    fun `une part absente n est pas retenue et se lit quand elle arrive`() {
        val s = Source(mutableMapOf(ShemotShelf.INDEX to index))

        assertNull(s.etagere.definition("alpha"))
        s.fichiers["shemot/a.json"] = partA
        assertNotNull(s.etagere.definition("alpha"))
    }

    // ── Le manifeste publié ────────────────────────────────────────────────

    private val json = Json { ignoreUnknownKeys = true }

    private fun entree(nom: String) = """{"chemin":"$nom","empreinte":"e-$nom","octets":1}"""

    private val avecLaCarte = """{"schema":2,"genere":"2026-12-24T10:00:00Z",
        "fichiers":{"shemot":${entree("shemot.json")},"plan":${entree("corpus.json")}},
        "shemot":{"index":${entree("shemot/index.json")},"parts":{"a":${entree("shemot/a.json")},"../x":${entree("x")}}}}"""

    @Test
    fun `avec la carte les parts remplacent le fichier entier`() {
        val m = json.decodeFromString<CorpusUpdater.Manifeste>(avecLaCarte)
        val locaux = m.tout.map { it.first }

        assertTrue(ShemotShelf.INDEX in locaux)
        assertTrue("shemot/a.json" in locaux)
        assertFalse("le fichier entier est encore pris", ShemotShelf.ENTIER in locaux)
        assertFalse("une clé de part hors du dossier est passée", locaux.any { ".." in it || it == "x" })
        assertTrue("corpus.json" in locaux)
    }

    @Test
    fun `un manifeste d avant la carte prend le fichier entier`() {
        val m = json.decodeFromString<CorpusUpdater.Manifeste>(
            """{"schema":2,"genere":"2026-12-24T10:00:00Z","fichiers":{"shemot":${entree("shemot.json")}}}""",
        )
        assertEquals(listOf(ShemotShelf.ENTIER), m.tout.map { it.first })
    }

    @Test
    fun `le fichier entier ne part qu une fois l index pose`() {
        val m = json.decodeFromString<CorpusUpdater.Manifeste>(avecLaCarte)
        val ancien = mapOf(ShemotShelf.ENTIER to "e-ancien")

        assertFalse("retiré alors que l'index n'est pas posé", m.entierDesShemotPerime(ancien))
        assertFalse(
            "retiré sur un index d'une autre publication",
            m.entierDesShemotPerime(ancien + (ShemotShelf.INDEX to "e-autre")),
        )
        assertTrue(m.entierDesShemotPerime(ancien + (ShemotShelf.INDEX to "e-shemot/index.json")))
        assertFalse(m.entierDesShemotPerime(mapOf(ShemotShelf.INDEX to "e-shemot/index.json")))
    }
}

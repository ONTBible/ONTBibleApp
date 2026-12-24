package com.labibleont.ont.data

import com.labibleont.ont.data.bundle.ShemotLanguage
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
    private class Source(val fichiers: MutableMap<String, String>, langue: String? = null) {
        val demandes = mutableListOf<String>()
        val existences = mutableListOf<String>()
        val etagere = ShemotShelf(
            lire = { chemin -> demandes += chemin; fichiers[chemin] },
            existe = { chemin -> existences += chemin; chemin in fichiers },
            langue = langue,
        )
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

    // ── Les fiches traduites (iOS #911) ────────────────────────────────────

    private val indexAnglais = """{"schema":1,"titles":{"alpha":"Alpha (en)","beta":"Beta (en)"}}"""
    private val partAAnglaise = """{"schema":1,"definitions":{"alpha":${corps("in English")}}}"""

    private fun sourceAnglaise(vararg enPlus: Pair<String, String>) = Source(
        mutableMapOf(
            ShemotShelf.INDEX to index, "shemot/a.json" to partA, "shemot/b.json" to partB,
            "shemot/en/index.json" to indexAnglais,
        ).apply { putAll(enPlus) },
        langue = "en",
    )

    @Test
    fun `une fiche passe a la langue quand sa part traduite est la`() {
        val s = sourceAnglaise("shemot/en/a.json" to partAAnglaise)

        val titres = s.etagere.entrees()!!.associate { it.lemma to it.title }
        assertEquals("Alpha (en)", titres["alpha"])
        assertTrue(texte(s.etagere.definition("alpha"))!!.contains("in English"))
    }

    @Test
    fun `sans sa part traduite une fiche reste entierement francaise`() {
        // L'index anglais traduit `beta`, mais le paquet n'a pas gardé `en/b.json`.
        val s = sourceAnglaise("shemot/en/a.json" to partAAnglaise)

        val titres = s.etagere.entrees()!!.associate { it.lemma to it.title }
        assertEquals("titre traduit sur un corps français", "Beta", titres["beta"])
        assertTrue(texte(s.etagere.definition("beta"))!!.contains("de la part b"))
    }

    @Test
    fun `la presence d une part traduite se demande une fois`() {
        val s = sourceAnglaise("shemot/en/a.json" to partAAnglaise)

        s.etagere.entrees()
        s.etagere.entrees()
        s.etagere.definition("alpha")
        assertEquals(listOf("shemot/en/a.json", "shemot/en/b.json"), s.existences.sorted())
    }

    @Test
    fun `en francais aucune traduction n est lue`() {
        val s = Source(
            mutableMapOf(ShemotShelf.INDEX to index, "shemot/a.json" to partA, "shemot/en/index.json" to indexAnglais),
        )

        assertEquals("Alpha", s.etagere.entrees()!!.first { it.lemma == "alpha" }.title)
        assertFalse(s.demandes.any { it.startsWith("shemot/en/") })
    }

    @Test
    fun `une langue qui sortirait du dossier est ignoree`() {
        assertNull(ShemotShelf(lire = { null }, langue = "../en").langue)
        assertFalse(ShemotShelf.langueSure("en/x"))
        assertTrue(ShemotShelf.langueSure("zh-Hans"))
    }

    @Test
    fun `la langue des fiches est celle de l interface`() {
        assertNull(ShemotLanguage.codeDuVault("fr"))
        assertEquals("en", ShemotLanguage.codeDuVault("en"))
        assertEquals("zh-Hans", ShemotLanguage.codeDuVault("zh-Hans"))
        assertEquals("he", ShemotLanguage.codeDuVault("he"))
    }

    @Test
    fun `seule la langue courante se telecharge`() {
        val m = json.decodeFromString<CorpusUpdater.Manifeste>(
            """{"schema":2,"genere":"2026-12-24T10:00:00Z",
            "shemot":{"index":${entree("shemot/index.json")},"parts":{},
              "languages":{
                "en":{"index":${entree("en-index")},"parts":{"a":${entree("en-a")},"../x":${entree("x")}}},
                "de":{"index":${entree("de-index")},"parts":{"a":${entree("de-a")}}}
              }}}""",
        )
        val locaux = m.toutPour(listOf("en")).map { it.first }

        assertTrue("shemot/en/index.json" in locaux)
        assertTrue("shemot/en/a.json" in locaux)
        assertFalse("une autre langue se télécharge", locaux.any { it.startsWith("shemot/de/") })
        assertFalse(locaux.any { ".." in it })
        assertFalse("le français seul prend une traduction", m.tout.any { it.first.startsWith("shemot/en/") })
    }
}

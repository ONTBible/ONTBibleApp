package com.labibleont.ont.data

import com.labibleont.ont.data.bundle.SourcesShelf
import com.labibleont.ont.kit.sources.AbsenceCause
import com.labibleont.ont.kit.sources.BookSources
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Le décodage du manifeste des sources, sur un manifeste **écrit ici**.
 *
 * Ces épreuves désignaient des livres du corpus, et le vault les complète un à
 * un : chazon-barukh a reçu son syriaque le 24 décembre 2026, et l'épreuve de
 * la cause accentuée a rougi sur les deux plateformes sans que rien ne soit
 * cassé. Ce qu'elles gardent est une règle de décodage ; un manifeste écrit
 * dans le test la garde sans dépendre de l'état du vault.
 *
 * Le livre 36 (décision du 24 décembre 2026) porte pour la première fois
 * **des témoins et une phrase de transmission** à la fois : son hébreu est
 * perdu, son grec est montré, et la phrase reste au-dessus.
 */
class SourcesManifestDecodingTest {

    private val manifest = """
        {
          "schema": 1,
          "temoins": {
            "grc-tischendorf": {"nom": "Tischendorf 1866", "langue": "grc", "attribution": "OCP"}
          },
          "livres": {
            "livre-perdu": {
              "transmission": "Aucun manuscrit antique ne le porte.",
              "cause": "témoin"
            },
            "livre-pas-libre": {
              "transmission": "Aucune édition n'est librement réutilisable.",
              "cause": "fichier"
            },
            "livre-en-vis-a-vis": {
              "temoins": {
                "grc-tischendorf": {"chemin": "sources/grc-tischendorf/livre-en-vis-a-vis.json", "octets": 1, "sha256": "x"}
              },
              "transmission": "Son hébreu est perdu ; il ne survit qu'en grec.",
              "cause": "témoin"
            }
          }
        }
    """.trimIndent()

    private val greekUnit = """
        {
          "temoin": "grc-tischendorf",
          "unites": {
            "u1": [
              {"n": 1, "t": "καὶ εἶπεν", "mots": [{"t": "καὶ"}, {"t": "εἶπεν"}], "bloc": "12"},
              {"n": 2, "t": ""},
              {"n": 3, "t": "", "bloc": "13"},
              {"n": 4, "t": "ἐγένετο"}
            ]
          }
        }
    """.trimIndent()

    // Décomposé : « é » en deux points de code. Un fichier écrit sur macOS peut
    // arriver ainsi, et la cause doit tomber sur le même cas.
    private val decomposedManifest = manifest.replace("\"témoin\"", "\"te\u0301moin\"")

    private fun shelf(text: String = manifest) = SourcesShelf { path ->
        when (path) {
            SourcesShelf.MANIFEST -> text
            "sources/grc-tischendorf/livre-en-vis-a-vis.json" -> greekUnit
            else -> null
        }
    }

    @Test
    fun `la cause accentuee du manifeste tombe sur le bon cas`() {
        val sources = shelf().sources("livre-perdu") as BookSources.None
        assertEquals(AbsenceCause.TextLost, sources.transmission?.cause)
        assertEquals(AbsenceCause.NoReusableEdition, (shelf().sources("livre-pas-libre") as BookSources.None).transmission?.cause)
    }

    @Test
    fun `la cause decomposee tombe sur le meme cas`() {
        val sources = shelf(decomposedManifest).sources("livre-perdu") as BookSources.None
        assertEquals(AbsenceCause.TextLost, sources.transmission?.cause)
    }

    @Test
    fun `un livre peut porter ses temoins et sa phrase a la fois`() {
        val sources = shelf().sources("livre-en-vis-a-vis")
        assertTrue("le livre a un témoin : $sources", sources is BookSources.Witnesses)
        assertEquals(listOf("grc-tischendorf"), sources!!.availableWitnesses.map { it.key })
        val note = sources.transmissionNote
        assertEquals("Son hébreu est perdu ; il ne survit qu'en grec.", note?.explanation)
        assertEquals(AbsenceCause.TextLost, note?.cause)
    }

    @Test
    fun `la phrase se lit de la meme facon avec ou sans temoin`() {
        assertEquals(
            "Aucun manuscrit antique ne le porte.",
            shelf().sources("livre-perdu")?.transmissionNote?.explanation,
        )
        assertNull(shelf().sources("livre-absent-du-manifeste")?.transmissionNote)
    }

    @Test
    fun `le chapitre du grec suit chaque verset`() {
        val verses = checkNotNull(shelf().unit("livre-en-vis-a-vis", "grc-tischendorf", "u1")).verses
        assertEquals(listOf("12", null, "13", null), verses.map { it.block })
    }

    @Test
    fun `un verset sans vis-a-vis garde son rang`() {
        val verses = checkNotNull(shelf().unit("livre-en-vis-a-vis", "grc-tischendorf", "u1")).verses
        assertEquals(listOf(0, 1, 2, 3), verses.map { it.rank })
        assertEquals(listOf(1, 2, 3, 4), verses.map { it.number })
        assertFalse(verses[0].hasNoCounterpart)
        assertTrue("le verset 2 n'a rien en face", verses[1].hasNoCounterpart)
        // Un bloc sans texte reste un vis-à-vis : la règle d'iOS (#1008).
        assertFalse("le verset 3 a un bloc en face", verses[2].hasNoCounterpart)
        assertFalse(verses[3].hasNoCounterpart)
    }
}

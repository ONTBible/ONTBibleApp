package com.labibleont.ont.features.lexicon

import com.labibleont.ont.kit.corpus.ShemEntry
import com.labibleont.ont.kit.glossary.GlossaryEntry
import org.junit.Assert.assertEquals
import org.junit.Test

/** Les segments du lexique : leur ordre, et ce que chacun laisse passer. */
class LexiconScopeTest {

    private fun terme(lemme: String, balise: Boolean, titre: String = lemme) = GlossaryEntry(
        lemma = lemme, title = titre, tagged = balise, forms = emptyList(), hebrew = null,
        rendering = null, definition = null, taggingNote = null, firstUse = null, sourceSection = null, count = 0,
        bodyCount = 0, glossCount = 0,
    )

    private val entrees = listOf(terme("chesed", true), terme("bara", false), terme("elohim", true, "Élohîm"))
    private val noms = listOf(ShemEntry("mikhael", "Mikhaʾel"), ShemEntry("naamah", "Na'amah"))

    @Test
    fun `l'ordre est celui de Gloire, Tout d'abord`() {
        assertEquals(
            listOf(LexiconScope.ALL, LexiconScope.TAGGED, LexiconScope.FIXED, LexiconScope.SHEMOT),
            LexiconScope.entries.toList(),
        )
    }

    @Test
    fun `chaque segment de termes garde sa part du glossaire`() {
        assertEquals(listOf("chesed", "elohim"), filtrerLesTermes(entrees, LexiconScope.TAGGED, "").map { it.lemma })
        assertEquals(listOf("bara"), filtrerLesTermes(entrees, LexiconScope.FIXED, "").map { it.lemma })
        assertEquals(3, filtrerLesTermes(entrees, LexiconScope.ALL, "").size)
        assertEquals(0, filtrerLesTermes(entrees, LexiconScope.SHEMOT, "").size)
    }

    @Test
    fun `la recherche se replie dans le segment choisi`() {
        assertEquals(listOf("elohim"), filtrerLesTermes(entrees, LexiconScope.ALL, "elohim").map { it.lemma })
        assertEquals(0, filtrerLesTermes(entrees, LexiconScope.FIXED, "elohim").size)
    }

    @Test
    fun `les noms se cherchent sans demi-anneau ni casse`() {
        assertEquals(listOf("mikhael"), filtrerLesNoms(noms, "mikhael").map { it.lemma })
        assertEquals(2, filtrerLesNoms(noms, "m").size)
    }

    @Test
    fun `Tout mele termes et noms, ranges par titre replie`() {
        val l = toutLeLexique(entrees, noms + ShemEntry("shaul", "Shaʾul"), "")
        assertEquals(
            listOf("bara", "chesed", "Élohîm", "Mikhaʾel", "Na'amah", "Shaʾul"),
            l.map { it.titre },
        )
    }

    // ʾ et ʿ sont des lettres pour Unicode (Lm) et ə n'est pas un e accentué :
    // un repli des seuls accents les rangerait tous trois après z. iOS l'a vu
    // dans son rail (#1022) ; ʿĀdāh doit se ranger sous A, Bəʾer avant Bina.
    @Test
    fun `demi-anneaux et schwa se rangent a leur lettre, pas apres z`() {
        val l = toutLeLexique(
            emptyList(),
            listOf(
                ShemEntry("zevulun", "Zəvulun"),
                ShemEntry("bina", "Bina"),
                ShemEntry("adah", "ʿĀdāh"),
                ShemEntry("beer", "Bəʾer"),
                ShemEntry("elohim", "ʾĔlōhīm"),
            ),
            "",
        )
        assertEquals(
            listOf("ʿĀdāh", "Bəʾer", "Bina", "ʾĔlōhīm", "Zəvulun"),
            l.map { it.titre },
        )
    }

    @Test
    fun `chercher un nom sous Tout le trouve`() {
        val l = toutLeLexique(entrees, noms + ShemEntry("shaul", "Shaʾul"), "shaul")
        assertEquals(listOf("shaul"), l.map { (it as EntreeDuLexique.Nom).nom.lemma })
    }
}

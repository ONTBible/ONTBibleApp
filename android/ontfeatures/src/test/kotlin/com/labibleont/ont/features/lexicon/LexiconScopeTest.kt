package com.labibleont.ont.features.lexicon

import com.labibleont.ont.kit.corpus.ShemEntry
import com.labibleont.ont.kit.glossary.GlossaryEntry
import com.labibleont.ont.kit.search.SearchEngine
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Les segments du lexique : leur ordre, et ce que chacun laisse passer. */
class LexiconScopeTest {

    private fun terme(lemme: String, balise: Boolean, titre: String = lemme, section: String? = null) = GlossaryEntry(
        lemma = lemme, title = titre, tagged = balise, forms = emptyList(), hebrew = null,
        rendering = null, definition = null, taggingNote = null, firstUse = null, sourceSection = section, count = 0,
        bodyCount = 0, glossCount = 0,
    )

    private fun List<LexiconRow>.lemmas() = map {
        when (it) {
            is LexiconRow.Term -> it.entry.lemma
            is LexiconRow.Name -> it.entry.lemma
            is LexiconRow.SourceWord -> it.entry.key
        }
    }

    private val entrees = listOf(terme("chesed", true), terme("bara", false, section = "3.2"), terme("elohim", true, "Élohîm"))
    private val noms = listOf(ShemEntry("mikhael", "Mikhaʾel"), ShemEntry("naamah", "Na'amah"))

    @Test
    fun `l'ordre est celui de Gloire, Tout d'abord`() {
        assertEquals(
            listOf(
                LexiconScope.ALL, LexiconScope.TAGGED, LexiconScope.FIXED,
                LexiconScope.VERBS, LexiconScope.WORDS, LexiconScope.SHEMOT,
            ),
            LexiconScope.entries.take(6),
        )
    }

    @Test
    fun `chaque segment de termes garde sa part du glossaire`() {
        assertEquals(listOf("chesed", "elohim"), LexiconIndex(entrees, noms).rows(LexiconScope.TAGGED, "").lemmas())
        assertEquals(listOf("bara"), LexiconIndex(entrees, noms).rows(LexiconScope.FIXED, "").lemmas())
        assertEquals(5, LexiconIndex(entrees, noms).rows(LexiconScope.ALL, "").size)
        assertTrue(LexiconIndex(entrees, noms).rows(LexiconScope.SHEMOT, "").all { it is LexiconRow.Name })
    }

    @Test
    fun `a common word without a section shows under All, never under Fixed vocabulary`() {
        val lexique = LexiconIndex(entrees + terme("bayit", false), noms)
        assertEquals(listOf("bara"), lexique.rows(LexiconScope.FIXED, "").lemmas())
        assertTrue(lexique.rows(LexiconScope.ALL, "").lemmas().contains("bayit"))
        assertTrue(lexique.rows(LexiconScope.ALL, "bayit").any { it.title == "bayit" })
    }

    @Test
    fun `only an untagged entry with its section is fixed vocabulary`() {
        assertTrue(terme("bara", false, section = "3.2").isFixedVocabulary)
        assertFalse(terme("bayit", false).isFixedVocabulary)
        assertFalse(terme("chesed", true, section = "2.5").isFixedVocabulary)
    }

    @Test
    fun `the sheet and the row label fixed vocabulary by the same rule as the filter`() {
        val dir = File("src/main/kotlin/com/labibleont/ont/features/lexicon")
        for (name in listOf("TermSheet.kt", "LexiconTab.kt")) {
            val source = File(dir, name).readText()
            assertFalse(name, source.contains("!entree.tagged"))
            assertTrue(name, source.contains("entree.isFixedVocabulary"))
        }
    }

    @Test
    fun `la recherche se replie dans le segment choisi`() {
        assertEquals(listOf("elohim"), LexiconIndex(entrees, noms).rows(LexiconScope.ALL, "elohim").lemmas())
        assertEquals(0, LexiconIndex(entrees, noms).rows(LexiconScope.FIXED, "elohim").size)
    }

    @Test
    fun `les noms se cherchent sans demi-anneau ni casse`() {
        assertEquals(listOf("mikhael"), LexiconIndex(entrees, noms).rows(LexiconScope.SHEMOT, "mikhael").lemmas())
        assertEquals(2, LexiconIndex(entrees, noms).rows(LexiconScope.SHEMOT, "m").size)
    }

    @Test
    fun `Tout mele termes et noms, ranges par titre replie`() {
        val l = LexiconIndex(entrees, noms + ShemEntry("shaul", "Shaʾul")).rows(LexiconScope.ALL, "")
        assertEquals(
            listOf("bara", "chesed", "Élohîm", "Mikhaʾel", "Na'amah", "Shaʾul"),
            l.map { it.title },
        )
    }

    // ʾ et ʿ sont des lettres pour Unicode (Lm) et ə n'est pas un e accentué :
    // un repli des seuls accents les rangerait tous trois après z. iOS l'a vu
    // dans son rail (#1022) ; ʿĀdāh doit se ranger sous A, Bəʾer avant Bina.
    @Test
    fun `demi-anneaux et schwa se rangent a leur lettre, pas apres z`() {
        val l = LexiconIndex(
            emptyList(),
            listOf(
                ShemEntry("zevulun", "Zəvulun"),
                ShemEntry("bina", "Bina"),
                ShemEntry("adah", "ʿĀdāh"),
                ShemEntry("beer", "Bəʾer"),
                ShemEntry("elohim", "ʾĔlōhīm"),
            ),
        ).rows(LexiconScope.ALL, "")
        assertEquals(
            listOf("ʿĀdāh", "Bəʾer", "Bina", "ʾĔlōhīm", "Zəvulun"),
            l.map { it.title },
        )
    }

    @Test
    fun `chercher un nom sous Tout le trouve`() {
        val l = LexiconIndex(entrees, noms + ShemEntry("shaul", "Shaʾul")).rows(LexiconScope.ALL, "shaul")
        assertEquals(listOf("shaul"), l.lemmas())
    }

    // L'algorithme d'avant l'index, recopié tel quel : il repliait à chaque
    // comparaison, mais son ordre fait foi.
    private fun previousAll(terms: List<GlossaryEntry>, names: List<ShemEntry>): List<String> =
        (terms.map { it.title } + names.map { it.title }).sortedWith(
            compareBy<String> { cleDeTri(it).let { c -> if (c.firstOrNull()?.isLetter() == true) 0 else 1 } }
                .thenBy { cleDeTri(it) },
        )

    @Test
    fun `the index sorts All exactly like the previous comparator`() {
        val heads = listOf("ʿĀ", "ʾĔ", "Bə", "Ch", "É", "a", "Z", "3", "'", "Ḥ", "Sh", "ō")
        val terms = (0 until 1200).map { i -> terme("t$i", i % 3 == 0, heads[i % heads.size] + "dam" + (i * 7919 % 1000)) }
        val names = (0 until 800).map { i -> ShemEntry("n$i", heads[(i * 5) % heads.size] + "el" + (i * 104729 % 1000)) }
        assertEquals(previousAll(terms, names), LexiconIndex(terms, names).rows(LexiconScope.ALL, "").map { it.title })
    }

    @Test
    fun `sorting by folded title computes each key once and keeps the order`() {
        val titles = listOf("Zohar", "Élohîm", "ʿĀdāh", "bara", "Bəʾer", "chesed")
        assertEquals(titles.sortedBy { cleDeTri(it) }, titles.sortedByFoldedTitle { it })
        assertEquals("elohim", SearchEngine.fold("Élohîm"))
    }

    /**
     * Le tri et la recherche ne replient plus dans un comparateur ni à chaque
     * recomposition (iOS, 25/12/26) : 1,7 s pour trier « Tout » sur iOS, et le
     * lexique grec (#1063) en double le nombre de fiches.
     */
    @Test
    fun `folding happens once per lexicon, never per comparison or recomposition`() {
        val dir = File("src/main/kotlin/com/labibleont/ont/features/lexicon")
        assertTrue("témoin : le dossier doit exister depuis ${File(".").absolutePath}", dir.isDirectory)
        val scope = File(dir, "LexiconScope.kt").readText()
        val model = File(dir, "LexiconModel.kt").readText()
        for (text in listOf(scope, model)) {
            assertFalse(Regex("""sortedBy \{ cleDeTri""").containsMatchIn(text))
            assertFalse(Regex("""compareBy<\w+> \{ cleDeTri""").containsMatchIn(text))
        }
        assertFalse(Regex("""get\(\) = (filtrer|toutLe|index\.rows)""").containsMatchIn(model))
        // La liste, et les nombres de la feuille de filtre : chacun mis en cache.
        assertEquals(2, Regex("""by derivedStateOf \{""").findAll(model).count())
    }
}

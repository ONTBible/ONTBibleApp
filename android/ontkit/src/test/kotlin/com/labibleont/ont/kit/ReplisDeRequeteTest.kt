package com.labibleont.ont.kit

import com.labibleont.ont.kit.search.SearchEngine
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Une apostrophe tapée à la place d'un demi-anneau ne doit pas empêcher de trouver (iOS #791). */
class ReplisDeRequeteTest {

    @Test
    fun `l'apostrophe en tete d'un mot hebreu tombe`() {
        assertEquals("elohim", SearchEngine.foldQuery("'Ĕlohīm"))
        assertEquals("malakhi", SearchEngine.foldQuery("mal'akhi"))
    }

    @Test
    fun `les elisions francaises restent`() {
        assertEquals("l'arbre", SearchEngine.foldQuery("l'arbre"))
        assertEquals("aujourd'hui", SearchEngine.foldQuery("Aujourd’hui"))
        assertEquals("jusqu'au soir", SearchEngine.foldQuery("jusqu'au soir"))
    }

    @Test
    fun `une requete avec apostrophe trouve le mot au demi-anneau`() {
        assertNotNull(SearchEngine.rangeOfMatch("'elohim", "Et ʾĔlōhīm dit"))
    }

    @Test
    fun `le schwa vaut e, dans le texte comme dans la requete`() {
        // Depuis iOS #805, le tiret de liaison et le h après t tombent aussi.
        assertEquals("bereshit", SearchEngine.fold("bə-řéʾshīth"))
        assertNotNull(SearchEngine.rangeOfMatch("be-reshith", "Au commencement, bə-řéʾshīth"))
        assertEquals("bereshit", SearchEngine.foldQuery("Bə-řéʾshīth"))
        assertEquals("ketuvim", SearchEngine.fold("Kəthūvīm"))
    }

    // ## Le tiret entre deux lettres tombe, et « th » vaut « t » (iOS #805)

    @Test
    fun `le tiret entre deux lettres tombe, et th vaut t, des deux cotes`() {
        assertEquals(SearchEngine.foldQuery("peut-etre"), SearchEngine.fold("peut-être"))
        assertEquals("teologie", SearchEngine.fold("Théologie"))
        assertEquals("t", SearchEngine.fold("t-h"))
        // Ce sont les voisins d'origine du tiret qui décident.
        assertEquals("1-3", SearchEngine.fold("1-3"))
        assertEquals("a - b", SearchEngine.fold("a - b"))
        assertEquals("abc", SearchEngine.fold("a-b-c"))
    }

    @Test
    fun `les contractions sont idempotentes`() {
        // L'index publié est plié à l'ancienne ; `versDomaine` le replie par
        // `fold` à la lecture. Replier un index déjà contracté ne change rien.
        val ancien = "au be-reshith, la theologie"
        val relu = SearchEngine.fold(ancien)
        assertEquals(relu, SearchEngine.fold(relu))
        assertTrue(relu.contains(SearchEngine.foldQuery("bereshit")))
        assertTrue(relu.contains(SearchEngine.foldQuery("théologie")))
    }

    @Test
    fun `le surlignage couvre le th et le tiret entiers`() {
        val texte = "Au bə-řéʾshīth, il créa."
        val plage = SearchEngine.rangeOfMatch("bereshit", texte)
        assertNotNull(plage)
        assertEquals("bə-řéʾshīth", texte.substring(plage!!.first, plage.last + 1))
    }

    @Test
    fun `un fragment trouve le mot entier`() {
        assertNotNull(SearchEngine.rangeOfMatch("elo", "Et ʾĔlōhīm dit"))
    }
}

package com.labibleont.ont.kit

import com.labibleont.ont.kit.search.SearchEngine
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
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
        assertEquals("be-reshith", SearchEngine.fold("bə-řéʾshīth"))
        assertNotNull(SearchEngine.rangeOfMatch("be-reshith", "Au commencement, bə-řéʾshīth"))
        assertEquals("be-reshith", SearchEngine.foldQuery("Bə-řéʾshīth"))
    }

    @Test
    fun `un fragment trouve le mot entier`() {
        assertNotNull(SearchEngine.rangeOfMatch("elo", "Et ʾĔlōhīm dit"))
    }
}

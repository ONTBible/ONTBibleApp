package com.labibleont.ont.kit

import com.labibleont.ont.kit.search.SearchEngine
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Le pliage doit être **identique** à celui du pipeline.
 *
 * Sinon l'index et la requête ne se rencontrent jamais, et la recherche ne rend
 * rien sans que rien ne signale d'erreur — le pire des défauts, parce qu'il
 * ressemble à « ce mot n'est pas dans le corpus ».
 *
 * Les attentes ci-dessous ne sont pas devinées : elles ont été produites par
 * `ont::search::fold` et `ont::search::strip_hebrew` eux-mêmes, sur ces
 * entrées-là. Si le pipeline change son pliage, ces tests tombent — c'est
 * exactement ce qu'on veut, puisque l'index changerait aussi.
 */
class SearchEngineTest {

    @Test
    fun `le pliage latin suit celui du pipeline`() {
        assertEquals("elohim", SearchEngine.fold("Élohîm"))
        assertEquals("l'etre faconne", SearchEngine.fold("L'ÊTRE  façonné"))
        assertEquals("espaces multiples", SearchEngine.fold("  ESPACES   multiples  "))
    }

    @Test
    fun `l'apostrophe courbe devient droite`() {
        // Le vault écrit « chesed’s » avec l'apostrophe typographique, un
        // lecteur tape la droite. Sans cette normalisation, il ne trouve rien.
        // « ch » se contracte en « h » depuis #821 : c'est l'apostrophe que
        // l'épreuve garde, pas la graphie du mot.
        assertEquals("hesed's", SearchEngine.fold("chesed’s"))
        assertEquals("hesed's", SearchEngine.fold("chesedʼs"))
    }

    @Test
    fun `les demi-anneaux tombent, comme dans le pipeline`() {
        assertEquals("malakhi", SearchEngine.fold("Malʾakhi"))
        assertEquals("eden", SearchEngine.fold("ʿeden"))
        assertEquals("yaaqov", SearchEngine.fold("Yaʿaqov"))
        assertEquals("hanokh", SearchEngine.fold("Ḥanokh"))
        assertEquals("l'homme", SearchEngine.fold("l’homme"))
    }

    @Test
    fun `l'hebreu se denude de son niqqud`() {
        // C'est ce qui permet de taper au clavier hébreu ordinaire — sans
        // voyelles — et de rencontrer un texte intégralement vocalisé.
        assertEquals("חסד", SearchEngine.stripHebrew("חֶסֶד"))
        assertEquals("בראשית", SearchEngine.stripHebrew("בְּרֵאשִׁ֖ית"))
    }

    @Test
    fun `le maqaf disparait comme dans le pipeline`() {
        // Le maqaf joint deux mots sans espace, et le pipeline le retire sans
        // en poser un. On fait pareil : ce qui compte n'est pas que ce soit
        // joli, c'est que les deux côtés produisent la même chaîne.
        assertEquals("אלהיםיהוה", SearchEngine.stripHebrew("אֱלֹהִ֑ים־יְהוָה"))
    }

    @Test
    fun `on reconnait une saisie en hebreu`() {
        assertTrue(SearchEngine.isHebrew("חסד"))
        assertFalse(SearchEngine.isHebrew("chesed"))
    }

    /** La plage trouvée se reporte sur le texte d'origine (iOS `rangeOfMatchInTheOriginal`, #677). */
    @Test
    fun `la plage trouvee se reporte sur le texte d'origine`() {
        val texte = "le livre de Malʾakhi, puis Ḥanokh"
        fun lu(r: IntRange?) = r?.let { texte.substring(it.first, it.last + 1) }
        assertEquals("Malʾakhi", lu(SearchEngine.rangeOfMatch("malakhi", texte)))
        assertEquals("Ḥanokh", lu(SearchEngine.rangeOfMatch("HANOKH", texte)))
        assertEquals("de Malʾakhi", lu(SearchEngine.rangeOfMatch("de malakhi", texte)))
        assertEquals(null, SearchEngine.rangeOfMatch("absent", texte))
    }

    /** Ranger n'est pas trouver : « ch » ne se contracte pas pour l'ordre (#821). */
    @Test
    fun `le repli de tri garde ch et plie le schwa`() {
        assertEquals("chesed", SearchEngine.foldForSorting("chesed"))
        assertTrue(SearchEngine.foldForSorting("chesed") < SearchEngine.foldForSorting("Élohîm"))
        assertTrue(SearchEngine.foldForSorting("bəhémāh") < SearchEngine.foldForSorting("boqèř"))
    }

    /** L'index du pipeline garde ς ; la lecture le contracte, et la requête aussi (#1063, iOS #1088). */
    @Test
    fun `the final sigma is a sigma, in the query as in the index read`() {
        // `versDomaine` replie l'index publié par `fold` à la lecture.
        val indexRead = SearchEngine.fold("εν αρχη ην ο λογος")
        for (query in listOf("λόγος", "λογοσ", "ΛΟΓΟΣ")) {
            assertTrue(query, indexRead.contains(SearchEngine.foldQuery(query)))
        }
        val shown = "Ἐν ἀρχῇ ἦν ὁ λόγος"
        val range = SearchEngine.rangeOfMatch("λογοσ", shown)
        assertEquals("λόγος", range?.let { shown.substring(it) })
    }
}

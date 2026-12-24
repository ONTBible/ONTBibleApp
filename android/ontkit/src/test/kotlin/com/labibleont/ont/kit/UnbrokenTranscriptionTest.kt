package com.labibleont.ont.kit

import com.labibleont.ont.kit.text.UnbrokenTranscription
import org.junit.Assert.assertEquals
import org.junit.Test

/** Les mêmes cas que `UnbrokenTranscriptionTests.swift` d'iOS (#1018). */
class UnbrokenTranscriptionTest {

    private val j = "\u2060"

    private fun display(text: String) = UnbrokenTranscription.display(text)

    @Test
    fun `chaque caractere de la transcription est joint`() {
        assertEquals("ʾAvřāhām（${j}ア${j}ヴ${j}ラ${j}）", display("ʾAvřāhām（アヴラ）"))
    }

    @Test
    fun `la coupure reste possible hors de la transcription`() {
        assertEquals(
            "Alexandros（${j}ア${j}）、Kurēnē（${j}ク${j}）の息子",
            display("Alexandros（ア）、Kurēnē（ク）の息子"),
        )
    }

    /** レ゚ (U+30EC U+309A) et ㇳ゙ (U+31F3 U+3099) : un seul caractère chacun. */
    @Test
    fun `une marque combinante reste sur son kana`() {
        assertEquals("（${j}レ\u309A${j}ㇳ\u3099${j}）", display("（レ\u309Aㇳ\u3099）"))
    }

    @Test
    fun `un titre sans transcription est rendu inchange`() {
        assertEquals("YHWH", display("YHWH"))
        assertEquals("Řūaḥ (souffle)", display("Řūaḥ (souffle)"))
    }

    @Test
    fun `sans ses joints le titre affiche est exactement le titre d'origine`() {
        val original = "Alexandros（アレ\u309Aㇰサンㇳ\u3099ロㇲ′）"
        assertEquals(original, display(original).replace(j, ""))
    }

    @Test
    fun `un nom compose se coupe entre ses mots, pas de joint apres le separateur`() {
        assertEquals("（${j}ヨ${j}ナ${j}・ベ${j}ン${j}）", display("（ヨナ・ベン）"))
        assertEquals("（${j}ア${j}＝イ${j}゠ウ${j}）", display("（ア＝イ゠ウ）"))
        // Le chinois sépare par · (U+00B7) et - (U+002D), mesuré dans le vault.
        assertEquals("（${j}恩${j}·贝${j}-伍${j}）", display("（恩·贝-伍）"))
    }

    @Test
    fun `au dela de vingt-quatre graphemes c'est de la prose, rien n'est soude`() {
        val prose = "（" + "ア".repeat(25) + "）"
        assertEquals(prose, display(prose))
        val transcription = "（" + "ア".repeat(24) + "）"
        assertEquals("（" + "${j}ア".repeat(24) + "${j}）", display(transcription))
    }

    /** Compté en graphèmes : レ゚ compte pour un, pas pour deux code points. */
    @Test
    fun `la borne compte les graphemes et non les code points`() {
        val kana = "レ\u309A"
        val twentyFour = "（" + kana.repeat(24) + "）"
        assertEquals("（" + "${j}$kana".repeat(24) + "${j}）", display(twentyFour))
        val twentyFive = "（" + kana.repeat(25) + "）"
        assertEquals(twentyFive, display(twentyFive))
    }

    @Test
    fun `une parenthese non fermee laisse le texte tel quel`() {
        assertEquals("Alexandros（アレ", display("Alexandros（アレ"))
        assertEquals("Ya（${j}ア${j}）, Bo（イ", display("Ya（ア）, Bo（イ"))
    }
}

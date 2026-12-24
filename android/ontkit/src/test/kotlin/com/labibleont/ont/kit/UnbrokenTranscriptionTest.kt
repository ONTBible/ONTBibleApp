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
}

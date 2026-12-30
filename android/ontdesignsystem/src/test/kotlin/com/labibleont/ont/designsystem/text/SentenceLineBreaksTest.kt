package com.labibleont.ont.designsystem.text

import com.labibleont.ont.kit.corpus.Inline
import org.junit.Assert.assertEquals
import org.junit.Test

/** Sans les gloses, on ne va à la ligne qu'entre deux phrases (#1101) : les cas d'iOS `SentenceLineBreakTests`. */
class SentenceLineBreaksTest {

    private val note = Inline.Gloss(listOf(Inline.Text("note")))

    private fun rendered(nodes: List<Inline>, gloss: Boolean = false, levelThree: Boolean = false) =
        nodes.prepared(showGloss = gloss, showLevel3 = levelThree).withoutEdgeLineBreaks().joinToString("") {
            when (it) {
                is Inline.Text -> it.value
                is Inline.Term -> it.value
                is Inline.Hebrew -> it.value
                is Inline.Translit -> it.translit
                Inline.LineBreak -> "\n"
                else -> ""
            }
        }

    /** Bə-řéʾshīth 1:27, resserré. */
    private val threeLines = listOf(
        Inline.Text("comme son représentant fonctionnel "),
        Inline.Translit("bə-tsalmō", "בְּצַלְמוֹ", null),
        Inline.Text(" —"), Inline.LineBreak,
        Inline.Text("comme représentant il l'orchestra —"), Inline.LineBreak,
        Inline.Text("mâle et femelle "), Inline.Gloss(listOf(Inline.Text("du singulier au pluriel"))),
        Inline.Text(" il les orchestra."),
    )

    @Test
    fun `an interrupted sentence reads in one go`() {
        assertEquals(
            "comme son représentant fonctionnel — comme représentant il l'orchestra — mâle et femelle il les orchestra.",
            rendered(threeLines),
        )
    }

    @Test
    fun `with glosses the vault lines stay`() {
        assertEquals(2, rendered(threeLines, gloss = true, levelThree = true).count { it == '\n' })
        assertEquals(2, rendered(threeLines, gloss = true).count { it == '\n' })
    }

    @Test
    fun `speech opens on its line, and so does what follows a finished sentence`() {
        for ((before, after) in listOf(
            "ʾĔlohīm formula :" to "« Faisons ʾĀdām",
            "Qu'advienne la Lumière. »" to "Et la Lumière advint",
            "Où es-tu ?" to "Et il répondit",
        )) {
            assertEquals("$before\n$after", rendered(listOf(Inline.Text(before), Inline.LineBreak, Inline.Text(after), note)))
        }
    }

    @Test
    fun `a paragraph stays a paragraph, and hebrew keeps its line`() {
        assertEquals("L'un.\n\nL'autre", rendered(listOf(Inline.Text("L'un."), Inline.LineBreak, Inline.LineBreak, Inline.Text("L'autre"), note)))
        assertEquals("אוֹר\nla lumière", rendered(listOf(Inline.Hebrew("אוֹר"), Inline.LineBreak, Inline.Text("la lumière"), note), levelThree = true))
    }

    @Test
    fun `a blank line inside a sentence leaves no hole`() {
        assertEquals(
            "tu n'en mangeras pas — frappé soit le sol",
            rendered(listOf(Inline.Text("tu n'en mangeras pas —"), Inline.LineBreak, Inline.Text(" "), Inline.LineBreak, Inline.Text("frappé soit le sol"), note)),
        )
        assertEquals(
            "Lèmèkh dit :\n« Entendez »",
            rendered(listOf(Inline.Text("Lèmèkh dit :"), Inline.LineBreak, Inline.LineBreak, Inline.Text("« Entendez »"), note)),
        )
    }

    @Test
    fun `text without annotations keeps its lines`() {
        assertEquals("un vers,\npuis l'autre", rendered(listOf(Inline.Text("un vers,"), Inline.LineBreak, Inline.Text("puis l'autre"))))
    }

    @Test
    fun `a transliteration still shown counts as text`() {
        val nodes = listOf(Inline.Text("il dit "), Inline.Translit("wa-yōmèř", "וַיֹּאמֶר", null), Inline.LineBreak, Inline.Text("à lui"))
        assertEquals("il dit wa-yōmèř à lui", rendered(nodes, levelThree = true))
    }
}

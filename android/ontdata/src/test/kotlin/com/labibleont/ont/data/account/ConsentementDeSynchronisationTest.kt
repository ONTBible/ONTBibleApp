package com.labibleont.ont.data.account

import com.labibleont.ont.kit.reader.Highlight
import com.labibleont.ont.kit.reader.HighlightColor
import com.labibleont.ont.kit.reader.ReadingPosition
import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * La garde du consentement (décision de Gloire du 23 décembre 2026, iOS #877) :
 * sans « Synchroniser mes annotations », rien ne descend ni ne monte, et la
 * proposition compte ce que le serveur garde — pierres tombales exclues.
 */
class ConsentementDeSynchronisationTest {

    private fun marque(verset: Int, effacee: Boolean = false) = Highlight(
        id = "m$verset",
        bookId = "bereshit",
        chapterId = "bereshit-1",
        verse = verset,
        color = HighlightColor.entries.first(),
        updatedAt = Instant.ofEpochMilli(1_000L + verset),
        deleted = effacee,
    )

    private val ici = listOf(marque(1))
    private val serveur = listOf(marque(2), marque(3), marque(4, effacee = true))
    private val position = ReadingPosition("bereshit", "bereshit-1", "Bereshit 1", 2, Instant.ofEpochMilli(5_000))

    @Test
    fun `sans consentement, rien n'est envoye ni fusionne`() {
        val plan = planifier(false, ici, null, serveur, position)
        assertNull(plan.envoi)
    }

    @Test
    fun `sans consentement, on compte les annotations vivantes du serveur`() {
        assertEquals(2, planifier(false, ici, null, serveur, null).enAttente)
    }

    @Test
    fun `avec consentement, la fusion part et rien n'attend`() {
        val plan = planifier(true, ici, null, serveur, position)
        val envoi = requireNotNull(plan.envoi)
        assertEquals(setOf(1, 2, 3, 4), envoi.marques.map { it.verse }.toSet())
        assertEquals(position, envoi.position)
        assertEquals(0, plan.enAttente)
    }
}

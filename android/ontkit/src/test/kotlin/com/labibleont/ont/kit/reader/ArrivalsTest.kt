package com.labibleont.ont.kit.reader

import java.time.LocalDateTime
import java.time.ZoneOffset
import org.junit.Assert.assertEquals
import org.junit.Test

/** Les épreuves d'iOS (`ArrivalsTests`, #1190), sur la règle seule. */
class ArrivalsTest {
    private val zone = ZoneOffset.UTC
    private fun at(month: Int, day: Int, hour: Int = 12, minute: Int = 0) =
        LocalDateTime.of(2027, month, day, hour, minute).toInstant(zone).toEpochMilli()

    private val installed = at(1, 1)

    private fun Arrivals.seeing(vararg ids: String, at: Long, shelf: String = "words") =
        recording(ids.toList(), shelf, at, zone)

    private val settled = Arrivals(startedAt = installed).seeing("a", at = installed)

    @Test
    fun `une installation neuve ne trouve rien nouveau, téléchargement compris`() {
        val arrivals = settled.seeing("a", "b", at = at(1, 1, 12, 10))

        assertEquals(emptySet<String>(), arrivals.newAt(at(1, 2), zone))
    }

    @Test
    fun `une fiche reçue plus tard est nouvelle un mois du calendrier, puis ne l'est plus`() {
        val arrivals = settled.seeing("a", "b", at = at(4, 1))

        assertEquals(setOf("b"), arrivals.newAt(at(4, 1), zone))
        assertEquals(setOf("b"), arrivals.newAt(at(4, 30), zone))
        assertEquals(emptySet<String>(), arrivals.newAt(at(5, 1), zone))
    }

    @Test
    fun `la relire ne prolonge pas son mois, la perdre de vue ne le recommence pas`() {
        val arrivals = settled
            .seeing("a", "b", at = at(1, 10))
            .seeing("a", at = at(1, 20))
            .seeing("a", "b", at = at(2, 5))

        assertEquals(emptySet<String>(), arrivals.newAt(at(2, 15), zone))
    }

    @Test
    fun `un rayon lu pour la première fois n'est pas une nouveauté, même vide`() {
        val greek = settled.seeing("grc", at = at(1, 10), shelf = "greek")
        assertEquals(emptySet<String>(), greek.newAt(at(1, 10), zone))

        // La toute première ḥuqqah porte la pastille : le rayon vide comptait.
        val huqqot = Arrivals(startedAt = installed)
            .seeing(at = installed, shelf = "chuqqot")
            .seeing("une", at = at(1, 6), shelf = "chuqqot")
        assertEquals(setOf("une"), huqqot.newAt(at(1, 6), zone))
    }

    @Test
    fun `le premier relevé d'un dépôt neuf est retenu`() {
        val memory = object : ArrivalsRepository {
            var stored: Arrivals? = null
            override fun load() = stored
            override fun save(arrivals: Arrivals) { stored = arrivals }
        }

        memory.newAfterRecording(mapOf("words" to listOf("a")), installed, zone)

        assertEquals(setOf("a"), memory.stored?.known?.get("words"))
        assertEquals(setOf("b"), memory.newAfterRecording(mapOf("words" to listOf("a", "b")), at(1, 3), zone))
    }
}

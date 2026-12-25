package com.labibleont.ont.data

import com.labibleont.ont.data.remote.DiskDailyVerseRepository
import com.labibleont.ont.kit.ports.DailyVerseRepository
import com.labibleont.ont.kit.reader.DailyVerse
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

/**
 * **Le verset du jour vient du vivier reçu** (iOS #1047).
 *
 * L'app, le widget et la notification lisaient le paquet, figé à la
 * compilation, pendant que `daily.json` descendait à chaque parution. L'ordre
 * est celui de Gloire, le 25/12/26 : l'atelier, puis le publié, puis le paquet.
 */
class DiskDailyVerseTest {
    @get:Rule
    val dossiers = TemporaryFolder()

    private val paquet = object : DailyVerseRepository {
        override fun pool() = listOf(DailyVerse(b = "b", c = "c", n = 1, r = "paquet", t = "t"))
    }

    private fun dossierAvec(reference: String?): File = dossiers.newFolder().also { d ->
        if (reference != null) {
            File(d, "daily.json").writeText(
                """{"schema":1,"verses":[{"b":"b","c":"c","n":1,"r":"$reference","t":"t"}]}""",
            )
        }
    }

    private fun lu(vararg d: File) = DiskDailyVerseRepository(d.toList(), paquet).pool().single().r

    @Test
    fun `l'atelier passe avant le publié`() {
        assertEquals("atelier", lu(dossierAvec("atelier"), dossierAvec("publié")))
    }

    @Test
    fun `sans vivier dans l'atelier, le publié et non le paquet`() {
        assertEquals("publié", lu(dossierAvec(null), dossierAvec("publié")))
    }

    @Test
    fun `rien sur le disque, le paquet`() {
        assertEquals("paquet", lu(dossierAvec(null), dossierAvec(null)))
    }

    @Test
    fun `un vivier vide ou illisible passe la main au suivant`() {
        val vide = dossiers.newFolder().also { File(it, "daily.json").writeText("""{"schema":1,"verses":[]}""") }
        val casse = dossiers.newFolder().also { File(it, "daily.json").writeText("{") }
        assertEquals("publié", lu(vide, casse, dossierAvec("publié")))
    }

    @Test
    fun `oublier relit le vivier d'une parution neuve`() {
        val publie = dossierAvec("avant")
        val depot = DiskDailyVerseRepository(listOf(publie), paquet)
        assertEquals("avant", depot.pool().single().r)
        File(publie, "daily.json").writeText("""{"schema":1,"verses":[{"b":"b","c":"c","n":1,"r":"après","t":"t"}]}""")
        assertEquals("avant", depot.pool().single().r)
        depot.oublier()
        assertEquals("après", depot.pool().single().r)
    }

    /** Le vrai fichier du pipeline, celui que le corpus publié porte, se lit. */
    @Test
    fun `le daily json du pipeline se lit`() {
        val donnees = generateSequence(File("").absoluteFile) { it.parentFile }
            .map { File(it, "app/Resources/data") }
            .first { it.isDirectory }
        val lus = DiskDailyVerseRepository(listOf(donnees), paquet).pool()
        assert(lus.size > 1) { "${lus.size} versets lus" }
    }
}

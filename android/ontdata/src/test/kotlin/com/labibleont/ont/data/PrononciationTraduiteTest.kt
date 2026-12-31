package com.labibleont.ont.data

import com.labibleont.ont.data.remote.DiskPrononciationRepository
import com.labibleont.ont.data.schema.PrononciationFile
import java.io.File
import java.nio.file.Files
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * La feuille de prononciation dans la langue de l'interface (pendant d'iOS
 * #969) : la première langue de la chaîne qui la porte répond, du disque puis
 * du paquet ; aucune, et c'est la feuille française.
 */
class PrononciationTraduiteTest {

    private fun sheet(title: String) = """{"schema":1,"title":"$title","blocks":[]}"""

    private fun folder(files: Map<String, String>): File =
        Files.createTempDirectory("prononciation-").toFile().apply {
            deleteOnExit()
            for ((path, text) in files) File(this, path).apply { parentFile.mkdirs() }.writeText(text)
        }

    private fun dto(title: String) = PrononciationFile(schema = 1, title = title, blocks = emptyList())

    private fun repository(
        disk: Map<String, String>,
        languages: List<String>,
        bundleTranslations: Map<String, String> = emptyMap(),
    ) = DiskPrononciationRepository(
        folder(disk),
        { dto("Prononciation (paquet)") },
        languages,
        { language -> bundleTranslations[language]?.let(::dto) },
    )

    @Test
    fun `la variante regionale passe avant sa langue`() {
        val repo = repository(
            disk = mapOf(
                "prononciation.json" to sheet("Prononciation"),
                "prononciation/en.json" to sheet("Pronunciation"),
                "prononciation/en-GB.json" to sheet("Pronunciation (GB)"),
            ),
            languages = listOf("en-GB", "en"),
        )
        assertEquals("Pronunciation (GB)", repo.feuille()?.titre)
    }

    @Test
    fun `la langue generale repond quand la variante manque`() {
        val repo = repository(
            disk = mapOf("prononciation.json" to sheet("Prononciation"), "prononciation/en.json" to sheet("Pronunciation")),
            languages = listOf("en-GB", "en"),
        )
        assertEquals("Pronunciation", repo.feuille()?.titre)
    }

    @Test
    fun `le paquet traduit repond quand le disque ne porte pas la langue`() {
        val repo = repository(
            disk = mapOf("prononciation.json" to sheet("Prononciation")),
            languages = listOf("de"),
            bundleTranslations = mapOf("de" to "Aussprache"),
        )
        assertEquals("Aussprache", repo.feuille()?.titre)
    }

    @Test
    fun `sans traduction la feuille reste francaise, du disque puis du paquet`() {
        assertEquals(
            "Prononciation",
            repository(disk = mapOf("prononciation.json" to sheet("Prononciation")), languages = listOf("ja")).feuille()?.titre,
        )
        assertEquals("Prononciation (paquet)", repository(disk = emptyMap(), languages = listOf("ja")).feuille()?.titre)
    }

    @Test
    fun `le francais seul ne lit aucune traduction`() {
        val repo = repository(
            disk = mapOf("prononciation.json" to sheet("Prononciation"), "prononciation/en.json" to sheet("Pronunciation")),
            languages = emptyList(),
        )
        assertEquals("Prononciation", repo.feuille()?.titre)
    }

    @Test
    fun `un code de langue qui n'est pas un nom de dossier sur est ecarte`() {
        val repo = repository(
            // `prononciation/` doit exister : sans lui, `prononciation/../en.json`
            // ne se résout pas, et l'épreuve passerait sans rien mesurer.
            disk = mapOf(
                "prononciation.json" to sheet("Prononciation"),
                "prononciation/de.json" to sheet("Aussprache"),
                "en.json" to sheet("Hors du dossier"),
            ),
            languages = listOf("../en"),
        )
        assertEquals("Prononciation", repo.feuille()?.titre)
    }
}

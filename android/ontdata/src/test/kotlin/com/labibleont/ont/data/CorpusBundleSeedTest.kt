package com.labibleont.ont.data

import com.labibleont.ont.data.remote.CorpusUpdater
import com.labibleont.ont.kit.ports.SilentReporter
import java.io.File
import java.nio.file.Files
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * La première synchronisation après une installation ne retélécharge pas ce
 * que le bundle porte déjà à l'octet près (#1077).
 */
class CorpusBundleSeedTest {

    private val plan = """{"schema":1,"books":["bereshit"]}"""
    private val bereshitInBundle = """{"id":"bereshit","v":1}"""
    private val bereshitPublished = """{"id":"bereshit","v":2}"""

    private fun entry(path: String, content: String) =
        """{"chemin":"$path","empreinte":"${CorpusUpdater.empreinte(content.toByteArray())}","octets":${content.length}}"""

    private fun manifest(bereshit: String) = """{"schema":2,"genere":"2026-12-24T10:00:00Z",
        "fichiers":{"plan":${entry("plan.1.json", plan)}},
        "livres":{"bereshit":${entry("books/bereshit.1.json", bereshit)}}}"""

    private fun synchronise(site: ServeurDEpreuve, published: String, bundle: Map<String, String>, folder: File): Int {
        site.route("/manifeste.json") { 200 to published }
        site.route("/plan.1.json") { 200 to plan }
        site.route("/books/bereshit.1.json") { 200 to bereshitPublished }
        return CorpusUpdater(
            origine = site.racine + "/",
            dossier = folder,
            rapporteur = SilentReporter,
            languages = emptyList(),
            manifesteEmbarque = { """{"generatedAt":"2026-12-01T00:00:00Z"}""" },
            bundled = { local -> bundle[local]?.toByteArray() },
        ).synchroniser()
    }

    private fun emptyFolder(): File = Files.createTempDirectory("corpus-").toFile().apply { deleteOnExit() }

    @Test
    fun `the published hash is the first twelve hex digits of SHA-256, like the site`() {
        // printf 'abc' | shasum -a 256
        assertEquals("ba7816bf8f01", CorpusUpdater.empreinte("abc".toByteArray()))
    }

    @Test
    fun `a fresh install downloads only what differs from its bundle`() {
        ServeurDEpreuve().use { site ->
            val folder = emptyFolder()
            synchronise(
                site,
                manifest(bereshitPublished),
                bundle = mapOf("corpus.json" to plan, "books/bereshit.json" to bereshitInBundle),
                folder = folder,
            )

            assertEquals("le plan, identique au bundle, a été téléchargé", 0, site.recu("/plan.1.json").appels.get())
            assertEquals(1, site.recu("/books/bereshit.1.json").appels.get())
            assertEquals(plan, File(folder, "corpus.json").readText())
            assertEquals(bereshitPublished, File(folder, "books/bereshit.json").readText())
            // Tout le manifeste est posé, sur le disque : l'estampille aussi.
            assertEquals("2026-12-24T10:00:00Z", File(folder, "estampille.txt").readText())
        }
    }

    @Test
    fun `a bundle identical to the publication downloads nothing`() {
        ServeurDEpreuve().use { site ->
            val folder = emptyFolder()
            synchronise(
                site,
                manifest(bereshitInBundle),
                bundle = mapOf("corpus.json" to plan, "books/bereshit.json" to bereshitInBundle),
                folder = folder,
            )

            assertEquals(0, site.recu("/plan.1.json").appels.get())
            assertEquals(0, site.recu("/books/bereshit.1.json").appels.get())
            assertTrue(File(folder, "estampille.txt").isFile)
        }
    }

    @Test
    fun `a body that is not the announced file is neither written nor recorded`() {
        ServeurDEpreuve().use { site ->
            val folder = emptyFolder()
            val published = """{"schema":2,"genere":"2026-12-24T10:00:00Z",
                "fichiers":{"plan":${entry("plan.1.json", "{}")}},"livres":{}}"""
            site.route("/manifeste.json") { 200 to published }
            var body = "[]" // même longueur, autre contenu — comme l'épreuve d'iOS
            site.route("/plan.1.json") { 200 to body }
            val updater = CorpusUpdater(
                origine = site.racine + "/",
                dossier = folder,
                rapporteur = SilentReporter,
                languages = emptyList(),
                manifesteEmbarque = { """{"generatedAt":"2026-12-01T00:00:00Z"}""" },
            )

            assertEquals(0, updater.synchroniser())
            assertFalse(File(folder, "corpus.json").exists())
            assertFalse(File(folder, "estampille.txt").exists())

            // Le registre ne l'a pas noté : la passe suivante le reprend.
            body = "{}"
            assertEquals(1, updater.synchroniser())
            assertEquals("{}", File(folder, "corpus.json").readText())
        }
    }

    @Test
    fun `without a bundled copy, the file is downloaded as before`() {
        ServeurDEpreuve().use { site ->
            synchronise(site, manifest(bereshitPublished), bundle = emptyMap(), folder = emptyFolder())

            assertEquals(1, site.recu("/plan.1.json").appels.get())
            assertEquals(1, site.recu("/books/bereshit.1.json").appels.get())
        }
    }
}

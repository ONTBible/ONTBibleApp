package com.labibleont.ont.data

import com.labibleont.ont.data.bundle.SourceLexiconShelf
import com.labibleont.ont.data.remote.CorpusUpdater
import com.labibleont.ont.data.remote.DiskSourceLexiconRepository
import com.labibleont.ont.kit.corpus.Block
import com.labibleont.ont.kit.corpus.Inline
import com.labibleont.ont.kit.glossary.SourceLanguage
import com.labibleont.ont.kit.glossary.WordNature
import com.labibleont.ont.kit.ports.SilentReporter
import java.io.File
import java.nio.file.Files
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Le lexique grec : sa lecture, sa génération entière, son téléchargement (#1063). */
class SourceLexiconTest {

    private fun index(vararg entries: Pair<String, String>) = entries.joinToString(
        prefix = """{"schema":1,"entries":[""",
        postfix = "]}",
    ) { (key, part) ->
        """{"key":"$key","title":"${key.removePrefix("grc-")}","greek":"γένος","language":"grc",
            "nature":"verbe","strong":"G1085","forms":["genous"],"greekForms":["γένους"],"part":"$part"}"""
    }

    private fun part(key: String, text: String) =
        """{"schema":1,"definitions":{"$key":[{"t":"para","nodes":[{"t":"text","v":"$text"}]}]}}"""

    private fun shelf(files: Map<String, String>) = SourceLexiconShelf("grc", lire = { files[it] })

    private fun text(blocks: List<Block>?): String? =
        (blocks?.firstOrNull() as? Block.Paragraph)?.nodes?.filterIsInstance<Inline.Text>()?.joinToString("") { it.value }

    private val bundle = mapOf(
        "lexiques/grc/index.json" to index("grc-genos" to "g"),
        "lexiques/grc/g.json" to part("grc-genos", "Du bundle."),
    )

    @Test
    fun `the index lists entries without bodies, and a part gives the body`() {
        val s = shelf(bundle)
        val genos = s.entries()?.single()
        assertEquals("grc-genos", genos?.key)
        assertEquals("γένος", genos?.greek)
        assertEquals(WordNature.VERB, genos?.nature)
        assertEquals(SourceLanguage.GREEK, genos?.language)
        assertEquals(listOf("γένους"), genos?.greekForms)
        assertEquals("Du bundle.", text(s.definition("grc-genos")))
        assertTrue(s.isComplete())
    }

    @Test
    fun `a part key that would leave the folder is dropped`() {
        val s = shelf(mapOf("lexiques/grc/index.json" to index("grc-genos" to "g", "grc-evil" to "../x")))
        assertEquals(listOf("grc-genos"), s.entries()?.map { it.key })
    }

    @Test
    fun `a disk index whose part is missing is not read, the bundle answers whole`() {
        // Le disque porte un index neuf, qui a renommé la part — mais pas la part.
        val disk = mapOf("lexiques/grc/index.json" to index("grc-genos" to "ga_ge"))
        val repo = DiskSourceLexiconRepository(disk = { shelf(disk) }, bundle = { shelf(bundle) })
        assertEquals("Du bundle.", text(repo.definition("grc-genos")))
    }

    @Test
    fun `a whole generation on disk wins over the bundle`() {
        val disk = mapOf(
            "lexiques/grc/index.json" to index("grc-genos" to "ga_ge"),
            "lexiques/grc/ga_ge.json" to part("grc-genos", "Du disque."),
        )
        val repo = DiskSourceLexiconRepository(disk = { shelf(disk) }, bundle = { shelf(bundle) })
        assertEquals("Du disque.", text(repo.definition("grc-genos")))
    }

    @Test
    fun `no lexicon anywhere is an empty list, not a crash`() {
        val repo = DiskSourceLexiconRepository(disk = { shelf(emptyMap()) }, bundle = { shelf(emptyMap()) })
        assertTrue(repo.all().isEmpty())
        assertNull(repo.definition("grc-genos"))
    }

    @Test
    fun `the manifest's lexiques map is downloaded under local names, hostile keys dropped`() {
        val idx = index("grc-genos" to "ab_ae")
        val pt = part("grc-genos", "Publié.")
        fun entry(path: String, content: String) =
            """{"chemin":"$path","empreinte":"${CorpusUpdater.empreinte(content.toByteArray())}","octets":${content.toByteArray().size}}"""
        ServeurDEpreuve().use { site ->
            site.route("/lexiques/grc/index.1.json") { 200 to idx }
            site.route("/lexiques/grc/ab_ae.1.json") { 200 to pt }
            site.route("/manifeste.json") {
                200 to """{"schema":2,"genere":"2026-12-24T10:00:00Z","fichiers":{},"livres":{},
                    "lexiques":{"grc":{"index":${entry("lexiques/grc/index.1.json", idx)},
                        "parts":{"ab_ae":${entry("lexiques/grc/ab_ae.1.json", pt)},"../x":${entry("x.json", "{}")}}},
                      "../evil":{"index":${entry("evil.json", "{}")},"parts":{}}}}"""
            }
            val folder = Files.createTempDirectory("lexique-").toFile().apply { deleteOnExit() }
            CorpusUpdater(
                origine = site.racine + "/",
                dossier = folder,
                rapporteur = SilentReporter,
                languages = emptyList(),
                manifesteEmbarque = { """{"generatedAt":"2026-12-01T00:00:00Z"}""" },
            ).synchroniser()

            assertEquals(idx, File(folder, "lexiques/grc/index.json").readText())
            assertEquals(pt, File(folder, "lexiques/grc/ab_ae.json").readText())
            assertFalse(File(folder, "x.json").exists())
            assertFalse(File(folder.parentFile, "evil").exists())
            assertEquals(0, site.recu("/x.json").appels.get() + site.recu("/evil.json").appels.get())
            assertEquals("2026-12-24T10:00:00Z", File(folder, "estampille.txt").readText())
        }
    }
}

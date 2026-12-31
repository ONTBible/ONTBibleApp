package com.labibleont.ont.data

import com.labibleont.ont.data.bundle.AssetGlossaryRepository
import com.labibleont.ont.data.remote.CorpusUpdater
import com.labibleont.ont.data.remote.DiskGlossaryRepository
import com.labibleont.ont.kit.corpus.Block
import com.labibleont.ont.kit.corpus.Inline
import com.labibleont.ont.kit.glossary.GlossaryEntry
import com.labibleont.ont.kit.ports.SilentReporter
import java.io.File
import java.nio.file.Files
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Les mots d'or dans la langue de l'interface, **fiche par fiche** — le
 * pendant de `GlossaryTranslationsTests` et `GlossaryTranslationsDownloadTests`
 * d'iOS (#966), cas par cas.
 *
 * `berit` est traduit en anglais et en britannique, `nefesh` en anglais
 * seulement, `shalom` nulle part. Les textes sont des exemples écrits pour
 * l'épreuve, ceux d'iOS.
 */
class GlossaryTranslationsTest {

    private val englishIndex =
        """{"schema":1,"entries":{"berit":{"title":"bəřīth (en)","part":"b"},"nefesh":{"title":"nèfèsh (en)","part":"n"}}}"""
    private val englishPartB = """{"schema":1,"definitions":{"berit":${body("A word given, in color.")}}}"""
    private val englishPartN = """{"schema":1,"definitions":{"nefesh":${body("The living being.")}}}"""
    private val britishIndex = """{"schema":1,"entries":{"berit":{"title":"bəřīth (en-GB)","part":"b"}}}"""
    private val britishPartB = """{"schema":1,"definitions":{"berit":${body("A word given, in colour.")}}}"""

    private val english = mapOf(
        "glossary/en/index.json" to englishIndex,
        "glossary/en/b.json" to englishPartB,
        "glossary/en/n.json" to englishPartN,
    )

    private fun body(text: String) = """[{"t":"para","nodes":[{"t":"text","v":"$text"}]}]"""

    private fun word(lemma: String, title: String, text: String) =
        """{"lemma":"$lemma","title":"$title","tagged":true,"forms":["$title"],"hebrew":"עברית",
            "rendering":"rendu","definition":${body(text)},"firstUse":"Bereshit 6:18","sourceSection":"3.2",
            "count":7,"bodyCount":5,"glossCount":2}"""

    /** Le français tel que le paquet le porte. */
    private val frenchGlossary = """{"schema":1,"entries":[
        ${word("berit", "bəřīth", "Une parole donnée.")},
        ${word("nefesh", "nèfèsh", "L'être vivant.")},
        ${word("shalom", "shālōm", "La plénitude.")}
    ]}"""

    /** Les entrées françaises, décodées par le chemin du paquet lui-même. */
    private val french: List<GlossaryEntry> =
        AssetGlossaryRepository(lire = { if (it == "glossary.json") frenchGlossary else null }).entries()

    private fun folder(files: Map<String, String>): File {
        val folder = Files.createTempDirectory("glossary-").toFile().apply { deleteOnExit() }
        for ((path, content) in files) {
            File(folder, path).apply { parentFile?.mkdirs() }.writeText(content)
        }
        return folder
    }

    /** Un paquet qui porte le français et [files] ; un disque qui porte [disk]. */
    private fun repository(
        disk: Map<String, String> = emptyMap(),
        bundle: Map<String, String> = emptyMap(),
        languages: List<String>,
        diskFolder: File = folder(disk),
    ): DiskGlossaryRepository {
        val packaged = bundle + ("glossary.json" to frenchGlossary)
        return DiskGlossaryRepository(diskFolder, AssetGlossaryRepository(lire = { packaged[it] }), languages)
    }

    private fun text(entry: GlossaryEntry?): String? = entry?.definition?.joinToString("") { block ->
        (block as? Block.Paragraph)?.nodes?.joinToString("") { (it as? Inline.Text)?.value.orEmpty() }.orEmpty()
    }

    private fun DiskGlossaryRepository.entry(lemma: String): GlossaryEntry? = entries().firstOrNull { it.lemma == lemma }

    @Test
    fun `un mot d or traduit s ouvre dans la langue, titre et corps`() {
        val repository = repository(bundle = english, languages = listOf("en"))
        val berit = repository.entry("berit")

        assertEquals("bəřīth (en)", berit?.title)
        assertEquals("A word given, in color.", text(berit))
        // Ce qui ne se traduit pas reste celui du français.
        val frenchBerit = french[0]
        assertEquals(frenchBerit.hebrew, berit?.hebrew)
        assertEquals(frenchBerit.forms, berit?.forms)
        assertEquals(frenchBerit.rendering, berit?.rendering)
        assertEquals(frenchBerit.firstUse, berit?.firstUse)
        assertEquals(7, berit?.count)
        assertEquals(5, berit?.bodyCount)
        assertEquals(2, berit?.glossCount)
        // Et l'ordre de la liste aussi.
        assertEquals(listOf("berit", "nefesh", "shalom"), repository.entries().map { it.lemma })
    }

    @Test
    fun `un mot d or que la langue ne traduit pas reste francais`() {
        val repository = repository(bundle = english, languages = listOf("en"))
        assertEquals(french[2], repository.entry("shalom"))
    }

    @Test
    fun `en francais rien ne change, meme quand une langue est la`() {
        val repository = repository(disk = english, bundle = english, languages = emptyList())
        assertEquals(french, repository.entries())
    }

    /**
     * La règle de #911 : un titre traduit ne s'affiche jamais sur un corps
     * français. C'est le cas d'une langue dont le paquet n'embarque que
     * l'index.
     */
    @Test
    fun `sans la part de son corps la fiche reste entierement francaise`() {
        val repository = repository(
            bundle = mapOf("glossary/en/index.json" to englishIndex, "glossary/en/n.json" to englishPartN),
            languages = listOf("en"),
        )
        assertEquals(french[0], repository.entry("berit"))
        // Sa voisine, dont la part est là, passe à la langue.
        assertEquals("nèfèsh (en)", repository.entry("nefesh")?.title)
    }

    /**
     * iOS vide son cache par `oublier()` ; le dépôt d'Android n'en garde pas
     * (il relit la liste à chaque demande, voir `DiskGlossaryRepository`) :
     * la lecture suivante suffit.
     */
    @Test
    fun `une part descendue fait basculer ses fiches a la lecture suivante`() {
        val disk = folder(mapOf("glossary/en/index.json" to englishIndex))
        val repository = repository(languages = listOf("en"), diskFolder = disk)
        assertEquals(french[0], repository.entry("berit"))

        File(disk, "glossary/en/b.json").writeText(englishPartB)

        assertEquals("bəřīth (en)", repository.entry("berit")?.title)
        assertEquals("A word given, in color.", text(repository.entry("berit")))
    }

    @Test
    fun `le disque l emporte sur le paquet, et son index fait foi`() {
        val corrected = """{"schema":1,"definitions":{"berit":${body("Corrected.")}}}"""
        // Le disque ne nomme plus `nefesh` : sa traduction a été retirée.
        val onlyBerit = """{"schema":1,"entries":{"berit":{"title":"bəřīth (corrected)","part":"b"}}}"""
        val repository = repository(
            disk = mapOf("glossary/en/index.json" to onlyBerit, "glossary/en/b.json" to corrected),
            bundle = english,
            languages = listOf("en"),
        )
        assertEquals("bəřīth (corrected)", repository.entry("berit")?.title)
        assertEquals("Corrected.", text(repository.entry("berit")))
        assertEquals(french[1], repository.entry("nefesh"))
    }

    @Test
    fun `une part du disque pas encore descendue se lit dans le paquet`() {
        val repository = repository(
            disk = mapOf("glossary/en/index.json" to englishIndex),
            bundle = english,
            languages = listOf("en"),
        )
        assertEquals("A word given, in color.", text(repository.entry("berit")))
    }

    @Test
    fun `le britannique d abord, puis l anglais, puis le francais`() {
        val files = english + mapOf(
            "glossary/en-GB/index.json" to britishIndex,
            "glossary/en-GB/b.json" to britishPartB,
        )
        val repository = repository(bundle = files, languages = listOf("en-GB", "en"))
        assertEquals("bəřīth (en-GB)", repository.entry("berit")?.title)
        assertEquals("A word given, in colour.", text(repository.entry("berit")))
        assertEquals("nèfèsh (en)", repository.entry("nefesh")?.title)
        assertEquals(french[2], repository.entry("shalom"))
    }

    @Test
    fun `une variante sans sa part laisse repondre sa langue`() {
        val files = english + ("glossary/en-GB/index.json" to britishIndex)
        val repository = repository(bundle = files, languages = listOf("en-GB", "en"))
        assertEquals("bəřīth (en)", repository.entry("berit")?.title)
    }

    /**
     * Sur le **disque** et non dans le paquet comme sur iOS : le paquet de
     * l'épreuve est une table de chemins, qui ne résout pas `..` — la garde y
     * serait éprouvée contre rien. Le disque, lui, le résout comme un vrai
     * dossier : `glossary/en/../b.json` y est bien `glossary/b.json`.
     */
    @Test
    fun `une cle de part qui sortirait du dossier est ecartee`() {
        val hostile = """{"schema":1,"entries":{"berit":{"title":"bəřīth (en)","part":"../b"}}}"""
        val repository = repository(
            disk = mapOf("glossary/en/index.json" to hostile, "glossary/b.json" to englishPartB),
            languages = listOf("en"),
        )
        assertEquals(french[0], repository.entry("berit"))
    }

    @Test
    fun `le francais du disque porte les traductions lui aussi`() {
        val glossary = """{"schema":1,"entries":[{"lemma":"berit","title":"bəřīth","tagged":true,"forms":[],
            "count":3,"bodyCount":3,"glossCount":0,"definition":${body("Du disque.")}}]}"""
        val repository = repository(disk = english + ("glossary.json" to glossary), languages = listOf("en"))
        val berit = repository.entry("berit")
        assertEquals("bəřīth (en)", berit?.title)
        assertEquals(3, berit?.count)
        assertEquals(1, repository.entries().size)
    }

    // ── Le téléchargement ──────────────────────────────────────────────────

    private fun entry(path: String, content: String) =
        """{"chemin":"$path","empreinte":"${CorpusUpdater.empreinte(content.toByteArray())}","octets":${content.toByteArray().size}}"""

    private val frenchShemIndex = """{"schema":1,"entries":[{"lemma":"ʾavram","title":"ʾAvram","part":"a"}]}"""
    private val frenchShemPartA = """{"schema":1,"definitions":{"ʾavram":${body("Père élevé.")}}}"""

    /** Les chemins publiés des mots d'or espagnols, pour compter ce qu'on leur demande. */
    private val spanishPaths = listOf("/glossary/es/index.1.json", "/glossary/es/b.1.json")

    /**
     * Le manifeste, ses fiches de Shem, et — sauf [withGlossary] faux — les
     * mots d'or de deux langues ; tout servi par [site]. Rend le texte du
     * manifeste.
     */
    private fun publish(site: ServeurDEpreuve, withGlossary: Boolean = true): String {
        fun serve(path: String, content: String): String {
            site.route("/$path") { 200 to content }
            return entry(path, content)
        }
        val shemot = """"shemot":{"index":${serve("shemot/index.1.json", frenchShemIndex)},
            "parts":{"a":${serve("shemot/a.1.json", frenchShemPartA)}}}"""
        if (!withGlossary) return """{"schema":2,"genere":"2026-12-24T10:00:00Z","fichiers":{},$shemot}"""
        val spanishIndex = """{"schema":1,"entries":{"berit":{"title":"bəřīth (es)","part":"b"}}}"""
        val glossary = """"glossary":{"languages":{
            "en":{"index":${serve("glossary/en/index.1.json", englishIndex)},
                  "parts":{"b":${serve("glossary/en/b.1.json", englishPartB)},"n":${serve("glossary/en/n.1.json", englishPartN)}}},
            "es":{"index":${serve("glossary/es/index.1.json", spanishIndex)},
                  "parts":{"b":${serve("glossary/es/b.1.json", englishPartB)}}}}}"""
        return """{"schema":2,"genere":"2026-12-24T10:00:00Z","fichiers":{},$shemot,$glossary}"""
    }

    private fun synchronise(site: ServeurDEpreuve, manifest: String, folder: File, languages: List<String>): Int {
        site.route("/manifeste.json") { 200 to manifest }
        return CorpusUpdater(
            origine = site.racine + "/",
            dossier = folder,
            rapporteur = SilentReporter,
            languages = languages,
            manifesteEmbarque = { """{"generatedAt":"2026-12-01T00:00:00Z"}""" },
        ).synchroniser()
    }

    @Test
    fun `seuls les mots d or de la langue de l interface descendent`() {
        ServeurDEpreuve().use { site ->
            val folder = folder(emptyMap())
            synchronise(site, publish(site), folder, listOf("en"))

            for (file in listOf("index", "b", "n")) {
                assertTrue("glossary/en/$file.json n'est pas posé", File(folder, "glossary/en/$file.json").isFile)
            }
            assertFalse(File(folder, "glossary/es").exists())
            assertEquals("l'espagnol a été demandé", 0, spanishPaths.sumOf { site.recu(it).appels.get() })
            // Et ce qui est posé se lit dans la langue.
            assertEquals("nèfèsh (en)", repository(languages = listOf("en"), diskFolder = folder).entry("nefesh")?.title)
        }
    }

    @Test
    fun `en francais aucun mot d or traduit ne descend`() {
        ServeurDEpreuve().use { site ->
            val folder = folder(emptyMap())
            synchronise(site, publish(site), folder, emptyList())

            val glossaryPaths = spanishPaths + listOf("/glossary/en/index.1.json", "/glossary/en/b.1.json", "/glossary/en/n.1.json")
            assertEquals(0, glossaryPaths.sumOf { site.recu(it).appels.get() })
            assertFalse(File(folder, "glossary").exists())
        }
    }

    /** Le site d'aujourd'hui : un manifeste sans `glossary`. */
    @Test
    fun `un manifeste sans mots d or traduits se lit comme avant`() {
        ServeurDEpreuve().use { site ->
            val folder = folder(emptyMap())
            val replaced = synchronise(site, publish(site, withGlossary = false), folder, listOf("en"))

            assertEquals(2, replaced)
            assertFalse(File(folder, "glossary").exists())
            // Rien ne manque : l'estampille est posée.
            assertEquals("2026-12-24T10:00:00Z", File(folder, "estampille.txt").readText())
        }
    }
}

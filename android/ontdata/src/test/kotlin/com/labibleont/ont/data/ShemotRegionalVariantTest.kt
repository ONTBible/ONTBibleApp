package com.labibleont.ont.data

import com.labibleont.ont.data.bundle.AssetShemotRepository
import com.labibleont.ont.data.bundle.ShemotLanguage
import com.labibleont.ont.data.bundle.ShemotShelf
import com.labibleont.ont.data.remote.ChainedShemotRepository
import com.labibleont.ont.data.remote.CorpusUpdater
import com.labibleont.ont.data.remote.DiskShemotRepository
import com.labibleont.ont.kit.corpus.Block
import com.labibleont.ont.kit.corpus.Inline
import com.labibleont.ont.kit.corpus.ShemEntry
import com.labibleont.ont.kit.ports.SilentReporter
import java.io.File
import java.nio.file.Files
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * La variante britannique des fiches : `en-GB`, puis `en`, puis le français —
 * **fiche par fiche**. Le pendant de `ShemotRegionalVariantTests` d'iOS
 * (#950), cas par cas.
 *
 * `shemot/en-GB/` ne porte que les fiches dont l'orthographe britannique
 * diffère de l'anglais. Ici `ʾavram` a les trois, `ḥanokh` l'anglais et le
 * français, `hevel` le français seul. Les exemples sont des noms publics de
 * Bereshit, ceux d'iOS.
 */
class ShemotRegionalVariantTest {

    private val frenchIndex = """{"schema":1,"entries":[
        {"lemma":"ʾavram","title":"ʾAvram","part":"a","hebrew":"אַבְרָם","forms":["ʾAvram"],"bodyCount":61},
        {"lemma":"ḥanokh","title":"Ḥanokh","part":"h"},
        {"lemma":"hevel","title":"Hevel","part":"h"}
    ]}"""
    private val frenchPartA = """{"schema":1,"definitions":{"ʾavram":${body("Père élevé.")}}}"""
    private val frenchPartH = """{"schema":1,"definitions":{"hevel":[],"ḥanokh":${body("Dédié.")}}}"""

    private val englishIndex = """{"schema":1,"titles":{"ʾavram":"ʾAvram, the honored father","ḥanokh":"Ḥanokh, the dedicated"}}"""
    private val englishPartA = """{"schema":1,"definitions":{"ʾavram":${body("Honored father.")}}}"""
    private val englishPartH = """{"schema":1,"definitions":{"ḥanokh":${body("Dedicated.")}}}"""

    private val britishIndex = """{"schema":1,"titles":{"ʾavram":"ʾAvram, the honoured father"}}"""
    private val britishPartA = """{"schema":1,"definitions":{"ʾavram":${body("Honoured father.")}}}"""

    private fun body(text: String) = """[{"t":"para","nodes":[{"t":"text","v":"$text"}]}]"""

    private fun threeLayers(britishParts: Boolean = true): Map<String, String> = buildMap {
        put("shemot/index.json", frenchIndex)
        put("shemot/a.json", frenchPartA)
        put("shemot/h.json", frenchPartH)
        put("shemot/en/index.json", englishIndex)
        put("shemot/en/a.json", englishPartA)
        put("shemot/en/h.json", englishPartH)
        put("shemot/en-GB/index.json", britishIndex)
        if (britishParts) put("shemot/en-GB/a.json", britishPartA)
    }

    private fun text(blocks: List<Block>?): String? = blocks?.joinToString("") { block ->
        (block as? Block.Paragraph)?.nodes?.joinToString("") { (it as? Inline.Text)?.value.orEmpty() }.orEmpty()
    }

    private fun titles(entries: List<ShemEntry>): Map<String, String> = entries.associate { it.lemma to it.title }

    private fun emptyFolder(): File = Files.createTempDirectory("shemot-").toFile().apply { deleteOnExit() }

    /** Un dépôt dont le paquet porte [bundle], sur le disque [disk] (vide par défaut). */
    private fun repository(
        bundle: Map<String, String>,
        languages: List<String>,
        disk: File = emptyFolder(),
    ): ChainedShemotRepository = ChainedShemotRepository(
        ChainedShemotRepository.layersFor(languages) { language ->
            DiskShemotRepository(
                disk,
                AssetShemotRepository(lire = { bundle[it] }, existe = { it in bundle }, langue = language),
                language,
            )
        },
    )

    // ── L'oubli, après un rafraîchissement (CorpusRefresh) ─────────────────

    @Test
    fun `l oubli de la chaine relit chaque etage sur le disque`() {
        val disk = emptyFolder()
        for ((path, content) in threeLayers()) File(disk, path).apply { parentFile.mkdirs() }.writeText(content)
        val repository = repository(bundle = emptyMap(), languages = listOf("en-GB", "en"), disk = disk)
        assertEquals("ʾAvram, the honoured father", repository.fiche("ʾavram")?.title)

        // Une publication neuve change le titre britannique sur le disque.
        File(disk, "shemot/en-GB/index.json").writeText("""{"schema":1,"titles":{"ʾavram":"ʾAvram, the honoured ancestor"}}""")
        assertEquals("sans oubli, le cache tient", "ʾAvram, the honoured father", repository.fiche("ʾavram")?.title)

        repository.oublier()
        assertEquals("ʾAvram, the honoured ancestor", repository.fiche("ʾavram")?.title)
    }

    // ── Quelle chaîne pour quel appareil ───────────────────────────────────

    @Test
    fun `l anglais d un appareil britannique lit en-GB puis en`() {
        assertEquals(listOf("en-GB", "en"), ShemotLanguage.chain("en", "GB"))
        assertEquals(listOf("en-GB", "en"), ShemotLanguage.chain("en-GB", "GB"))
        assertEquals(listOf("en-GB", "en"), ShemotLanguage.chain("en", "gb"))
        // Le code de la variante est un nom de dossier sûr : sans quoi
        // `ShemotShelf` et `CorpusUpdater` l'écarteraient en silence.
        assertTrue(ShemotShelf.langueSure("en-GB"))
    }

    @Test
    fun `ailleurs une seule langue, et le francais n en a aucune`() {
        assertEquals(listOf("en"), ShemotLanguage.chain("en", "US"))
        assertEquals(listOf("en"), ShemotLanguage.chain("en", null))
        // La région seule ne fait pas la variante : il faut l'anglais.
        assertEquals(listOf("de"), ShemotLanguage.chain("de", "GB"))
        assertEquals(emptyList<String>(), ShemotLanguage.chain("fr", "GB"))
        assertEquals(emptyList<String>(), ShemotLanguage.chain(null, "GB"))
        // Les codes que `Registre.interfaceLanguageOf` rend tels quels.
        assertEquals(listOf("zh-Hans"), ShemotLanguage.chain("zh-Hans", "CN"))
        assertEquals(listOf("he"), ShemotLanguage.chain("iw", "IL"))
    }

    // ── Le repli, fiche par fiche ──────────────────────────────────────────

    @Test
    fun `chaque fiche prend la langue la plus particuliere qui la traduit`() {
        val repository = repository(threeLayers(), listOf("en-GB", "en"))
        val titles = titles(repository.all())

        assertEquals("ʾAvram, the honoured father", titles["ʾavram"])
        assertEquals("Ḥanokh, the dedicated", titles["ḥanokh"])
        assertEquals("Hevel", titles["hevel"])
        assertEquals("Honoured father.", text(repository.definition("ʾavram")))
        assertEquals("Dedicated.", text(repository.definition("ḥanokh")))
        // La fiche seule suit la même superposition que la liste.
        assertEquals("ʾAvram, the honoured father", repository.fiche("ʾavram")?.title)
        // Ce qui ne change pas avec la langue reste celui de l'index français.
        assertEquals("אַבְרָם", repository.fiche("ʾavram")?.hebrew)
        assertEquals("אַבְרָם", repository.all().first { it.lemma == "ʾavram" }.hebrew)
        assertEquals("ʾAvram, the honoured father", repository.titresTraduits()?.get("ʾavram"))
        assertEquals("Ḥanokh, the dedicated", repository.titresTraduits()?.get("ḥanokh"))
    }

    /**
     * La règle de #911, un étage plus haut : sans sa part britannique, la
     * fiche ne prend pas le titre britannique — elle descend à l'anglais,
     * titre et corps ensemble.
     */
    @Test
    fun `un index en-GB sans sa part laisse la fiche a l anglais, titre compris`() {
        val repository = repository(threeLayers(britishParts = false), listOf("en-GB", "en"))

        assertEquals("ʾAvram, the honored father", titles(repository.all())["ʾavram"])
        assertEquals("ʾAvram, the honored father", repository.fiche("ʾavram")?.title)
        assertEquals("Honored father.", text(repository.definition("ʾavram")))
    }

    @Test
    fun `hors du Royaume-Uni le dossier en-GB n est pas lu`() {
        val english = repository(threeLayers(), listOf("en"))
        assertEquals("ʾAvram, the honored father", titles(english.all())["ʾavram"])
        assertEquals("Honored father.", text(english.definition("ʾavram")))

        val french = repository(threeLayers(), emptyList())
        assertEquals("ʾAvram", titles(french.all())["ʾavram"])
        assertEquals("Père élevé.", text(french.definition("ʾavram")))
        assertNull(french.titresTraduits())
    }

    // ── Ce qui descend du site ─────────────────────────────────────────────

    private val json = Json { ignoreUnknownKeys = true }

    /** Une langue publiée : son index et ses parts, sous des noms à empreinte. */
    private class Published(val code: String, val index: String, val parts: Map<String, String>)

    private fun entry(path: String, content: String) =
        """{"chemin":"$path","empreinte":"${CorpusUpdater.empreinte(content.toByteArray())}","octets":${content.toByteArray().size}}"""

    /**
     * Le manifeste, et ses fichiers servis par [site] quand il y en a un ; le
     * français plus [languages]. Rend le texte du manifeste.
     */
    private fun publish(site: ServeurDEpreuve?, languages: List<Published>): String {
        fun serve(path: String, content: String) = site?.route("/$path") { 200 to content }
        serve("shemot/index.1.json", frenchIndex)
        serve("shemot/a.1.json", frenchPartA)
        val carte = languages.joinToString(",") { language ->
            val indexPath = "shemot/${language.code}/index.1.json"
            serve(indexPath, language.index)
            val parts = language.parts.entries.joinToString(",") { (key, content) ->
                val partPath = "shemot/${language.code}/$key.1.json"
                serve(partPath, content)
                """"$key":${entry(partPath, content)}"""
            }
            """"${language.code}":{"index":${entry(indexPath, language.index)},"parts":{$parts}}"""
        }
        return """{"schema":2,"genere":"2026-12-24T10:00:00Z","fichiers":{},
            "shemot":{"index":${entry("shemot/index.1.json", frenchIndex)},"parts":{"a":${entry("shemot/a.1.json", frenchPartA)}},
              "languages":{$carte}}}"""
    }

    private val siteLanguages = listOf(
        Published("en", englishIndex, mapOf("a" to englishPartA)),
        Published("es", """{"schema":1,"titles":{}}""", emptyMap()),
        Published("en-GB", britishIndex, mapOf("a" to britishPartA)),
    )

    @Test
    fun `un appareil britannique telecharge en-GB et en, rien d autre`() {
        ServeurDEpreuve().use { site ->
            val manifest = publish(site, siteLanguages)
            site.route("/manifeste.json") { 200 to manifest }
            // Tout ce qui viserait l'espagnol se compte ici.
            site.route("/shemot/es/") { 404 to "" }
            val folder = emptyFolder()

            CorpusUpdater(
                origine = site.racine + "/",
                dossier = folder,
                rapporteur = SilentReporter,
                languages = listOf("en-GB", "en"),
                manifesteEmbarque = { """{"generatedAt":"2026-12-01T00:00:00Z"}""" },
            ).synchroniser()

            for (path in listOf("shemot/en-GB/index.json", "shemot/en-GB/a.json", "shemot/en/index.json", "shemot/en/a.json")) {
                assertTrue("$path n'est pas posé", File(folder, path).isFile)
            }
            assertEquals("l'espagnol a été demandé", 0, site.recu("/shemot/es/").appels.get())
            // Toute la chaîne est posée : l'estampille l'est aussi.
            assertEquals("2026-12-24T10:00:00Z", File(folder, "estampille.txt").readText())

            // Et ce qui est posé se lit dans la variante.
            val repository = repository(
                bundle = mapOf("shemot/index.json" to frenchIndex),
                languages = listOf("en-GB", "en"),
                disk = folder,
            )
            assertEquals("Honoured father.", text(repository.definition("ʾavram")))
        }
    }

    /**
     * L'estampille dit « le dossier porte la génération du tant » : pour un
     * lecteur britannique, la génération, c'est **les deux** dossiers.
     */
    @Test
    fun `l estampille exige toute la chaine`() {
        val m = json.decodeFromString<CorpusUpdater.Manifeste>(publish(null, siteLanguages))
        val french = m.toutPour(emptyList()).associate { (local, e) -> local to e.empreinte }
        val english = m.toutPour(listOf("en")).associate { (local, e) -> local to e.empreinte }
        val all = m.toutPour(listOf("en-GB", "en")).associate { (local, e) -> local to e.empreinte }

        assertTrue(m.entierementPose(all, listOf("en-GB", "en")))
        assertFalse("entier sans en-GB", m.entierementPose(english, listOf("en-GB", "en")))
        assertFalse("entier sans en", m.entierementPose(all - "shemot/en/index.json", listOf("en-GB", "en")))
        assertFalse(m.entierementPose(french, listOf("en-GB", "en")))
        assertFalse("l'espagnol est pris", all.keys.any { it.startsWith("shemot/es/") })
    }
}

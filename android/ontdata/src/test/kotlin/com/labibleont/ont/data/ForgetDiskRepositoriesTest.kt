package com.labibleont.ont.data

import com.labibleont.ont.data.remote.DiskPrononciationRepository
import com.labibleont.ont.data.remote.DiskSearchIndex
import com.labibleont.ont.data.remote.DiskSourcesRepository
import com.labibleont.ont.data.remote.Generations
import com.labibleont.ont.data.remote.SourcesUpdater
import com.labibleont.ont.data.schema.PrononciationFile
import com.labibleont.ont.data.schema.RecordKind
import com.labibleont.ont.data.schema.SearchFile
import com.labibleont.ont.data.schema.SearchRecord
import com.labibleont.ont.data.schema.ontJson
import com.labibleont.ont.kit.ports.SearchIndex
import com.labibleont.ont.kit.ports.SourcesRepository
import com.labibleont.ont.kit.search.SearchRecord as DomainSearchRecord
import com.labibleont.ont.kit.sources.BookSources
import com.labibleont.ont.kit.sources.SourceUnit
import java.io.File
import java.nio.file.Files
import kotlinx.serialization.encodeToString
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * **L'oubli relit le disque, et seul l'oubli le fait.**
 *
 * Les dépôts disque mémorisaient par `by lazy`, qui ne s'oublie pas : un
 * fichier remplacé par la tâche de fond restait invisible jusqu'au lancement
 * suivant. Chaque épreuve suit le même geste — écrire, lire, remplacer le
 * fichier, relire **sans** oublier (l'ancien : le cache tient, c'est voulu),
 * oublier, relire (le neuf).
 *
 * La moitié « sans oubli » compte autant que l'autre : un dépôt qui ne
 * mémoriserait plus rien passerait la seconde moitié et paierait une lecture
 * de 640 Ko à chaque recherche.
 *
 * Le lexique et les fiches (`DiskGlossaryRepository`, `DiskShemotRepository`)
 * n'ont pas d'épreuve ici : ils ne se construisent pas sans `Context`, et deux
 * branches voisines réécrivent leurs constructeurs. Ils emploient le même
 * [com.labibleont.ont.data.remote.ForgettableLazy] que la feuille et l'index,
 * éprouvé ci-dessous.
 */
class ForgetDiskRepositoriesTest {

    private val dir: File = Files.createTempDirectory("oubli").toFile()

    @After
    fun cleanUp() {
        dir.deleteRecursively()
    }

    @Test
    fun `the pronunciation sheet is reread only after forgetting`() {
        fun write(title: String) = File(dir, "prononciation.json")
            .writeText(ontJson.encodeToString(PrononciationFile(schema = 1, title = title, blocks = emptyList())))

        write("ancienne")
        val repository = DiskPrononciationRepository(dir, duBundle = { null })
        assertEquals("ancienne", repository.feuille()?.titre)

        write("neuve")
        assertEquals("sans oubli, le cache tient", "ancienne", repository.feuille()?.titre)

        repository.oublier()
        assertEquals("neuve", repository.feuille()?.titre)
    }

    @Test
    fun `the search index is reread only after forgetting`() {
        fun write(text: String) = File(dir, "search.json").writeText(
            ontJson.encodeToString(
                SearchFile(
                    schema = 1,
                    records = listOf(
                        SearchRecord(
                            b = "bereshit", c = "bereshit-1", v = 1, k = RecordKind.VERSE,
                            t = text, g = "", h = "", l = emptyList(), x = text,
                        ),
                    ),
                ),
            ),
        )

        write("ancienne")
        val index = DiskSearchIndex(dir, EmptyIndex)
        assertEquals("ancienne", index.records().single().t)

        write("neuve")
        assertEquals("sans oubli, le cache tient", "ancienne", index.records().single().t)

        index.oublier()
        assertEquals("neuve", index.records().single().t)
    }

    /**
     * Les sources sont en **générations** : la neuve est un autre dossier. Un
     * oubli qui ne ferait que vider le cache relirait l'ancienne génération,
     * toujours sur le disque jusqu'à la purge du lancement suivant.
     */
    @Test
    fun `after forgetting, the sources repository reads the newly designated generation`() {
        val root = File(dir, "sources").apply { mkdirs() }
        val corpus = File(dir, "corpus").apply { mkdirs() }
        val first = generation(root, witnessName = "génération lue au lancement")
        Generations.designate(root, first.name)

        val launchDir = SourcesUpdater.directoryToRead(null, root, corpus)
        assertEquals(first, launchDir)
        val repository = DiskSourcesRepository(launchDir, { SourcesUpdater.directoryToRead(null, root, corpus) }, MutePackage)
        assertEquals("génération lue au lancement", witnessName(repository))

        // La tâche de fond désigne une génération neuve ; l'ancienne reste.
        val second = generation(root, witnessName = "génération neuve")
        Generations.designate(root, second.name)
        assertEquals("sans oubli, la génération du lancement", "génération lue au lancement", witnessName(repository))

        repository.oublier()
        assertEquals("génération neuve", witnessName(repository))
    }

    // ── L'outillage ───────────────────────────────────────────────────────

    /** Une génération complète, minimale : un manifeste et son estampille. */
    private fun generation(root: File, witnessName: String): File {
        val generation = File(root, "gen-${java.util.UUID.randomUUID()}")
        File(generation, "sources").mkdirs()
        File(generation, "sources/manifeste.json").writeText(
            """
            {"schema":1,"genere":"2026-12-24T00:00:00Z",
             "temoins":{"he-wlc":{"nom":"$witnessName","langue":"he","attribution":""}},
             "livres":{"bereshit":{"temoins":{"he-wlc":{"chemin":"sources/he-wlc/bereshit.json","octets":1,"sha256":"${"a".repeat(64)}"}}}}}
            """.trimIndent(),
        )
        File(generation, "estampille.txt").writeText("2026-12-24T00:00:00Z")
        return generation
    }

    private fun witnessName(repository: SourcesRepository): String? =
        (repository.sources("bereshit") as? BookSources.Witnesses)?.witnesses?.single()?.name

    private object EmptyIndex : SearchIndex {
        override fun records(): List<DomainSearchRecord> = emptyList()
    }

    /** Un paquet sans rien : tout ce qui se lit vient du disque. */
    private object MutePackage : SourcesRepository {
        override fun sources(book: String): BookSources = BookSources.None(null)
        override fun witnessesInUse() = emptyList<com.labibleont.ont.kit.sources.Witness>()
        override fun unit(book: String, witness: String, unit: String): SourceUnit? = null
    }
}

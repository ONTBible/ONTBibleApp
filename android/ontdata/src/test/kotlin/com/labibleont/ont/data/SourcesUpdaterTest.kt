package com.labibleont.ont.data

import com.labibleont.ont.data.bundle.SourceFileRef
import com.labibleont.ont.data.remote.DiskSourcesRepository
import com.labibleont.ont.data.remote.SourcesUpdater
import com.labibleont.ont.data.remote.SourcesUpdater.Result
import com.labibleont.ont.kit.ports.SourcesRepository
import com.labibleont.ont.kit.sources.BookSources
import com.labibleont.ont.kit.sources.SourceUnit
import java.io.File
import java.nio.file.Files
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonObject
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

/**
 * **La mise à jour des sources, éprouvée génération par génération** — le
 * pendant de `SourcesUpdaterTests` d'iOS, cas par cas.
 *
 * Les fixtures sont **celles d'iOS**, le fichier émis par le pipeline copié tel
 * quel (A07 : « tester à partir d'un véritable fichier ») ; les lire là plutôt
 * qu'en recopier une seconde garde les deux plateformes sur la même forme.
 *
 * Le réseau est un vrai serveur sur `127.0.0.1` ([ServeurDEpreuve]) : chaque
 * octet traverse le `HttpURLConnection` livré. Chaque garde est éprouvée
 * **capable de refuser** — une garde qui ne trouve rien à comparer et passe en
 * silence est la famille de défauts que l'audit a nommée trois fois.
 */
class SourcesUpdaterTest {

    private val serveur = ServeurDEpreuve()
    private val dossier: File = Files.createTempDirectory("sources-updater").toFile()

    /** Ce que « le site » sert ; mutable, parce qu'un chemin ne se route qu'une fois. */
    private var manifestePublie: ByteArray? = null
    private var bereshitPublie: ByteArray? = null

    init {
        serveur.routeBytes(MANIFESTE) { manifestePublie?.let { 200 to it } ?: (404 to ByteArray(0)) }
        serveur.routeBytes(BERESHIT) { bereshitPublie?.let { 200 to it } ?: (404 to ByteArray(0)) }
    }

    @After
    fun fermer() {
        serveur.close()
        dossier.deleteRecursively()
    }

    private fun updater(plancher: String? = "2026-09-10T00:00:00Z") =
        SourcesUpdater("${serveur.racine}/", dossier, plancher)

    private fun servir(genere: String? = "2026-09-11T17:23:15Z", bereshit: ByteArray? = fixture("he-wlc/bereshit.json")) {
        manifestePublie = manifeste(genere)
        bereshitPublie = bereshit
    }

    private val actif: File? get() = SourcesUpdater.activeGeneration(dossier)

    private fun generations(): List<String> =
        dossier.listFiles().orEmpty().filter { it.isDirectory && it.name.startsWith("gen-") }.map { it.name }

    // ── Le décodage du vrai fichier ───────────────────────────────────────

    @Test
    fun `le manifeste emis par le pipeline annonce bereshit en hebreu, et lui seul`() {
        val annonces = SourcesUpdater.announcedFiles(
            com.labibleont.ont.data.schema.ontJson.decodeFromString(
                com.labibleont.ont.data.bundle.SourcesManifestFile.serializer(),
                fixture("manifeste.json").decodeToString(),
            ),
        )
        // Six livres à `temoins` vides : leur absence est déclarée, la
        // complétude ne les attend pas.
        assertEquals(listOf("sources/he-wlc/bereshit.json"), annonces.map { it.path })
        assertEquals(64, annonces.single().sha256.length)
    }

    // ── La génération qui passe ───────────────────────────────────────────

    @Test
    fun `une generation complete bascule, l estampille en dernier`() {
        servir()
        val manifeste = manifestePublie!!

        assertEquals(Result.Installed(1), updater().synchronize())

        val actif = actif ?: return fail("aucune génération active")
        assertArrayEquals(fixture("he-wlc/bereshit.json"), File(actif, "sources/he-wlc/bereshit.json").readBytes())
        // Le manifeste est posé dans ses octets reçus — pas re-sérialisé.
        assertArrayEquals(manifeste, File(actif, "sources/manifeste.json").readBytes())
        assertEquals("2026-09-11T17:23:15Z", File(actif, "estampille.txt").readText())
        // Aucun candidat orphelin : la seule génération est la désignée.
        assertEquals(listOf(actif.name), generations())
    }

    @Test
    fun `rien de neuf ne coute qu une requete et ne touche a rien`() {
        servir()
        assertEquals(Result.Installed(1), updater().synchronize())
        val avant = actif
        // La même publication, resservie : l'actif la porte déjà.
        assertEquals(Result.NothingNew, updater().synchronize())
        assertEquals(1, serveur.recu(BERESHIT).appels.get())
        assertEquals(avant, actif)
        assertFalse(Result.NothingNew.isRefusal)
    }

    // ── Les gardes, chacune prouvée capable de refuser ────────────────────

    @Test
    fun `un contenu faux de meme taille jette le candidat entier`() {
        val abime = fixture("he-wlc/bereshit.json").copyOf()
        abime[abime.size / 2] = (abime[abime.size / 2].toInt() xor 0xFF).toByte() // même longueur, autre empreinte
        servir(bereshit = abime)

        val issue = updater().synchronize()
        val motif = (issue as? Result.IncompleteGeneration)?.reason ?: return fail("attendu IncompleteGeneration, obtenu $issue")
        // Le motif nomme le fichier et sa taille : c'est ce qu'un lecteur du
        // journal a besoin de savoir.
        assertTrue(motif, motif.contains("he-wlc/bereshit.json"))
        assertTrue(motif, motif.contains("empreinte fausse"))
        assertTrue("la taille reçue doit être dite", motif.contains("${abime.size}"))
        assertNull(actif)
        assertTrue("rien n'est installé, rien ne traîne", generations().isEmpty())
    }

    @Test
    fun `une taille inattendue porte les deux nombres`() {
        val entier = fixture("he-wlc/bereshit.json")
        servir(bereshit = entier.copyOf(1204))

        val issue = updater().synchronize()
        val motif = (issue as? Result.IncompleteGeneration)?.reason ?: return fail("attendu IncompleteGeneration, obtenu $issue")
        assertTrue(motif, motif.contains("1204 octets reçus"))
        assertTrue(motif, motif.contains("${entier.size} annoncés"))
        assertNull(actif)
        assertTrue(generations().isEmpty())
    }

    @Test
    fun `un fichier manquant ne bascule rien`() {
        servir(bereshit = null) // 404
        val issue = updater().synchronize()
        assertTrue("attendu IncompleteGeneration, obtenu $issue", issue is Result.IncompleteGeneration)
        assertTrue(issue.isRefusal)
        assertTrue((issue as Result.IncompleteGeneration).reason.contains("404"))
        assertNull(actif)
        assertTrue(generations().isEmpty())
    }

    @Test
    fun `un manifeste sans date est indecidable, donc refuse`() {
        servir(genere = null)
        assertEquals(Result.UndecidableDate, updater().synchronize())
        assertNull(actif)
        // Une forme voisine n'est pas une date : elle s'ordonnerait n'importe comment.
        servir(genere = "2026-09-11")
        assertEquals(Result.UndecidableDate, updater().synchronize())
        assertNull(actif)
        assertEquals("aucun octet demandé pour une date indécidable", 0, serveur.recu(BERESHIT).appels.get())
    }

    @Test
    fun `une publication sous le plancher, ou au niveau, est refusee`() {
        servir(genere = "2026-09-11T17:23:15Z")
        assertEquals(Result.NothingNew, updater(plancher = "2026-09-12T00:00:00Z").synchronize())
        assertNull(actif)
        // L'égalité n'est pas « plus récent » : le paquet porte déjà cette génération.
        assertEquals(Result.NothingNew, updater(plancher = "2026-09-11T17:23:15Z").synchronize())
        assertNull(actif)
        assertEquals(0, serveur.recu(BERESHIT).appels.get())
    }

    @Test
    fun `un plancher illisible se nomme, il n est pas le repos`() {
        servir()
        val issue = updater(plancher = "pas-une-date").synchronize()
        assertEquals(Result.UnreadableFloor, issue)
        assertTrue("un gel programmé doit se lire comme un refus", issue.isRefusal)
        assertEquals(Result.UnreadableFloor, updater(plancher = null).synchronize())
        assertNull(actif)
    }

    @Test
    fun `une publication plus vieille que l actif, ou egale, est refusee - le scenario A08`() {
        // V1 = plancher, V3 = téléchargée et active, V2 = publiée ensuite.
        // Ne comparer qu'au paquet laisserait V2 recouvrir V3.
        servir(genere = "2026-09-11T17:23:15Z")
        assertEquals(Result.Installed(1), updater(plancher = "2026-09-01T00:00:00Z").synchronize())

        servir(genere = "2026-09-05T00:00:00Z")
        assertEquals(Result.NothingNew, updater(plancher = "2026-09-01T00:00:00Z").synchronize())
        servir(genere = "2026-09-11T17:23:15Z")
        assertEquals(Result.NothingNew, updater(plancher = "2026-09-01T00:00:00Z").synchronize())
        assertEquals("l'actif garde sa génération", "2026-09-11T17:23:15Z", File(actif!!, "estampille.txt").readText())
        assertEquals(1, serveur.recu(BERESHIT).appels.get())
    }

    @Test
    fun `une publication plus neuve que l actif le remplace d un bloc`() {
        servir(genere = "2026-09-11T17:23:15Z")
        assertEquals(Result.Installed(1), updater().synchronize())
        val ancienne = actif!!
        servir(genere = "2026-09-12T08:00:00Z")
        assertEquals(Result.Installed(1), updater().synchronize())
        assertEquals("2026-09-12T08:00:00Z", File(actif!!, "estampille.txt").readText())
        assertTrue(actif != ancienne)
        // L'ancienne reste jusqu'au lancement suivant : l'app en cours la lit.
        assertTrue(ancienne.isDirectory)
        SourcesUpdater.purge(dossier, inUse = null)
        assertFalse(ancienne.exists())
        assertEquals(listOf(actif!!.name), generations())
    }

    @Test
    fun `deux annonces sur le meme chemin se percutent - refusees avant tout octet`() {
        val objet = Json.parseToJsonElement(fixture("manifeste.json").decodeToString()).jsonObject
        val livres = objet["livres"]!!.jsonObject
        val percute = JsonObject(
            objet + mapOf(
                "genere" to JsonPrimitive("2026-09-16T00:00:00Z"),
                "livres" to JsonObject(
                    livres + mapOf(
                        // Un second livre annonce LE chemin de bereshit, sous une autre empreinte.
                        "doublon" to buildJsonObject {
                            putJsonObject("temoins") {
                                putJsonObject("he-wlc") {
                                    put("chemin", "sources/he-wlc/bereshit.json")
                                    put("octets", 3)
                                    put("sha256", "a".repeat(64))
                                }
                            }
                        },
                    ),
                ),
            ),
        )
        manifestePublie = percute.toString().toByteArray()
        bereshitPublie = fixture("he-wlc/bereshit.json")

        val issue = updater().synchronize()
        val motif = (issue as? Result.IncompleteGeneration)?.reason ?: return fail("attendu IncompleteGeneration, obtenu $issue")
        assertTrue(motif, motif.contains("deux fois"))
        assertNull(actif)
        assertEquals(0, serveur.recu(BERESHIT).appels.get())
    }

    @Test
    fun `un chemin reserve ou evade est une percussion, pas un fichier`() {
        fun annonce(chemin: String) = listOf(SourceFileRef(path = chemin, bytes = 1, sha256 = "a".repeat(64)))
        // Réservés : l'updater écrit lui-même ces deux noms.
        assertNotNull(SourcesUpdater.collision(annonce("sources/manifeste.json")))
        assertNotNull(SourcesUpdater.collision(annonce("estampille.txt")))
        // Évadés : la bascule n'emporte que la génération.
        assertNotNull(SourcesUpdater.collision(annonce("sources/../../evade.json")))
        assertNotNull(SourcesUpdater.collision(annonce("/tmp/absolu.json")))
        // Et le chemin légitime passe — la garde discrimine, elle ne bloque pas.
        assertNull(SourcesUpdater.collision(annonce("sources/he-wlc/bereshit.json")))
    }

    @Test
    fun `un chemin evade dans un manifeste publie n ecrit rien hors du dossier`() {
        val objet = Json.parseToJsonElement(fixture("manifeste.json").decodeToString()).jsonObject
        val evade = buildJsonObject {
            objet.forEach { (k, v) -> put(k, v) }
            put("genere", "2026-09-16T00:00:00Z")
            putJsonObject("livres") {
                putJsonObject("bereshit") {
                    putJsonObject("temoins") {
                        putJsonObject("he-wlc") {
                            put("chemin", "sources/../../evade.json")
                            put("octets", 3)
                            put("sha256", "a".repeat(64))
                        }
                    }
                }
            }
        }
        manifestePublie = evade.toString().toByteArray()
        val issue = updater().synchronize()
        val motif = (issue as? Result.IncompleteGeneration)?.reason ?: return fail("attendu IncompleteGeneration, obtenu $issue")
        assertTrue(motif, motif.contains("hors du candidat"))
        assertFalse(File(dossier.parentFile, "evade.json").exists())
        assertNull(actif)
    }

    @Test
    fun `un schema inconnu remonte au lieu de se taire`() {
        val objet = Json.parseToJsonElement(fixture("manifeste.json").decodeToString()).jsonObject
        manifestePublie = JsonObject(objet + ("schema" to JsonPrimitive(2))).toString().toByteArray()
        try {
            updater().synchronize()
            fail("un schéma inconnu doit lever")
        } catch (e: SourcesUpdater.UnsupportedSchema) {
            assertEquals(2, e.version)
        }
        assertNull(actif)
    }

    @Test
    fun `un manifeste injoignable n est pas le repos`() {
        // Rien de servi : 404 sur le manifeste.
        val issue = updater().synchronize()
        assertEquals(Result.ManifestUnreachable, issue)
        assertTrue(issue.isRefusal)
        manifestePublie = "{pas du json".toByteArray()
        assertEquals(Result.ManifestUnreachable, updater().synchronize())
    }

    // ── La bascule : tout ou rien ─────────────────────────────────────────

    @Test
    fun `un echec au milieu laisse l actif intact, octet pour octet`() {
        servir(genere = "2026-09-11T17:23:15Z")
        assertEquals(Result.Installed(1), updater().synchronize())
        val avant = actif!!
        val octetsAvant = File(avant, "sources/he-wlc/bereshit.json").readBytes()

        // Une génération plus neuve, dont le fichier ne prouve pas son empreinte.
        val abime = fixture("he-wlc/bereshit.json").copyOf()
        abime[10] = (abime[10].toInt() xor 0x01).toByte()
        servir(genere = "2026-09-12T00:00:00Z", bereshit = abime)
        assertTrue(updater().synchronize() is Result.IncompleteGeneration)

        assertEquals(avant, actif)
        assertArrayEquals(octetsAvant, File(avant, "sources/he-wlc/bereshit.json").readBytes())
        assertEquals("2026-09-11T17:23:15Z", File(avant, "estampille.txt").readText())
        assertEquals("le candidat raté est parti", listOf(avant.name), generations())
    }

    @Test
    fun `une designation refusee se nomme et ne laisse rien`() {
        // Le pointeur est un dossier non vide : le `rename` atomique ne peut
        // pas le remplacer — un disque qui refuse, à la façon de Linux.
        File(dossier, "actif/bloque").mkdirs()
        File(dossier, "actif/bloque/x").writeText("x")
        servir()
        val issue = updater().synchronize()
        assertTrue("attendu SwitchRefused, obtenu $issue", issue is Result.SwitchRefused)
        assertTrue(issue.isRefusal)
        assertTrue(generations().isEmpty())
    }

    @Test
    fun `une generation sans estampille n est jamais lue, meme designee`() {
        val orpheline = File(dossier, "gen-orpheline").apply { mkdirs() }
        File(orpheline, "sources").mkdirs()
        File(orpheline, "sources/manifeste.json").writeBytes(fixture("manifeste.json"))
        File(dossier, "actif").writeText("gen-orpheline")
        assertNull(SourcesUpdater.activeGeneration(dossier))
        // Et elle ne bloque pas l'arrivée d'une vraie.
        servir()
        assertEquals(Result.Installed(1), updater().synchronize())
        assertEquals("2026-09-11T17:23:15Z", File(actif!!, "estampille.txt").readText())
    }

    // ── La purge au lancement ─────────────────────────────────────────────

    @Test
    fun `la purge ecarte une generation sous le plancher, et elle seule`() {
        fun poser(estampille: String?): File {
            val nom = "gen-${System.nanoTime()}"
            val g = File(dossier, nom).apply { mkdirs() }
            estampille?.let { File(g, "estampille.txt").writeText(it) }
            File(dossier, "actif").writeText(nom)
            return g
        }
        val plancher = "2026-09-10T00:00:00Z"

        // Sous le plancher : purgée.
        var g = poser("2026-09-01T00:00:00Z")
        SourcesUpdater.purgeIfBundleIsNewer(dossier, plancher)
        assertFalse(g.exists())
        assertNull(actif)

        // Sans estampille : une génération que personne n'a datée date d'avant ce code.
        g = poser(null)
        SourcesUpdater.purgeIfBundleIsNewer(dossier, plancher)
        assertFalse(g.exists())

        // Au niveau ou au-dessus : gardée.
        g = poser(plancher)
        SourcesUpdater.purgeIfBundleIsNewer(dossier, plancher)
        assertTrue(g.exists())
        assertEquals(g, actif)

        // Sans plancher lisible, on ne purge pas : détruire sur une absence
        // d'information serait décider sur du silence.
        g = poser("2026-09-01T00:00:00Z")
        SourcesUpdater.purgeIfBundleIsNewer(dossier, null)
        SourcesUpdater.purgeIfBundleIsNewer(dossier, "pas-une-date")
        assertTrue(g.exists())
    }

    @Test
    fun `apres la purge, le paquet repond a la place de la generation perimee`() {
        servir(genere = "2026-09-11T17:23:15Z")
        assertEquals(Result.Installed(1), updater(plancher = "2026-09-01T00:00:00Z").synchronize())
        // Une mise à jour de l'app embarque un paquet plus neuf.
        SourcesUpdater.purgeIfBundleIsNewer(dossier, "2026-09-20T00:00:00Z")
        val corpus = Files.createTempDirectory("corpus").toFile()
        try {
            assertEquals(corpus, SourcesUpdater.directoryToRead(null, dossier, corpus))
            val depot = DiskSourcesRepository(SourcesUpdater.directoryToRead(null, dossier, corpus), PaquetTemoin)
            assertEquals("le paquet", depot.sources("bereshit").availableWitnesses.single().name)
        } finally {
            corpus.deleteRecursively()
        }
    }

    // ── Le côté lecture ───────────────────────────────────────────────────

    @Test
    fun `la lecture voit la generation neuve, puis l atelier s il porte des sources`() {
        val corpus = Files.createTempDirectory("corpus").toFile()
        val atelier = Files.createTempDirectory("atelier-gen").toFile()
        try {
            // Rien de téléchargé : le dossier du corpus, donc le paquet.
            assertEquals(corpus, SourcesUpdater.directoryToRead(null, dossier, corpus))

            servir()
            assertEquals(Result.Installed(1), updater().synchronize())
            val lu = SourcesUpdater.directoryToRead(null, dossier, corpus)
            assertEquals(actif, lu)
            val depot = DiskSourcesRepository(lu, PaquetTemoin)
            assertTrue(depot.sources("bereshit") is BookSources.Witnesses)
            val unite = depot.unit("bereshit", "he-wlc", "bereshit-1") ?: return fail("l'unité doit se lire du disque")
            assertTrue("le texte vient de la génération téléchargée", unite.verses.isNotEmpty())
            assertFalse(unite.witness.name == "le paquet")

            // Un atelier sans sources ne masque pas la génération téléchargée…
            assertEquals(actif, SourcesUpdater.directoryToRead(atelier, dossier, corpus))
            // …un atelier qui en porte l'emporte, comme le dossier du corpus sur iOS.
            File(atelier, "sources").mkdirs()
            File(atelier, "sources/manifeste.json").writeBytes(fixture("manifeste.json"))
            assertEquals(atelier, SourcesUpdater.directoryToRead(atelier, dossier, corpus))
        } finally {
            corpus.deleteRecursively()
            atelier.deleteRecursively()
        }
    }

    @Test
    fun `la purge des generations garde la designee et celle qu on lit`() {
        servir(genere = "2026-09-11T17:23:15Z")
        updater().synchronize()
        val lue = actif!!
        servir(genere = "2026-09-12T00:00:00Z")
        updater().synchronize()
        val designee = actif!!
        File(dossier, "gen-orpheline").mkdirs()
        SourcesUpdater.purge(dossier, inUse = lue)
        assertEquals(setOf(lue.name, designee.name), generations().toSet())
    }

    // ── L'outillage ───────────────────────────────────────────────────────

    /** Un paquet qui se reconnaît à son nom de témoin. */
    private object PaquetTemoin : SourcesRepository {
        override fun witnessesInUse() = emptyList<com.labibleont.ont.kit.sources.Witness>()
        override fun sources(book: String): BookSources = BookSources.Witnesses(
            listOf(
                com.labibleont.ont.kit.sources.Witness(
                    key = "he-wlc",
                    name = "le paquet",
                    language = com.labibleont.ont.kit.sources.SourceLanguage("he"),
                    attribution = "",
                    degree = null,
                ),
            ),
        )
        override fun unit(book: String, witness: String, unit: String): SourceUnit? = null
    }

    private companion object {
        const val MANIFESTE = "/sources/manifeste.json"
        const val BERESHIT = "/sources/he-wlc/bereshit.json"

        /** Les fixtures d'iOS : le fichier **émis par le pipeline**, copié tel quel. */
        val FIXTURES = File("../../app/Packages/ONTData/Tests/ONTDataTests/Fixtures/sources")

        fun fixture(chemin: String): ByteArray = File(FIXTURES, chemin).readBytes()

        /**
         * Le manifeste publié d'un scénario : la fixture réelle, plus la date.
         * Re-sérialisé, et c'est acceptable **ici seulement** : le manifeste
         * n'est prouvé par aucune empreinte — ce sont les livres qui le sont.
         */
        fun manifeste(genere: String?): ByteArray {
            val objet = Json.parseToJsonElement(fixture("manifeste.json").decodeToString()).jsonObject
            val sans = objet - "genere"
            val avec = if (genere == null) sans else sans + ("genere" to JsonPrimitive(genere))
            return JsonObject(avec).toString().toByteArray()
        }
    }
}

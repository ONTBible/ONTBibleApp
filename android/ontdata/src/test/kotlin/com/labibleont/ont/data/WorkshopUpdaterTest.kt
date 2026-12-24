package com.labibleont.ont.data

import com.labibleont.ont.data.remote.WorkshopUpdater
import com.labibleont.ont.data.remote.WorkshopUpdater.Resultat
import java.io.File
import java.nio.file.Files
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

/**
 * L'atelier sur Android — le pendant d'`AtelierUpdaterTests` d'iOS, contre un
 * serveur local. Les livres sont **fictifs** : rien de l'atelier ne paraît
 * dans le dépôt public.
 */
class WorkshopUpdaterTest {

    private val serveur = ServeurDEpreuve()
    private val dossier: File = Files.createTempDirectory("atelier").toFile()

    @After
    fun fermer() {
        serveur.close()
        dossier.deleteRecursively()
        File(dossier.parentFile, "${dossier.name}-a-oublier").delete()
    }

    private fun updater(jeton: String? = "jwt") = WorkshopUpdater(serveur.racine, dossier, { jeton })

    private fun manifeste(empreinte: String = "e1", unites: Int = 2, genere: String = "2026-12-16T10:00:00Z") =
        """{"genere":"$genere","unites":$unites,"empreinte":"$empreinte","octets":120}"""

    /** Une enveloppe à deux livres fictifs, dont un entier trop grand pour un `Double`. */
    private fun enveloppe(unites: Int = 2, chemin: String = "books/livre-fictif.json") =
        """{"genere":"2026-12-16T10:00:00Z","unites":$unites,"fichiers":{
            "corpus.json":{"t":"corpus","titre":"Un corpus fictif"},
            "$chemin":{"t":"book","n":9007199254740993,"versets":[1,2.5,null,true]}
        }}"""

    private fun servir(manifeste: String = manifeste(), corpus: String = enveloppe(), gzip: Boolean = false) {
        serveur.route("/workshop/manifest") { 200 to manifeste }
        serveur.route("/workshop", gzip = gzip) { 200 to corpus }
    }

    private fun echoue(bloc: () -> Unit): WorkshopUpdater.Echec {
        try {
            bloc()
        } catch (e: WorkshopUpdater.Echec) {
            return e
        }
        fail("le passage devait échouer")
        error("inatteignable")
    }

    @Test
    fun `sans jeton rien n est demande`() {
        servir()
        assertEquals(Resultat.PasConcerne, updater(jeton = null).synchroniser())
        assertEquals(0, serveur.recu("/workshop/manifest").appels.get())
    }

    @Test
    fun `un atelier neuf est pose dans une generation designee`() {
        servir()
        val resultat = updater().synchroniser()
        assertTrue(resultat is Resultat.Posee)
        assertEquals("Bearer jwt", serveur.recu("/workshop/manifest").autorisation)
        assertEquals("e1", WorkshopUpdater.manifestePose(dossier)?.empreinte)
        val generation = WorkshopUpdater.generationActive(dossier)!!
        assertTrue(File(generation, "corpus.json").readText().contains("\"t\":\"corpus\""))
    }

    /** Un transporteur qui passerait par un `Double` écrirait …992. */
    @Test
    fun `un grand entier traverse sans perte`() {
        servir()
        updater().synchroniser()
        val livre = File(WorkshopUpdater.generationActive(dossier), "books/livre-fictif.json").readText()
        assertTrue(livre, livre.contains("9007199254740993"))
    }

    /**
     * **Le pointeur, au-delà de 6 Mo** (23 décembre 2026). La requête vers
     * l'objet ne porte pas `Authorization` : S3 rend `400` à une URL signée qui
     * arrive avec un `Bearer`. Et le backend, lui, est prié de rendre l'adresse.
     */
    @Test
    fun `par le pointeur l objet se telecharge sans le jeton du compte`() {
        serveur.route("/workshop/manifest") { 200 to manifeste() }
        serveur.route("/objet-signe", gzip = true) { 200 to enveloppe() }
        serveur.route("/workshop", typeDeContenu = WorkshopUpdater.TYPE_DU_POINTEUR) {
            200 to """{"url":"${serveur.racine}/objet-signe?X-Amz-Signature=fictive","etag":"\"e1\""}"""
        }

        val resultat = updater("jeton-du-compte").synchroniser()

        assertTrue("l'atelier n'a pas été posé : $resultat", resultat is Resultat.Posee)
        assertEquals("Bearer jeton-du-compte", serveur.recu("/workshop").autorisation)
        assertTrue(
            "le backend n'a pas été prié de rendre le pointeur",
            serveur.recu("/workshop").accepte?.contains(WorkshopUpdater.TYPE_DU_POINTEUR) == true,
        )
        assertEquals("l'objet n'a pas été demandé", 1, serveur.recu("/objet-signe").appels.get())
        assertNull("le jeton du compte est parti vers l'objet", serveur.recu("/objet-signe").autorisation)
    }

    /** Un serveur d'avant le pointeur — ou un paquet servi depuis le zip — rend le corps : adopté comme hier. */
    @Test
    fun `un serveur qui rend le corps est lu comme avant`() {
        servir(gzip = true)
        serveur.route("/objet-signe") { 200 to enveloppe() }

        assertTrue(updater().synchroniser() is Resultat.Posee)
        assertEquals(0, serveur.recu("/objet-signe").appels.get())
    }

    @Test
    fun `le corps gzip est decompresse`() {
        servir(gzip = true)
        assertTrue(updater().synchroniser() is Resultat.Posee)
    }

    @Test
    fun `la meme empreinte ne retelecharge pas`() {
        servir()
        updater().synchroniser()
        assertEquals(Resultat.DejaAJour, updater().synchroniser())
        assertEquals(1, serveur.recu("/workshop").appels.get())
    }

    @Test
    fun `401 et 503 ne sont pas des erreurs et gardent l atelier`() {
        servir()
        updater().synchroniser()
        for (statut in listOf(401, 503)) {
            val autre = ServeurDEpreuve().apply { route("/workshop/manifest") { statut to "" } }
            val resultat = WorkshopUpdater(autre.racine, dossier, { "jwt" }).synchroniser()
            autre.close()
            assertEquals(Resultat.PasConcerne, resultat)
            assertEquals("e1", WorkshopUpdater.manifestePose(dossier)?.empreinte)
            assertTrue(!File(dossier.parentFile, "${dossier.name}-a-oublier").exists())
        }
    }

    /**
     * Le droit retiré : l'atelier est **marqué**, rien n'est effacé pendant la
     * session ; le lancement suivant efface et retire la marque (iOS #717).
     */
    @Test
    fun `403 marque l atelier et le lancement suivant l efface`() {
        servir()
        updater().synchroniser()
        val autre = ServeurDEpreuve().apply { route("/workshop/manifest") { 403 to "" } }
        val resultat = WorkshopUpdater(autre.racine, dossier, { "jwt" }).synchroniser()
        autre.close()
        assertEquals(Resultat.Retire, resultat)
        val marque = File(dossier.parentFile, "${dossier.name}-a-oublier")
        assertTrue(marque.exists())
        assertEquals("e1", WorkshopUpdater.manifestePose(dossier)?.empreinte)
        WorkshopUpdater.appliquerLOubli(dossier)
        assertNull(WorkshopUpdater.manifestePose(dossier))
        assertTrue(!dossier.exists() && !marque.exists())
    }

    @Test
    fun `sans marque le lancement garde l atelier`() {
        servir()
        updater().synchroniser()
        WorkshopUpdater.appliquerLOubli(dossier)
        assertEquals("e1", WorkshopUpdater.manifestePose(dossier)?.empreinte)
    }

    @Test
    fun `une enveloppe tronquee n est pas adoptee et l ancien reste`() {
        servir()
        updater().synchroniser()
        val autre = ServeurDEpreuve().apply {
            route("/workshop/manifest") { 200 to manifeste(empreinte = "e2", unites = 3) }
            route("/workshop") { 200 to enveloppe(unites = 2) }
        }
        echoue { WorkshopUpdater(autre.racine, dossier, { "jwt" }).synchroniser() }
        autre.close()
        assertEquals("e1", WorkshopUpdater.manifestePose(dossier)?.empreinte)
        assertEquals(1, dossier.listFiles()!!.count { it.name.startsWith("gen-") })
    }

    @Test
    fun `un chemin qui sort de la generation est refuse`() {
        servir(corpus = enveloppe(chemin = "../evade.json"))
        echoue { updater().synchroniser() }
        assertNull(WorkshopUpdater.manifestePose(dossier))
        assertTrue(!File(dossier.parentFile, "evade.json").exists())
        assertEquals(0, dossier.listFiles().orEmpty().count { it.name.startsWith("gen-") })
    }

    @Test
    fun `un atelier sans date n est pas adopte`() {
        servir(manifeste = manifeste(genere = ""))
        echoue { updater().synchroniser() }
        assertEquals(0, serveur.recu("/workshop").appels.get())
    }

    @Test
    fun `la purge garde la designee et la lue`() {
        servir()
        updater().synchroniser()
        val premiere = WorkshopUpdater.generationActive(dossier)!!
        val autre = ServeurDEpreuve().apply {
            route("/workshop/manifest") { 200 to manifeste(empreinte = "e2") }
            route("/workshop") { 200 to enveloppe() }
        }
        WorkshopUpdater(autre.racine, dossier, { "jwt" }).synchroniser()
        autre.close()
        val seconde = WorkshopUpdater.generationActive(dossier)!!
        WorkshopUpdater.purger(dossier, lue = premiere)
        assertTrue(premiere.isDirectory && seconde.isDirectory)
        WorkshopUpdater.purger(dossier, lue = null)
        assertTrue(!premiere.exists() && seconde.isDirectory)
    }

    /** Un pointeur illisible ne désigne rien de sûr : la purge ne touche à rien. */
    @Test
    fun `un pointeur illisible ne purge rien`() {
        servir()
        updater().synchroniser()
        val designee = WorkshopUpdater.generationActive(dossier)!!
        val morte = File(dossier, "gen-morte").apply { mkdirs() }
        File(dossier, "actif").writeText("../ailleurs")
        WorkshopUpdater.purger(dossier, lue = null)
        assertTrue(designee.isDirectory && morte.isDirectory)
    }

    /** La désignée reste, même sans manifeste : la purge lit le pointeur, pas la complétude. */
    @Test
    fun `la designee incomplete n est pas purgee`() {
        val incomplete = File(dossier, "gen-incomplete").apply { mkdirs() }
        val morte = File(dossier, "gen-morte").apply { mkdirs() }
        File(dossier, "actif").writeText("gen-incomplete")
        WorkshopUpdater.purger(dossier, lue = null)
        assertTrue(incomplete.isDirectory)
        assertTrue(!morte.exists())
    }

    @Test
    fun `les ponts de l atelier se lisent dans son paquet`() {
        servir(corpus = """{"genere":"2026-12-16T10:00:00Z","unites":2,"fichiers":{
            "corpus.json":{"t":"corpus"},
            "ponts.json":{"un pont fictif":{"en":"a fictional bridge"}}
        }}""")
        updater().synchroniser()
        val ponts = WorkshopUpdater.workshopBridges(WorkshopUpdater.generationActive(dossier)!!)
        assertEquals("a fictional bridge", ponts["un pont fictif"]?.get("en"))
    }

    // ── « atelier » devient « workshop » (24 décembre 2026) ───────────────

    @Test
    fun `un backend d avant le renommage rend son pointeur sous l ancien nom`() {
        serveur.route("/workshop/manifest") { 200 to manifeste() }
        serveur.route("/objet-signe") { 200 to enveloppe() }
        serveur.route("/workshop", typeDeContenu = WorkshopUpdater.ANCIEN_TYPE_DU_POINTEUR) {
            200 to """{"url":"${serveur.racine}/objet-signe","etag":"\"e1\""}"""
        }

        assertTrue(updater().synchroniser() is Resultat.Posee)
        assertEquals("le pointeur d'avant n'a pas été suivi", 1, serveur.recu("/objet-signe").appels.get())
        val accepte = serveur.recu("/workshop").accepte.orEmpty()
        assertTrue("l'ancien nom n'est plus demandé : $accepte", WorkshopUpdater.ANCIEN_TYPE_DU_POINTEUR in accepte)
        assertTrue(
            "le nouveau nom n'est pas demandé en premier : $accepte",
            accepte.indexOf(WorkshopUpdater.TYPE_DU_POINTEUR) < accepte.indexOf(WorkshopUpdater.ANCIEN_TYPE_DU_POINTEUR),
        )
    }

    private val racine: File = Files.createTempDirectory("files").toFile()

    @After
    fun fermerLaRacine() {
        racine.deleteRecursively()
    }

    /** Un atelier posé par une app d'avant le renommage : dossier, pointeur, génération, manifeste. */
    private fun ancienAtelier(): File {
        val ancien = File(racine, "atelier").apply { mkdirs() }
        File(ancien, "actif").writeText("gen-1")
        File(ancien, "gen-1/books").mkdirs()
        File(ancien, "gen-1/atelier-manifeste.json").writeText(manifeste(empreinte = "ancien"))
        File(ancien, "gen-1/books/livre-fictif.json").writeText("{}")
        return ancien
    }

    @Test
    fun `l atelier d avant le renommage est lu sous son nouveau nom`() {
        ancienAtelier()

        WorkshopUpdater.migrerLAncienDossier(racine)

        val nouveau = File(racine, "workshop")
        assertFalse("l'ancien dossier est resté", File(racine, "atelier").exists())
        assertEquals("ancien", WorkshopUpdater.manifestePose(nouveau)?.empreinte)
        assertTrue(File(WorkshopUpdater.generationActive(nouveau), "books/livre-fictif.json").isFile)
    }

    @Test
    fun `la marque d oubli suit le dossier`() {
        ancienAtelier()
        File(racine, "atelier-a-oublier").writeText("")

        WorkshopUpdater.migrerLAncienDossier(racine)
        WorkshopUpdater.appliquerLOubli(File(racine, "workshop"))

        assertFalse("l'oubli demandé avant la mise à jour s'est perdu", File(racine, "workshop").exists())
        assertFalse(File(racine, "atelier-a-oublier").exists())
    }

    @Test
    fun `la migration rejouee ne change rien`() {
        ancienAtelier()
        WorkshopUpdater.migrerLAncienDossier(racine)
        val avant = File(racine, "workshop").walkTopDown().map { it.relativeTo(racine).path }.toSet()

        WorkshopUpdater.migrerLAncienDossier(racine)

        assertEquals(avant, File(racine, "workshop").walkTopDown().map { it.relativeTo(racine).path }.toSet())
        assertEquals("ancien", WorkshopUpdater.manifestePose(File(racine, "workshop"))?.empreinte)
    }

    @Test
    fun `un atelier deja au nouveau nom l emporte sur un reste de l ancien`() {
        ancienAtelier()
        val nouveau = File(racine, "workshop").apply { mkdirs() }
        File(nouveau, "actif").writeText("gen-2")
        File(nouveau, "gen-2").mkdirs()
        File(nouveau, "gen-2/workshop-manifest.json").writeText(manifeste(empreinte = "neuf"))

        WorkshopUpdater.migrerLAncienDossier(racine)

        assertFalse(File(racine, "atelier").exists())
        assertEquals("neuf", WorkshopUpdater.manifestePose(nouveau)?.empreinte)
    }
}

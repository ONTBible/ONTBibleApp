package com.labibleont.ont.data

import com.labibleont.ont.data.remote.AtelierUpdater
import com.labibleont.ont.data.remote.AtelierUpdater.Resultat
import java.io.File
import java.nio.file.Files
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

/**
 * L'atelier sur Android — le pendant d'`AtelierUpdaterTests` d'iOS, contre un
 * serveur local. Les livres sont **fictifs** : rien de l'atelier ne paraît
 * dans le dépôt public.
 */
class AtelierUpdaterTest {

    private val serveur = ServeurDEpreuve()
    private val dossier: File = Files.createTempDirectory("atelier").toFile()

    @After
    fun fermer() {
        serveur.close()
        dossier.deleteRecursively()
        File(dossier.parentFile, "${dossier.name}-a-oublier").delete()
    }

    private fun updater(jeton: String? = "jwt") = AtelierUpdater(serveur.racine, dossier, { jeton })

    private fun manifeste(empreinte: String = "e1", unites: Int = 2, genere: String = "2026-12-16T10:00:00Z") =
        """{"genere":"$genere","unites":$unites,"empreinte":"$empreinte","octets":120}"""

    /** Une enveloppe à deux livres fictifs, dont un entier trop grand pour un `Double`. */
    private fun enveloppe(unites: Int = 2, chemin: String = "books/livre-fictif.json") =
        """{"genere":"2026-12-16T10:00:00Z","unites":$unites,"fichiers":{
            "corpus.json":{"t":"corpus","titre":"Un corpus fictif"},
            "$chemin":{"t":"book","n":9007199254740993,"versets":[1,2.5,null,true]}
        }}"""

    private fun servir(manifeste: String = manifeste(), corpus: String = enveloppe(), gzip: Boolean = false) {
        serveur.route("/atelier/manifeste") { 200 to manifeste }
        serveur.route("/atelier", gzip = gzip) { 200 to corpus }
    }

    private fun echoue(bloc: () -> Unit): AtelierUpdater.Echec {
        try {
            bloc()
        } catch (e: AtelierUpdater.Echec) {
            return e
        }
        fail("le passage devait échouer")
        error("inatteignable")
    }

    @Test
    fun `sans jeton rien n est demande`() {
        servir()
        assertEquals(Resultat.PasConcerne, updater(jeton = null).synchroniser())
        assertEquals(0, serveur.recu("/atelier/manifeste").appels.get())
    }

    @Test
    fun `un atelier neuf est pose dans une generation designee`() {
        servir()
        val resultat = updater().synchroniser()
        assertTrue(resultat is Resultat.Posee)
        assertEquals("Bearer jwt", serveur.recu("/atelier/manifeste").autorisation)
        assertEquals("e1", AtelierUpdater.manifestePose(dossier)?.empreinte)
        val generation = AtelierUpdater.generationActive(dossier)!!
        assertTrue(File(generation, "corpus.json").readText().contains("\"t\":\"corpus\""))
    }

    /** Un transporteur qui passerait par un `Double` écrirait …992. */
    @Test
    fun `un grand entier traverse sans perte`() {
        servir()
        updater().synchroniser()
        val livre = File(AtelierUpdater.generationActive(dossier), "books/livre-fictif.json").readText()
        assertTrue(livre, livre.contains("9007199254740993"))
    }

    /**
     * **Le pointeur, au-delà de 6 Mo** (23 décembre 2026). La requête vers
     * l'objet ne porte pas `Authorization` : S3 rend `400` à une URL signée qui
     * arrive avec un `Bearer`. Et le backend, lui, est prié de rendre l'adresse.
     */
    @Test
    fun `par le pointeur l objet se telecharge sans le jeton du compte`() {
        serveur.route("/atelier/manifeste") { 200 to manifeste() }
        serveur.route("/objet-signe", gzip = true) { 200 to enveloppe() }
        serveur.route("/atelier", typeDeContenu = AtelierUpdater.TYPE_DU_POINTEUR) {
            200 to """{"url":"${serveur.racine}/objet-signe?X-Amz-Signature=fictive","etag":"\"e1\""}"""
        }

        val resultat = updater("jeton-du-compte").synchroniser()

        assertTrue("l'atelier n'a pas été posé : $resultat", resultat is Resultat.Posee)
        assertEquals("Bearer jeton-du-compte", serveur.recu("/atelier").autorisation)
        assertTrue(
            "le backend n'a pas été prié de rendre le pointeur",
            serveur.recu("/atelier").accepte?.contains(AtelierUpdater.TYPE_DU_POINTEUR) == true,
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
        assertEquals(1, serveur.recu("/atelier").appels.get())
    }

    @Test
    fun `401 et 503 ne sont pas des erreurs et gardent l atelier`() {
        servir()
        updater().synchroniser()
        for (statut in listOf(401, 503)) {
            val autre = ServeurDEpreuve().apply { route("/atelier/manifeste") { statut to "" } }
            val resultat = AtelierUpdater(autre.racine, dossier, { "jwt" }).synchroniser()
            autre.close()
            assertEquals(Resultat.PasConcerne, resultat)
            assertEquals("e1", AtelierUpdater.manifestePose(dossier)?.empreinte)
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
        val autre = ServeurDEpreuve().apply { route("/atelier/manifeste") { 403 to "" } }
        val resultat = AtelierUpdater(autre.racine, dossier, { "jwt" }).synchroniser()
        autre.close()
        assertEquals(Resultat.Retire, resultat)
        val marque = File(dossier.parentFile, "${dossier.name}-a-oublier")
        assertTrue(marque.exists())
        assertEquals("e1", AtelierUpdater.manifestePose(dossier)?.empreinte)
        AtelierUpdater.appliquerLOubli(dossier)
        assertNull(AtelierUpdater.manifestePose(dossier))
        assertTrue(!dossier.exists() && !marque.exists())
    }

    @Test
    fun `sans marque le lancement garde l atelier`() {
        servir()
        updater().synchroniser()
        AtelierUpdater.appliquerLOubli(dossier)
        assertEquals("e1", AtelierUpdater.manifestePose(dossier)?.empreinte)
    }

    @Test
    fun `une enveloppe tronquee n est pas adoptee et l ancien reste`() {
        servir()
        updater().synchroniser()
        val autre = ServeurDEpreuve().apply {
            route("/atelier/manifeste") { 200 to manifeste(empreinte = "e2", unites = 3) }
            route("/atelier") { 200 to enveloppe(unites = 2) }
        }
        echoue { AtelierUpdater(autre.racine, dossier, { "jwt" }).synchroniser() }
        autre.close()
        assertEquals("e1", AtelierUpdater.manifestePose(dossier)?.empreinte)
        assertEquals(1, dossier.listFiles()!!.count { it.name.startsWith("gen-") })
    }

    @Test
    fun `un chemin qui sort de la generation est refuse`() {
        servir(corpus = enveloppe(chemin = "../evade.json"))
        echoue { updater().synchroniser() }
        assertNull(AtelierUpdater.manifestePose(dossier))
        assertTrue(!File(dossier.parentFile, "evade.json").exists())
        assertEquals(0, dossier.listFiles().orEmpty().count { it.name.startsWith("gen-") })
    }

    @Test
    fun `un atelier sans date n est pas adopte`() {
        servir(manifeste = manifeste(genere = ""))
        echoue { updater().synchroniser() }
        assertEquals(0, serveur.recu("/atelier").appels.get())
    }

    @Test
    fun `la purge garde la designee et la lue`() {
        servir()
        updater().synchroniser()
        val premiere = AtelierUpdater.generationActive(dossier)!!
        val autre = ServeurDEpreuve().apply {
            route("/atelier/manifeste") { 200 to manifeste(empreinte = "e2") }
            route("/atelier") { 200 to enveloppe() }
        }
        AtelierUpdater(autre.racine, dossier, { "jwt" }).synchroniser()
        autre.close()
        val seconde = AtelierUpdater.generationActive(dossier)!!
        AtelierUpdater.purger(dossier, lue = premiere)
        assertTrue(premiere.isDirectory && seconde.isDirectory)
        AtelierUpdater.purger(dossier, lue = null)
        assertTrue(!premiere.exists() && seconde.isDirectory)
    }

    /** Un pointeur illisible ne désigne rien de sûr : la purge ne touche à rien. */
    @Test
    fun `un pointeur illisible ne purge rien`() {
        servir()
        updater().synchroniser()
        val designee = AtelierUpdater.generationActive(dossier)!!
        val morte = File(dossier, "gen-morte").apply { mkdirs() }
        File(dossier, "actif").writeText("../ailleurs")
        AtelierUpdater.purger(dossier, lue = null)
        assertTrue(designee.isDirectory && morte.isDirectory)
    }

    /** La désignée reste, même sans manifeste : la purge lit le pointeur, pas la complétude. */
    @Test
    fun `la designee incomplete n est pas purgee`() {
        val incomplete = File(dossier, "gen-incomplete").apply { mkdirs() }
        val morte = File(dossier, "gen-morte").apply { mkdirs() }
        File(dossier, "actif").writeText("gen-incomplete")
        AtelierUpdater.purger(dossier, lue = null)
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
        val ponts = AtelierUpdater.pontsDeLAtelier(AtelierUpdater.generationActive(dossier)!!)
        assertEquals("a fictional bridge", ponts["un pont fictif"]?.get("en"))
    }
}

package com.labibleont.ont.data

import com.labibleont.ont.data.account.ServiceDesDroits
import com.labibleont.ont.kit.account.DroitDuCompte
import com.labibleont.ont.kit.account.EchecDeDroits
import com.labibleont.ont.kit.account.EntreeDuRegistre
import com.labibleont.ont.kit.account.ErreurDeDroits
import java.net.ServerSocket
import kotlinx.coroutines.test.runTest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.fail
import org.junit.Test

/**
 * Le contrat de `/droits` et `/administration/droits`, contre un serveur réel.
 *
 * ## D'où viennent les charges
 *
 * Copiées de la forme que le backend écrit — `droits` et `administration_droits`
 * de `backend/src/interface/mod.rs` —, et non de ce que notre Kotlin produit.
 * Une épreuve qui relirait notre propre écriture mesurerait la cohérence, jamais
 * la justesse. C'est la règle de `ContratDeCompteTest`.
 *
 * ## Ce qu'elle garde que le compilateur ne voit pas
 *
 * - `designe` a **trois** états, et `null` ne devient jamais `false` ;
 * - `nom_actuel` se lit — le champ où iOS a trouvé son piège de nommage ;
 * - un refus, une panne et une absence de session ne se confondent pas : l'écran
 *   ne propose pas « Réessayer » à qui n'a pas le droit.
 */
class ContratDesDroitsTest {

    private val serveur = ServeurDEpreuve()

    @After
    fun fermer() = serveur.close()

    private fun service(jeton: String? = "jwt") = ServiceDesDroits(serveur.racine) { jeton }

    /** Le motif de l'échec, ou une faute si rien n'a échoué. */
    private suspend fun motifDe(bloc: suspend () -> Unit): EchecDeDroits {
        try {
            bloc()
        } catch (e: ErreurDeDroits) {
            return e.motif
        }
        fail("la lecture devait échouer")
        error("inatteignable")
    }

    @Test
    fun `les droits propres se lisent tels que le backend les ecrit`() = runTest {
        serveur.route("/droits") {
            200 to """{"compte":"6f1c-uuid","droits":["atelier","administration"]}"""
        }

        val droits = service().droitsPropres()

        assertEquals(setOf("atelier", "administration"), droits)
        assertEquals("Bearer jwt", serveur.recu("/droits").autorisation)
    }

    /**
     * Les trois états de `designe`, côte à côte dans la même réponse.
     *
     * C'est là que le défaut serait silencieux : un `Boolean` non nul ferait du
     * troisième sujet un « non » — une accusation — sans qu'aucune lecture
     * n'échoue.
     */
    @Test
    fun `le registre garde les trois etats de designe et nom_actuel`() = runTest {
        serveur.route("/administration/droits") {
            200 to """
                {"sujets":[
                  {"sujet":"@gloiiire_","nature":"nom","droits":["atelier","administration"],"designe":true},
                  {"sujet":"@gloiiire","nature":"nom","droits":["atelier"],"designe":false},
                  {"sujet":"6f1c-uuid","nature":"identifiant","droits":["atelier"],"designe":null,"nom_actuel":"@gloiiire_"}
                ]}
            """.trimIndent()
        }

        val registre = service().registre()

        assertEquals(3, registre.size)
        assertEquals(true, registre[0].designe)
        assertEquals(false, registre[1].designe)
        assertNull("null doit rester « non vérifié », pas devenir false", registre[2].designe)
        assertEquals("@gloiiire_", registre[2].nomActuel)
        assertEquals(EntreeDuRegistre.Nature.IDENTIFIANT, registre[2].nature)
        assertNull("un serveur d'avant n'écrit pas nom_actuel", registre[0].nomActuel)
    }

    /** Un serveur plus récent que l'app : rien ne se devine, rien ne se perd. */
    @Test
    fun `une nature ou un droit inconnus restent lisibles`() = runTest {
        serveur.route("/administration/droits") {
            200 to """{"sujets":[{"sujet":"x","nature":"groupe","droits":["atelier","inedit"],"designe":true}]}"""
        }

        val entree = service().registre().single()

        assertNull(entree.nature)
        assertEquals("groupe", entree.natureBrute)
        assertEquals(listOf("atelier", "inedit"), entree.droits)
    }

    @Test
    fun `401 se lit comme une session perdue`() = runTest {
        serveur.route("/droits") { 401 to "" }
        assertEquals(EchecDeDroits.NonConnecte, motifDe { service().droitsPropres() })
    }

    @Test
    fun `403 se lit comme un refus et non comme une panne`() = runTest {
        serveur.route("/administration/droits") { 403 to "" }
        assertEquals(EchecDeDroits.Refuse, motifDe { service().registre() })
    }

    /** Un serveur d'avant ces routes — pas « aucun droit ». */
    @Test
    fun `404 est une panne de serveur et non une liste vide`() = runTest {
        serveur.route("/droits") { 404 to "" }
        assertEquals(EchecDeDroits.Serveur(404), motifDe { service().droitsPropres() })
    }

    @Test
    fun `un corps illisible n est pas une liste vide`() = runTest {
        serveur.route("/droits") { 200 to "pas du json" }
        assertEquals(EchecDeDroits.Serveur(200), motifDe { service().droitsPropres() })
    }

    @Test
    fun `sans jeton rien ne part`() = runTest {
        serveur.route("/droits") { 200 to """{"compte":"c","droits":["administration"]}""" }

        assertEquals(EchecDeDroits.NonConnecte, motifDe { service(jeton = null).droitsPropres() })
        assertEquals("aucune requête ne devait partir", 0, serveur.recu("/droits").appels.get())
    }

    /**
     * Un port fermé, réellement : on en ouvre un, on le referme, on y frappe.
     *
     * Le témoin qu'un « injoignable » se distingue d'un refus — c'est lui qui
     * vaut « Réessayer ».
     */
    @Test
    fun `un serveur absent se lit comme injoignable`() = runTest {
        val portFerme = ServerSocket(0).use { it.localPort }
        val absent = ServiceDesDroits("http://127.0.0.1:$portFerme") { "jwt" }

        assertEquals(EchecDeDroits.Injoignable, motifDe { absent.droitsPropres() })
    }
    // ── La gestion des droits (#453) ────────────────────────────────────

    /** Le corps envoyé est l'**état voulu**, trié — pas un ajout. */
    @Test
    fun `accorder envoie l etat voulu et lit la reponse du serveur`() = runTest {
        serveur.route("/administration/droits") {
            200 to """{"sujet":"@lecteur","nature":"nom","avant":[],"accordes":["atelier"],"socle":["administration"]}"""
        }

        val rendu = service().accorder(" @lecteur ", setOf("atelier"))

        assertEquals("""{"sujet":"@lecteur","droits":["atelier"]}""", serveur.recu("/administration/droits").corps)
        assertEquals(listOf("atelier"), rendu.accordes)
        assertEquals(listOf("administration"), rendu.socle)
        assertEquals(emptyList<String>(), rendu.avant)
    }

    /** Une liste vide retire tout l'accordé : elle doit partir telle quelle. */
    @Test
    fun `retirer tout envoie une liste vide`() = runTest {
        serveur.route("/administration/droits") {
            200 to """{"sujet":"@x","nature":"nom","avant":["atelier"],"accordes":[],"socle":[]}"""
        }
        service().accorder("@x", emptySet())
        assertEquals("""{"sujet":"@x","droits":[]}""", serveur.recu("/administration/droits").corps)
    }

    /** Le 422 porte le message du serveur, affiché sous le champ. */
    @Test
    fun `422 rend le message du serveur`() = runTest {
        serveur.route("/administration/droits") { 422 to """{"error":"sujet refusé"}""" }
        assertEquals(EchecDeDroits.Invalide("sujet refusé"), motifDe { service().accorder("pas-un-sujet", setOf("atelier")) })
    }

    @Test
    fun `le journal se lit dans l ordre ou le serveur l ecrit`() = runTest {
        serveur.route("/administration/journal") {
            200 to """{"entrees":[
              {"quand":"2026-12-10T16:02:00Z","par":"6f1c-uuid","sujet":"@b","nature":"nom","avant":["atelier"],"apres":[]},
              {"quand":"2026-12-10T15:58:00Z","par":"6f1c-uuid","sujet":"@a","nature":"nom","avant":[],"apres":["atelier"]}
            ]}"""
        }

        val journal = service().journal()

        assertEquals(listOf("@b", "@a"), journal.map { it.sujet })
        assertEquals("6f1c-uuid", journal[0].par)
        assertEquals(emptyList<String>(), journal[0].apres)
    }

    /**
     * `socle` et `accordes` sont additifs : présents, ils se lisent ; absents
     * (serveur d'avant #453), ils restent `null` — et non une liste vide, qui
     * ferait proposer des interrupteurs que l'écran ne peut pas tenir.
     */
    @Test
    fun `socle et accordes se lisent et leur absence reste null`() = runTest {
        serveur.route("/administration/droits") {
            200 to """{"sujets":[
              {"sujet":"@a","nature":"nom","droits":["administration","atelier"],"designe":true,"socle":["administration"],"accordes":["atelier"]},
              {"sujet":"@b","nature":"nom","droits":["atelier"],"designe":true}
            ]}"""
        }

        val (a, b) = service().registre()

        assertEquals(listOf("administration"), a.socle)
        assertEquals(listOf("atelier"), a.accordes)
        assertNull("un serveur d'avant n'écrit pas socle", b.socle)
        assertNull(b.accordes)
    }

    // ── « atelier » devient « workshop » (24 décembre 2026) ───────────────
    // Le backend émettra un jour les nouveaux noms ; l'app doit déjà les lire.

    @Test
    fun `les nouveaux noms des droits se lisent comme les anciens`() = runTest {
        serveur.route("/droits") {
            200 to """{"compte":"6f1c-uuid","droits":["workshop","workshop-preview","administration"]}"""
        }

        assertEquals(setOf("atelier", "atelier-essai", "administration"), service().droitsPropres())
    }

    @Test
    fun `le registre et le journal lisent aussi les nouveaux noms`() = runTest {
        serveur.route("/administration/droits") {
            200 to """{"sujets":[{"sujet":"@a","nature":"nom","droits":["workshop","atelier"],"designe":true,
                "socle":["workshop"],"accordes":["workshop-preview"]}]}"""
        }
        serveur.route("/administration/journal") {
            200 to """{"entrees":[{"quand":"2026-12-24T10:00:00Z","par":"6f1c-uuid","sujet":"@a","nature":"nom",
                "avant":[],"apres":["workshop"]}]}"""
        }

        val entree = service().registre().single()
        assertEquals("deux noms du même droit ne font qu'un", listOf("atelier"), entree.droits)
        assertEquals(listOf("atelier"), entree.socle)
        assertEquals(listOf("atelier-essai"), entree.accordes)
        assertEquals(listOf("atelier"), service().journal().single().apres)
    }

    @Test
    fun `l app emet toujours les anciens noms`() = runTest {
        serveur.route("/administration/droits") {
            200 to """{"sujet":"@x","nature":"nom","avant":[],"accordes":["workshop"],"socle":[]}"""
        }

        val rendu = service().accorder("@x", setOf(DroitDuCompte.WORKSHOP))

        assertEquals("""{"sujet":"@x","droits":["atelier"]}""", serveur.recu("/administration/droits").corps)
        assertEquals(listOf("atelier"), rendu.accordes)
    }
}

package com.labibleont.ont.kit

import com.labibleont.ont.kit.account.ChangementDeDroits
import com.labibleont.ont.kit.account.DroitsAffiches
import com.labibleont.ont.kit.account.DroitDuCompte
import com.labibleont.ont.kit.account.GestionDesDroits
import com.labibleont.ont.kit.account.ResultatDAccord
import com.labibleont.ont.kit.account.EchecDeDroits
import com.labibleont.ont.kit.account.EntreeDuRegistre
import com.labibleont.ont.kit.account.ErreurDeDroits
import com.labibleont.ont.kit.account.RightsRepository
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * L'entrée « Administration » de l'onglet Compte : quand elle paraît, et surtout
 * quand elle **disparaît**.
 *
 * Les cinq épreuves d'iOS (`app/Tests/AccountRightsTests.swift`, PR #440),
 * reprises une à une — même intention, même ordre.
 *
 * ## Le témoin qui compte le plus est négatif
 *
 * Une épreuve qui ne vérifierait que « un administrateur voit l'entrée »
 * passerait avec une règle qui la montre à tout le monde. Les quatre autres
 * gardent donc l'inverse : sans le droit, sur panne, sans session, et après
 * déconnexion, l'entrée n'est pas là.
 */
class DroitsDuCompteTest {

    /**
     * Un service des droits qui rend ce qu'on lui dit, ou lève, et **compte ses
     * appels** — pour pouvoir mesurer qu'une requête n'a *pas* eu lieu.
     */
    private class FauxDroits(var reponse: Result<Set<String>>) : RightsRepository {
        var appels = 0
            private set

        override suspend fun droitsPropres(): Set<String> {
            appels += 1
            return reponse.getOrThrow()
        }

        override suspend fun registre(): List<EntreeDuRegistre> = emptyList()
        override suspend fun accorder(sujet: String, droits: Set<String>): ResultatDAccord =
            error("non employé ici")
        override suspend fun journal(): List<ChangementDeDroits> = emptyList()
    }

    @Test
    fun `un compte qui porte administration voit l entree`() = runTest {
        val droits = DroitsAffiches.lire(
            connecte = true,
            service = FauxDroits(Result.success(setOf("atelier", "administration"))),
        )
        assertTrue(DroitsAffiches.peutAdministrer(droits))
    }

    @Test
    fun `un compte qui ne porte que l atelier ne la voit pas`() = runTest {
        val droits = DroitsAffiches.lire(
            connecte = true,
            service = FauxDroits(Result.success(setOf("atelier"))),
        )
        assertFalse(DroitsAffiches.peutAdministrer(droits))
    }

    /**
     * Le cas qui justifie la règle « masquer sur panne » : un droit lu une
     * première fois ne doit pas **survivre** à une lecture qui échoue. Sinon
     * l'entrée resterait affichée sur la foi d'une réponse périmée.
     *
     * `affiches` joue l'état de l'écran : il est **assigné** à chaque lecture,
     * comme `MainActivity` le fait. C'est cette assignation, et non un
     * effacement explicite, qui retire l'entrée.
     */
    @Test
    fun `une panne de droits retire l entree meme deja affichee`() = runTest {
        val service = FauxDroits(Result.success(setOf("administration")))

        var affiches = DroitsAffiches.lire(connecte = true, service = service)
        assertTrue(DroitsAffiches.peutAdministrer(affiches))

        service.reponse = Result.failure(ErreurDeDroits(EchecDeDroits.Injoignable))
        affiches = DroitsAffiches.lire(connecte = true, service = service)
        assertFalse(DroitsAffiches.peutAdministrer(affiches))
        assertTrue(affiches.isEmpty())
    }

    @Test
    fun `sans session rien n est demande au serveur`() = runTest {
        val service = FauxDroits(Result.success(setOf("administration")))
        val droits = DroitsAffiches.lire(connecte = false, service = service)

        assertEquals("aucun appel ne devait partir sans session", 0, service.appels)
        assertFalse(DroitsAffiches.peutAdministrer(droits))
    }

    /**
     * Se déconnecter oublie les droits du compte.
     *
     * Sur Android, la déconnexion passe `connecte` à faux : la lecture suivante
     * rend du vide **sans interroger le serveur**. L'écran remet aussi l'ensemble
     * à vide au moment même du geste, pour qu'aucune image ne montre l'entrée du
     * compte précédent entre la déconnexion et la relecture.
     */
    @Test
    fun `se deconnecter oublie les droits du compte`() = runTest {
        val service = FauxDroits(Result.success(setOf("administration")))

        var affiches = DroitsAffiches.lire(connecte = true, service = service)
        assertTrue(DroitsAffiches.peutAdministrer(affiches))

        affiches = DroitsAffiches.lire(connecte = false, service = service)
        assertFalse(DroitsAffiches.peutAdministrer(affiches))
        assertEquals("la relecture déconnectée ne doit rien demander", 1, service.appels)
    }

    /**
     * Une nature inconnue ne se devine pas, et `designe` garde ses trois états.
     *
     * Le pendant, côté domaine, de ce que `ContratDesDroitsTest` garde côté fil.
     */
    @Test
    fun `une nature inconnue reste brute et designe garde ses trois etats`() {
        val inconnue = EntreeDuRegistre("x", "groupe", listOf("atelier"), designe = null)
        assertEquals(null, inconnue.nature)
        assertEquals("groupe", inconnue.natureBrute)

        val nom = EntreeDuRegistre("@a", "nom", emptyList(), designe = false)
        assertEquals(EntreeDuRegistre.Nature.NOM, nom.nature)
        assertEquals(false, nom.designe)
    }
    // ── La gestion : ce que l'écran propose, et ce qu'il envoie ─────────────

    private fun personne(socle: List<String>?, accordes: List<String>?) = EntreeDuRegistre(
        sujet = "@lecteur",
        natureBrute = "nom",
        droits = (socle.orEmpty() + accordes.orEmpty()).distinct(),
        designe = true,
        socle = socle,
        accordes = accordes,
    )

    /**
     * **Le témoin qui compte** : un droit du socle n'est jamais un
     * interrupteur, même s'il figure aussi parmi les accordés. Sans cette
     * règle, l'écran offrirait de retirer ce que le serveur ne retirera pas —
     * et l'interrupteur reviendrait tout seul, sans dire pourquoi.
     */
    @Test
    fun `un droit du socle est verrouille et jamais un interrupteur`() {
        val p = personne(socle = listOf("administration"), accordes = listOf("administration", "atelier"))
        assertEquals(GestionDesDroits.Ligne.DuSocle, GestionDesDroits.ligne(p, "administration"))
        assertEquals(GestionDesDroits.Ligne.Interrupteur(accorde = true), GestionDesDroits.ligne(p, "atelier"))
    }

    @Test
    fun `un droit hors socle non accorde est un interrupteur eteint`() {
        val p = personne(socle = emptyList(), accordes = emptyList())
        assertEquals(GestionDesDroits.Ligne.Interrupteur(accorde = false), GestionDesDroits.ligne(p, "atelier"))
    }

    /**
     * Un serveur d'avant #453 n'écrit ni `socle` ni `accordes`. L'écran ne
     * sait alors pas ce qui est retirable : il **montre**, il ne propose rien.
     */
    @Test
    fun `sans socle ni accordes l ecran ne propose aucun interrupteur`() {
        val ancien = EntreeDuRegistre("@x", "nom", listOf("atelier"), designe = true)
        assertEquals(GestionDesDroits.Ligne.Lecture(porte = true), GestionDesDroits.ligne(ancien, "atelier"))
        assertEquals(GestionDesDroits.Ligne.Lecture(porte = false), GestionDesDroits.ligne(ancien, "administration"))
    }

    @Test
    fun `activer envoie accordes union le droit et retirer accordes moins le droit`() {
        val accordes = listOf("atelier")
        assertEquals(setOf("atelier", "administration"), GestionDesDroits.etatVoulu(accordes, "administration", activer = true))
        assertEquals(emptySet<String>(), GestionDesDroits.etatVoulu(accordes, "atelier", activer = false))
        // Idempotent : activer un droit déjà accordé ne change rien.
        assertEquals(setOf("atelier"), GestionDesDroits.etatVoulu(accordes, "atelier", activer = true))
    }

    /** L'état affiché après un accord est celui du serveur, socle compris. */
    @Test
    fun `apres un accord l entree prend l etat rendu par le serveur`() {
        val avant = personne(socle = listOf("administration"), accordes = emptyList())
        val rendu = ResultatDAccord("@lecteur", "nom", avant = emptyList(), accordes = listOf("atelier"), socle = listOf("administration"))
        val apres = GestionDesDroits.apresAccord(avant, rendu)
        assertEquals(listOf("atelier"), apres.accordes)
        assertEquals(listOf("administration"), apres.socle)
        assertEquals(setOf("administration", "atelier"), apres.droits.toSet())
    }
    // ── Les trois règles alignées sur iOS avant la fusion de #460 ────────

    /**
     * **Le défaut qu'elle ferme** : ajouter l'administration à qui a déjà
     * l'atelier envoyait `["administration"]`, et la route — qui pose un état —
     * lui retirait l'atelier.
     */
    @Test
    fun `ajouter une personne deja presente unit les droits sans la casse`() {
        val registre = listOf(personne(socle = emptyList(), accordes = listOf("atelier")))
        assertEquals(
            setOf("administration", "atelier"),
            GestionDesDroits.droitsAEnvoyer(" @LECTEUR ", setOf("administration"), registre),
        )
    }

    @Test
    fun `ajouter une personne absente envoie seulement les droits coches`() {
        assertEquals(setOf("atelier"), GestionDesDroits.droitsAEnvoyer("@nouveau", setOf("atelier"), emptyList()))
    }

    @Test
    fun `l auteur du journal est le nom actuel sinon un identifiant abrege`() {
        val registre = listOf(
            EntreeDuRegistre("6F1C2A90-77DE-4B0E-9A1E-2D3C4B5A6F70", "identifiant", listOf("administration"), true, nomActuel = "@gloiiire_"),
        )
        assertEquals("@gloiiire_", GestionDesDroits.auteur("6f1c2a90-77de-4b0e-9a1e-2d3c4b5a6f70", registre))
        assertEquals("0a1b2c3d…", GestionDesDroits.auteur("0a1b2c3d-0000-0000-0000-000000000000", registre))
    }

    @Test
    fun `le journal se trie du plus recent au plus ancien`() {
        val ancien = ChangementDeDroits("2026-12-10T15:00:00Z", "p", "@a", "nom", emptyList(), emptyList())
        val recent = ChangementDeDroits("2026-12-10T16:00:00Z", "p", "@b", "nom", emptyList(), emptyList())
        assertEquals(listOf("@b", "@a"), GestionDesDroits.trierLeJournal(listOf(ancien, recent)).map { it.sujet })
    }

    /**
     * `atelier-essai` (iOS #623) est **nommé**, pas **proposé** : l'écran ne
     * doit pas offrir de l'accorder tant que Gloire ne l'a pas décidé.
     */
    @Test
    fun `l essai est connu mais pas propose a l accord`() {
        assertEquals("atelier-essai", DroitDuCompte.WORKSHOP_PREVIEW)
        assertFalse(DroitDuCompte.WORKSHOP_PREVIEW in GestionDesDroits.DROITS_CONNUS)
    }
}

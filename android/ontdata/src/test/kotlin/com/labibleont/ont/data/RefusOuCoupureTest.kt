package com.labibleont.ont.data

import com.labibleont.ont.data.account.CoffreDeSession
import com.labibleont.ont.data.account.ErreurDeCompte
import com.labibleont.ont.data.account.RenouvellementImpossible
import com.labibleont.ont.data.account.ServiceDeCompte
import com.labibleont.ont.kit.account.EchecDeConnexion
import com.labibleont.ont.kit.account.Fournisseur
import com.labibleont.ont.kit.account.Session
import java.net.ServerSocket
import kotlinx.coroutines.test.runTest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.fail
import org.junit.Test

/**
 * **Seul un refus efface la session.** Une coupure n'en dit rien.
 *
 * ## Le défaut
 *
 * Trouvé par la session iOS le 10 décembre 2026, en portant la course du jeton
 * long : son renouvellement jetait la session sur **toute** erreur. Android
 * faisait pareil, par un autre chemin — `poster` rendait `null` sur toute
 * exception comme sur tout statut, et le rafraîchissement effaçait le coffre sur
 * ce `null`.
 *
 * Un lecteur qui ouvrait l'app **hors ligne**, jeton d'accès expiré, était donc
 * **déconnecté** : la synchronisation de lancement demandait un jeton, le
 * rafraîchissement échouait faute de réseau, et le coffre était vidé.
 *
 * ## Ce qu'est un refus, d'après le backend et non d'après nous
 *
 * `consume_refresh` rend `SessionInvalid` pour un jeton long inconnu, consommé
 * ou expiré, et `interface/mod.rs` le traduit en **401**. Une panne de la base
 * rend `Storage`, donc **500**. Le statut est la seule chose qui distingue « ce
 * jeton ne vaut plus » de « je n'ai pas pu le vérifier ».
 *
 * > ==Une coupure réseau ne dit rien de ce qu'elle empêche de savoir.==
 * > (la session iOS)
 */
class RefusOuCoupureTest {

    private class CoffreEnMemoire(initiale: Session?) : CoffreDeSession {
        @Volatile private var session: Session? = initiale
        @Volatile var effacements = 0
            private set

        override fun lire(): Session? = session
        override fun ecrire(session: Session) { this.session = session }
        override fun effacer() {
            effacements += 1
            session = null
        }
    }

    private val serveur = ServeurDEpreuve()

    @After
    fun fermer() = serveur.close()

    private fun expiree() = CoffreEnMemoire(
        Session(jetonDAcces = "ancien", jetonDeRafraichissement = "R", expiration = 0, creation = false),
    )

    /** Un port certainement fermé : on l'ouvre, on le referme, on y frappe. */
    private fun racineAbsente(): String = "http://127.0.0.1:${ServerSocket(0).use { it.localPort }}"

    @Test
    fun `hors ligne avec un jeton expire le lecteur reste connecte`() {
        val coffre = expiree()

        // Hors ligne, il n'y a pas de jeton à rendre — et ce n'est pas un refus :
        // `jetonValide()` le dit en levant, plutôt que par un `null` qu'on
        // confondrait avec une session perdue (voir `RegistreHorsLigneTest`).
        val coupure = assertThrows(RenouvellementImpossible::class.java) {
            ServiceDeCompte(racineAbsente(), coffre).jetonValide()
        }

        assertNull("une coupure n'a pas de statut", coupure.statut)
        assertEquals("une coupure ne doit rien effacer", 0, coffre.effacements)
        assertNotNull("le lecteur doit rester connecté", coffre.lire())
    }

    /** `Storage` côté backend : la base n'a pas répondu, rien n'a été refusé. */
    @Test
    fun `une panne du serveur ne deconnecte pas`() {
        serveur.route("/auth/refresh") { 500 to """{"error":"erreur interne"}""" }
        val coffre = expiree()

        val panne = assertThrows(RenouvellementImpossible::class.java) {
            ServiceDeCompte(serveur.racine, coffre).jetonValide()
        }
        assertEquals(500, panne.statut)
        assertEquals("un 500 ne doit rien effacer", 0, coffre.effacements)
        assertEquals("R", coffre.lire()?.jetonDeRafraichissement)
    }

    /**
     * **Le témoin inverse** : un refus efface toujours.
     *
     * Sans lui, un correctif qui ne effacerait **jamais** passerait les deux
     * épreuves ci-dessus — et chaque requête bouclerait ensuite sur un jeton
     * long mort, sans que le lecteur soit jamais invité à se reconnecter.
     */
    @Test
    fun `un refus efface toujours la session`() {
        serveur.route("/auth/refresh") { 401 to """{"error":"session expirée"}""" }
        val coffre = expiree()

        assertNull(ServiceDeCompte(serveur.racine, coffre).jetonValide())
        assertEquals("un 401 doit effacer", 1, coffre.effacements)
        assertNull(coffre.lire())
    }

    /**
     * La même forme, à la connexion : un réseau coupé n'est pas un refus du
     * fournisseur. Le lecteur doit lire « injoignable », pas « refusée ».
     */
    @Test
    fun `une connexion hors ligne se dit injoignable et non refusee`() = runTest {
        val compte = ServiceDeCompte(racineAbsente(), CoffreEnMemoire(null))
        try {
            compte.ouvrir(Fournisseur.GOOGLE, "code", "ont://auth/callback", "verif")
            fail("la connexion devait échouer")
        } catch (e: ErreurDeCompte) {
            assertEquals(EchecDeConnexion.Injoignable, e.motif)
        }
    }

    @Test
    fun `une connexion refusee par le fournisseur se dit refusee`() = runTest {
        serveur.route("/auth/google") { 401 to """{"error":"connexion refusée"}""" }
        val compte = ServiceDeCompte(serveur.racine, CoffreEnMemoire(null))
        try {
            compte.ouvrir(Fournisseur.GOOGLE, "code", "ont://auth/callback", "verif")
            fail("la connexion devait échouer")
        } catch (e: ErreurDeCompte) {
            assertEquals(EchecDeConnexion.Refusee, e.motif)
        }
    }
}

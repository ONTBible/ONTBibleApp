package com.labibleont.ont.data

import com.labibleont.ont.data.account.CoffreDeSession
import com.labibleont.ont.data.account.ServiceDeCompte
import com.labibleont.ont.kit.account.Session
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Test

/**
 * Deux demandeurs, un jeton long, **un seul** rafraîchissement.
 *
 * ## Le défaut que cette épreuve garde fermé
 *
 * Le backend fait tourner le jeton long : chacun ne sert qu'une fois, et une
 * seconde présentation est refusée (`consume_refresh`, dans
 * `backend/src/domain/ports.rs`). Côté app, un rafraîchissement refusé **efface
 * le coffre**.
 *
 * Jusqu'au 10 décembre 2026, la synchronisation était le seul appelant
 * authentifié. Le registre des droits en ajoute un second, que l'onglet Compte
 * lance pendant que la synchronisation de lancement tourne peut-être encore.
 * Deux chemins de rafraîchissement auraient donc présenté le même jeton long :
 *
 * ```text
 * A : R → accepté, R2 écrit au coffre
 * B : R → refusé (déjà consommé) → effacer()  ← emporte aussi R2
 * ```
 *
 * Le lecteur se serait retrouvé déconnecté alors qu'un des deux appels avait
 * réussi — un défaut rare, non reproductible, qui se présenterait comme « l'app
 * me déconnecte de temps en temps ».
 *
 * ## Le serveur imite la rotation, il ne la suppose pas
 *
 * Il accepte `R` **une fois**, puis le refuse en 401. C'est la règle du backend,
 * pas une commodité d'épreuve : sans elle, deux rafraîchissements passeraient
 * tous les deux, et l'épreuve verdirait sur le défaut.
 */
class UnSeulRafraichissementTest {

    /** Le coffre, en mémoire — ce que `CoffreDeSession` permet. */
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

    private val serveur = ServeurDEpreuve(concurrent = true)

    @After
    fun fermer() = serveur.close()

    @Test
    fun `deux demandeurs simultanes ne rafraichissent qu une fois`() {
        val consomme = AtomicBoolean(false)
        serveur.route("/auth/refresh") { corps ->
            if ("\"R\"" in corps && consomme.compareAndSet(false, true)) {
                // Le temps que l'autre demandeur arrive à son tour.
                Thread.sleep(300)
                200 to """{"access_token":"neuf","refresh_token":"R2","expires_in":3600}"""
            } else {
                // Le jeton long a déjà servi : le backend refuse.
                401 to ""
            }
        }

        // Une session dont le jeton d'accès est expiré — les deux demandeurs
        // devront donc passer par le rafraîchissement.
        val coffre = CoffreEnMemoire(
            Session(jetonDAcces = "ancien", jetonDeRafraichissement = "R", expiration = 0, creation = false),
        )
        val compte = ServiceDeCompte(serveur.racine, coffre)

        val depart = CountDownLatch(1)
        val fils = Executors.newFixedThreadPool(2)
        val resultats = (1..2).map {
            fils.submit<String?> {
                depart.await()
                compte.jetonValide()
            }
        }
        depart.countDown()
        val jetons = resultats.map { it.get(10, TimeUnit.SECONDS) }
        fils.shutdown()

        assertEquals(
            "le jeton long ne doit être présenté qu'une fois",
            1,
            serveur.recu("/auth/refresh").appels.get(),
        )
        assertEquals("les deux demandeurs reçoivent le même jeton neuf", listOf("neuf", "neuf"), jetons)
        assertEquals("rien ne devait effacer le coffre", 0, coffre.effacements)
        assertNotNull("le lecteur doit rester connecté", coffre.lire())
        assertEquals("R2", coffre.lire()?.jetonDeRafraichissement)
    }

    /**
     * Le témoin positif : un jeton encore bon ne coûte **aucun** aller-retour.
     *
     * Sans lui, un `jetonValide()` qui rafraîchirait à chaque appel passerait
     * l'épreuve ci-dessus — une seule requête pour deux appels concurrents, si
     * le second relit — tout en doublant le trafic en temps normal.
     */
    @Test
    fun `un jeton encore bon ne demande rien`() {
        serveur.route("/auth/refresh") { 500 to "" }
        val coffre = CoffreEnMemoire(
            Session("bon", "R", expiration = System.currentTimeMillis() + 3_600_000, creation = false),
        )

        assertEquals("bon", ServiceDeCompte(serveur.racine, coffre).jetonValide())
        assertEquals(0, serveur.recu("/auth/refresh").appels.get())
    }
}

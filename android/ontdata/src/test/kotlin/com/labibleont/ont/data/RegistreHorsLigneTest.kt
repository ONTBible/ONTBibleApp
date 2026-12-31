package com.labibleont.ont.data

import com.labibleont.ont.data.account.CoffreDeSession
import com.labibleont.ont.data.account.ServiceDeCompte
import com.labibleont.ont.data.account.ServiceDeSynchronisation
import com.labibleont.ont.data.account.ServiceDesDroits
import com.labibleont.ont.kit.account.EchecDeDroits
import com.labibleont.ont.kit.account.ErreurDeDroits
import com.labibleont.ont.kit.account.Session
import com.labibleont.ont.kit.ports.HighlightRepository
import com.labibleont.ont.kit.ports.PositionRepository
import com.labibleont.ont.kit.reader.Highlight
import com.labibleont.ont.kit.reader.ReadingPosition
import java.net.ServerSocket
import kotlinx.coroutines.test.runTest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.fail
import org.junit.Test

/**
 * Le registre dit **pourquoi** il ne s'affiche pas — même quand la panne est
 * survenue en cherchant le jeton.
 *
 * ## Le défaut
 *
 * `jetonValide()` rendait `null` pour « pas de session » comme pour « réseau
 * coupé ». `ServiceDesDroits` lisait ce `null` comme une session perdue : hors
 * ligne avec un jeton expiré, le registre disait « La session a expiré.
 * Reconnectez-vous » à quelqu'un dont la session allait très bien — et l'invitait
 * à un geste inutile.
 *
 * La même forme exactement côté iOS : un `try?` qui écrasait `.offline` en
 * `nil`. Corrigé par la session iOS dans #442, dont cette épreuve reprend la
 * **table des issues** :
 *
 * | le jeton | le registre |
 * |---|---|
 * | aucune session, ou refusé (401) | `NonConnecte` |
 * | coupure | **`Injoignable`** — « Le serveur n'a pas répondu » + Réessayer |
 * | statut serveur `n` | `Serveur(n)` |
 *
 * Éprouvée sur la **chaîne réelle** — `ServiceDeCompte` puis `ServiceDesDroits`,
 * contre un serveur local —, parce que le défaut vivait entre les deux : chacun
 * était juste seul.
 */
class RegistreHorsLigneTest {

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

    private fun racineAbsente(): String = "http://127.0.0.1:${ServerSocket(0).use { it.localPort }}"

    /** La chaîne de l'app : le registre prend son jeton au seul chemin. */
    private fun registre(racine: String, coffre: CoffreDeSession): ServiceDesDroits {
        val compte = ServiceDeCompte(racine, coffre)
        return ServiceDesDroits(racine, compte::jetonValide)
    }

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
    fun `hors ligne avec un jeton expire le registre dit injoignable`() = runTest {
        val coffre = expiree()

        val motif = motifDe { registre(racineAbsente(), coffre).registre() }

        assertEquals(
            "une coupure en cherchant le jeton n'est pas une session perdue",
            EchecDeDroits.Injoignable,
            motif,
        )
        assertNotNull("et la session est intacte", coffre.lire())
    }

    @Test
    fun `une panne au renouvellement remonte son statut`() = runTest {
        serveur.route("/auth/refresh") { 503 to """{"error":"indisponible"}""" }

        val motif = motifDe { registre(serveur.racine, expiree()).registre() }

        assertEquals(EchecDeDroits.Serveur(503), motif)
    }

    /**
     * **Le témoin inverse** : un vrai refus reste « non connecté ».
     *
     * Sans lui, une correction qui rendrait « injoignable » sur toute erreur
     * passerait les deux épreuves ci-dessus — et dirait « le serveur n'a pas
     * répondu » à une session morte, en l'invitant à réessayer indéfiniment.
     */
    @Test
    fun `un refus au renouvellement reste non connecte`() = runTest {
        serveur.route("/auth/refresh") { 401 to """{"error":"session expirée"}""" }
        val coffre = expiree()

        val motif = motifDe { registre(serveur.racine, coffre).registre() }

        assertEquals(EchecDeDroits.NonConnecte, motif)
        assertNull("un refus efface toujours", coffre.lire())
    }

    /**
     * La synchronisation de lancement, hors ligne : elle **ne lève pas**.
     *
     * Le jeton peut désormais lever sur une coupure. La synchronisation doit
     * l'absorber — une panne de réseau n'y est pas une erreur, et une exception
     * qui en sortirait partirait chez Sentry à chaque lancement sans réseau.
     */
    @Test
    fun `la synchronisation hors ligne rend null sans lever`() = runTest {
        val coffre = expiree()
        val racine = racineAbsente()
        val sync = ServiceDeSynchronisation(
            racine = racine,
            compte = ServiceDeCompte(racine, coffre),
            marques = AucuneMarque,
            positions = AucunePosition,
            consentement = { true },
        )

        assertNull(sync.synchroniser())
        assertEquals("rien n'est effacé", 0, coffre.effacements)
    }

    private object AucuneMarque : HighlightRepository {
        override fun all(): List<Highlight> = emptyList()
        override fun allForSync(): List<Highlight> = emptyList()
        override fun highlight(chapterId: String, verse: Int): Highlight? = null
        override fun save(highlight: Highlight) = Unit
        override fun remove(highlight: Highlight) = Unit
    }

    private object AucunePosition : PositionRepository {
        override val position: ReadingPosition? = null
        override fun remember(position: ReadingPosition) = Unit
    }
}

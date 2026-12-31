package com.labibleont.ont.features

import android.graphics.Bitmap
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import com.labibleont.ont.designsystem.tokens.ONTColors
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.performTextInput
import kotlinx.coroutines.CompletableDeferred
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.isDialog
import androidx.compose.ui.test.isToggleable
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.labibleont.ont.designsystem.theme.ONTTheme
import com.labibleont.ont.features.you.RegistreDesDroits
import com.labibleont.ont.kit.account.ChangementDeDroits
import com.labibleont.ont.kit.account.EchecDeDroits
import com.labibleont.ont.kit.account.EntreeDuRegistre
import com.labibleont.ont.kit.account.ErreurDeDroits
import com.labibleont.ont.kit.account.ResultatDAccord
import com.labibleont.ont.kit.reader.ReadingTheme
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * L'écran du registre modifiable, **affiché pour de vrai** sur un appareil.
 *
 * ## Pourquoi une épreuve instrumentée, et pas seulement les épreuves JVM
 *
 * Les règles vivent dans `GestionDesDroits` et s'éprouvent en JVM. Mais ce qui
 * se voit ne s'y voit pas : qu'un droit du socle n'affiche **aucun**
 * interrupteur, qu'un retrait passe **par** la confirmation, qu'un échec laisse
 * l'interrupteur **où il était**. Et le rendu sombre, qui est une exigence.
 *
 * Il faut une session `administration` pour voir cet écran dans l'app ;
 * l'émulateur n'en a pas. Ici l'écran reçoit des fonctions imitées.
 *
 * ## Ce qui ne la fait pas tourner
 *
 * **La CI ne lance pas les épreuves instrumentées** (`./gradlew test` seulement).
 * Celle-ci tourne à la main, sur un émulateur :
 *
 *     ./gradlew :ontfeatures:installDebugAndroidTest
 *     adb shell am instrument -w \
 *       com.labibleont.ont.features.test/androidx.test.runner.AndroidJUnitRunner
 *
 * Elle écrit ses captures dans `Android/data/com.labibleont.ont.features.test/files`.
 */
@RunWith(AndroidJUnit4::class)
class RegistreDesDroitsEcranTest {

    @get:Rule
    val regle = createComposeRule()

    private val contexte = InstrumentationRegistry.getInstrumentation().targetContext

    /**
     * Trois personnes, choisies pour couvrir les trois formes d'une ligne :
     * tout au socle, tout accordé, et un identifiant avec un nom actuel.
     */
    private val entrees = listOf(
        EntreeDuRegistre(
            "@gloiiire_", "nom", listOf("administration", "atelier"), designe = true,
            socle = listOf("administration", "atelier"), accordes = emptyList(),
        ),
        EntreeDuRegistre(
            "@lecteur", "nom", listOf("atelier"), designe = true,
            socle = emptyList(), accordes = listOf("atelier"),
        ),
        EntreeDuRegistre(
            "6f1c2a90-77de-4b0e-9a1e-2d3c4b5a6f70", "identifiant", listOf("atelier"), designe = null,
            nomActuel = "@ancien", socle = emptyList(), accordes = listOf("atelier"),
        ),
    )

    private val journal = listOf(
        // `par` est l'identifiant complet d'une ligne du registre : l'écran doit
        // montrer son nom actuel, « @ancien », et non l'UUID.
        ChangementDeDroits("2026-12-10T16:02:00Z", "6f1c2a90-77de-4b0e-9a1e-2d3c4b5a6f70", "@lecteur", "nom", emptyList(), listOf("atelier")),
        ChangementDeDroits("2026-12-10T15:58:00Z", "6f1c2a90-77de-4b0e-9a1e-2d3c4b5a6f70", "@ancien", "nom", listOf("atelier"), emptyList()),
    )

    private val demandes = mutableListOf<Pair<String, Set<String>>>()

    private fun afficher(
        theme: ReadingTheme = ReadingTheme.MYSTIQUE,
        accorder: suspend (String, Set<String>) -> ResultatDAccord = { sujet, droits ->
            demandes += sujet to droits
            ResultatDAccord(sujet, "nom", listOf("atelier"), droits.toList(), emptyList())
        },
    ) {
        regle.setContent {
            ONTTheme(theme) {
                // Le fond de page, **comme l'app le peint** : c'est le
                // `Scaffold` de `MainActivity` qui le pose (`containerColor`),
                // pas `ONTTheme`. Sans cette boîte, l'activité de test laisse
                // son blanc par défaut autour des cartes — et la capture en
                // sombre montrerait un écran que personne ne voit.
                Box(Modifier.fillMaxSize().background(ONTColors.background(theme))) {
                    RegistreDesDroits(
                        charger = { entrees },
                        accorder = accorder,
                        chargerLeJournal = { journal },
                    )
                }
            }
        }
        regle.waitForIdle()
    }

    /**
     * [dialogue] : une alerte ouverte fait **deux** fenêtres, et `onRoot()` ne
     * sait plus laquelle prendre — on capture alors l'alerte elle-même.
     */
    private fun capturer(nom: String, dialogue: Boolean = false) {
        val noeud = if (dialogue) regle.onNode(isDialog()) else regle.onRoot()
        val image = noeud.captureToImage().asAndroidBitmap()
        val fichier = File(contexte.getExternalFilesDir(null), "$nom.png")
        fichier.outputStream().use { image.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    /**
     * Le socle n'a **aucun** interrupteur. Les deux droits de `@gloiiire_` sont
     * au socle : sur six interrupteurs à l'écran — deux pour `@lecteur`, deux
     * pour l'identifiant, deux pour « Ajouter une personne » —, aucun n'est à
     * lui, et le mot « socle » paraît deux fois.
     */
    @Test
    fun le_socle_n_a_aucun_interrupteur() {
        afficher()
        capturer("registre-mystique-haut")
        regle.onAllNodes(isToggleable()).assertCountEquals(6)
        regle.onAllNodesWithText(contexte.getString(R.string.socle)).assertCountEquals(2)
    }

    /**
     * Retirer passe **par** la confirmation : rien ne part avant qu'on la
     * valide, et ce qui part ensuite est `accordés \ {droit}` — ici, vide.
     */
    @Test
    fun retirer_demande_une_confirmation_puis_envoie_l_etat_voulu() {
        afficher()
        // Le premier interrupteur est l'atelier de `@lecteur`, accordé.
        regle.onAllNodes(isToggleable())[0].performScrollTo().performClick()
        regle.waitForIdle()
        capturer("registre-mystique-confirmation", dialogue = true)
        assertEquals("rien ne doit partir avant la confirmation", 0, demandes.size)

        regle.onNodeWithText(contexte.getString(R.string.retirer)).performClick()
        regle.waitForIdle()
        assertEquals(listOf("@lecteur" to emptySet<String>()), demandes)
    }

    /**
     * **Aucun optimisme** : le serveur ne répond pas, et l'interrupteur est
     * toujours où il était — il n'a jamais bougé —, avec le message de la panne.
     */
    @Test
    fun un_echec_laisse_l_interrupteur_ou_il_etait() {
        afficher(accorder = { _, _ -> throw ErreurDeDroits(EchecDeDroits.Injoignable) })
        regle.onAllNodes(isToggleable())[0].performScrollTo().performClick()
        regle.onNodeWithText(contexte.getString(R.string.retirer)).performClick()
        regle.waitForIdle()

        regle.onAllNodes(isToggleable())[0].assertIsOn()
        regle.onNodeWithText(contexte.getString(R.string.registre_injoignable)).performScrollTo()
        capturer("registre-mystique-echec")
    }

    /** Le journal et le formulaire, en bas de la même vue — en sombre. */
    @Test
    fun le_bas_de_la_vue_en_mystique() {
        afficher()
        // Jusqu'à la **dernière** ligne du journal : c'est elle qu'on veut voir.
        regle.onAllNodesWithText(contexte.getString(R.string.journal_par, "@ancien"))[1].performScrollTo()
        regle.waitForIdle()
        capturer("registre-mystique-bas")
    }
    /**
     * **Une requête à la fois par personne.** Pendant qu'une bascule vole —
     * le serveur imité ne répond pas tant qu'on ne le libère pas —, l'autre
     * interrupteur de la même personne est grisé. Sans cela, deux bascules
     * partiraient du même `accordes`, et la seconde effacerait la première.
     */
    @Test
    fun une_bascule_en_vol_grise_les_autres_interrupteurs_de_la_personne() {
        val reponse = CompletableDeferred<ResultatDAccord>()
        afficher(accorder = { _, _ -> reponse.await() })
        // Interrupteur n° 1 : l'administration de `@lecteur`, éteinte — l'activer
        // part aussitôt, sans confirmation.
        regle.onAllNodes(isToggleable())[1].performScrollTo().performClick()
        regle.waitForIdle()

        regle.onAllNodes(isToggleable())[0].assertIsNotEnabled()
        regle.onAllNodes(isToggleable())[1].assertIsNotEnabled()

        reponse.complete(ResultatDAccord("@lecteur", "nom", listOf("atelier"), listOf("atelier", "administration"), emptyList()))
        regle.waitForIdle()
    }

    /**
     * **L'union à l'ajout.** `@LECTEUR`, en capitales, est la personne
     * `@lecteur` qui a déjà l'atelier : ajouter l'administration doit envoyer
     * les deux — la route pose un état, et sans l'union elle retirerait
     * l'atelier.
     */
    @Test
    fun ajouter_une_personne_deja_presente_garde_ce_qu_elle_avait() {
        afficher()
        regle.onNode(hasSetTextAction()).performScrollTo().performTextInput("@LECTEUR")
        // Interrupteurs 4 et 5 : ceux du formulaire — atelier, administration.
        regle.onAllNodes(isToggleable())[5].performScrollTo().performClick()
        regle.onNodeWithText(contexte.getString(R.string.ajouter)).performScrollTo().performClick()
        regle.waitForIdle()

        assertEquals(listOf("@LECTEUR" to setOf("administration", "atelier")), demandes)
    }
}

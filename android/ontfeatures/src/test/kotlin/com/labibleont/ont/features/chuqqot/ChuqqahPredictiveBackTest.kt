package com.labibleont.ont.features.chuqqot

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * La page d'une ḥuqqah se quitte d'un geste suivi au doigt, comme la lecture
 * (refonte #788), et l'index la retrouve à sa hauteur.
 *
 * Une garde sur le source, faute d'épreuve d'interface : le geste demande un
 * appareil. Elle tient les trois choses qu'un retour à `BackHandler` perdrait
 * sans bruit.
 */
class ChuqqahPredictiveBackTest {

    private val tab = File("src/main/kotlin/com/labibleont/ont/features/chuqqot/ChuqqotTab.kt").readText()

    @Test
    fun `le retour de la page suit le doigt`() {
        assertTrue(tab.contains("PredictiveBackHandler(enabled = ouverte != null)"))
        assertFalse(Regex("""\bBackHandler\s*\{""").containsMatchIn(tab))
    }

    @Test
    fun `la page recule de la forme commune, l'index se devoile dessous`() {
        assertEquals(1, Regex("""\.leavingOnBack\(geste\)""").findAll(tab).count())
        assertEquals(1, Regex("""\.revealedOnBack\(it\)""").findAll(tab).count())
    }

    @Test
    fun `la lecture recule de la meme forme, ecrite une seule fois`() {
        val activite = File("../app/src/main/kotlin/com/labibleont/ont/MainActivity.kt").readText()
        assertTrue(activite.contains(".leavingOnBack(geste?.geste)"))
        assertFalse(activite.contains("0.1f * p"))
    }

    @Test
    fun `le defilement de l'index vit au-dessus de la liste`() {
        assertEquals(1, Regex("""rememberLazyListState\(\)""").findAll(tab).count())
        assertTrue(tab.contains("ListeDesChuqqot(model.chuqqot, model::isNew, etatDeLIndex)"))
    }

    // Le bouton retour était en haut de la page et partait au premier
    // défilement : il vit dans la barre de la racine, qui reste.
    @Test
    fun `le retour d'une huqqah est dans la barre, pas dans la page`() {
        assertFalse(tab.contains("IconButton("))
        val activite = File("../app/src/main/kotlin/com/labibleont/ont/MainActivity.kt").readText()
        assertTrue(activite.contains("} else if (compact || huqqahOuverte) {"))
        assertEquals(1, Regex("""IconButton\(onClick = \{ chuqqot\.ouverte = null \}\)""").findAll(activite).count())
    }
}

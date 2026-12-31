package com.labibleont.ont

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * **L'aperçu du verset du jour ne décode pas pendant la composition.**
 *
 * `remember { VersetDuJourWorker.apercu(contexte) }` relisait `daily.json`
 * sur le fil principal à chaque ouverture du réglage. À 60 Ko, rien ne se
 * voyait ; le vivier de l'atelier passe à ~4 700 versets, 1,4 Mo (iOS #1052).
 */
class DailyPreviewOffMainThreadTest {
    private val activite = File("src/main/kotlin/com/labibleont/ont/MainActivity.kt").readText()

    @Test
    fun `l'aperçu se calcule hors du fil principal, sur le vivier déjà chargé`() {
        assertFalse(activite.contains("remember { VersetDuJourWorker.apercu("))
        assertTrue(activite.contains("withContext(Dispatchers.IO) { VersetDuJourWorker.apercu(vivier.pool()) }"))
    }
}

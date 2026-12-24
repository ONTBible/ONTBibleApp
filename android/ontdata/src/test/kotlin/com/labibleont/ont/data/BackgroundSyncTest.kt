package com.labibleont.ont.data

import com.labibleont.ont.data.remote.BackgroundSync
import com.labibleont.ont.data.remote.SourcesUpdater.Result
import com.labibleont.ont.kit.ports.Reporter
import java.io.IOException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Une passe de la tâche de fond : **quand oublier**, et **qui remonter**.
 *
 * Deux défauts possibles, opposés. Oublier trop rarement laisse le neuf sur le
 * disque et l'ancien à l'écran ; remonter trop souvent noie Sentry sous « rien
 * de neuf » et « pas de réseau », les deux cas normaux.
 */
class BackgroundSyncTest {

    private class RecordingReporter : Reporter {
        val reports = mutableListOf<String>()
        val breadcrumbs = mutableListOf<String>()
        override fun report(error: Throwable, context: String) {
            reports += context
        }
        override fun breadcrumb(message: String) {
            breadcrumbs += message
        }
    }

    @Test
    fun `nothing new on either side forgets nothing and reports nothing`() {
        val reporter = RecordingReporter()
        assertFalse(BackgroundSync.run({ 0 }, { Result.NothingNew }, reporter))
        assertEquals(emptyList<String>(), reporter.reports)
    }

    @Test
    fun `a replaced corpus file is enough to forget`() {
        assertTrue(BackgroundSync.run({ 1 }, { Result.NothingNew }, RecordingReporter()))
    }

    @Test
    fun `a designated sources generation is enough to forget`() {
        assertTrue(BackgroundSync.run({ 0 }, { Result.Installed(3) }, RecordingReporter()))
    }

    @Test
    fun `an unreachable network is not an error`() {
        val reporter = RecordingReporter()
        assertFalse(BackgroundSync.run({ 0 }, { Result.ManifestUnreachable }, reporter))
        assertEquals(emptyList<String>(), reporter.reports)
        assertEquals(1, reporter.breadcrumbs.size)
    }

    @Test
    fun `a sources refusal other than the network is reported`() {
        val reporter = RecordingReporter()
        assertFalse(BackgroundSync.run({ 0 }, { Result.UndecidableDate }, reporter))
        assertEquals(listOf("synchronisation des sources"), reporter.reports)
    }

    /** Les deux téléchargeurs sont indépendants : la panne de l'un ne prive pas l'autre. */
    @Test
    fun `a failing corpus does not stop the sources, and is reported`() {
        val reporter = RecordingReporter()
        var sourcesRan = false
        val changed = BackgroundSync.run(
            syncCorpus = { throw IOException("coupure") },
            syncSources = { sourcesRan = true; Result.Installed(1) },
            reporter = reporter,
        )
        assertTrue(sourcesRan)
        assertTrue("la génération de sources posée doit faire oublier", changed)
        assertEquals(listOf("synchronisation du corpus"), reporter.reports)
    }

    @Test
    fun `failing sources keep the corpus decision, and are reported`() {
        val reporter = RecordingReporter()
        assertTrue(BackgroundSync.run({ 2 }, { throw IOException("coupure") }, reporter))
        assertEquals(listOf("synchronisation des sources"), reporter.reports)
    }
}

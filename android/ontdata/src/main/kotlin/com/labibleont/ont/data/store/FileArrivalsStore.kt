package com.labibleont.ont.data.store

import com.labibleont.ont.kit.ports.Reporter
import com.labibleont.ont.kit.ports.SilentReporter
import com.labibleont.ont.kit.reader.Arrivals
import com.labibleont.ont.kit.reader.ArrivalsRepository
import java.io.File
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * Les arrivées sur le disque, un fichier par onglet (iOS `FileArrivalsStore`).
 *
 * Illisible, il repart de zéro : on y perd des pastilles, jamais un texte.
 * L'écriture passe par un fichier provisoire renommé.
 */
public class FileArrivalsStore(
    private val file: File,
    private val reporter: Reporter = SilentReporter,
) : ArrivalsRepository {

    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

    override fun load(): Arrivals? {
        if (!file.exists()) return null
        return runCatching {
            val stored = json.decodeFromString(Stored.serializer(), file.readText())
            Arrivals(stored.startedAt, stored.known, stored.recent)
        }.onFailure { reporter.report(it, "relecture des arrivées") }.getOrNull()
    }

    override fun save(arrivals: Arrivals) {
        runCatching {
            val draft = File(file.parentFile, "${file.name}.tmp")
            draft.writeText(
                json.encodeToString(Stored.serializer(), Stored(arrivals.startedAt, arrivals.known, arrivals.recent)),
            )
            draft.renameTo(file)
        }.onFailure { reporter.report(it, "écriture des arrivées") }
    }

    @Serializable
    private data class Stored(
        val startedAt: Long,
        val known: Map<String, Set<String>> = emptyMap(),
        val recent: Map<String, Long> = emptyMap(),
    )
}

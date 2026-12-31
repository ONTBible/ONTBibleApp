package com.labibleont.ont.kit.reader

import java.time.Instant
import java.time.ZoneId
import java.time.ZonedDateTime

/**
 * **Quand chaque texte est arrivé chez ce lecteur** (iOS `Arrivals`, #1190).
 *
 * Le mois d'une nouveauté est propre à chacun (Gloire, 30/12/26) : il part du
 * jour où elle arrive sur l'appareil, pas d'une date de parution. Une fiche
 * parue il y a trois mois est nouvelle pour qui rouvre l'app aujourd'hui.
 */
public data class Arrivals(
    val startedAt: Long,
    /** Tout ce qui a été vu, par rayon. Rien n'en sort : une fiche qui revient n'est pas neuve. */
    val known: Map<String, Set<String>> = emptyMap(),
    /** Le moment d'arrivée de ce qui a moins d'un mois. */
    val recent: Map<String, Long> = emptyMap(),
) {
    /**
     * Note ce qui est présent. Le premier relevé d'un rayon ne rend rien
     * nouveau, même vide : c'est lui qui dit ce que le lecteur avait déjà.
     */
    public fun recording(present: Collection<String>, shelf: String, now: Long, zone: ZoneId): Arrivals {
        val seen = known[shelf]
        val isFirstLook = seen == null || now < startedAt + SETTLING_TIME
        val arrived = present.toSet() - seen.orEmpty()
        val added = if (isFirstLook) emptyMap() else arrived.associateWith { now }
        return copy(
            known = known + (shelf to seen.orEmpty() + arrived),
            recent = (recent + added).filterValues { isRecent(it, now, zone) },
        )
    }

    public fun newAt(now: Long, zone: ZoneId): Set<String> = recent.filterValues { isRecent(it, now, zone) }.keys

    private fun isRecent(arrival: Long, now: Long, zone: ZoneId): Boolean {
        // Un mois du calendrier, pas trente jours.
        val end = ZonedDateTime.ofInstant(Instant.ofEpochMilli(arrival), zone).plusMonths(1)
        return Instant.ofEpochMilli(now).isBefore(end.toInstant())
    }

    private companion object {
        /**
         * Une app fraîchement installée télécharge le corpus dans ses premières
         * minutes : rien de ce qui arrive alors n'est une nouveauté.
         */
        const val SETTLING_TIME = 3_600_000L
    }
}

public interface ArrivalsRepository {
    public fun load(): Arrivals?
    public fun save(arrivals: Arrivals)
}

/** Relève les rayons, garde le relevé, et rend ce qui est nouveau. */
public fun ArrivalsRepository.newAfterRecording(
    shelves: Map<String, Collection<String>>,
    now: Long,
    zone: ZoneId = ZoneId.systemDefault(),
): Set<String> = synchronized(this) {
    val before = load()
    val arrivals = shelves.entries.fold(before ?: Arrivals(startedAt = now)) { soFar, (shelf, present) ->
        soFar.recording(present, shelf, now, zone)
    }
    if (arrivals != before) save(arrivals)
    arrivals.newAt(now, zone)
}

/** Aucune mémoire : rien n'est jamais nouveau. */
public object NoArrivals : ArrivalsRepository {
    override fun load(): Arrivals? = null
    override fun save(arrivals: Arrivals) {}
}

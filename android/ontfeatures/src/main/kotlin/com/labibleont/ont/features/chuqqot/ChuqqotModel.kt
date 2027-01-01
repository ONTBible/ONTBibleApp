package com.labibleont.ont.features.chuqqot

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.labibleont.ont.kit.corpus.Chuqqah
import com.labibleont.ont.kit.ports.ChuqqotRepository
import com.labibleont.ont.kit.reader.ArrivalsRepository
import com.labibleont.ont.kit.reader.NoArrivals
import com.labibleont.ont.kit.reader.newAfterRecording
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Le modèle de l'écran **Ḥuqqot** (iOS `ChuqqotModel`).
 *
 * Un seul port : l'écran n'a aucune raison de lire le corpus, le lexique ou le
 * compte, et ne le peut donc pas.
 */
public class ChuqqotModel(
    private val depot: ChuqqotRepository,
    private val arrivals: ArrivalsRepository = NoArrivals,
    private val now: () -> Long = System::currentTimeMillis,
) : ViewModel() {

    /**
     * Les ḥuqqot publiées, dans l'ordre de lecture. Vide est la réponse normale
     * tant qu'aucune n'est validée : l'écran le dit en toutes lettres.
     */
    public var chuqqot: List<Chuqqah> by mutableStateOf(emptyList())
        private set

    /** Arrivées chez ce lecteur depuis moins d'un mois (#1190). */
    private var newIds: Set<String> by mutableStateOf(emptySet())

    public fun isNew(id: String): Boolean = id in newIds

    /** Celle dont la page est ouverte. */
    public var ouverte: Chuqqah? by mutableStateOf(null)

    /**
     * La ḥuqqah à l'écran et le bloc en haut de sa page — nul tant qu'on n'a
     * pas défilé. C'est ce que Récents retient.
     */
    public data class Position(val id: String, val block: Int?)

    public var position: Position? by mutableStateOf(null)
        private set

    internal fun reading(id: String, block: Int?) {
        position = Position(id, block)
    }

    internal fun stoppedReading(id: String) {
        if (position?.id == id) position = null
    }

    /** La place à rejoindre, posée par une carte de Récents et prise par la page. */
    public var resume: Position? by mutableStateOf(null)

    /**
     * Relit le dépôt **à chaque appel** : une ḥuqqah validée arrive par le
     * corpus, en cours de route. Un chargement unique la ferait attendre le
     * prochain lancement — le défaut qu'ont connu la table des matières et le
     * lexique d'iOS, deux fois.
     */
    public fun charger() {
        viewModelScope.launch { read() }
    }

    /**
     * À appeler quand le corpus sur disque a changé (iOS `corpusChanged()`).
     *
     * Jumelle de [com.labibleont.ont.features.lexicon.LexiconModel.glossaryChanged],
     * et pour la même raison : le dépôt a oublié son cache, encore faut-il que
     * quelqu'un le relise et que l'écran l'apprenne. Celle qui est ouverte
     * reste ouverte.
     */
    public fun corpusChanged() {
        charger()
    }

    /**
     * La ḥuqqah qu'un renvoi `((cible))` désigne, si elle est publiée. Relue
     * d'abord : le renvoi arrive de la lecture, souvent avant que l'écran des
     * ḥuqqot ait jamais été ouvert.
     */
    public suspend fun trouver(id: String): Chuqqah? {
        read()
        return chuqqot.firstOrNull { it.id == id }
    }

    private suspend fun read() {
        val (published, fresh) = withContext(Dispatchers.IO) {
            val published = depot.chuqqot()
            published to arrivals.newAfterRecording(mapOf("chuqqot" to published.map { it.id }), now())
        }
        chuqqot = published
        newIds = fresh
    }
}

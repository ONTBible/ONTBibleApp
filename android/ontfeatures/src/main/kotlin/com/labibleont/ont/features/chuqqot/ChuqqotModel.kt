package com.labibleont.ont.features.chuqqot

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.labibleont.ont.kit.corpus.Chuqqah
import com.labibleont.ont.kit.ports.ChuqqotRepository
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Le modèle de l'écran **Ḥuqqot** (iOS `ChuqqotModel`).
 *
 * Un seul port : l'écran n'a aucune raison de lire le corpus, le lexique ou le
 * compte, et ne le peut donc pas.
 */
public class ChuqqotModel(private val depot: ChuqqotRepository) : ViewModel() {

    /**
     * Les ḥuqqot publiées, dans l'ordre de lecture. Vide est la réponse normale
     * tant qu'aucune n'est validée : l'écran le dit en toutes lettres.
     */
    public var chuqqot: List<Chuqqah> by mutableStateOf(emptyList())
        private set

    /** Celle dont la page est ouverte. */
    public var ouverte: Chuqqah? by mutableStateOf(null)

    /**
     * Relit le dépôt **à chaque appel** : une ḥuqqah validée arrive par le
     * corpus, en cours de route. Un chargement unique la ferait attendre le
     * prochain lancement — le défaut qu'ont connu la table des matières et le
     * lexique d'iOS, deux fois.
     */
    public fun charger() {
        viewModelScope.launch {
            chuqqot = withContext(Dispatchers.IO) { depot.chuqqot() }
        }
    }

    /**
     * La ḥuqqah qu'un renvoi `((cible))` désigne, si elle est publiée. Relue
     * d'abord : le renvoi arrive de la lecture, souvent avant que l'écran des
     * ḥuqqot ait jamais été ouvert.
     */
    public suspend fun trouver(id: String): Chuqqah? {
        chuqqot = withContext(Dispatchers.IO) { depot.chuqqot() }
        return chuqqot.firstOrNull { it.id == id }
    }
}

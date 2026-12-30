package com.labibleont.ont.features.lexicon

import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.labibleont.ont.kit.glossary.GlossaryEntry
import com.labibleont.ont.kit.glossary.Occurrence
import com.labibleont.ont.kit.glossary.OccurrenceLevel
import com.labibleont.ont.kit.ports.GlossaryRepository
import com.labibleont.ont.kit.ports.FeuilleDePrononciation
import com.labibleont.ont.kit.ports.PrononciationRepository
import com.labibleont.ont.kit.ports.ShemotRepository
import com.labibleont.ont.kit.corpus.ShemEntry
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Le lexique des intraduisibles.
 *
 * C'est l'équivalent ONT d'un numéro Strong, à ceci près qu'il n'a pas fallu
 * l'inventer : le glossaire du `CLAUDE.md` §2.5 *est* le lexique, et le pipeline
 * le dérive à chaque build.
 */
public class LexiconModel(
    private val glossaire: GlossaryRepository,
    private val feuilles: PrononciationRepository,
    private val depotDesNoms: ShemotRepository,
) : ViewModel() {

    public var entrees: kotlin.collections.List<GlossaryEntry> by mutableStateOf(emptyList())
        private set

    /** Les noms propres, triés comme les termes. Le segment Shemot les montre. */
    public var noms: kotlin.collections.List<ShemEntry> by mutableStateOf(emptyList())
        private set

    public var portee: LexiconScope by mutableStateOf(LexiconScope.ALL)

    /**
     * La feuille de prononciation, ou `null` tant que le vault ne la porte pas.
     *
     * L'absence est un **état déclaré**, pas un échec : le pipeline n'écrit rien
     * quand le vault n'a pas la feuille. Le pavé disparaît alors du Lexique, au
     * lieu d'ouvrir une feuille vide qui ferait croire à une panne.
     */
    public var prononciation: FeuilleDePrononciation? by mutableStateOf(null)
        private set

    public var requete: String by mutableStateOf("")

    /**
     * Ce que la liste montre.
     *
     * La recherche plie la requête **et** ce qu'elle compare, avec le même
     * `fold` que le pipeline : taper « chesed » doit trouver *Chesed*, et
     * « elohim » doit trouver *Élohîm*. Un `contains` nu ne le ferait pas, et
     * l'absence de résultat ressemblerait à « ce terme n'existe pas ».
     */
    public val visibles: kotlin.collections.List<GlossaryEntry> by derivedStateOf { index.terms(portee, requete) }

    /** Le segment « Tout » : termes et noms mêlés, chacun sa forme. */
    public val toutMele: kotlin.collections.List<EntreeDuLexique> by derivedStateOf {
        if (portee.mixesNames) index.all(requete) else emptyList()
    }

    /** Les noms que la recherche laisse passer : « mikhael » trouve `Mikhaʾel`. */
    public val nomsVisibles: kotlin.collections.List<ShemEntry> by derivedStateOf {
        if (portee.showsNames) index.names(requete) else emptyList()
    }

    // Plié hors du fil principal à chaque lecture du lexique. Les trois listes
    // ci-dessus ne se recalculent que si l'index, la portée ou la requête
    // changent, et non à chaque recomposition de l'onglet.
    private var index: LexiconIndex by mutableStateOf(LexiconIndex.EMPTY)

    public fun charger() {
        if (entrees.isNotEmpty()) return
        lire()
    }

    /**
     * À appeler quand le lexique sur disque a changé (iOS `glossaryChanged()`).
     *
     * [charger] ne lit qu'une fois : une entrée corrigée en cours de route
     * resterait invisible jusqu'au lancement suivant, alors même qu'elle est
     * déjà écrite sur le disque. Ici, on relit sans condition — les termes, les
     * noms et la feuille. La portée et la requête du lecteur restent ce
     * qu'elles étaient : la liste se remplit sous le même filtre.
     */
    public fun glossaryChanged() {
        lire()
    }

    private fun lire() {
        viewModelScope.launch {
            // Triées sur la forme pliée : sans ça, « Élohîm » se rangerait
            // après « Zohar » dans l'ordre des codes de caractères.
            val (termes, propres, plie) = withContext(Dispatchers.IO) {
                val termes = glossaire.entries().sortedByFoldedTitle { it.title }
                val propres = depotDesNoms.all().sortedByFoldedTitle { it.title }
                Triple(termes, propres, LexiconIndex(termes, propres))
            }
            entrees = termes
            noms = propres
            index = plie
            // Dans le même `launch` et le même `Dispatchers.IO` : la feuille est
            // un fichier de treize kilo-octets, lu une fois. Lui donner son
            // propre passage doublerait le va-et-vient pour rien.
            prononciation = withContext(Dispatchers.IO) { feuilles.feuille() }
        }
    }

    public fun entree(lemme: String): GlossaryEntry? = entrees.firstOrNull { it.lemma == lemme }

    /**
     * Les passages où un lemme paraît.
     *
     * [corpsSeulement] sépare « où le texte dit ce mot » de « où on l'explique ».
     * Ce ne sont pas deux filtres du même besoin mais deux questions distinctes
     * (§2.1), et l'une ne doit pas noyer l'autre : `YHWH` paraît 150 fois dans
     * le corps et 313 fois dans les gloses.
     */
    public fun occurrences(
        lemme: String,
        corpsSeulement: Boolean,
    ): kotlin.collections.List<Occurrence> {
        val toutes = glossaire.occurrences(lemme)
        return if (corpsSeulement) toutes.filter { it.level == OccurrenceLevel.BODY } else toutes
    }
}

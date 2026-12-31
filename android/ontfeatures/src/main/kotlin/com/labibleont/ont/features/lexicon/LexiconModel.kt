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
import com.labibleont.ont.kit.ports.SourceLexiconRepository
import com.labibleont.ont.kit.reader.ArrivalsRepository
import com.labibleont.ont.kit.reader.NoArrivals
import com.labibleont.ont.kit.reader.newAfterRecording
import com.labibleont.ont.kit.corpus.Block
import com.labibleont.ont.kit.glossary.SourceLexiconEntry
import com.labibleont.ont.kit.glossary.WordTheme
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
    private val sourceLexicon: SourceLexiconRepository,
    private val arrivals: ArrivalsRepository = NoArrivals,
    private val now: () -> Long = System::currentTimeMillis,
) : ViewModel() {

    public var entrees: kotlin.collections.List<GlossaryEntry> by mutableStateOf(emptyList())
        private set

    /** Les noms propres, triés comme les termes. Le segment Shemot les montre. */
    public var noms: kotlin.collections.List<ShemEntry> by mutableStateOf(emptyList())
        private set

    /** Les mots du lexique grec (#1063), sans leurs corps. */
    private var sourceWords: Map<String, SourceLexiconEntry> by mutableStateOf(emptyMap())

    public var portee: LexiconScope by mutableStateOf(LexiconScope.ALL)
        private set

    /** Le thème des mots, combinable avec le filtre et la langue (#1109) ; `null` pour tous. */
    public var wordTheme: WordTheme? by mutableStateOf(null)

    /**
     * Passer aux noms oublie le thème : un nom n'en a pas, et gardé en silence,
     * il reviendrait plus tard filtrer une liste sans qu'on l'ait remis.
     */
    public fun choose(scope: LexiconScope) {
        portee = scope
        if (scope.showsOnlyNames) wordTheme = null
    }

    /** Toucher un choix le prend ; le toucher encore le rend. */
    public fun toggle(scope: LexiconScope) {
        choose(if (portee == scope) LexiconScope.ALL else scope)
    }

    public fun toggle(language: LanguageChoice) {
        languageChoice = if (languageChoice == language) LanguageChoice.ALL else language
    }

    public fun toggle(theme: WordTheme) {
        wordTheme = if (wordTheme == theme) null else theme
    }

    /** Seulement les fiches arrivées depuis un mois (#1190). Voir [com.labibleont.ont.kit.reader.Arrivals]. */
    public var onlyNew: Boolean by mutableStateOf(false)
        private set

    public fun toggleNew() {
        onlyNew = !onlyNew
    }

    internal val filterCounts: LexiconFilterCounts by derivedStateOf {
        index.counts(portee, requete, languageChoice, wordTheme, onlyNew)
    }

    public val isFiltered: Boolean
        get() = onlyNew || portee != LexiconScope.ALL || languageChoice != LanguageChoice.ALL || wordTheme != null

    public fun showAll() {
        onlyNew = false
        portee = LexiconScope.ALL
        languageChoice = LanguageChoice.ALL
        wordTheme = null
    }

    /** Les filtres et les thèmes que ce corpus peut remplir. */
    public val availableScopes: kotlin.collections.List<LexiconScope> get() = index.scopes
    public val availableThemes: kotlin.collections.List<WordTheme> get() = index.themes
    public val availableLanguages: kotlin.collections.List<LanguageChoice> get() = index.languages

    public var languageChoice: LanguageChoice by mutableStateOf(LanguageChoice.ALL)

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
    public val rows: kotlin.collections.List<LexiconRow> by derivedStateOf {
        index.rows(portee, requete, languageChoice, wordTheme, onlyNew)
    }

    // Plié hors du fil principal à chaque lecture du lexique. La liste
    // ci-dessus ne se recalcule que si l'index, un filtre ou la requête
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
            val read = withContext(Dispatchers.IO) {
                val terms = glossaire.entries().sortedByFoldedTitle { it.title }
                val names = depotDesNoms.all().sortedByFoldedTitle { it.title }
                val words = sourceLexicon.all()
                // Un rayon vide n'a pas été lu : le relever ferait de tout le
                // lexique une nouveauté à la lecture suivante.
                val shelves = mapOf(
                    "words" to terms.map { LexiconRow.Term(it).id },
                    "names" to names.map { LexiconRow.Name(it).id },
                    "greek" to words.map { LexiconRow.SourceWord(it).id },
                ).filterValues { it.isNotEmpty() }
                val newRows = arrivals.newAfterRecording(shelves, now())
                Reading(terms, names, words.associateBy { it.key }, LexiconIndex(terms, names, words, newRows))
            }
            entrees = read.terms
            noms = read.names
            sourceWords = read.sourceWords
            index = read.index
            // Dans le même `launch` et le même `Dispatchers.IO` : la feuille est
            // un fichier de treize kilo-octets, lu une fois. Lui donner son
            // propre passage doublerait le va-et-vient pour rien.
            prononciation = withContext(Dispatchers.IO) { feuilles.feuille() }
        }
    }

    private class Reading(
        val terms: kotlin.collections.List<GlossaryEntry>,
        val names: kotlin.collections.List<ShemEntry>,
        val sourceWords: Map<String, SourceLexiconEntry>,
        val index: LexiconIndex,
    )

    /** Un mot du lexique grec, par sa clé : `grc-genos`. */
    public fun sourceWord(key: String): SourceLexiconEntry? = sourceWords[key]

    /** Le corps d'un mot grec, lu dans sa part ; `null` quand la part n'est pas sur l'appareil. */
    public fun sourceWordDefinition(key: String): kotlin.collections.List<Block>? = sourceLexicon.definition(key)

    public fun entree(lemme: String): GlossaryEntry? = entrees.firstOrNull { it.lemma == lemme }

    /**
     * Un mot d'or du texte peut porter la clé d'un mot grec (#1176).
     *
     * D'après la clé et non l'index : il peut encore se charger quand la fiche
     * s'ouvre, et le mot passerait pour non documenté.
     */
    public fun isSourceWord(lemma: String): Boolean = entree(lemma) == null && lemma.startsWith("grc-")

    /** Le lexique a été lu : une clé sans fiche l'est pour de bon. */
    internal val hasRead: Boolean get() = index !== LexiconIndex.EMPTY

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

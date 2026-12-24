package com.labibleont.ont.data.bundle

import com.labibleont.ont.data.schema.ShemotFile
import com.labibleont.ont.data.schema.ShemotIndexFile
import com.labibleont.ont.data.schema.ShemotPartFile
import com.labibleont.ont.data.schema.ShemotTranslationIndexFile
import com.labibleont.ont.data.schema.ontJson
import com.labibleont.ont.kit.corpus.Block
import com.labibleont.ont.kit.corpus.ShemEntry
import java.util.concurrent.ConcurrentHashMap

/**
 * Les fiches de Shem d'**une** source — un dossier du disque, ou les assets.
 * Le pendant de `ShemotShelf` d'iOS (#903).
 *
 * ## Deux formes, et l'index l'emporte
 *
 * Depuis le 24 décembre 2026, le pipeline émet les fiches deux fois :
 *
 *     shemot/index.json     toutes les fiches, sans corps
 *     shemot/<part>.json    les corps, une part par lettre
 *     shemot.json           tout, entier — le site et les anciennes versions
 *
 * Une source qui porte l'index est lue par lui : la liste se décode en
 * ~450 Ko au lieu de 16,8 Mo, et une part ne se lit qu'à l'ouverture d'une
 * fiche de sa lettre. Une source qui ne porte que `shemot.json` est lue
 * entière, comme avant — le disque d'une app servie par un site qui ne publie
 * pas encore les parts.
 *
 * ## Les fiches traduites — 24 décembre 2026, iOS #911
 *
 *     shemot/<langue>/index.json   les titres traduits, fiches traduites seules
 *     shemot/<langue>/<part>.json  leurs corps, sous la clé de part française
 *
 * **Une fiche ne passe à la langue que si la part de son corps est là**, dans
 * cette source. Sinon elle reste entièrement française, titre compris : un
 * titre traduit ne s'affiche jamais sur un corps français. Le paquet ne garde
 * que l'index d'une langue trop lourde (`trim-shemot-languages.sh`) ; ses
 * corps se téléchargent, et une part arrivée fait basculer ses fiches au
 * prochain chargement.
 *
 * @param lire rend le texte d'un fichier de la source par son chemin relatif
 *   (`shemot/a.json`), ou `null` s'il n'y est pas.
 * @param existe dit si un fichier est là sans le lire — une fois par part.
 * @param langue le code de dossier du vault (`en`, `zh-Hans`), `null` pour le
 *   français.
 */
internal class ShemotShelf(
    private val lire: (String) -> String?,
    existe: ((String) -> Boolean)? = null,
    langue: String? = null,
) {
    private val existe: (String) -> Boolean = existe ?: { lire(it) != null }

    val langue: String? = langue?.takeIf { langueSure(it) }

    private sealed interface Chargement {
        /** L'index, et pour chaque lemme la part qui porte son corps. */
        data class Decoupe(val entrees: List<ShemEntry>, val partDe: Map<String, String>) : Chargement

        /** `shemot.json` entier, corps compris. */
        data class Entier(val entrees: List<ShemEntry>, val corps: Map<String, List<Block>>) : Chargement

        data object Absent : Chargement
    }

    private val chargement: Chargement by lazy(LazyThreadSafetyMode.SYNCHRONIZED) {
        chargerLIndex() ?: chargerLEntier() ?: Chargement.Absent
    }

    // Un échec n'est pas retenu : la part peut arriver par la synchronisation
    // suivante, et la fiche rouverte doit alors la trouver.
    private val parts = ConcurrentHashMap<String, Map<String, List<Block>>>()

    /** Les fiches de cette source, titres traduits posés ; `null` si elle n'en porte pas. */
    fun entrees(): List<ShemEntry>? = entreesFrancaises()?.let { superposer(it, titresTraduits()) }

    /** Les fiches françaises de cette source, sans corps ; `null` si elle n'en porte pas. */
    fun entreesFrancaises(): List<ShemEntry>? = when (val c = chargement) {
        is Chargement.Decoupe -> c.entrees
        is Chargement.Entier -> c.entrees
        Chargement.Absent -> null
    }

    /** Le corps d'une fiche, traduit s'il est là ; `null` si cette source ne peut pas le donner. */
    fun definition(lemma: String): List<Block>? = corpsTraduit(lemma) ?: definitionFrancaise(lemma)

    /** Le corps français d'une fiche ; `null` si cette source ne peut pas le donner. */
    fun definitionFrancaise(lemma: String): List<Block>? = when (val c = chargement) {
        is Chargement.Decoupe -> c.partDe[lemma]?.let { corpsDeLaPart(it)?.get(lemma) }
        is Chargement.Entier -> c.corps[lemma]
        Chargement.Absent -> null
    }

    private val indexDesTraductions: Map<String, String>? by lazy(LazyThreadSafetyMode.SYNCHRONIZED) {
        langue?.let { decoder<ShemotTranslationIndexFile>(cheminDeLIndexTraduit(it))?.titles }
    }

    // La présence d'une part traduite se demande une fois : la liste entière
    // la consulte, et un `exists` par fiche serait 3 300 appels au système.
    private val partsTraduitesPresentes = ConcurrentHashMap<String, Boolean>()
    private val partsTraduites = ConcurrentHashMap<String, Map<String, List<Block>>>()

    /** L'index traduit de cette source, sans filtre ; `null` s'il n'y est pas. */
    fun indexTraduit(): Map<String, String>? = indexDesTraductions

    /**
     * Les titres traduits **dont la part du corps est là** dans cette source ;
     * `null` sans index traduit.
     */
    fun titresTraduits(): Map<String, String>? {
        val index = indexDesTraductions ?: return null
        val l = langue ?: return emptyMap()
        val decoupe = chargement as? Chargement.Decoupe ?: return emptyMap()
        return index.filterKeys { lemma ->
            val part = decoupe.partDe[lemma] ?: return@filterKeys false
            partsTraduitesPresentes.getOrPut(part) { existe(cheminDeLaPartTraduite(l, part)) }
        }
    }

    /** Le corps traduit d'une fiche, si cette source porte son titre et sa part. */
    fun corpsTraduit(lemma: String): List<Block>? {
        val l = langue ?: return null
        if (titresTraduits()?.containsKey(lemma) != true) return null
        val part = (chargement as? Chargement.Decoupe)?.partDe?.get(lemma) ?: return null
        partsTraduites[part]?.let { return it[lemma] }
        val fichier = decoder<ShemotPartFile>(cheminDeLaPartTraduite(l, part)) ?: return null
        val corps = fichier.definitions.mapValues { (_, blocs) -> blocs.map { it.versDomaine() } }
        partsTraduites[part] = corps
        return corps[lemma]
    }

    private fun chargerLIndex(): Chargement? {
        val fichier = decoder<ShemotIndexFile>(INDEX) ?: return null
        val partDe = fichier.entries.filter { cleDePartSure(it.part) }.associate { it.lemma to it.part }
        return Chargement.Decoupe(fichier.entries.map { it.versDomaine() }, partDe)
    }

    private fun chargerLEntier(): Chargement? {
        val fichier = decoder<ShemotFile>(ENTIER) ?: return null
        val corps = HashMap<String, List<Block>>()
        for (e in fichier.entries) corps.putIfAbsent(e.lemma, e.definition.map { it.versDomaine() })
        return Chargement.Entier(fichier.entries.map { it.versDomaine() }, corps)
    }

    private fun corpsDeLaPart(part: String): Map<String, List<Block>>? {
        parts[part]?.let { return it }
        val fichier = decoder<ShemotPartFile>(cheminDeLaPart(part)) ?: return null
        val corps = fichier.definitions.mapValues { (_, blocs) -> blocs.map { it.versDomaine() } }
        parts[part] = corps
        return corps
    }

    private inline fun <reified T> decoder(chemin: String): T? =
        lire(chemin)?.let { texte -> runCatching { ontJson.decodeFromString<T>(texte) }.getOrNull() }

    companion object {
        const val INDEX: String = "shemot/index.json"
        const val ENTIER: String = "shemot.json"

        fun cheminDeLaPart(part: String): String = "shemot/$part.json"

        fun cheminDeLIndexTraduit(langue: String): String = "shemot/$langue/index.json"

        fun cheminDeLaPartTraduite(langue: String, part: String): String = "shemot/$langue/$part.json"

        /** Un code de langue qui ne peut désigner qu'un dossier sous `shemot/` — jamais `/` ni `.`. */
        fun langueSure(code: String): Boolean =
            code.isNotEmpty() && code.all { it in 'a'..'z' || it in 'A'..'Z' || it in '0'..'9' || it == '-' }

        /** Les fiches, chacune sous son titre traduit quand [titres] le porte. */
        fun superposer(entrees: List<ShemEntry>, titres: Map<String, String>?): List<ShemEntry> =
            if (titres.isNullOrEmpty()) {
                entrees
            } else {
                entrees.map { e -> titres[e.lemma]?.let { e.copy(title = it) } ?: e }
            }

        /**
         * Une clé de part qui ne peut désigner qu'un fichier du dossier `shemot/`.
         *
         * Elle arrive du réseau — par l'index, ou par le manifeste publié. Le
         * pipeline n'écrit que `a`–`z` et `_` ; chiffres et tiret sont tolérés
         * pour ne pas lier ce garde-fou à la règle du jour, mais jamais `/` ni `.`.
         */
        fun cleDePartSure(cle: String): Boolean =
            cle.isNotEmpty() && cle.all { it in 'a'..'z' || it in '0'..'9' || it == '_' || it == '-' }
    }
}

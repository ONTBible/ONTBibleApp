package com.labibleont.ont.data.bundle

import com.labibleont.ont.data.schema.ShemotFile
import com.labibleont.ont.data.schema.ShemotIndexFile
import com.labibleont.ont.data.schema.ShemotPartFile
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
 * @param lire rend le texte d'un fichier de la source par son chemin relatif
 *   (`shemot/a.json`), ou `null` s'il n'y est pas.
 */
internal class ShemotShelf(private val lire: (String) -> String?) {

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

    /** Les fiches de cette source, sans corps ; `null` si elle n'en porte pas. */
    fun entrees(): List<ShemEntry>? = when (val c = chargement) {
        is Chargement.Decoupe -> c.entrees
        is Chargement.Entier -> c.entrees
        Chargement.Absent -> null
    }

    /** Le corps d'une fiche ; `null` si cette source ne peut pas le donner. */
    fun definition(lemma: String): List<Block>? = when (val c = chargement) {
        is Chargement.Decoupe -> c.partDe[lemma]?.let { corpsDeLaPart(it)?.get(lemma) }
        is Chargement.Entier -> c.corps[lemma]
        Chargement.Absent -> null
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

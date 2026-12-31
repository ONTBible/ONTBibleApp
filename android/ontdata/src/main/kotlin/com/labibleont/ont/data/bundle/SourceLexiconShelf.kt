package com.labibleont.ont.data.bundle

import com.labibleont.ont.data.schema.LexiconIndexEntry
import com.labibleont.ont.data.schema.LexiconIndexFile
import com.labibleont.ont.data.schema.LexiconPartFile
import com.labibleont.ont.data.schema.ontJson
import com.labibleont.ont.kit.corpus.Block
import com.labibleont.ont.kit.glossary.SourceLanguage
import com.labibleont.ont.kit.glossary.SourceLexiconEntry
import com.labibleont.ont.kit.glossary.WordNature
import com.labibleont.ont.kit.glossary.WordTheme
import java.util.concurrent.ConcurrentHashMap

/**
 * Le lexique d'une langue source dans **une** source — un dossier du disque,
 * ou les assets (#1063).
 *
 *     lexiques/<langue>/index.json    toutes les fiches, sans corps
 *     lexiques/<langue>/<part>.json   les corps, par préfixe, sous 200 Kio
 *
 * La part d'une fiche se lit dans l'index ; elle ne se recalcule jamais. Une
 * clé de part qui ne nommerait pas un simple fichier est écartée, comme pour
 * les Shemot.
 *
 * @param lire le texte d'un fichier de la source par son chemin relatif, ou `null`.
 * @param existe si un fichier est là, sans le lire.
 */
internal class SourceLexiconShelf(
    private val language: String,
    private val lire: (String) -> String?,
    private val existe: (String) -> Boolean = { lire(it) != null },
) {
    private class Loaded(val entries: List<SourceLexiconEntry>, val partOf: Map<String, String>)

    private val loaded: Loaded? by lazy(LazyThreadSafetyMode.SYNCHRONIZED) {
        if (!ShemotShelf.langueSure(language)) return@lazy null
        val file = decode<LexiconIndexFile>(indexPath(language)) ?: return@lazy null
        val safe = file.entries.filter { ShemotShelf.cleDePartSure(it.part) }
        Loaded(safe.map { it.toDomain() }, safe.associate { it.key to it.part })
    }

    // Un échec n'est pas retenu : la part peut arriver par la synchronisation suivante.
    private val parts = ConcurrentHashMap<String, Map<String, List<Block>>>()

    /** Les fiches de cette source ; `null` si elle ne porte pas l'index. */
    fun entries(): List<SourceLexiconEntry>? = loaded?.entries

    /**
     * Cette source porte-t-elle **toute une génération** — l'index et chaque
     * part qu'il nomme ? Une source à moitié posée ne doit pas être lue : son
     * index peut nommer une part renommée qu'elle n'a pas encore.
     */
    fun isComplete(): Boolean {
        val l = loaded ?: return false
        return l.partOf.values.toSet().all { existe(partPath(language, it)) }
    }

    /** Le corps d'une fiche ; `null` si cette source ne peut pas le donner. */
    fun definition(key: String): List<Block>? {
        val part = loaded?.partOf?.get(key) ?: return null
        parts[part]?.let { return it[key] }
        val file = decode<LexiconPartFile>(partPath(language, part)) ?: return null
        val bodies = file.definitions.mapValues { (_, blocks) -> blocks.map { it.versDomaine() } }
        parts[part] = bodies
        return bodies[key]
    }

    private inline fun <reified T> decode(path: String): T? =
        lire(path)?.let { text -> runCatching { ontJson.decodeFromString<T>(text) }.getOrNull() }

    companion object {
        fun indexPath(language: String): String = "lexiques/$language/index.json"

        fun partPath(language: String, part: String): String = "lexiques/$language/$part.json"
    }
}

internal fun LexiconIndexEntry.toDomain(): SourceLexiconEntry = SourceLexiconEntry(
    key = key,
    title = title,
    greek = greek,
    language = SourceLanguage.of(language),
    nature = WordNature.of(nature),
    strong = strong,
    theme = WordTheme.of(theme),
    forms = forms,
    greekForms = greekForms,
)

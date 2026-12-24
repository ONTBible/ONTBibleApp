package com.labibleont.ont.data.bundle

import com.labibleont.ont.data.schema.GlossaryTranslationIndexEntry
import com.labibleont.ont.data.schema.GlossaryTranslationIndexFile
import com.labibleont.ont.data.schema.ShemotPartFile
import com.labibleont.ont.data.schema.ontJson
import com.labibleont.ont.kit.corpus.Block
import com.labibleont.ont.kit.glossary.GlossaryEntry

/**
 * Les mots d'or traduits d'**une** source — un dossier du disque, ou le
 * paquet — dans **une** langue (iOS #966, `GlossaryTranslationShelf`).
 *
 *     glossary/<langue>/index.json    lemme → titre traduit et part du corps
 *     glossary/<langue>/<part>.json   les corps, une part par initiale
 *
 * Le français n'est pas ici : `glossary.json` le porte entier, avec tout ce
 * qui ne se traduit pas — l'hébreu, les formes, le rendu, les comptes.
 *
 * **Une fiche ne passe à la langue que si son corps traduit est là**, comme
 * les fiches de Shem ([ShemotShelf]) : un titre traduit sur un corps français
 * serait une fiche incohérente. Une langue dont le paquet n'embarque que
 * l'index laisse donc toutes ses fiches en français, jusqu'à ce que ses parts
 * descendent.
 *
 * Sans verrou : une étagère vit le temps d'une lecture de la liste (voir
 * [GlossaryTranslations]), dans un seul fil.
 *
 * @param read le texte d'un fichier de la source par son chemin relatif
 *   (`glossary/en/b.json`), ou `null` s'il n'y est pas.
 */
internal class GlossaryTranslationShelf(
    private val read: (String) -> String?,
    val language: String,
) {
    /** Un titre et un corps traduits, toujours ensemble. */
    data class Translation(val title: String, val definition: List<Block>)

    private val index: Map<String, GlossaryTranslationIndexEntry>? by lazy(LazyThreadSafetyMode.NONE) {
        val file = if (ShemotShelf.langueSure(language)) decode<GlossaryTranslationIndexFile>(indexPath(language)) else null
        // Une clé de part arrive du réseau : jamais hors du dossier.
        file?.entries?.filterValues { ShemotShelf.cleDePartSure(it.part) }
    }

    // Un échec n'est pas retenu : la part peut arriver par la synchronisation
    // suivante.
    private val parts = HashMap<String, Map<String, List<Block>>>()

    /**
     * Ce que la langue **traduit** selon cette source ; `null` si elle ne porte
     * pas la langue. Ne dit pas ce qui peut s'afficher : pour cela,
     * [translation].
     */
    fun index(): Map<String, GlossaryTranslationIndexEntry>? = index

    /**
     * Le titre et le corps traduits d'un mot d'or ; `null` si la langue ne le
     * traduit pas, ou si la part de son corps n'est pas là.
     */
    fun translation(lemma: String): Translation? {
        val entry = index?.get(lemma) ?: return null
        val definition = definitionsIn(entry.part)?.get(lemma) ?: return null
        return Translation(entry.title, definition)
    }

    private fun definitionsIn(part: String): Map<String, List<Block>>? {
        parts[part]?.let { return it }
        val file = decode<ShemotPartFile>(partPath(language, part)) ?: return null
        val definitions = file.definitions.mapValues { (_, blocks) -> blocks.map { it.versDomaine() } }
        parts[part] = definitions
        return definitions
    }

    private inline fun <reified T> decode(path: String): T? =
        read(path)?.let { text -> runCatching { ontJson.decodeFromString<T>(text) }.getOrNull() }

    companion object {
        fun indexPath(language: String): String = "glossary/$language/index.json"

        fun partPath(language: String, part: String): String = "glossary/$language/$part.json"
    }
}

/**
 * Les mots d'or dans la langue de l'interface, **variante régionale
 * comprise** : `en-GB`, puis `en`, puis le français — fiche par fiche (iOS
 * #966, `GlossaryTranslations`).
 *
 * Un étage par dossier du vault, et dans chaque étage le disque sur le paquet,
 * avec le partage des fiches de Shem : **le disque fait foi quand il porte la
 * langue**. Une fiche que son index ne nomme plus n'est plus traduite, même si
 * le paquet la traduisait ; une fiche qu'il nomme mais dont la part n'est pas
 * descendue se lit dans le paquet.
 *
 * @param readDisk et [readBundle] lisent un chemin relatif dans chaque source.
 * @param languages les dossiers à lire, du plus particulier au plus général —
 *   [ShemotLanguage.chain] ; vide pour le français seul.
 */
internal class GlossaryTranslations(
    readDisk: (String) -> String?,
    readBundle: (String) -> String?,
    languages: List<String>,
) {
    private class Layer(val disk: GlossaryTranslationShelf, val bundle: GlossaryTranslationShelf) {
        fun translation(lemma: String): GlossaryTranslationShelf.Translation? {
            val published = disk.index()
            if (published != null && lemma !in published) return null
            return disk.translation(lemma) ?: bundle.translation(lemma)
        }
    }

    private val layers: List<Layer> = languages.filter { ShemotShelf.langueSure(it) }.map { language ->
        Layer(GlossaryTranslationShelf(readDisk, language), GlossaryTranslationShelf(readBundle, language))
    }

    /**
     * Chaque entrée sous son titre et son corps traduits quand un étage les
     * porte tous deux ; la française, intacte, sinon.
     *
     * **Seuls le titre et le corps changent.** L'hébreu, les formes, le rendu,
     * la note de balisage et les comptes ne se traduisent pas.
     */
    fun overlay(entries: List<GlossaryEntry>): List<GlossaryEntry> {
        if (layers.isEmpty()) return entries
        return entries.map { entry ->
            val translation = layers.firstNotNullOfOrNull { it.translation(entry.lemma) } ?: return@map entry
            entry.copy(title = translation.title, definition = translation.definition)
        }
    }
}

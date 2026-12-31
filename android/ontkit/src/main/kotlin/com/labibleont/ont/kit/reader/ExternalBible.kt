package com.labibleont.ont.kit.reader

import com.labibleont.ont.kit.corpus.Inline
import com.labibleont.ont.kit.corpus.PorteeDeLaReference

/**
 * **Une Bible d'une autre app**, où ouvrir un verset que l'ONT ne porte pas
 * encore — demande de Gloire, 10 décembre 2026 (iOS `ExternalBible`).
 *
 * Toujours en **Louis Segond 1910** : la traduction française que les deux
 * apps portent, et celle dont la numérotation est celle des renvois.
 */
public enum class ExternalBible(
    /** La clé du fichier de réglages, celle d'iOS. */
    public val key: String,
    /** Le nom de l'app, tel que son éditeur l'écrit : il ne se traduit pas. */
    public val appName: String,
    /** À déclarer aussi dans `<queries>`, sans quoi l'app paraît absente. */
    public val packageName: String,
    /**
     * Le site montre-t-il le verset à qui n'a pas l'app ? Celui de Bible Strong
     * répond 404 (mesuré le 30 décembre 2026) : on n'y envoie personne.
     */
    public val hasVersePages: Boolean,
) {
    YOU_VERSION("youVersion", "YouVersion", "com.sirma.mobile.bible.android", hasVersePages = true),
    BIBLE_STRONG("bibleStrong", "Bible Strong", "com.smontlouis.biblestrong", hasVersePages = false),
    ;

    /** `null` : un code mal formé ouvrirait un autre livre, mieux vaut ne rien ouvrir. */
    public fun url(usfm: String, chapter: Int, extent: PorteeDeLaReference): String? {
        if (!WELL_FORMED_CODE.matches(usfm) || chapter <= 0) return null
        val verses = when (extent) {
            PorteeDeLaReference.Chapitre -> null
            is PorteeDeLaReference.Verset -> extent.n..extent.n
            is PorteeDeLaReference.Plage -> extent.premier..maxOf(extent.premier, extent.dernier)
        }
        if (verses != null && verses.first <= 0) return null
        val passage = verses?.let { if (it.first == it.last) "${it.first}" else "${it.first}-${it.last}" }
        return when (this) {
            YOU_VERSION ->
                "https://www.bible.com/bible/93/" +
                    listOfNotNull(usfm.uppercase(), "$chapter", passage).joinToString(".")
            BIBLE_STRONG ->
                "https://bible-strong.app/bible/lsg/" +
                    listOfNotNull(usfm.lowercase(), "$chapter", passage).joinToString("/")
        }
    }

    public companion object {
        private val WELL_FORMED_CODE = Regex("[A-Za-z0-9]{3}")

        public fun fromKey(key: String?): ExternalBible? = entries.firstOrNull { it.key == key }
    }
}

/** L'adresse du passage dans [bible], ou `null` si le renvoi n'a pas de code de livre. */
public fun Inline.Reference.urlIn(bible: ExternalBible): String? =
    usfm?.let { bible.url(it, chapitre, portee) }

package com.labibleont.ont.kit.reader

/**
 * Comment une référence s'écrit **à l'écran** — « 1 : 6 ».
 *
 * Une espace fine insécable (U+202F) de part et d'autre des deux-points : la
 * typographie française, et un « 13 : 5 » qui ne se casse jamais en fin de
 * ligne. Décision de Gloire du 11 décembre 2026, portée depuis iOS (#608,
 * `ReferenceStyle.chapterVerseSeparator`).
 *
 * **À l'écran seulement.** Le texte copié ou partagé garde « 1:6 » — la forme
 * que tout le monde colle et que tout outil relit (`VerseRange.reference`,
 * `Partage`).
 *
 * L'adresse est **isolée de gauche à droite** (U+2066 … U+2069) : dans une
 * interface en hébreu, les espaces coupaient « 7 : 19 » en deux nombres, rangés
 * à l'envers.
 */
public object ReferenceStyle {
    public const val CHAPTER_VERSE_SEPARATOR: String = "\u202F:\u202F"

    public fun chapterVerse(unit: String, verse: String): String = "\u2066$unit$CHAPTER_VERSE_SEPARATOR$verse\u2069"
}

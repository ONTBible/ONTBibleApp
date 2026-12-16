package com.labibleont.ont.kit.corpus

/**
 * La numérotation des livres : « Qorintiyim Bet » ([HEBREW]) ou
 * « 2 Qorintiyim » ([DIGITS]). Parité d'iOS #674 (issue #673).
 */
public enum class BookNumbering(public val cle: String) {
    HEBREW("hebrew"),
    DIGITS("digits"),
    ;

    public companion object {
        /** Une clé inconnue retombe sur l'hébreu, le défaut. */
        public fun depuis(cle: String?): BookNumbering = entries.firstOrNull { it.cle == cle } ?: HEBREW
    }
}

/**
 * **Le nom ONT d'un livre tel que le lecteur l'a choisi.**
 *
 * Par défaut le nom court du vault, sinon le titre ; le titre seul si
 * « Noms complets » est allumé. Puis, en chiffres, le numéro final
 * (Alef, Bet, Gimel, Dalet — « alef » compris) passe devant. Un nom sans
 * numéro final, ou fait du seul numéro, ne bouge pas.
 */
public data class BookNaming(
    public val full: Boolean = false,
    public val numbering: BookNumbering = BookNumbering.HEBREW,
) {
    public fun name(title: String, short: String?): String {
        val chosen = if (full) title else short?.takeIf { it.isNotEmpty() } ?: title
        return if (numbering == BookNumbering.DIGITS) digitsFirst(chosen) else chosen
    }

    public companion object {
        public val STANDARD: BookNaming = BookNaming()

        // Les mots que le vault écrit dans les titres : ils ne se traduisent pas.
        private val HEBREW_ORDINALS = mapOf("Alef" to 1, "Bet" to 2, "Gimel" to 3, "Dalet" to 4)

        internal fun digitsFirst(name: String): String {
            val space = name.lastIndexOf(' ')
            if (space < 0) return name
            val last = name.substring(space + 1)
            val rest = name.substring(0, space).trim()
            val capitalized = last.replaceFirstChar { it.uppercaseChar() }
            val number = HEBREW_ORDINALS[capitalized] ?: return name
            if (rest.isEmpty()) return name
            return "$number $rest"
        }
    }
}

public fun BookOutline.ontName(naming: BookNaming): String = naming.name(title, short)

public fun Book.ontName(naming: BookNaming): String = naming.name(title, short)

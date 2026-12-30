package com.labibleont.ont.kit.glossary

/**
 * **La langue dans laquelle le texte écrit une fiche** (#1063).
 *
 * Pas l'origine du mot : *Parʿoh* est un nom égyptien que le texte écrit en
 * hébreu. La fiche dit ce que le lecteur a sous les yeux.
 */
public enum class SourceLanguage {
    HEBREW,
    ARAMAIC,
    GREEK,
    ;

    public companion object {
        /**
         * Le code ISO 639 du fil. L'hébreu, langue par défaut, y est une
         * absence ; un code inconnu y retombe aussi, pour ne pas faire
         * disparaître la fiche d'une version qui ne le connaîtrait pas.
         */
        public fun of(code: String?): SourceLanguage = when (code) {
            "arc" -> ARAMAIC
            "grc" -> GREEK
            else -> HEBREW
        }
    }
}

/** **La nature d'un mot** (#1064) : ce qui le range sous « Verbes », sous « Mots », ou sous les deux. */
public enum class WordNature {
    WORD,
    VERB,

    /** *qāhāl* : le nom et le verbe. */
    WORD_AND_VERB,
    ;

    public val isVerb: Boolean get() = this != WORD
    public val isWord: Boolean get() = this != VERB

    public companion object {
        /** Une valeur absente ou inconnue est un mot, la nature par défaut. */
        public fun of(code: String?): WordNature = when (code) {
            "verbe" -> VERB
            "mot et verbe" -> WORD_AND_VERB
            else -> WORD
        }
    }
}

/** Un nom grec d'un porteur et son numéro : `G4074`, `Πέτρος`. */
public data class GreekForm(
    /** `null` quand la fiche n'en donne pas. */
    public val strong: String?,
    public val form: String,
)

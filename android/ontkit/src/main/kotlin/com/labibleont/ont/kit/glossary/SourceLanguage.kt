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

    /** Le vieux slave, seul témoin du *Ḥăzōn ʾAvřāhām* (#1215). */
    SLAVONIC,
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
            "cu" -> SLAVONIC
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

    /**
     * *YHWH*, *ʾĔlohīm*… : un nom de YHWH, rangé parmi les Shemot et non parmi
     * les intraduisibles, dont il garde l'or (#1109).
     */
    DIVINE_NAME,
    ;

    public val isVerb: Boolean get() = this == VERB || this == WORD_AND_VERB
    public val isWord: Boolean get() = this == WORD || this == WORD_AND_VERB

    public companion object {
        /** Une valeur absente ou inconnue est un mot, la nature par défaut. */
        public fun of(code: String?): WordNature = when (code) {
            "verbe" -> VERB
            "mot et verbe" -> WORD_AND_VERB
            "nom divin" -> DIVINE_NAME
            else -> WORD
        }
    }
}

/**
 * **Ce qu'un Shem désigne** (#1109). *Kənaʿan* est un homme, un peuple et un
 * pays : une fiche en porte autant qu'il en faut, dans l'ordre du vault.
 */
public enum class ShemNature(private val code: String) {
    PERSON("personne"),

    /** Qui n'existe que dans une parabole, un poème ou une vision : le semeur (#1279). */
    FIGURE("figure"),
    PLACE("lieu"),
    PEOPLE("peuple"),

    /** *MīkhāʾÉl*, *GavřīʾÉl* : un envoyé. */
    MESSENGER("messager"),

    /** Un dieu des nations : *Baʿal*, *Dāgōn*. */
    FOREIGN_GOD("dieu"),
    DIVINE_NAME("nom divin"),
    ;

    public companion object {
        /** `null` pour une valeur inconnue : la fiche reste dans « Shemot », sans filtre plus fin. */
        public fun of(code: String): ShemNature? = entries.firstOrNull { it.code == code }
    }
}

/** **Le thème d'un mot** (#1064, #1109) : la liste fermée du vault, commune à l'hébreu et au grec. */
public enum class WordTheme(private val code: String) {
    ANIMALS_AND_PLANTS("bêtes et plantes"),
    BODY("corps"),
    FAMILY("famille"),
    JUSTICE_AND_FAULT("justice et faute"),
    HOUSE_AND_OBJECTS("maison et objets"),
    CRAFTS_AND_TRADE("métiers et commerce"),
    MOVEMENT_AND_GESTURE("mouvement et geste"),
    FOOD("nourriture"),
    SPEECH("parole"),
    THOUGHT_AND_DESIRE("pensée et désir"),
    SMALL_WORDS("petits mots"),
    KINGSHIP_AND_WAR("royauté et guerre"),
    SIZE_AND_QUALITY("taille et qualité"),
    TIME_AND_NUMBERS("temps et nombres"),
    TEMPLE_AND_OFFERING("Temple et offrande"),
    EARTH_AND_SKY("terre et ciel"),
    LIFE_AND_DEATH("vie et mort"),
    ;

    public companion object {
        public fun of(code: String?): WordTheme? = entries.firstOrNull { it.code == code }
    }
}

/**
 * Les langues qu'une fiche **montre ou déclare** (#1147). L'hébreu est une
 * absence sur le fil : sans forme hébraïque pour l'attester, il ne se dit pas.
 * Vide quand la fiche ne dit rien (« L'aveugle de naissance »).
 */
internal fun attestedLanguages(
    declared: SourceLanguage,
    hebrew: String?,
    greek: List<GreekForm>,
): List<SourceLanguage> = buildList {
    if (hebrew != null || declared != SourceLanguage.HEBREW) add(declared)
    if (greek.isNotEmpty() && SourceLanguage.GREEK !in this) add(SourceLanguage.GREEK)
}

/** Un nom grec d'un porteur et son numéro : `G4074`, `Πέτρος`. */
public data class GreekForm(
    /** `null` quand la fiche n'en donne pas. */
    public val strong: String?,
    public val form: String,
)

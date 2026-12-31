package com.labibleont.ont.kit.sources

import com.labibleont.ont.kit.corpus.Chapter
import com.labibleont.ont.kit.corpus.CibleDuNiveauTrois
import com.labibleont.ont.kit.corpus.Verse

/*
 * **Les langues sources** — ce que le lecteur voit quand il demande la
 * référence derrière un verset traduit. Le pendant de
 * `ONTKit/LanguesSources/Temoins.swift` ; les noms y sont français
 * (`Temoin`, `VersetSource`, `MotSource`…), ici anglais, et chaque type nomme
 * son homologue pour qu'on passe de l'un à l'autre sans chercher.
 *
 * ## L'invariant de toute cette couche
 *
 * > **Le rang est la clé, le numéro est un affichage.**
 *
 * Une parashah peut couvrir deux chapitres bibliques, et la numérotation repart
 * alors de ¹ au second (§2.2 du vault) : *Bereshit* 7 porte deux versets « 1 ».
 * Un accès par numéro s'attacherait au premier des deux, sur ces unités-là
 * seulement, et sans rien dire. Versets et mots portent donc un `rank` — leur
 * position, unique par construction — et c'est lui qui les identifie.
 */

/**
 * La langue d'un témoin (iOS `Langue`).
 *
 * Un type plutôt qu'une chaîne, pour que « s'écrit-il de droite à gauche » soit
 * répondu **une fois**, ici, et non dans chaque vue qui rend du texte source.
 * Le code reste libre : une énumération fermée ferait échouer le décodage du
 * manifeste le jour où un témoin syriaque arrive.
 */
public data class SourceLanguage(public val code: String) {
    /**
     * Vrai pour les écritures sémitiques qui courent vers la gauche. La liste est
     * explicite plutôt que déduite : le guèze s'écrit de gauche à droite.
     */
    public val rightToLeft: Boolean get() = code in RIGHT_TO_LEFT

    private companion object {
        val RIGHT_TO_LEFT = setOf("he", "arc", "syr", "ar", "hbo")
    }
}

/**
 * Un témoin — une édition nommée d'une langue source (iOS `Temoin`).
 *
 * [attribution] est **la phrase exacte à afficher**, écrite dans le vault : les
 * licences des éditions critiques exigent un crédit littéral, que l'app ne
 * recompose jamais.
 */
public data class Witness(
    /** La clé du manifeste — `he-wlc`, `grc-sblgnt`. */
    public val key: String,
    public val name: String,
    public val language: SourceLanguage,
    public val attribution: String,
    /** Sa place dans la transmission — absente pour un témoin de première main. */
    public val degree: String? = null,
)

/**
 * Pourquoi un livre n'a pas de texte source (iOS `CauseDeLAbsence`).
 *
 * *Perdu* n'est pas *pas encore libre* : quatre des six livres sans source
 * recevront la leur. [Unknown] garde une cause que cette version ne connaît pas
 * **sans la perdre**.
 */
public sealed interface AbsenceCause {
    /** `témoin` — le texte lui-même est perdu, il ne survit que dans une autre langue. */
    public data object TextLost : AbsenceCause

    /** `fichier` — il existe, mais aucune édition n'en est librement réutilisable. */
    public data object NoReusableEdition : AbsenceCause

    public data class Unknown(public val raw: String) : AbsenceCause
}

/**
 * Ce qu'on dit quand il n'y a pas de texte source (iOS `Transmission`).
 * [explanation] vient du vault, mot pour mot ; l'app ne la compose jamais.
 */
public data class Transmission(
    public val explanation: String,
    public val cause: AbsenceCause?,
)

/**
 * Ce que la couche sait d'un livre (iOS `SourcesDuLivre`).
 *
 * **Un type somme, pas une liste qui pourrait être vide.** Six livres sur sept
 * n'ont aucun témoin : l'absence est le cas ordinaire, et une liste vide
 * obligerait chaque appelant à se souvenir de tester `isEmpty`.
 */
public sealed interface BookSources {
    /**
     * Au moins un témoin, dans l'ordre des clés du manifeste.
     *
     * [transmission] peut l'accompagner : un livre dont l'original est perdu
     * peut montrer un témoin d'une autre langue, la phrase du vault gardée
     * au-dessus (le livre 36 et son grec, décision du 24 décembre 2026).
     */
    public data class Witnesses(
        public val witnesses: List<Witness>,
        public val transmission: Transmission? = null,
    ) : BookSources

    /** Aucun — et le vault dit pourquoi, quand il le dit. */
    public data class None(public val transmission: Transmission?) : BookSources

    public val availableWitnesses: List<Witness>
        get() = (this as? Witnesses)?.witnesses.orEmpty()

    /** La phrase du vault, qu'il y ait des témoins ou non. */
    public val transmissionNote: Transmission?
        get() = when (this) {
            is Witnesses -> transmission
            is None -> transmission
        }
}

/**
 * Un mot du texte source (iOS `MotSource`).
 *
 * [rank] est l'identité : une même forme peut paraître deux fois dans un
 * verset. [target] manque quand **aucune fiche ONT ne correspond** — un mot sans
 * fiche se lit comme un mot sans fiche, jamais comme celle d'un autre.
 */
public data class SourceWord(
    public val rank: Int,
    /** La forme écrite, voyelles et cantillation comprises. */
    public val text: String,
    /** Le Strong tel que le témoin l'écrit — « 430 », « b/7225 ». */
    public val lemma: String? = null,
    /** Le code morphologique du témoin — « HVqp3ms ». */
    public val morphology: String? = null,
    /** La translittération que le vault a écrite — récoltée, jamais calculée. */
    public val transliteration: String? = null,
    public val target: CibleDuNiveauTrois? = null,
)

/** Un verset dans sa langue source (iOS `VersetSource`). */
public data class SourceVerse(
    /** La **position** dans l'unité. C'est la clé. */
    public val rank: Int,
    /** Le numéro **à afficher** — il se répète, il sert de garde. */
    public val number: Int,
    /** Le verset entier, joint : il garde la ponctuation que les mots perdent. */
    public val text: String,
    /** Vide quand le témoin n'étiquette pas. */
    public val words: List<SourceWord> = emptyList(),
    /**
     * Le chapitre du témoin mis en vis-à-vis de ce verset, quand le témoin ne
     * suit pas la numérotation ONT (le grec du livre 36 : « chapitre 12 du
     * grec »). C'est un chapitre entier, pas le grec exact du verset, et le
     * lecteur doit le voir écrit.
     */
    public val block: String? = null,
    /** Le nom du bloc quand ce n'est pas un chapitre — « 1Q23, fragment 3 » (#1215). */
    public val blockLabel: String? = null,
) {
    public fun word(rank: Int): SourceWord? = words.getOrNull(rank)

    /**
     * Un verset gardé à son rang sans rien en face : ni bloc, ni texte, ni mots
     * (iOS `isWithoutCounterpart`, #1008). Un bloc, même sans texte, est un
     * vis-à-vis : il dit quel chapitre du témoin fait face.
     */
    public val hasNoCounterpart: Boolean get() = block == null && text.isEmpty() && words.isEmpty()
}

/** Le texte d'une unité chez un témoin (iOS `UniteSource`). */
public data class SourceUnit(
    public val witness: Witness,
    /** L'unité ONT — `bereshit-7`. */
    public val unit: String,
    /** Les versets **dans l'ordre** : l'index est le rang. */
    public val verses: List<SourceVerse>,
) {
    public val id: String get() = "${witness.key}#$unit"

    /** **Positionnel, jamais par numéro** — voir l'en-tête du fichier. */
    public fun verse(rank: Int): SourceVerse? = verses.getOrNull(rank)
}

/** Un verset chez un témoin — une ligne de la feuille (iOS `VersetChezUnTemoin`). */
public data class VerseAtWitness(
    public val witness: Witness,
    public val verse: SourceVerse,
) {
    public val id: String get() = "${witness.key}#${verse.rank}"
}

/**
 * Où se trouve un verset, **en position et non en numéro** (iOS
 * `PositionDeVerset`).
 */
public data class VersePosition(
    public val book: String,
    public val unit: String,
    public val position: Int,
)

/**
 * La position d'un verset dans son unité, tous blocs confondus.
 *
 * **Pas son numéro** : *Bereshit* 7 porte deux versets « 1 », et chercher par
 * numéro attraperait le premier des deux. La recherche se fait sur l'unité
 * telle que le corpus la porte — jamais sur les blocs réunis de la prose
 * continue, qui gardent les mêmes versets dans le même ordre.
 */
public fun Chapter.positionOf(verse: Verse): VersePosition? {
    val index = verses.indexOf(verse)
    if (index < 0) return null
    return VersePosition(book = bookId, unit = id, position = index)
}

package com.labibleont.ont.kit.reader

import com.labibleont.ont.kit.corpus.BookNaming
import com.labibleont.ont.kit.corpus.BookNumbering
import java.time.Instant

/**
 * Une couleur de surlignage.
 *
 * Le domaine ne connaît que le **nom** de la teinte, jamais sa valeur : la
 * couleur réelle est une décision de présentation, elle vit dans le design
 * system. C'est ce qui permet de retoucher la palette sans migrer les données
 * déjà enregistrées, et de la décliner par thème.
 */
public enum class HighlightColor(public val cle: String, public val label: String) {
    GOLD("gold", "Or"),
    OLIVE("olive", "Olive"),
    SKY("sky", "Ciel"),
    ROSE("rose", "Rose"),
    VIOLET("violet", "Violet");

    public companion object {
        /**
         * La teinte nommée par sa clé, l'or à défaut.
         *
         * ## L'or n'est pas un choix anodin, c'est un rétrécissement
         *
         * `color` est une **chaîne libre** côté backend : le serveur ne valide
         * aucune liste, et chaque client tient la sienne. Une clé inconnue vient
         * donc, selon toute vraisemblance, d'une version plus récente d'une
         * autre plateforme.
         *
         * Retomber sur l'or garde le surlignage visible, et c'est bien : perdre
         * la marque du lecteur serait pire que la montrer d'une autre couleur.
         *
         * **Mais la lecture ne fait pas que lire.** Le disque réécrit ensuite
         * `color.cle`, donc une marque enregistrée `turquoise` par un client
         * futur revient `gold` — et la valeur d'origine n'existe plus nulle
         * part sur cet appareil.
         *
         * ## Aujourd'hui inoffensif, demain non
         *
         * Android n'envoie rien au serveur : `remote/` ne porte que
         * l'actualiseur de corpus, et le compte n'est pas branché. Le
         * rétrécissement s'arrête donc au disque de l'appareil.
         *
         * **Le jour où `/sync` arrivera, ce sera l'inverse** : cet appareil
         * renverra `gold` pour une marque que quelqu'un d'autre a posée en
         * turquoise, et l'écrasera pour tout le monde. C'est le motif du corpus
         * publié qui recouvrait un paquet plus neuf, transposé sur une couleur.
         *
         * iOS a tranché autrement, et le dit dans `Services.swift` : une ligne
         * de couleur inconnue est **ignorée** plutôt que ramenée à une teinte
         * connue — « on préfère ignorer la ligne plutôt que de faire échouer
         * toute la synchronisation ». Sa lecture ne réécrit donc rien.
         *
         * **Qui écrira la synchronisation d'Android doit trancher ici**, pas
         * dans le service : soit garder la clé d'origine à côté de la teinte
         * affichée, soit ne pas renvoyer les lignes qu'on n'a pas comprises.
         * Ce que cette fonction ne peut pas faire, c'est laisser croire qu'elle
         * a lu ce qu'elle a en fait remplacé.
         */
        public fun depuis(cle: String?): HighlightColor =
            entries.firstOrNull { it.cle == cle } ?: GOLD
    }
}

/**
 * Un surlignage, posé sur un verset.
 *
 * La granularité est le **verset**, pas la plage de caractères : c'est l'unité
 * que le lecteur retient et cite, et la seule qui résiste à une révision du
 * texte. Un décalage de caractères deviendrait faux dès qu'une glose change ;
 * un numéro de verset, non.
 */
public data class Highlight(
    public val id: String,
    public val bookId: String,
    public val chapterId: String,
    public val verse: Int,
    public val color: HighlightColor,
    /**
     * La clé telle qu'elle est arrivée, quand ce n'est pas celle de [color].
     *
     * ## Pourquoi une teinte ne suffit pas
     *
     * `color` est **une chaîne libre** côté backend : le serveur ne valide
     * aucune liste, et chaque client tient la sienne. Une clé inconnue vient
     * donc d'une version plus récente d'une autre plateforme — pas d'une donnée
     * corrompue.
     *
     * [color] retombe sur l'or pour **afficher**, et c'est juste : perdre la
     * marque du lecteur serait pire que la montrer d'une autre teinte. Mais
     * jusqu'ici la lecture ne faisait pas que lire — elle réécrivait `gold`, et
     * la valeur d'origine n'existait plus nulle part.
     *
     * Depuis que la synchronisation existe, cet écrasement **atteint le
     * serveur** : Android détruisait pour tous ce que le site préserve et
     * qu'iOS ignore. Arbitrage rendu par iOS le 8 septembre 2026 — *préserver,
     * comme le site*.
     *
     * `null` quand la clé reçue est l'une des cinq connues : ne rien garder de
     * redondant, pour qu'un champ non nul signale toujours quelque chose.
     */
    public val cleDOrigine: String? = null,
    public val note: String? = null,
    public val updatedAt: Instant = Instant.now(),
    /**
     * Une **pierre tombale**, et non une absence.
     *
     * Supprimer physiquement un surlignage ne se synchronise pas : l'appareil
     * qui efface n'a plus rien à envoyer, et celui qui reçoit ne voit qu'un
     * objet manquant — indistinguable d'un objet qu'il n'a pas encore. Il le
     * renvoie donc, et le surlignage ressuscite au prochain échange.
     *
     * On garde donc la ligne, marquée. C'est ce que le serveur attend déjà :
     * son `Highlight` porte `deleted` depuis le premier jour.
     */
    public val deleted: Boolean = false,
) {
    /** La clé d'un verset — `bereshit-18#19`. */
    public val key: String get() = key(chapterId, verse)

    public companion object {
        public fun key(chapterId: String, verse: Int): String = "$chapterId#$verse"
    }
}

/** Où le lecteur en était. */
public data class ReadingPosition(
    public val bookId: String,
    public val chapterId: String,
    public val chapterTitle: String,
    public val verse: Int,
    public val date: Instant = Instant.now(),
    /**
     * Où la ligne de lecture tombe dans ce verset : 0 à son début, 1 à sa fin.
     * Nul : on ne sait que le verset. Reste sur l'appareil (iOS #1277).
     */
    public val depth: Double? = null,
)

/**
 * La fonte du corps.
 *
 * Un choix laissé au lecteur, pas arbitré une fois pour toutes : ce qui est
 * confortable dépend de la vue, de l'âge, de l'habitude, et personne ne lit une
 * Bible de la même manière. L'app en propose sept ; elle en impose une par
 * défaut, ce qui n'est pas la même chose.
 *
 * Toutes sont sous licence OFL et embarquées, sauf [GEORGIA] — livrée par le
 * système sur iOS. **Sur Android elle n'existe pas** : le système fournit Noto
 * Serif. Le domaine nomme un choix, pas un fichier de fonte ; c'est au design
 * system de dire à quoi ce choix correspond sur chaque plateforme, et c'est
 * précisément pourquoi ce nom-ci reste ici tel quel.
 */
public enum class ReadingFont(
    public val cle: String,
    public val label: String,
) {
    // Ce que chaque fonte apporte, en une ligne, est un texte d'interface :
    // il vit dans les ressources (`font_*_note`), pas dans le domaine.
    LITERATA("literata", "Literata"),
    EB_GARAMOND("ebGaramond", "EB Garamond"),
    SPECTRAL("spectral", "Spectral"),
    SOURCE_SERIF("sourceSerif", "Source Serif"),
    NEWSREADER("newsreader", "Newsreader"),
    JOST("jost", "Jost"),
    GEORGIA("georgia", "Georgia");

    public companion object {
        public fun depuis(cle: String?): ReadingFont =
            entries.firstOrNull { it.cle == cle } ?: LITERATA
    }
}

/**
 * La fonte de l'écriture hébraïque carrée (iOS #796).
 *
 * **Deux réglages, pas un** (Gloire, 23/12/26) : l'hébreu du corpus porte les
 * teʿamim, celui de l'interface — lexique, fiches, titres — n'a que le
 * niqqud, et toutes les fontes ne tiennent pas les deux. Mesuré par iOS avec
 * HarfBuzz sur les 3 777 mots de Bereshit : seules Ezra SIL et Cardo posent
 * une voyelle et un taʿam côte à côte sous la même lettre ([forCorpus]).
 *
 * La clé est celle d'iOS, pour que lecteur.json se lise des deux côtés.
 */
public enum class HebrewFont(public val cle: String, public val label: String) {
    EZRA_SIL("ezraSIL", "Ezra SIL"),
    CARDO("cardo", "Cardo"),
    FRANK_RUHL_LIBRE("frankRuhlLibre", "Frank Ruhl Libre"),
    DAVID_LIBRE("davidLibre", "David Libre"),
    LIBERTINUS_SERIF("libertinusSerif", "Libertinus Serif"),
    BELLEFAIR("bellefair", "Bellefair"),
    NOTO_SANS_HEBREW("notoSansHebrew", "Noto Sans Hebrew"),
    ARIMO("arimo", "Arimo"),
    ALEF("alef", "Alef"),
    ;

    public companion object {
        /** Ce que le texte du corpus peut prendre. */
        public val forCorpus: List<HebrewFont> = listOf(EZRA_SIL, CARDO)

        /** Ce que l'interface peut prendre : toutes celles qui placent le niqqud. */
        public val forInterface: List<HebrewFont> = entries

        /** Une clé inconnue retombe sur Ezra SIL, sans effacer le reste. */
        public fun depuis(cle: String?): HebrewFont = entries.firstOrNull { it.cle == cle } ?: EZRA_SIL

        /** Pour le corpus : hors de [forCorpus], on retombe aussi sur Ezra SIL. */
        public fun duCorpus(cle: String?): HebrewFont = depuis(cle).takeIf { it in forCorpus } ?: EZRA_SIL
    }
}

/**
 * Quand le lecteur veut recevoir le verset du jour.
 *
 * L'heure est à la minute près parce que la minute est ce qui rend le rappel
 * utilisable : 7 h 00 tombe dans le réveil, 7 h 12 dans le trajet. Une app qui
 * ne propose que des heures rondes force à choisir entre deux mauvais moments.
 */
public data class DailyVerseSchedule(
    public val enabled: Boolean = false,
    public val hour: Int = 7,
    public val minute: Int = 30,
) {
    init {
        require(hour in 0..23) { "heure hors bornes : $hour" }
        require(minute in 0..59) { "minute hors bornes : $minute" }
    }

    public companion object {
        public val DEFAUT: DailyVerseSchedule = DailyVerseSchedule()

        /** Borne plutôt que de refuser — pour ce qui vient d'un fichier relu. */
        public fun borne(enabled: Boolean, hour: Int, minute: Int): DailyVerseSchedule =
            DailyVerseSchedule(enabled, hour.coerceIn(0, 23), minute.coerceIn(0, 59))
    }
}

/**
 * Ce que le lecteur a réglé.
 *
 * Les deux premiers champs ne sont pas des préférences d'affichage : ce sont
 * les **niveaux du texte** (CLAUDE.md §2.1), et pouvoir les éteindre est la
 * raison d'être de la liseuse. Corps seul, on lit d'une traite ; gloses
 * allumées, on lit l'appareil ; hébreu allumé, on travaille.
 */
public data class ReadingPreferences(
    /** Niveau 2 — les gloses. */
    public val showGloss: Boolean = true,
    /** Niveau 3 — translittération et hébreu. */
    public val showLevel3: Boolean = true,
    /**
     * Le corps du texte, en points, avant mise à l'échelle système.
     *
     * Sur Android l'échelle vient de `fontScale`, l'équivalent du Dynamic Type
     * — et elle doit être suivie sans plafond. Un lecteur qui monte le curseur
     * le fait parce qu'il ne voit pas autrement.
     */
    public val textSize: Double = 19.0,
    /** L'interligne, en multiple de la taille du corps. */
    public val lineSpacing: Double = 0.5,
    public val theme: ReadingTheme = ReadingTheme.PARCHMENT,
    public val bodyFont: ReadingFont = ReadingFont.LITERATA,
    /** L'hébreu du corpus (verset, teʿamim) — toujours l'une de [HebrewFont.forCorpus]. */
    public val corpusHebrewFont: HebrewFont = HebrewFont.EZRA_SIL,
    /** L'hébreu de l'interface : lexique, fiches, introductions, ḥuqqot, titres. */
    public val interfaceHebrewFont: HebrewFont = HebrewFont.EZRA_SIL,
    /**
     * Les versets à la suite, en prose continue, plutôt qu'un par bloc.
     *
     * Deux façons de lire, pas deux goûts : le bloc par verset sert l'étude —
     * on vise, on annote, on compare. La prose continue sert la lecture suivie,
     * où la découpe en versets est un artefact du XIIIᵉ siècle qui hache une
     * phrase en trois.
     *
     * À la suite par défaut : on ouvre une Bible pour la lire. Qui vient
     * étudier trouvera le mode blocs dans les réglages ; l'inverse demandait de
     * savoir qu'un texte haché en trois n'était pas une fatalité.
     */
    public val continuous: Boolean = true,
    /**
     * Nommer les livres et les sections dans le français reçu.
     *
     * **Vrai par défaut**, et c'est délibéré : un lecteur qui arrive doit
     * pouvoir se repérer avec les mots qu'il connaît — « Apocalypse »,
     * « la Loi », « Chapitre 7 ».
     *
     * À faux, il lit ce que le nom ONT veut dire : « le **machazeh** de
     * Yohanan », « la Fondation », « **Parashah** 7 ». Les intraduisibles y
     * restent en hébreu, là où le français les rend.
     *
     * **L'écart entre les deux est le projet lui-même** : la *torah*,
     * l'instruction qui vise, est devenue *nomos*, le code qui contraint, puis
     * « la Loi ». Le réglage laisse le lecteur passer d'un monde à l'autre au
     * lieu de le lui raconter.
     *
     * La valeur par défaut au constructeur **est** la tolérance de relecture :
     * kotlinx.serialization retombe dessus quand la clé manque. Un réglage
     * enregistré avant l'arrivée de ce champ se relit donc sans erreur — c'est
     * ce que fait le `decodeIfPresent` d'iOS, ici gratuitement.
     */
    public val french: Boolean = true,
    /**
     * La langue du nom reçu quand [french] est allumé — un code (`fr`, `en`,
     * `zh-Hans`…), ou `null` pour suivre l'interface.
     *
     * Le nom reçu est celui que le lecteur connaît par sa tradition — « la
     * Loi », *the Law*, 律法 —, pas la traduction ONT : la glose ne se traduit
     * jamais. Demande de Gloire, 10 décembre 2026 (iOS, #587) : on peut lire
     * l'interface en anglais et garder les noms en français. Local à
     * l'appareil, comme sur iOS.
     */
    public val bridgeLanguage: String? = null,
    /**
     * Le rappel quotidien.
     *
     * Ici plutôt que dans un second magasin, parce qu'il n'y a qu'un port de
     * préférences et qu'en ouvrir un deuxième pour trois entiers coûterait plus
     * que la petite impureté de ranger un rappel avec des réglages d'affichage.
     */
    public val daily: DailyVerseSchedule = DailyVerseSchedule.DEFAUT,
    /** « Noms complets » : le titre du vault plutôt que son nom court (iOS #674). */
    public val fullBookNames: Boolean = false,
    /** « Numérotation des livres » : Alef, Bet ou 1, 2 (iOS #674). */
    public val bookNumbering: BookNumbering = BookNumbering.HEBREW,
    /** L'app où ouvrir un verset que l'ONT ne porte pas ; `null` : aucune. */
    public val externalBible: ExternalBible? = null,
    /** Un renvoi vers un livre pas encore traduit s'ouvre dans [externalBible]. */
    public val opensMissingVersesExternally: Boolean = false,
) {
    /** Les deux réglages du nom des livres, réunis pour la règle du domaine. */
    public val bookNaming: BookNaming get() = BookNaming(fullBookNames, bookNumbering)

    /**
     * Les réglages d'affichage remis au départ — le rappel quotidien intact.
     *
     * La Bible externe traverse aussi : ce n'est pas un réglage d'affichage.
     *
     * [daily] traverse, et c'est tout l'intérêt de ne pas écrire
     * `preferences = ReadingPreferences()` dans l'écran. Le rappel n'est pas un
     * réglage d'affichage : il vit sur son propre écran, il a demandé une
     * autorisation système, et le remettre au départ reprogrammerait
     * silencieusement des notifications que personne n'a demandé de toucher.
     *
     * Reconstruit par le constructeur plutôt que champ par champ : un réglage
     * d'affichage ajouté demain revient au départ sans qu'on y pense, alors
     * qu'une liste à recopier s'oublie exactement une fois.
     */
    public fun resettingDisplay(): ReadingPreferences = ReadingPreferences(
        daily = daily,
        externalBible = externalBible,
        opensMissingVersesExternally = opensMissingVersesExternally,
    )

    /**
     * Vrai quand aucun réglage d'affichage ne s'écarte du départ.
     *
     * Sert à éteindre le bouton de remise à zéro : proposer d'annuler ce qu'on
     * n'a pas changé fait douter d'avoir changé quelque chose.
     */
    public val isDisplayDefault: Boolean get() = this == resettingDisplay()

    public companion object {
        public val DEFAUT: ReadingPreferences = ReadingPreferences()
    }
}

/**
 * **Les réglages gloses et niveau 3 ne valent que pour le corpus** (Gloire,
 * 16/12/26 : « je ne veux pas que ce paramètre impacte les intros et les
 * ḥuqqot » ; iOS #751, `ONTTheme.horsCorpus`). L'introduction d'un livre, la
 * page d'une ḥuqqah et les fiches du lexique montrent toujours gloses et
 * hébreu ; seuls les chapitres du corpus suivent les deux interrupteurs.
 */
public fun ReadingPreferences.horsCorpus(): ReadingPreferences = copy(showGloss = true, showLevel3 = true)

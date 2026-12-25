package com.labibleont.ont.kit.search

import com.labibleont.ont.kit.glossary.OccurrenceLevel
import java.text.Normalizer

/** Ce qu'une entrée d'index représente. */
public enum class SearchKind(public val cle: String) {
    VERSE("verse"),
    HEADING("heading"),
    PROSE("prose");

    public companion object {
        public fun depuis(cle: String?): SearchKind =
            entries.firstOrNull { it.cle == cle } ?: VERSE
    }
}

/**
 * Une entrée de l'index de recherche, telle que le pipeline l'émet.
 *
 * Les noms d'une lettre viennent du fichier — c'est un format serré, chargé en
 * entier au lancement. Les accesseurs longs évitent que le reste du code les
 * subisse.
 */
public data class SearchRecord(
    public val b: String,
    public val c: String,
    public val v: Int,
    public val k: SearchKind,
    /** Le corps de la traduction, plié. */
    public val t: String,
    /** Les gloses seules, pliées. */
    public val g: String,
    /** L'hébreu dénudé de son niqqud et de ses te'amim. */
    public val h: String,
    /** Les lemmes d'intraduisibles présents. */
    public val l: kotlin.collections.List<String>,
    /** Le corps tel qu'il s'affiche, pour l'extrait. */
    public val x: String,
) {
    public val bookId: String get() = b
    public val chapterId: String get() = c
    public val verse: Int? get() = if (v == 0) null else v
}

/**
 * Où chercher — les niveaux du texte, en question de recherche.
 *
 * « Où le texte dit-il **chesed** » et « où l'explique-t-on » sont deux
 * questions distinctes (§2.1), et l'une ne doit pas noyer l'autre.
 */
public enum class SearchScope {
    // Leurs noms à l'écran vivent dans les ressources (`in_the_text`…).
    BODY,
    GLOSS,
    ALL,
}

public data class SearchHit(
    public val record: SearchRecord,
    /** Là où la correspondance a été trouvée. */
    public val level: OccurrenceLevel,
    public val score: Int,
    /** L'extrait à afficher. */
    public val snippet: String,
) {
    public val id: String get() = "${record.c}-${record.v}-${level.cle}"
}

/**
 * Le moteur de recherche.
 *
 * Volontairement sans index inversé : à l'échelle du corpus — quelques dizaines
 * de milliers d'entrées une fois les 70 slots rédigés — un balayage de
 * sous-chaînes sur des chaînes déjà pliées prend quelques millisecondes. Un
 * index inversé ajouterait de la complexité sans gain mesurable, et interdirait
 * la recherche par sous-chaîne au milieu d'un mot, qui est précisément ce qu'on
 * veut pour l'hébreu et les formes construites.
 */
public object SearchEngine {

    private val MARQUES = Regex("\\p{M}")
    /** Une apostrophe, avec le mot qui la précède (vide en début de mot). */
    private val APOSTROPHE = Regex("""(\p{L}*)'""")

    /** Les élisions françaises qu'une apostrophe a le droit de suivre. */
    private val ELISIONS = setOf(
        "l", "d", "j", "m", "n", "s", "t", "c", "qu", "jusqu", "lorsqu", "puisqu",
        "quoiqu", "presqu", "quelqu", "aujourd",
    )

    private val ESPACES = Regex("\\s+")
    private val PONCTUATION_HEBRAIQUE = setOf('־', '׀', '׃', '׆', '׳', '״')

    /**
     * Plie une chaîne latine pour la comparaison.
     *
     * ## Elle est copiée du pipeline, pas du Swift
     *
     * `search.rs::fold` est la source : c'est lui qui a plié l'index, et une
     * requête qui plierait autrement ne le rencontrerait jamais. On reprend
     * donc **son** enchaînement, dans **son** ordre — décomposer, retirer les
     * marques, mettre en minuscules, normaliser l'apostrophe, réduire les
     * espaces :
     *
     *     décomposition NFD  →  \p{M} retirées  →  minuscules
     *       →  ’ et ʼ deviennent '  →  \s+ deviennent un espace  →  élagage
     *
     * L'ordre compte. Mettre en minuscules avant de décomposer donnerait le
     * même résultat sur du français et un résultat différent sur le grec final
     * sigma ou le turc sans point — le genre d'écart qui ne se voit jamais
     * pendant les essais.
     */
    public fun fold(input: String): String = contracted(foldForSorting(input))

    /**
     * [fold] **sans les contractions** : accents, casse, demi-anneaux, schwa,
     * apostrophe et espaces, mais « ch » reste « ch ».
     *
     * Pour ranger par ordre alphabétique, pas pour trouver : depuis #821, le
     * repli de la recherche contracte « ch » en « h », et « chesed » se serait
     * rangé après « Élohîm » dans le Lexique.
     */
    public fun foldForSorting(input: String): String {
        val decompose = Normalizer.normalize(input, Normalizer.Form.NFD)
        val sansMarques = MARQUES.replace(decompose, "")
        // Les demi-anneaux tombent, comme dans le pipeline : ʾ et ʿ sont des
        // caractères, pas des marques, et « malakhi » ne trouvait pas *Malʾakhi*
        // (Gloire, 16/12/26). L'apostrophe reste : le français élide.
        val minuscules = sansMarques.lowercase().filterNot { it == '\u02BE' || it == '\u02BF' }
        val normalisees = minuscules.map { c ->
            when (c) {
                '’', 'ʼ' -> '\''
                // Le schwa est une lettre, pas une marque : NFD ne le décompose
                // pas. Seconde réforme de la translittération (bə-řéʾshīth) :
                // « bereshith » doit trouver *bə-řéʾshīth* (iOS #791).
                'ə' -> 'e'
                else -> c
            }
        }.joinToString("")
        return ESPACES.replace(normalisees, " ").trim()
    }

    /** Le texte, après les contractions de [contractions]. */
    public fun contracted(input: String): String =
        contractions(input).joinToString("") { kept(input[it.source]).toString() }

    /**
     * **Le sigma final est un sigma** : « λογοσ » trouve *λόγος* (#1063).
     * Ici et non dans le repli, comme les contractions : l'index écrit garde
     * ς, et les apps installées le lisent avec leur ancien repli. Même règle
     * que `contracter` en Rust et `SearchEngine.contracted` en Swift (#1088).
     */
    private fun kept(c: Char): Char = if (c == 'ς') 'σ' else c

    /**
     * **Les contractions de la graphie du 21/12/26** (iOS #805, #821) : le
     * tiret entre deux lettres tombe, « th » vaut « t », et « ch » vaut « h ».
     *
     * La translittération écrit désormais *bə-řéʾshīth* : sans elles,
     * « bereshit » ne trouvait plus le texte. Le français y passe aussi
     * (« peut-être » → « peutetre », « théologie » → « teologie ») sans rien
     * perdre : texte et requête se plient de la même façon. « 1-3 » et
     * « a - b » gardent leur tiret : ce sont ses voisins d'origine qui
     * décident, pas ce qui reste après lui.
     *
     * **L'index publié n'est pas touché** : il arrive plié à l'ancienne aux
     * apps déjà installées. C'est `versDomaine` qui le replie par [fold] à la
     * lecture, donc avec les contractions — et elles sont idempotentes.
     *
     * Rend, pour chaque caractère gardé, sa position d'origine et l'étendue
     * d'origine qu'il couvre, pour que [rangeOfMatch] reporte le surlignage
     * sur le « th » ou le « ḥ » entier et non sur une seule lettre.
     */
    internal fun contractions(text: CharSequence): List<Contraction> {
        val gardes = ArrayList<Contraction>(text.length)
        for (position in text.indices) {
            val c = text[position]
            val tiretDeLiaison = c == '-' &&
                position > 0 && text[position - 1].isLetter() &&
                position + 1 < text.length && text[position + 1].isLetter()
            if (tiretDeLiaison) continue
            if (c == 'h') {
                // Le h se fond dans ce qui le précède, de proche en proche :
                // « ch » vaut « h » (c'est ainsi qu'on tape ḥ, qui se plie en
                // h : « ruach » pour *ruaḥ*, iOS #821), et « th » vaut « t ».
                // En un seul passage, pour que la contraction soit idempotente :
                // « tch » donne « t », jamais « th ».
                var debut = position
                while (gardes.isNotEmpty() && text[gardes.last().source] == 'c') {
                    debut = gardes.removeAt(gardes.size - 1).first
                }
                val precedent = gardes.lastOrNull()
                if (precedent != null && text[precedent.source] == 't') {
                    gardes[gardes.size - 1] = precedent.copy(last = position)
                } else {
                    gardes.add(Contraction(source = position, first = debut, last = position))
                }
                continue
            }
            gardes.add(Contraction(source = position, first = position, last = position))
        }
        return gardes
    }

    /** Un caractère gardé par [contractions] : d'où il vient, et l'étendue d'origine qu'il couvre. */
    internal data class Contraction(val source: Int, val first: Int, val last: Int)

    /**
     * **Le repli d'une requête** — [fold], puis le retrait de toute apostrophe
     * qui n'est pas une élision française en début de mot (iOS #791).
     *
     * Le texte perd ses demi-anneaux au repli ; une requête tapée au clavier
     * les remplace par une apostrophe — « 'Ĕlohīm » —, que [fold] garde pour
     * le français. La requête ne trouvait donc pas *ʾĔlōhīm*. « 'elohim »
     * devient « elohim », « mal'akhi » devient « malakhi », « l'arbre » reste
     * « l'arbre ».
     *
     * **Sur la requête seulement** : le texte garde le repli de [fold].
     */
    public fun foldQuery(input: String): String =
        APOSTROPHE.replace(fold(input)) { trouve ->
            val avant = trouve.groupValues[1]
            if (avant.isNotEmpty() && avant in ELISIONS) trouve.value else avant
        }

    /**
     * **Où la requête se trouve dans le texte d'origine**, repli compris —
     * `SearchEngine.rangeOfMatch` d'iOS (#677).
     *
     * Le texte est replié caractère par caractère, et chaque caractère replié
     * garde la plage d'origine d'où il vient : la plage trouvée dans le replié
     * se reporte exactement sur le texte, même quand le repli retire un
     * caractère (ʾ, ʿ) ou une marque. Chercher l'indice dans le replié puis le
     * relire dans l'original surlignait à côté — ou ne surlignait rien.
     *
     * On avance par point de code, pour ne pas couper une paire de substitution ;
     * un blanc devient une seule espace, comme le fait [fold] sur un texte.
     *
     * @return la plage `[début, fin)` dans [text], ou `null`.
     */
    public fun rangeOfMatch(query: String, text: String): IntRange? {
        val needle = foldQuery(query)
        if (needle.isEmpty()) return null
        val folded = StringBuilder()
        val debuts = ArrayList<Int>()
        val fins = ArrayList<Int>()
        var i = 0
        while (i < text.length) {
            val suivant = text.offsetByCodePoints(i, 1)
            val morceau = text.substring(i, suivant)
            val replie = if (morceau.isBlank()) " " else fold(morceau)
            for (c in replie) {
                folded.append(c)
                debuts.add(i)
                fins.add(suivant)
            }
            i = suivant
        }
        // Les contractions se font sur le texte replié entier — elles
        // dépendent des voisins —, et chaque caractère gardé couvre de la
        // première à la dernière position d'origine qu'il remplace.
        val gardes = contractions(folded)
        val contracte = gardes.joinToString("") { kept(folded[it.source]).toString() }
        val debutsGardes = gardes.map { debuts[it.first] }
        val finsGardes = gardes.map { fins[it.last] }
        val debut = contracte.indexOf(needle)
        if (debut < 0) return null
        return debutsGardes[debut] until finsGardes[debut + needle.length - 1]
    }

    /**
     * Dénude l'hébreu : consonnes seules, sans niqqud ni te'amim.
     *
     * C'est ce qui permet à une saisie au clavier hébreu ordinaire — sans
     * voyelles, comme on écrit l'hébreu tous les jours — de rencontrer un texte
     * biblique intégralement vocalisé. Sans ça, taper חסד ne trouverait jamais
     * חֶסֶד.
     */
    public fun stripHebrew(input: String): String {
        val sansMarques = MARQUES.replace(input, "")
        val sansPonctuation = sansMarques.filter { it !in PONCTUATION_HEBRAIQUE }
        return ESPACES.replace(sansPonctuation, " ").trim()
    }

    public fun isHebrew(input: String): Boolean =
        input.any { it.code in 0x0590..0x05FF }

    /**
     * Cherche dans l'index.
     *
     * [lemmas] — les lemmes du glossaire, pour que taper « chesed » trouve
     * aussi les passages où le terme ne paraît qu'en hébreu.
     */
    public fun search(
        query: String,
        records: kotlin.collections.List<SearchRecord>,
        scope: SearchScope,
        lemmas: Set<String> = emptySet(),
        limit: Int = 300,
    ): kotlin.collections.List<SearchHit> {
        val raw = query.trim()
        if (raw.length < 2) return emptyList()

        // Une requête en écriture hébraïque se compare à la forme dénudée.
        val hebrewNeedle = if (isHebrew(raw)) stripHebrew(raw) else null
        val needle = foldQuery(raw)
        // Les identifiants de lemme s'écrivent sans contraction (« chesed »),
        // la requête en porte (« hesed ») : on compare par la contraction, et
        // l'on garde l'identifiant brut pour le chercher dans `record.l` (#821).
        val lemmaNeedle = if (lemmas.contains(needle)) needle else lemmas.firstOrNull { contracted(it) == needle }

        val hits = mutableListOf<SearchHit>()

        for (record in records) {
            if (hebrewNeedle != null) {
                if (!record.h.contains(hebrewNeedle)) continue
                hits.add(hit(record, OccurrenceLevel.BODY, 500))
                continue
            }

            var matched = false

            if (scope != SearchScope.GLOSS) {
                val found = record.t.indexOf(needle)
                if (found >= 0) {
                    // Un mot entier vaut mieux qu'un fragment, et un début de
                    // verset mieux qu'un milieu.
                    var score = 300
                    if (record.t.startsWith(needle)) score += 60
                    if (isWordBoundary(record.t, found, found + needle.length)) score += 40
                    if (record.k == SearchKind.HEADING) score += 30
                    hits.add(hit(record, OccurrenceLevel.BODY, score))
                    matched = true
                }
            }

            if (scope != SearchScope.BODY && record.g.contains(needle)) {
                hits.add(hit(record, OccurrenceLevel.GLOSS, 150))
                matched = true
            }

            // Le lemme rattrape les passages où le terme n'est qu'en hébreu.
            if (!matched && lemmaNeedle != null && record.l.contains(lemmaNeedle)) {
                hits.add(hit(record, OccurrenceLevel.BODY, 100))
            }
        }

        return hits
            .sortedWith(compareByDescending<SearchHit> { it.score }.thenBy { it.record.c })
            .take(limit)
    }

    private fun hit(record: SearchRecord, level: OccurrenceLevel, score: Int): SearchHit =
        SearchHit(record = record, level = level, score = score, snippet = record.x)

    /** Vrai si la correspondance commence et finit sur une frontière de mot. */
    private fun isWordBoundary(text: String, debut: Int, fin: Int): Boolean {
        val avant = debut == 0 || !text[debut - 1].isLetter()
        val apres = fin >= text.length || !text[fin].isLetter()
        return avant && apres
    }
}

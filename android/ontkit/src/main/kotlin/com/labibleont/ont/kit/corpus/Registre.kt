package com.labibleont.ont.kit.corpus

/**
 * Le second nom d'une chose, selon le registre que le lecteur a choisi.
 *
 * ## Pourquoi cette règle vit dans le domaine
 *
 * Elle tient en trois lignes, et c'est précisément ce qui la rend dangereuse :
 * une règle courte se recopie. Sur iOS elle l'était — en privé dans un écran,
 * et **absente** d'un autre, si bien que le sélecteur de référence n'appliquait
 * le registre nulle part. Android portait la même duplication.
 *
 * Une règle de trois lignes recopiée dans les vues est une règle qu'un écran
 * finit par ne pas appliquer.
 */
public object Registre {

    /**
     * Ce qui s'écrit **sous** le nom principal, ou rien.
     *
     * Français reçu allumé, on montre le français ; éteint, on montre la glose
     * de l'ONT et, à défaut, le français — un livre sans glose n'a pas à
     * disparaître parce qu'on a changé de registre.
     *
     * Rend `null` quand la ligne se redoublerait. *Ketouvim* est « Écrits » des
     * deux côtés : répéter le même mot sous lui-même n'apprend rien et occupe
     * une ligne. **Ce n'est pas un défaut** — le site fait pareil.
     */
    public fun second(french: String?, glose: String?, francaisRecu: Boolean): String? =
        secondOf(bridge(french), glose, francaisRecu)

    private fun secondOf(bridge: String?, glose: String?, francaisRecu: Boolean): String? {
        val choisi = if (francaisRecu) bridge else (gloss(glose) ?: bridge)
        return choisi?.takeIf { it.isNotEmpty() }
    }

    // ── La langue du nom reçu (iOS, #587) ───────────────────────────────

    /** Une langue proposée pour le nom reçu, nommée dans sa propre langue. */
    public data class BridgeLanguage(val code: String, val name: String)

    /** Les sept langues de l'interface — la liste d'iOS, endonymes compris. */
    public val bridgeLanguages: kotlin.collections.List<BridgeLanguage> = listOf(
        BridgeLanguage("fr", "Français"),
        BridgeLanguage("en", "English"),
        BridgeLanguage("ja", "日本語"),
        BridgeLanguage("de", "Deutsch"),
        BridgeLanguage("es", "Español"),
        BridgeLanguage("he", "עברית"),
        BridgeLanguage("zh-Hans", "简体中文"),
    )

    /**
     * La table des noms reçus : pont français du corpus → langue → nom.
     *
     * Lue au lancement depuis `Ponts.xcstrings`, la table d'iOS embarquée
     * telle quelle — une seule source pour les deux plateformes.
     *
     * Un état partagé plutôt qu'un paramètre de plus, comme sur iOS : `title`,
     * `subtitle` et `second` ont une vingtaine d'appelants, et un appelant
     * oublié afficherait un nom dans la mauvaise langue sans que rien le dise.
     */
    @Volatile
    public var bridgeNames: Map<String, Map<String, String>> = emptyMap()

    /** La langue choisie pour le nom reçu — `null` : celle de l'interface. */
    @Volatile
    public var bridgeLanguage: String? = null

    /** La langue de l'interface, telle que l'app l'affiche — posée par l'activité. */
    @Volatile
    public var interfaceLanguage: String = "fr"

    /**
     * La table des gloses traduites : glose française → langue → glose.
     * Lue au lancement depuis `Gloses.xcstrings`, la table d'iOS (#710).
     */
    @Volatile
    public var glossNames: Map<String, Map<String, String>> = emptyMap()

    /**
     * **La glose dans la langue du pont** — décision de Gloire du 16 décembre
     * 2026 (« mon UI est en EN et pourtant j'ai des sous-titres en FR, fais une
     * trad »), qui lève la règle « la glose ne se traduit jamais ». Les
     * intraduisibles y restent en hébreu translittéré : « those who carry the
     * davar ». Une glose que la table ne connaît pas reste en français.
     *
     * iOS consulte d'abord les ponts du paquet de l'atelier ; Android n'a pas
     * d'atelier, il commence donc à la table publique.
     */
    public fun gloss(french: String?): String? = traduit(french, glossNames)

    /**
     * Les ponts traduits du paquet de l'atelier : pont français → langue →
     * nom. Vide hors de l'atelier. Ils voyagent dans son paquet privé, jamais
     * dans la table publique, et passent **avant** elle — pour les noms comme
     * pour les gloses (iOS #710).
     */
    @Volatile
    public var workshopBridges: Map<String, Map<String, String>> = emptyMap()

    /** Le nom reçu dans la langue en vigueur. */
    public fun bridge(french: String?): String? = traduit(french, bridgeNames)

    /** L'atelier d'abord, la table publique ensuite, le français à défaut. */
    private fun traduit(french: String?, table: Map<String, Map<String, String>>): String? {
        val language = bridgeLanguage ?: interfaceLanguage
        val key = french?.takeUnless { it.isBlank() } ?: return null
        if (language != "fr") workshopBridges[key]?.get(language)?.let { return it }
        return bridge(key, language, table)
    }

    /**
     * La même chose sans état partagé — c'est elle que les épreuves
     * interrogent. Un nom que la table ne connaît pas reste en français
     * plutôt que de disparaître.
     */
    public fun bridge(french: String?, language: String?, names: Map<String, Map<String, String>>): String? {
        val key = french?.takeUnless { it.isBlank() } ?: return null
        return names[key]?.get(language ?: return key) ?: key
    }

    /**
     * « Chapitre 7 » est un nom reçu : il suit la langue du pont. Valeurs
     * reprises du catalogue d'iOS (`Chapitre %lld`), non retraduites.
     */
    public fun chapterLabel(n: Int): String = chapterLabel(n, bridgeLanguage ?: interfaceLanguage)

    public fun chapterLabel(n: Int, language: String): String = when (language) {
        "en" -> "Chapter $n"
        "de" -> "Kapitel $n"
        "es" -> "Capítulo $n"
        "he" -> "פרק $n"
        "ja", "zh-Hans" -> "第${n}章"
        else -> "Chapitre $n"
    }

    /**
     * La langue d'interface que l'app affiche pour une locale Android.
     *
     * L'app a sept langues ; ailleurs, Android retombe sur `values/`, qui est
     * l'anglais. Android nomme encore l'hébreu `iw`, et le chinois simplifié
     * se reconnaît au script ou, faute de script, à la région.
     */
    public fun interfaceLanguageOf(language: String, script: String, region: String): String = when (language) {
        "fr", "en", "ja", "de", "es" -> language
        "he", "iw" -> "he"
        "zh" -> if (script == "Hant" || (script.isEmpty() && region in setOf("TW", "HK", "MO"))) "en" else "zh-Hans"
        else -> "en"
    }

    /**
     * **Le titre d'un livre ou d'une section**, selon le registre du lecteur.
     *
     * « Le français reçu » allumé met le pont français **en titre**, et le nom
     * ONT passe dessous. Décision de Gloire du 10 décembre 2026, portée depuis
     * iOS (#488) : une exception assumée à la §2.6 de la charte — « le nom
     * hébreu translittéré est le vrai titre du livre » — pour qui allume le
     * réglage. Éteint, rien ne change. Les sections suivent la même règle.
     */
    public fun title(ont: String, french: String?, receivedFrench: Boolean): String {
        val bridge = bridge(french)?.trim()?.takeIf { receivedFrench && it.isNotEmpty() } ?: return ont
        return withCapitalInitial(bridge)
    }

    /**
     * Le nom sous le titre : le nom ONT quand le pont est en titre, sinon le
     * second nom du registre choisi ([second]).
     *
     * Un pont qui redit le nom ONT — « Torah reste Torah », a dit Gloire — est
     * tenu pour absent : jamais « Torah » sous « Torah ».
     */
    public fun subtitle(ont: String, french: String?, gloss: String?, receivedFrench: Boolean): String? {
        val bridge = bridge(french)?.takeUnless { repeats(withoutArticle(it), ont) }
        if (frenchIsTitle(bridge, receivedFrench)) return ont
        return secondOf(bridge, gloss?.takeUnless { it.isBlank() }, receivedFrench)
    }

    /** Vrai quand le titre affiché est le pont — qui ne prend donc pas l'italique de la translittération. */
    public fun frenchIsTitle(french: String?, receivedFrench: Boolean): Boolean =
        receivedFrench && !french.isNullOrBlank()

    /**
     * Les ponts des sections portent l'article en minuscule — « la Nouvelle
     * Alliance » —, faits pour se lire *sous* l'hébreu. En titre, l'initiale
     * prend la majuscule, et elle seule.
     */
    private fun withCapitalInitial(text: String): String =
        text.replaceFirstChar { if (it.isLowerCase()) it.titlecase() else it.toString() }

    /**
     * Le pont sans son article, pour le comparer au nom ONT : « la Torah »
     * redit « Torah », et on ne lira pas « Torah » sous « La Torah » (iOS #679,
     * demande de Gloire, 16/12/26). Les articles du pont français — ils ne se
     * traduisent pas.
     */
    private fun withoutArticle(text: String): String {
        val article = listOf("la ", "le ", "les ", "l'", "l’").firstOrNull { text.lowercase().startsWith(it) }
            ?: return text
        return text.substring(article.length)
    }

    /** Égalité insensible à la casse et aux accents, comme le `compare` d'iOS. */
    private fun repeats(a: String, b: String): Boolean = fold(a) == fold(b)

    private fun fold(text: String): String =
        java.text.Normalizer.normalize(text.trim(), java.text.Normalizer.Form.NFD)
            .replace(Regex("\\p{M}+"), "")
            .lowercase()

    /**
     * Ce sur quoi une recherche de livre doit porter — les deux registres.
     *
     * Un lecteur en glose doit retrouver le livre en tapant « actes », et un
     * lecteur en français reçu en tapant « gevurot ». Chercher dans le seul
     * registre affiché rendrait introuvable ce que l'autre nomme.
     */
    public fun cherchable(book: BookOutline): String =
        listOfNotNull(book.title, book.french, book.glose).joinToString(" ")
}

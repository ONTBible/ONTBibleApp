package com.labibleont.ont.data.remote

import android.content.Context
import com.labibleont.ont.data.bundle.GlossaryTranslationShelf
import com.labibleont.ont.data.bundle.ShemotLanguage
import com.labibleont.ont.data.bundle.ShemotShelf
import com.labibleont.ont.data.bundle.SourceLexiconShelf
import com.labibleont.ont.kit.ports.Reporter
import com.labibleont.ont.kit.ports.SilentReporter
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * Le corpus se met à jour sans passer par le magasin.
 *
 * ## Pourquoi ça existe
 *
 * Une correction de traduction ne devrait pas attendre une revue d'App Store ou
 * de Play. Le vault bouge tous les jours ; l'app, bien plus rarement. Sans ce
 * chemin, un lecteur reste des semaines sur un texte dont on sait qu'il est
 * corrigé.
 *
 * iOS le fait depuis toujours. Android ne le faisait pas, **et la fiche du Play
 * Store l'annonçait quand même** — la phrase avait été portée depuis la fiche
 * App Store sans vérifier qu'elle décrivait la même application.
 *
 * ## Le montage, repris d'iOS
 *
 * Le bundle porte un corpus complet : l'app fonctionne au premier lancement,
 * sans réseau, et fonctionnera toujours. **Le disque ne fait que le recouvrir,
 * fichier par fichier.** Un téléchargement raté ne casse rien — il laisse le
 * fichier précédent en place.
 *
 * Le manifeste est le seul fichier à nom fixe, et le point d'entrée. Tout le
 * reste porte son empreinte dans son nom, ce qui autorise un cache éternel :
 * `plan.4814dcb178e2.json` ne changera jamais de contenu.
 */
public class CorpusUpdater internal constructor(
    private val origine: String,
    /** Où le corpus téléchargé se pose — [dossierParDefaut] sur l'appareil. */
    private val dossier: File,
    /**
     * Où partent les échecs de mise à jour.
     *
     * Muet par défaut, pour que les tests ne remontent rien.
     */
    private val rapporteur: Reporter,
    /**
     * Les dossiers de fiches traduites à télécharger — voir
     * [ShemotLanguage.chain] ; vide : le français seul. Un code qui sortirait
     * du dossier est écarté ici, une fois.
     */
    languages: kotlin.collections.List<String>,
    /**
     * Le texte du manifeste embarqué, ou `null`. Injectable pour que
     * l'épreuve de la variante régionale (iOS #950) synchronise sans
     * `Context`, comme `SourcesUpdater` reçoit son plancher.
     */
    private val manifesteEmbarque: () -> String?,
    /**
     * Les octets d'un fichier du bundle par son chemin local, ou `null`.
     * Injectable comme [manifesteEmbarque], pour s'éprouver sans `Context`.
     */
    private val bundled: (String) -> ByteArray? = { null },
) {

    public constructor(
        context: Context,
        origine: String = "https://ontbible.com/corpus/",
        rapporteur: Reporter = SilentReporter,
        languages: kotlin.collections.List<String> = emptyList(),
    ) : this(
        origine,
        dossierParDefaut(context),
        rapporteur,
        languages,
        manifesteEmbarque = {
            runCatching {
                context.assets.open("data/manifest.json").use { flux -> flux.readBytes().decodeToString() }
            }.getOrNull()
        },
        bundled = { local -> runCatching { context.assets.open("data/$local").use { it.readBytes() } }.getOrNull() },
    )

    private val languages: kotlin.collections.List<String> = languages.filter { ShemotShelf.langueSure(it) }

    /**
     * Le manifeste publié.
     *
     * [genere] date le **contenu** du corpus, pas le moment de sa compilation.
     * C'est ce qui permet de comparer deux corpus sans casser le déterminisme du
     * pipeline — voir [plusRecentQueLeBundle].
     */
    @Serializable
    internal data class Manifeste(
        val schema: Int,
        val genere: String = "",
        val fichiers: Map<String, Entree> = emptyMap(),
        val livres: Map<String, Entree> = emptyMap(),
        /** Absente d'un manifeste publié avant le partage des fiches de Shem. */
        val shemot: CarteDesShemot? = null,
        /** Absente tant que le site ne publie pas les mots d'or traduits (iOS #966). */
        val glossary: GlossaryMap? = null,
        /**
         * Les lexiques des langues sources, par code — `lexiques.grc` (#1063,
         * site #489). Une carte à part, pour la raison de [CarteDesShemot].
         */
        val lexiques: Map<String, CarteDeLangue>? = null,
    ) {
        @Serializable
        internal data class Entree(val chemin: String, val empreinte: String, val octets: Int)

        /**
         * Les fiches de Shem partagées — l'index sans corps, et une part de
         * corps par lettre (24 décembre 2026, iOS #903).
         *
         * **Une carte à part, et pas des clés de plus dans `fichiers`.** Une
         * version installée avant elle décode le manifeste sans la voir et
         * continue de prendre `fichiers.shemot`, le fichier entier. Monter
         * `schema` pour l'annoncer ferait refuser le manifeste **entier** à ces
         * versions : plus aucune correction ne les atteindrait.
         */
        @Serializable
        internal data class CarteDesShemot(
            val index: Entree,
            val parts: Map<String, Entree> = emptyMap(),
            /** Les fiches traduites, par code de langue — absente tant que le site ne les publie pas (iOS #911). */
            val languages: Map<String, CarteDeLangue>? = null,
        )

        @Serializable
        internal data class CarteDeLangue(val index: Entree, val parts: Map<String, Entree> = emptyMap())

        /**
         * Les mots d'or traduits — `glossary.languages.en` (iOS #966).
         *
         * Le français n'y est pas : il reste `fichiers.glossaire`, entier.
         * **Une carte à part et facultative**, pour la raison de
         * [CarteDesShemot] : une version installée avant elle décode le
         * manifeste sans la voir, et `schema` ne monte pas.
         */
        @Serializable
        internal data class GlossaryMap(val languages: Map<String, CarteDeLangue>? = null)

        /**
         * Tout ce qu'il désigne, sous la forme `nom local → entrée`.
         *
         * Les noms locaux sont ceux qu'attend le lecteur de disque, calqués sur
         * ceux des assets. Un nom du manifeste qu'on ne connaît pas est
         * **ignoré** : une version future peut publier des fichiers que
         * celle-ci ne saurait pas lire, et les écrire sans les comprendre ne
         * ferait qu'occuper le disque.
         */
        val tout: kotlin.collections.List<Pair<String, Entree>>
            get() = toutPour(languages = emptyList())

        /**
         * [tout], plus les fiches traduites de **la seule** langue de
         * l'interface : un lecteur n'en lit qu'une, et télécharger les six
         * autres occuperait le disque pour rien. Elle peut tenir en deux
         * dossiers — une variante régionale, `en-GB`, et sa langue, `en` (iOS
         * #950) —, d'où la liste. Vide : le français seul.
         */
        fun toutPour(languages: kotlin.collections.List<String>): kotlin.collections.List<Pair<String, Entree>> =
            toutEnFrancais + languages.flatMap { fichiersTraduits(it) } + languages.flatMap { glossaryTranslationFiles(it) }

        /**
         * L'index et les parts des mots d'or d'une langue, sous leurs noms
         * locaux — `glossary/en/index.json`, `glossary/en/b.json`. Rien si le
         * manifeste ne la porte pas, ou si son code ou une clé de part
         * sortiraient du dossier.
         */
        private fun glossaryTranslationFiles(language: String): kotlin.collections.List<Pair<String, Entree>> {
            if (!ShemotShelf.langueSure(language)) return emptyList()
            val published = glossary?.languages?.get(language) ?: return emptyList()
            return listOf(GlossaryTranslationShelf.indexPath(language) to published.index) +
                published.parts.filterKeys { ShemotShelf.cleDePartSure(it) }
                    .map { (key, e) -> GlossaryTranslationShelf.partPath(language, key) to e }
        }

        private fun fichiersTraduits(langue: String): kotlin.collections.List<Pair<String, Entree>> {
            val l = langue.takeIf { ShemotShelf.langueSure(it) } ?: return emptyList()
            val publiee = shemot?.languages?.get(l) ?: return emptyList()
            return listOf(ShemotShelf.cheminDeLIndexTraduit(l) to publiee.index) +
                publiee.parts.filterKeys { ShemotShelf.cleDePartSure(it) }
                    .map { (cle, e) -> ShemotShelf.cheminDeLaPartTraduite(l, cle) to e }
        }

        private val toutEnFrancais: kotlin.collections.List<Pair<String, Entree>>
            get() {
                val noms = mapOf(
                    "plan" to "corpus.json",
                    "quotidien" to "daily.json",
                    "glossaire" to "glossary.json",
                    "occurrences" to "occurrences.json",
                    // `recherche` manquait, et le commentaire au-dessus dit
                    // pourquoi ça ne se voyait pas : un nom du manifeste qu'on
                    // ne connaît pas est **ignoré**. `search.json` n'était donc
                    // jamais téléchargé, sans une ligne de journal — la
                    // recherche restait sur l'index du bundle pendant que le
                    // reste du corpus se mettait à jour.
                    //
                    // Le silence est délibéré et il a sa raison (une version
                    // future publiera des fichiers que celle-ci ne sait pas
                    // lire). Ce qu'il ne distingue pas, c'est « pas encore
                    // connu » de « oublié ».
                    "recherche" to "search.json",
                    "shemot" to "shemot.json",
                    // Les ḥuqqot, depuis qu'Android a leur écran (#273).
                    "chuqqot" to "chuqqot.json",
                )
                // **Le fichier entier ou les parts, jamais les deux.** Quand le
                // manifeste porte les parts, `fichiers.shemot` reste publié
                // pour les versions d'avant — le prendre aussi retéléchargerait
                // 2,25 Mo compressés à chaque fiche corrigée, le défaut même
                // que les parts réparent.
                val ecartes = if (shemot == null) emptySet() else setOf("shemot")
                return fichiers.mapNotNull { (cle, e) -> if (cle in ecartes) null else noms[cle]?.let { it to e } } +
                    livres.map { (id, e) -> "books/$id.json" to e } +
                    fichiersDesShemot +
                    sourceLexiconFiles
            }

        /**
         * Les lexiques des langues sources, sous leurs noms locaux —
         * `lexiques/grc/index.json`, `lexiques/grc/ab_ae.json`. Tous, quelle que
         * soit la langue de l'interface : ce sont des langues du texte. Un code
         * ou une clé de part qui sortirait du dossier est écarté.
         */
        private val sourceLexiconFiles: kotlin.collections.List<Pair<String, Entree>>
            get() = lexiques.orEmpty().filterKeys { ShemotShelf.langueSure(it) }.flatMap { (language, map) ->
                listOf(SourceLexiconShelf.indexPath(language) to map.index) +
                    map.parts.filterKeys { ShemotShelf.cleDePartSure(it) }
                        .map { (part, e) -> SourceLexiconShelf.partPath(language, part) to e }
            }

        /**
         * `shemot.json` est-il à retirer du disque ? Oui quand ce manifeste
         * porte les parts, que l'index qu'il désigne est **réellement** posé, et
         * que le fichier entier l'est encore.
         */
        internal fun entierDesShemotPerime(connus: Map<String, String>): Boolean {
            val carte = shemot ?: return false
            return connus[ShemotShelf.INDEX] == carte.index.empreinte && connus.containsKey(ShemotShelf.ENTIER)
        }

        /**
         * Tout ce que ce manifeste désigne pour [languages] est-il
         * **réellement** posé, à l'empreinte près ? Toute la chaîne : un
         * lecteur britannique sans `shemot/en/` n'a pas la génération.
         *
         * C'est la condition de l'estampille, qui ne parle pas d'un fichier :
         * elle dit « le dossier porte la génération du tant ». Voir
         * [synchroniser].
         */
        fun entierementPose(connus: Map<String, String>, languages: kotlin.collections.List<String>): Boolean =
            toutPour(languages).all { (local, entree) -> connus[local] == entree.empreinte }

        /**
         * L'index et les parts, sous leurs noms locaux — `shemot/index.json`,
         * `shemot/a.json`. Une clé de part qui ne nommerait pas un simple
         * fichier — `../x`, `a/b` — est écartée : elle écrirait hors du dossier.
         */
        private val fichiersDesShemot: kotlin.collections.List<Pair<String, Entree>>
            get() {
                val carte = shemot ?: return emptyList()
                return listOf(ShemotShelf.INDEX to carte.index) +
                    carte.parts.filterKeys { ShemotShelf.cleDePartSure(it) }
                        .map { (cle, e) -> ShemotShelf.cheminDeLaPart(cle) to e }
            }
    }

    public companion object {
        /** La version de manifeste que cette app sait lire. */
        internal const val SCHEMA: Int = 2

        /** Le dossier où le corpus téléchargé recouvre celui du bundle. */
        public fun dossierParDefaut(context: Context): File =
            File(context.filesDir, "corpus")

        /**
         * **Écarte le corpus du disque quand celui du bundle est plus récent.**
         *
         * ## Le trou que la garde de [synchroniser] laisse
         *
         * Refuser un corpus publié plus vieux empêche d'en *poser* un mauvais.
         * Ça ne fait rien à celui qui est **déjà là**. Or le disque recouvre le
         * bundle, fichier par fichier et sans condition : une copie téléchargée
         * avant la garde continue donc de gagner sur un bundle plus neuf, et
         * indéfiniment — jusqu'au jour où le site publie plus récent qu'elle.
         *
         * Constaté sur iOS, où la même correction avait été faite d'abord : la
         * 1.0.5 embarquait la couche des Shemot, et **aucun nom ne s'affichait**.
         * Le disque portait le corpus de l'avant-veille, sans un seul nœud
         * `shem`, et il répondait à sa place. La correction précédente avait
         * arrêté la cause et laissé l'effet.
         *
         * Android portait la garde de [synchroniser] sans celle-ci : il avait
         * donc hérité de la moitié du remède.
         *
         * ## Ce que la purge coûte, et pourquoi ce n'est rien
         *
         * Le corpus est **entièrement retéléchargeable**, et le bundle répond en
         * attendant : l'app n'est jamais sans texte, même une seconde. Rien de
         * ce que le lecteur a écrit ne vit ici — surlignages, notes et position
         * sont dans son propre fichier, ailleurs.
         *
         * ## Une estampille absente vaut « plus vieux »
         *
         * Toutes les installations d'aujourd'hui sont dans ce cas : un corpus
         * sur le disque et aucune estampille, puisque personne n'en écrivait.
         * Les traiter comme périmées est exact — il date forcément d'avant cette
         * version — et c'est ce qui rend la réparation automatique au premier
         * lancement.
         */
        public fun purgerSiLeBundleEstPlusNeuf(
            context: Context,
            dossier: File = dossierParDefaut(context),
        ) {
            val embarquee = CorpusUpdater(context).dateDuBundle()
            val surDisque = runCatching {
                File(dossier, "estampille.txt").readText().trim()
            }.getOrDefault("")
            if (!doitPurger(surDisque = surDisque, embarquee = embarquee)) return
            dossier.deleteRecursively()
        }

        /**
         * L'arbitrage de la purge, isolé de tout contexte.
         *
         * Comme [plusRecent], et pour la même raison : il ne dépend ni du
         * disque, ni des assets, ni de l'appareil, donc il s'éprouve tel quel.
         * Laissé dans [purgerSiLeBundleEstPlusNeuf], il aurait exigé un
         * `Context` — et une épreuve qui a besoin d'un appareil est une épreuve
         * qu'on n'écrit pas.
         *
         * ## Pourquoi ce n'est pas `!plusRecent(...)`
         *
         * [plusRecent] est **strict**, et l'égalité est ici le cas ordinaire :
         * le disque porte alors exactement le corpus du bundle. Le nier
         * purgerait à chaque lancement pour reposer les mêmes octets. **Aussi
         * récent suffit à garder.**
         *
         * Une estampille absente ou mal formée ne s'ordonne pas : elle est
         * traitée comme périmée. C'est le cas de toutes les installations
         * antérieures à cette version, et c'est ce qui rend la réparation
         * automatique au premier lancement.
         */
        /**
         * Le manifeste que le pipeline embarque dans les assets.
         *
         * Réduit à la seule clé qu'on lui demande : les autres — `vault`,
         * `stats` — ne regardent pas la liseuse. `ignoreUnknownKeys` les laisse
         * passer.
         */
        @Serializable
        internal data class ManifesteEmbarque(val generatedAt: String = "")

        /**
         * La date d'un manifeste embarqué, **depuis son texte**.
         *
         * Séparée de la lecture des assets pour qu'une épreuve puisse lui donner
         * un vrai document du pipeline. C'est tout le sujet : le défaut vivait
         * dans le décodage, et une épreuve qui part de la valeur *déjà décodée*
         * ne peut pas le voir.
         */
        internal fun dateDuManifesteEmbarque(source: String): String =
            runCatching {
                Json { ignoreUnknownKeys = true }
                    .decodeFromString<ManifesteEmbarque>(source)
                    .generatedAt
            }.getOrDefault("")

        /**
         * L'empreinte publiée d'un fichier : les douze premiers caractères
         * hexadécimaux du SHA-256 de ses octets, comme `empreinte()` de
         * `corpus-publie.py`, côté site.
         */
        internal fun empreinte(octets: ByteArray): String =
            MessageDigest.getInstance("SHA-256").digest(octets)
                .joinToString("") { "%02x".format(it) }
                .take(12)

        internal fun doitPurger(surDisque: String, embarquee: String): Boolean {
            val e = embarquee.trim()
            // Un bundle indatable ne peut rien opposer : ne rien jeter vaut
            // mieux que jeter un corpus peut-être bon.
            if (!bienFormee(e)) return false
            val d = surDisque.trim()
            if (!bienFormee(d)) return true
            return d < e
        }

        /**
         * L'arbitrage, isolé de tout contexte.
         *
         * Il ne dépend ni du réseau, ni des assets, ni de l'appareil — donc il
         * s'éprouve tel quel. C'était l'inverse qui posait problème sur iOS :
         * les premiers cas de refus **passaient sans la garde**, parce que leurs
         * manifestes ne listaient aucun fichier et que « zéro téléchargement »
         * était le résultat attendu de toute façon. Un instrument dont la panne
         * ressemble au résultat.
         *
         * ## Ce qu'on ne consulte jamais
         *
         * L'horloge de l'appareil. Un téléphone qui se croit en 2019 — et il y
         * en a, le lecteur règle sa date lui-même — refuserait tout corpus comme
         * venant du futur, et son texte se figerait sans que rien ne l'explique.
         * On ne compare que deux valeurs de la même chaîne.
         */
        internal fun plusRecent(publiee: String, embarquee: String): Boolean {
            val p = publiee.trim()
            // Une forme voisine est traitée comme absente : elle s'ordonne
            // n'importe comment contre la forme stricte, et se tromper dans ce
            // sens-là est ce qui a produit le défaut.
            if (!bienFormee(p)) return false
            val e = embarquee.trim()
            // Un bundle sans date ne peut rien opposer. La refuser priverait ses
            // lecteurs de toute mise à jour, pour toujours.
            if (!bienFormee(e)) return true
            // La forme étant fixe, l'ordre lexicographique est l'ordre du temps.
            return p > e
        }

        /**
         * `2026-08-30T22:45:48Z` — vingt signes, UTC, secondes obligatoires.
         *
         * Partagée avec [SourcesUpdater] : c'est la même estampille des deux
         * côtés, et deux écritures de la règle finiraient par ordonner
         * différemment les mêmes dates.
         */
        internal fun bienFormee(s: String): Boolean =
            s.length == 20 &&
                s[4] == '-' && s[7] == '-' && s[10] == 'T' &&
                s[13] == ':' && s[16] == ':' && s[19] == 'Z' &&
                intArrayOf(0, 1, 2, 3, 5, 6, 8, 9, 11, 12, 14, 15, 17, 18)
                    .all { s[it].isDigit() }
    }

    private val json = Json { ignoreUnknownKeys = true }
    private val registre get() = File(dossier, "empreintes.json")

    /**
     * L'estampille du corpus **posé sur le disque**.
     *
     * À côté de lui, et pas dans le registre d'empreintes : celui-ci dit *quels
     * fichiers* on tient, celle-là dit *de quand ils datent*. Deux questions,
     * deux fichiers — les mêler ferait qu'une réponse partielle à l'une abîmerait
     * l'autre.
     */
    private val estampilleDuDisque get() = File(dossier, "estampille.txt")

    /**
     * Synchronise, et rend le nombre de fichiers remplacés.
     *
     * Zéro veut dire « rien de neuf », ce qui est le cas ordinaire. Une panne de
     * réseau n'est pas une erreur : l'app lit ce qu'elle a.
     */
    public fun synchroniser(): Int {
        val manifeste = manifestePublie() ?: return 0
        if (manifeste.schema != SCHEMA) return 0
        if (!plusRecentQueLeBundle(manifeste)) return 0

        dossier.mkdirs()
        val connus = empreintesConnues().toMutableMap()
        var remplaces = 0

        for ((local, entree) in manifeste.toutPour(languages)) {
            if (connus[local] == entree.empreinte) continue
            val octets = identicalInBundle(local, entree) ?: telecharger(entree) ?: continue
            if (!ecrire(octets, local)) continue
            // L'empreinte n'est notée que pour ce qui vient **réellement** d'être
            // écrit. Noter tout le manifeste dès qu'un fichier passe déclarerait
            // à jour un téléchargement raté, qui ne serait jamais retenté — la
            // correction qu'il portait n'arriverait qu'au prochain changement de
            // ce livre-là, c'est-à-dire peut-être jamais.
            connus[local] = entree.empreinte
            remplaces++
        }

        // **L'estampille n'est posée que si le manifeste est entier.**
        //
        // Un fichier qui échoue n'emporte pas les autres : sept livres sur huit
        // valent mieux que rien. Mais l'estampille ne parle pas d'un fichier,
        // elle dit « le dossier porte la génération du tant ». Posée après un
        // téléchargement partiel, elle mentirait, et le mensonge durerait :
        // c'est elle que `purgerSiLeBundleEstPlusNeuf` compare, et une
        // estampille trop neuve empêche la purge d'un corpus mêlé.
        //
        // Ne rien écrire est exact : le dossier est alors traité comme portant
        // l'ancienne génération, ce qu'il porte en partie. Le registre, lui,
        // garde ce qui est réellement arrivé, et la passe suivante ne
        // retélécharge que ce qui manque.
        //
        // Relevé sur iOS par un audit externe le 8 septembre 2026 ; Android
        // posait l'estampille dès un seul fichier remplacé jusqu'au
        // 24 décembre 2026.
        val entier = manifeste.entierementPose(connus, languages)

        // **Le fichier entier d'avant les parts n'a plus de lecteur** dès que
        // l'index est posé : l'index l'emporte sur lui. Le garder laisserait
        // 16,8 Mo sur l'appareil pour rien. Seulement quand le manifeste est
        // entier, comme sur iOS : avec une part manquante, c'est encore ce
        // fichier qui répond pour elle.
        val entierRetire = entier && manifeste.entierDesShemotPerime(connus) &&
            runCatching { File(dossier, ShemotShelf.ENTIER).delete() || !File(dossier, ShemotShelf.ENTIER).exists() }
                .getOrDefault(false)
        if (entierRetire) connus.remove(ShemotShelf.ENTIER)

        if (remplaces > 0 || entierRetire) {
            // Après les fichiers, comme le registre et pour la même raison : une
            // estampille écrite d'avance promettrait un corpus qu'une coupure
            // aurait laissé à moitié posé.
            if (entier) runCatching { estampilleDuDisque.writeText(manifeste.genere) }
            enregistrerLesEmpreintes(connus)
        }
        return remplaces
    }

    /**
     * Le corpus publié est-il plus récent que celui du bundle ?
     *
     * ## Le défaut que cette garde ferme
     *
     * Sans elle, le disque gagne **toujours**. Une build neuve, embarquant un
     * corpus neuf, se fait donc écraser au premier lancement par le corpus
     * publié — qui est plus ancien tant que le site n'a pas republié.
     *
     * Trouvé sur iOS : une build portant 1 913 Shemot en affichait 217, ceux du
     * corpus publié. La fonctionnalité arrivait **invisible**, et aucun test ne
     * pouvait l'attraper — ils mesurent tous le corpus du bundle, que personne
     * ne lit.
     *
     * ## Pourquoi une date, et laquelle
     *
     * Une empreinte dit que deux corpus **diffèrent**, jamais lequel vient
     * après. Il faut donc un ordre, et `genere` le porte.
     *
     * C'est la date du **contenu** — l'état du vault — et non celle de la
     * compilation. La distinction n'est pas cosmétique : le pipeline garantit
     * que deux exécutions sur le même vault produisent le même octet, donc la
     * même empreinte, donc aucun retéléchargement inutile. Un horodatage de
     * build romprait cette garantie et republierait tout le corpus à chaque
     * passage de CI.
     *
     * ## Un manifeste sans date est refusé
     *
     * On ne peut pas prouver qu'il est plus récent, et se tromper dans ce
     * sens-là est exactement ce qui a produit le défaut. Un corpus qui ne se met
     * pas à jour est visible et réparable ; un corpus silencieusement remplacé
     * par du plus vieux ne l'est pas.
     */
    internal fun plusRecentQueLeBundle(manifeste: Manifeste): Boolean =
        plusRecent(publiee = manifeste.genere, embarquee = dateDuBundle())

    /**
     * La date du corpus embarqué, lue du manifeste des assets.
     *
     * ## Deux manifestes, deux documents
     *
     * Celui du bundle est écrit par le pipeline et porte `generatedAt`, `vault`
     * et les statistiques du build. Celui du site est écrit par
     * `corpus-publie.py` et porte `genere`, `fichiers` et `livres`. **Ils ne se
     * ressemblent que de loin**, et la même date n'y a pas le même nom.
     *
     * Les décoder avec la même classe compilait, passait les épreuves, et
     * rendait la chaîne vide sur le manifeste du bundle — kotlinx cherchait
     * `genere`, ne le trouvait pas, et prenait la valeur par défaut. La garde
     * entière tombait alors : `plusRecent` traite un bundle indatable comme
     * n'ayant rien à opposer, donc **acceptait tout**.
     *
     * Le défaut ne se voyait nulle part. Les épreuves nourrissaient la sortie de
     * cette fonction, jamais son entrée.
     */
    internal fun dateDuBundle(): String =
        runCatching { manifesteEmbarque()?.let(::dateDuManifesteEmbarque) }.getOrNull().orEmpty()

    private fun manifestePublie(): Manifeste? = runCatching {
        lire(URL(origine + "manifeste.json"))?.let {
            json.decodeFromString<Manifeste>(it.decodeToString())
        }
    }.onFailure {
        // Un manifeste illisible arrête **toute** mise à jour : le lecteur
        // reste sur le corpus du paquet, indéfiniment, et l'app ne montre
        // aucun signe. C'est la panne la plus silencieuse de la chaîne.
        //
        // Une panne de réseau, elle, ne passe pas ici : `lire` rend `null`
        // sans lever. Ce qui arrive jusque-là est un manifeste qu'on a reçu
        // et qu'on n'a pas su lire — donc un vrai défaut, pas un tunnel.
        rapporteur.report(it, "lecture du manifeste publié")
    }.getOrNull()

    /**
     * Le fichier du bundle, s'il porte déjà l'empreinte publiée (#1077).
     *
     * Le registre part vide à l'installation : sans cette étape, la première
     * synchronisation face à un publié plus récent retéléchargeait **tout** le
     * manifeste, y compris ce que le bundle porte à l'octet près. Le fichier
     * est recopié depuis le bundle plutôt que seulement noté : le registre dit
     * ce que le disque porte, et une mise à jour de l'app qui changerait ce
     * fichier du bundle ne doit pas le contredire.
     */
    private fun identicalInBundle(local: String, entree: Manifeste.Entree): ByteArray? =
        bundled(local)?.takeIf { empreinte(it) == entree.empreinte }

    /**
     * Les octets publiés, **seulement s'ils portent l'empreinte annoncée**.
     *
     * Un corps 200 n'est pas une preuve : un portail captif, un CDN fautif ou
     * une coupure rendent autre chose que le fichier. Posé et noté au
     * registre, ce corps-là ne se décodait pas, la lecture retombait en
     * silence sur le bundle, et le fichier n'était plus jamais retenté. iOS
     * vérifie depuis toujours (CorpusUpdater.swift, `telecharger()`).
     */
    private fun telecharger(entree: Manifeste.Entree): ByteArray? {
        val octets = runCatching { lire(URL(origine + entree.chemin)) }.getOrNull() ?: return null
        if (empreinte(octets) == entree.empreinte) return octets
        rapporteur.report(
            IllegalStateException("empreinte attendue ${entree.empreinte}, reçue ${empreinte(octets)}"),
            "corpus téléchargé refusé : ${entree.chemin} (${octets.size} octets, ${entree.octets} annoncés)",
        )
        return null
    }

    private fun lire(url: URL): ByteArray? {
        val c = url.openConnection() as HttpURLConnection
        return try {
            c.connectTimeout = 15_000
            c.readTimeout = 30_000
            if (c.responseCode != 200) null else c.inputStream.use { it.readBytes() }
        } catch (_: Exception) {
            null
        } finally {
            c.disconnect()
        }
    }

    private fun ecrire(octets: ByteArray, local: String): Boolean = runCatching {
        val cible = File(dossier, local)
        cible.parentFile?.mkdirs()
        // Par un fichier provisoire : un `write` interrompu — batterie, mise à
        // mort par le système — laisserait sinon un JSON tronqué que l'app lirait
        // au lancement suivant, et qui gagnerait sur le bundle intact.
        val provisoire = File(cible.parentFile, "${cible.name}.tmp")
        provisoire.writeBytes(octets)
        provisoire.renameTo(cible)
    }.onFailure {
        // Le fichier est arrivé et n'a pas pu être posé — disque plein,
        // permission, interruption. L'empreinte n'est donc pas notée et on
        // réessaiera, mais si la cause persiste on réessaiera pour toujours,
        // en silence.
        rapporteur.report(it, "écriture du corpus téléchargé : $local")
    }.getOrDefault(false)

    private fun empreintesConnues(): Map<String, String> = runCatching {
        json.decodeFromString<Map<String, String>>(registre.readText())
    }.getOrDefault(emptyMap())

    private fun enregistrerLesEmpreintes(table: Map<String, String>) {
        // Écrit **après** les fichiers, délibérément. Dans l'autre ordre, une
        // interruption laisserait un registre qui déclare à jour des fichiers
        // jamais écrits — et l'app ne les redemanderait plus.
        runCatching { registre.writeText(json.encodeToString(table)) }
    }
}

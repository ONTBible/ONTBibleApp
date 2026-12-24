package com.labibleont.ont.data.remote

import android.content.Context
import com.labibleont.ont.data.bundle.SourceFileRef
import com.labibleont.ont.data.bundle.SourcesManifestFile
import com.labibleont.ont.data.bundle.SourcesShelf
import com.labibleont.ont.data.schema.ontJson
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.zip.GZIPInputStream

/**
 * La mise à jour des langues sources par le réseau — le pendant de
 * `ONTData/Remote/SourcesUpdater.swift` d'iOS, dont il porte **les règles**, pas
 * seulement la forme.
 *
 * ## Pourquoi il existe sur Android
 *
 * Mesuré sur l'émulateur le 24 décembre 2026 : les fiches venaient du corpus
 * publié sur le disque (graphie `noaḥ`), les sources du paquet, d'une
 * génération plus ancienne (graphie `noach`). Les cibles de la feuille du
 * verset d'origine visaient donc des fiches qui n'existaient pas, et le lecteur
 * lisait « Ce mot n'a pas encore de fiche ONT » sous un mot qui en a une.
 * Sources et fiches doivent être de la même génération.
 *
 * ## Pourquoi il ne ressemble pas à [CorpusUpdater]
 *
 * Le corpus se remplace fichier par fichier : ses morceaux sont indépendants.
 * Les sources non. Le manifeste et ses fichiers se répondent — une empreinte,
 * un chemin, un compte d'octets par témoin — et le paquet ne porte qu'un témoin
 * sur cinq. Un remplacement partiel pourrait être plus neuf pour le grec et
 * plus vieux pour l'hébreu, sans qu'aucune estampille sache le dire (audit du
 * 8 septembre 2026, A08). D'où, comme sur iOS :
 *
 * > **Une génération = un dossier = une estampille.** Le paquet est le
 * > plancher : sous le plancher on purge, on ne fusionne jamais.
 *
 * Tout ce que le manifeste annonce se télécharge dans une génération candidate,
 * chaque fichier prouvé par son `sha256` **sur les octets reçus** (A09) et par
 * sa taille ; l'estampille s'écrit en dernier ; puis la génération est désignée
 * d'un seul geste.
 *
 * ## Ce qui diffère d'iOS, et pourquoi
 *
 * - **La bascule.** iOS échange deux dossiers par `replaceItemAt`. Linux ne
 *   remplace pas un dossier non vide d'un geste : on reprend le montage de
 *   l'atelier, des générations `gen-*` et un pointeur `actif` ([Generations]).
 *   Le candidat est donc déjà un `gen-*` ; il ne devient visible que par le
 *   pointeur, et les anciens sont retirés au lancement suivant ([purge]) —
 *   jamais pendant que l'app lit celle qu'elle a choisie.
 * - **Le schéma inconnu** lève [UnsupportedSchema], comme iOS, là où le
 *   [CorpusUpdater] d'Android rend `0` : le manifeste d'une version inconnue
 *   dit quelque chose, et l'appelant le remonte.
 *
 * ## Où le site le publie
 *
 * `https://ontbible.com/sources/manifeste.json`, par `scripts/sources-publie.py`
 * du site, qui publie le manifeste du pipeline **verbatim** : les `chemin` ne
 * sont pas réécrits (le premier jet les préfixait de l'empreinte, abandonné
 * parce que la mise en page du disque aurait divergé de celle du paquet). Un
 * fichier se demande donc à `<origine><chemin>`, et s'écrit sous la génération
 * au même `chemin` — la même chaîne dans le paquet, sur le disque et chez le
 * publieur. Cache de cinq minutes, invalidé à chaque publication.
 */
public class SourcesUpdater internal constructor(
    /** Avec sa barre finale : les `chemin` du manifeste commencent par `sources/`. */
    private val origin: String,
    private val dir: File,
    /**
     * Le plancher : l'estampille du paquet, lue de `data/manifest.json` — la
     * même que celle du corpus, et c'est voulu (iOS) : corpus et sources
     * embarquent dans le même passage de `corpus.sh`. Injectable pour que
     * l'épreuve des gardes ne dépende pas des assets.
     */
    private val floor: String?,
) {
    public constructor(context: Context, origin: String = DEFAULT_ORIGIN) :
        this(origin, defaultDirectory(context), CorpusUpdater(context).dateDuBundle())

    /**
     * Ce que la synchronisation a fait — ou **pourquoi elle ne l'a pas fait**.
     *
     * Un type et non un compte, pour la raison qu'iOS a payée : quatre chemins
     * sortaient par le même `0`, dont « rien de neuf », le cas normal. Un
     * appelant ne distinguait pas le repos d'un refus répété depuis trois
     * semaines. **Une garde qui refuse sans le dire est un gel programmé.**
     *
     * Les cas portent les noms d'iOS traduits : `installee`, `rienDeNeuf`,
     * `manifesteInjoignable`, `dateIndecidable`, `plancherIllisible`,
     * `generationIncomplete`, `basculeRefusee`.
     */
    public sealed interface Result {
        /**
         * Une génération entière est désignée. L'app ouverte la lit dès que
         * [DiskSourcesRepository.oublier] est appelé — ce que la composition
         * fait avec l'oubli du corpus ; sinon, au lancement suivant.
         */
        public data class Installed(val files: Int) : Result

        /** Le publié n'est pas plus récent que ce qu'on a. **Le cas normal.** */
        public data object NothingNew : Result

        /** Pas de manifeste lisible — réseau, 404, JSON illisible. Sans gravité une fois. */
        public data object ManifestUnreachable : Result

        /** `genere` absent ou mal formé : ni plus vieux ni plus neuf, **indécidable**, donc refusé. */
        public data object UndecidableDate : Result

        /**
         * L'estampille du **paquet** est illisible. Sans plancher, aucune
         * publication n'est prouvable plus récente : un défaut du build, qui
         * gèlerait toutes les synchronisations à venir.
         */
        public data object UnreadableFloor : Result

        /** Un fichier n'est pas arrivé, ou n'a pas prouvé sa taille ou son empreinte. */
        public data class IncompleteGeneration(val reason: String) : Result

        /** Tout était prêt, la désignation a échoué — disque plein, permissions. */
        public data class SwitchRefused(val reason: String) : Result

        /** Vrai quand rien n'a été installé **et que ce n'est pas normal**. */
        public val isRefusal: Boolean get() = this !is Installed && this !is NothingNew
    }

    /** Un manifeste d'un schéma que cette version ne sait pas lire. Mieux vaut rester sur le paquet. */
    public class UnsupportedSchema(public val version: Int) :
        IOException("Manifeste des sources non pris en charge, version $version")

    /**
     * Ce qu'un fichier reçu a de faux — **avec ses nombres**.
     *
     * L'écart de taille et son sens disent quoi chercher (mesuré par le vault
     * le 18 septembre 2026, iOS `Reception`) :
     *
     *     annoncés ≫ reçus    troncature, mauvais fichier, transfert coupé
     *     annoncés ≪ reçus    génération construite avec `ONT_PRETTY` armé
     *
     * L'un se répare en retentant, l'autre en republiant.
     */
    internal sealed class ReceptionError(message: String) : IOException(message) {
        class Status(path: String, code: Int) : ReceptionError("$path : le serveur a répondu $code")

        class UnexpectedSize(path: String, announced: Long, received: Int) :
            ReceptionError("$path : $received octets reçus, $announced annoncés")

        class WrongDigest(path: String, bytes: Int) :
            ReceptionError("$path : empreinte fausse sur $bytes octets — la taille est juste, le contenu non")
    }

    /**
     * Va chercher la génération publiée si elle est plus récente, et la désigne.
     *
     * **Ne lève pas sur une panne de réseau** : une mise à jour est un
     * agrément, la liseuse lit ce qu'elle a. Seul un schéma inconnu lève.
     * Bloquant — à appeler hors du fil principal.
     */
    public fun synchronize(): Result {
        val (manifest, manifestBytes) = publishedManifest() ?: return Result.ManifestUnreachable
        if (manifest.schema != SCHEMA) throw UnsupportedSchema(manifest.schema)

        // **On n'accepte que ce qu'on peut prouver plus récent** — que le
        // plancher du paquet ET que la génération active. Ne comparer qu'au
        // paquet laisserait une publication V2 recouvrir une V3 téléchargée,
        // tant que V2 reste plus neuve que le paquet V1 (A08). Trois causes,
        // trois réponses : une date absente est un défaut du publieur, un
        // plancher illisible un défaut du build, une date plus vieille le repos.
        val published = manifest.generated?.trim().orEmpty()
        if (!CorpusUpdater.bienFormee(published)) return Result.UndecidableDate
        val floor = floor?.trim().orEmpty()
        if (!CorpusUpdater.bienFormee(floor)) return Result.UnreadableFloor
        // La forme étant fixe, l'ordre lexicographique est l'ordre du temps.
        if (published <= floor) return Result.NothingNew
        val active = activeStamp(dir)
        if (active != null && published <= active) return Result.NothingNew

        // **La génération entière.** Un livre à `temoins` vide est complet par
        // déclaration — son absence est du contrat, pas un trou.
        val announced = announcedFiles(manifest)
        // Et les annonces ne doivent pas se percuter ENTRE ELLES : chaque garde
        // ci-dessous compare un fichier à SON entrée, aucune ne voit deux
        // entrées sur le même chemin (question du vault, 16 septembre 2026).
        collision(announced)?.let { return Result.IncompleteGeneration(it) }

        val name = Generations.newName()
        val candidate = File(dir, name)
        try {
            if (!candidate.mkdirs()) throw IOException("génération candidate impossible à créer : $name")
            for (file in announced) {
                write(download(file), file.path, candidate)
            }
            // Le manifeste dans ses octets reçus — pas re-sérialisé : une
            // re-sérialisation est une normalisation de plus.
            write(manifestBytes, SourcesShelf.MANIFEST, candidate)
            // **L'estampille en dernier.** Tant qu'elle n'y est pas, le
            // candidat n'est pas une génération : [activeGeneration] l'écarte,
            // même désigné par erreur.
            File(candidate, STAMP).writeText(published)
        } catch (e: Exception) {
            candidate.deleteRecursively()
            return Result.IncompleteGeneration(e.message ?: e.toString())
        }

        // **La bascule, d'un seul geste** : le pointeur se remplace par un
        // `rename`. L'ancienne génération reste sur le disque jusqu'au
        // lancement suivant, où [purge] la retire — l'app en cours la lit.
        try {
            Generations.designate(dir, name)
        } catch (e: Exception) {
            candidate.deleteRecursively()
            return Result.SwitchRefused(e.message ?: e.toString())
        }
        return Result.Installed(announced.size)
    }

    // ── Le réseau ─────────────────────────────────────────────────────────

    private fun publishedManifest(): Pair<SourcesManifestFile, ByteArray>? = runCatching {
        val bytes = fetch(origin + SourcesShelf.MANIFEST).let { (code, body) -> body.takeIf { code == 200 } }
            ?: return null
        ontJson.decodeFromString(SourcesManifestFile.serializer(), bytes.decodeToString()) to bytes
    }.getOrNull()

    private fun download(file: SourceFileRef): ByteArray {
        val (code, bytes) = fetch(origin + file.path)
        if (code != 200) throw ReceptionError.Status(file.path, code)
        // La taille d'abord, pour le diagnostic : c'est l'écart qui dit quoi chercher.
        if (bytes.size.toLong() != file.bytes) throw ReceptionError.UnexpectedSize(file.path, file.bytes, bytes.size)
        // **L'empreinte, sur les octets reçus** (A09) — pleine, 64 signes. Un
        // contenu faux de même taille ne doit jamais passer pour bon.
        if (digest(bytes) != file.sha256.lowercase()) throw ReceptionError.WrongDigest(file.path, bytes.size)
        return bytes
    }

    /** Le statut et le corps ; un corps vide hors `200`. */
    private fun fetch(address: String): Pair<Int, ByteArray> {
        val connection = (URL(address).openConnection() as HttpURLConnection).apply {
            connectTimeout = 15_000
            readTimeout = 60_000
        }
        try {
            val code = connection.responseCode
            if (code != 200) return code to ByteArray(0)
            return code to readBody(connection)
        } finally {
            connection.disconnect()
        }
    }

    /**
     * Le corps, décompressé s'il arrive encore compressé — le moteur d'Android
     * défait le gzip seul, celui de la JVM des épreuves non (voir
     * [WorkshopUpdater]). L'empreinte porte sur le fichier, pas sur le transport.
     */
    private fun readBody(connection: HttpURLConnection): ByteArray {
        val raw: InputStream = connection.inputStream
        val gzip = connection.getHeaderField("Content-Encoding")?.equals("gzip", ignoreCase = true) == true
        return (if (gzip) GZIPInputStream(raw) else raw).use { it.readBytes() }
    }

    // ── Le disque ─────────────────────────────────────────────────────────

    /** Écrit sous le candidat, au chemin que le manifeste donne. */
    private fun write(bytes: ByteArray, path: String, candidate: File) {
        val target = File(candidate, path)
        target.parentFile?.let { if (!it.isDirectory && !it.mkdirs()) throw IOException("dossier impossible à créer : $path") }
        target.writeBytes(bytes)
    }

    public companion object {
        /** La version du manifeste des sources que ce code sait lire — celle d'iOS. */
        internal const val SCHEMA: Int = 1

        public const val DEFAULT_ORIGIN: String = "https://ontbible.com/"

        private const val STAMP = "estampille.txt"
        private const val DIRECTORY = "sources"

        /** `files/sources` — **à côté** de `files/corpus`, comme l'atelier. */
        public fun defaultDirectory(context: Context): File = File(context.filesDir, DIRECTORY)

        /**
         * La génération désignée **et complète** — son estampille posée — ou
         * `null`. Ses chemins valent comme partout :
         * `gen-…/sources/he-wlc/bereshit.json`.
         */
        public fun activeGeneration(dir: File): File? {
            val name = Generations.designated(dir) ?: return null
            return File(dir, name).takeIf { File(it, STAMP).isFile }
        }

        /** L'estampille de la génération active, si elle est bien formée. */
        internal fun activeStamp(dir: File): String? = activeGeneration(dir)
            ?.let { runCatching { File(it, STAMP).readText().trim() }.getOrNull() }
            ?.takeIf { CorpusUpdater.bienFormee(it) }

        /**
         * **Le dossier où la feuille lit les sources**, choisi une fois au
         * lancement, dans cet ordre :
         *
         * 1. l'atelier en cours, **s'il porte** `sources/manifeste.json` — iOS
         *    lit les sources dans le dossier du corpus, atelier compris, et
         *    l'enveloppe de l'atelier emporte tous les JSON du pipeline ;
         * 2. la génération de sources téléchargée ;
         * 3. le dossier du corpus — qui n'en porte pas, donc le paquet répond.
         *
         * [DiskSourcesRepository] garde sa règle : un manifeste sur le disque
         * fait foi pour tout, sinon le paquet.
         */
        public fun directoryToRead(workshopInUse: File?, sourcesRoot: File, corpusDir: File): File =
            workshopInUse?.takeIf { File(it, SourcesShelf.MANIFEST).isFile }
                ?: activeGeneration(sourcesRoot)
                ?: corpusDir

        /**
         * **Écarte la génération téléchargée quand le paquet est plus récent.**
         *
         * Le pendant de la garde de [synchronize], pour ce qui est **déjà là** :
         * refuser de poser du plus vieux ne fait rien à une génération posée
         * avant. Leçon du corpus (30 août 2026), généralisée par l'audit (A08).
         * À appeler au lancement, **avant** de choisir le dossier à lire.
         *
         * Une estampille absente vaut « plus vieux » ; un plancher illisible ne
         * purge rien — détruire sur une absence d'information serait décider
         * sur du silence. C'est l'arbitrage de [CorpusUpdater.doitPurger], le
         * même au caractère près.
         */
        public fun purgeIfBundleIsNewer(context: Context) {
            purgeIfBundleIsNewer(defaultDirectory(context), CorpusUpdater(context).dateDuBundle())
        }

        internal fun purgeIfBundleIsNewer(dir: File, floor: String?) {
            val name = Generations.designated(dir) ?: return
            val generation = File(dir, name)
            val stamp = runCatching { File(generation, STAMP).readText() }.getOrDefault("")
            if (!CorpusUpdater.doitPurger(surDisque = stamp, embarquee = floor.orEmpty())) return
            // Le pointeur d'abord : sa suppression est le geste atomique qui
            // rend la main au paquet ; le dossier peut suivre à loisir.
            File(dir, Generations.POINTER).delete()
            generation.deleteRecursively()
        }

        /** Retire les générations que personne ne lit, en gardant la désignée et [inUse]. */
        public fun purge(dir: File, inUse: File?) {
            Generations.purge(dir, inUse)
        }

        /**
         * Tous les fichiers que la génération doit porter — les témoins de
         * chaque livre, et l'apparat d'éditions quand il existe. C'est le
         * manifeste qui parle, pas une convention de nommage.
         */
        internal fun announcedFiles(manifest: SourcesManifestFile): List<SourceFileRef> =
            manifest.books.values
                .flatMap { book -> book.witnesses.values + listOfNotNull(book.editions) }
                .sortedBy { it.path }

        /**
         * La collision entre annonces, s'il y en a une — `null` sinon. Trois
         * formes : un chemin **en double** (un seul fichier écrit, la preuve du
         * premier annulée) ; un chemin **réservé** (ce que l'updater écrit
         * lui-même) ; un chemin **qui s'évade** (`..`, ou absolu — hors de la
         * génération, que la bascule n'emporterait pas).
         */
        internal fun collision(announced: List<SourceFileRef>): String? {
            val seen = HashSet<String>()
            for (file in announced) {
                val path = file.path
                if (!seen.add(path)) return "chemin annoncé deux fois : $path"
                if (path == SourcesShelf.MANIFEST || path == STAMP) return "chemin réservé à l'updater : $path"
                if (path.startsWith("/") || path.split('/').contains("..")) return "chemin hors du candidat : $path"
            }
            return null
        }

        /** `sha256` plein, hexadécimal minuscule — la forme du manifeste des sources. */
        internal fun digest(bytes: ByteArray): String =
            MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) }
    }
}

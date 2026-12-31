package com.labibleont.ont.data.bundle

import android.content.Context
import com.labibleont.ont.data.schema.CibleDuNiveauTrois as DtoCible
import com.labibleont.ont.data.schema.ontJson
import com.labibleont.ont.kit.ports.SourcesRepository
import com.labibleont.ont.kit.sources.AbsenceCause
import com.labibleont.ont.kit.sources.BookSources
import com.labibleont.ont.kit.sources.SourceLanguage
import com.labibleont.ont.kit.sources.SourceUnit
import com.labibleont.ont.kit.sources.SourceVerse
import com.labibleont.ont.kit.sources.SourceWord
import com.labibleont.ont.kit.sources.Transmission
import com.labibleont.ont.kit.sources.Witness
import java.text.Normalizer
import java.util.concurrent.ConcurrentHashMap
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.decodeFromString

/*
 * La forme des fichiers de `dist/sources/`, et sa traduction vers le domaine —
 * le pendant de `ONTData/Bundle/SourcesFile.swift`.
 *
 * ## ⚠︎ Ces DTO sont **écrits à la main**
 *
 * `Schema.kt` est engendré depuis `schema.rs` ; un champ renommé là-bas casse
 * la compilation ici. **Pas cette couche-ci** : le codegen ne couvre pas
 * `pipeline/src/sources.rs` (`ManifesteSources`, `TemoinPublie`,
 * `LivrePublie`, `FichierPublie`, `LivreSources`, `VersetPublie`,
 * `MotPublie`). Un nom de champ qui dérive décoderait `null` là où il y avait
 * une valeur, et la feuille s'ouvrirait sans ses mots touchables — ce qui se
 * lit exactement comme un témoin qui n'étiquette pas.
 *
 * Le seul garde-fou est `SourcesDuPaquetTest`, qui décode le **vrai** fichier
 * émis et vérifie des valeurs connues. Chaque nom de champ est donc écrit en
 * `@SerialName`, tel que le pipeline l'émet, pour qu'on le lise d'un coup d'œil
 * contre `sources.rs`.
 *
 *     sources/manifeste.json          les témoins, leurs crédits, les empreintes
 *     sources/<témoin>/<livre>.json   un fichier par livre et par témoin
 */

/** `sources/manifeste.json`. */
@Serializable
internal data class SourcesManifestFile(
    val schema: Int,
    /** L'estampille de la génération — lue par le téléchargeur, pas ici. */
    @SerialName("genere") val generated: String? = null,
    @SerialName("temoins") val witnesses: Map<String, WitnessFile> = emptyMap(),
    @SerialName("livres") val books: Map<String, SourcesBookFile> = emptyMap(),
)

@Serializable
internal data class WitnessFile(
    @SerialName("nom") val name: String,
    @SerialName("langue") val language: String,
    val attribution: String,
    @SerialName("degre") val degree: String? = null,
)

@Serializable
internal data class SourcesBookFile(
    /** Vide quand aucun témoin ne porte ce livre — et `transmission` parle alors. */
    @SerialName("temoins") val witnesses: Map<String, SourceFileRef> = emptyMap(),
    val transmission: String? = null,
    /**
     * **En français et accentué** — « témoin », « fichier ». Le pipeline émet la
     * chaîne telle quelle ; attendre « temoin » sans accent ferait tomber la
     * nuance dans [AbsenceCause.Unknown] sans qu'aucune erreur ne le dise.
     */
    val cause: String? = null,
    /** Les divergences entre éditions imprimées — pas encore lues, déclarées pour mémoire. */
    val editions: SourceFileRef? = null,
)

@Serializable
internal data class SourceFileRef(
    /**
     * Relatif à la racine du corpus — `sources/he-wlc/bereshit.json`. C'est le
     * manifeste qui dit où est le fichier ; le recomposer serait réécrire une
     * convention qu'on ne contrôle pas.
     */
    @SerialName("chemin") val path: String,
    @SerialName("octets") val bytes: Long,
    val sha256: String,
)

/** `sources/<témoin>/<livre>.json`. */
@Serializable
internal data class WitnessBookFile(
    @SerialName("temoin") val witness: String,
    /** Unité ONT → ses versets, **dans l'ordre**. L'ordre du tableau est la donnée ; `n` ne l'est pas. */
    @SerialName("unites") val units: Map<String, List<SourceVerseFile>> = emptyMap(),
)

@Serializable
internal data class SourceVerseFile(
    /** Le numéro à afficher. **Pas une clé** — il se répète. */
    val n: Int,
    val t: String,
    /** Absent quand le témoin n'étiquette pas (`skip_serializing_if`). */
    @SerialName("mots") val words: List<SourceWordFile> = emptyList(),
    /** Le chapitre du témoin en vis-à-vis, quand il ne suit pas la numérotation ONT. */
    val bloc: String? = null,
    /** Où lire ce bloc, quand le vault le nomme. */
    val label: String? = null,
)

@Serializable
internal data class SourceWordFile(
    val t: String,
    val lem: String? = null,
    val morph: String? = null,
    /** Absente pour les formes que le vault ne translittère pas. */
    val translit: String? = null,
    /**
     * **Le même type que le niveau 3 du corpus** — `{"t":"term","lemma":"bara"}`.
     * Le pipeline réemploie `CibleDuNiveauTrois`, donc la liseuse réemploie le
     * DTO engendré : deux décodeurs pour une même forme finiraient par diverger.
     */
    val cible: DtoCible? = null,
)

// ── La forme du fichier devient le domaine ────────────────────────────────

/** `témoin` / `fichier` — des valeurs du fichier, pas des textes : elles ne se traduisent pas. */
// NFC d'abord : Swift compare deux `String` à l'équivalence canonique près, et
// iOS reconnaît donc « témoin » même décomposé. Kotlin compare les points de
// code ; sans cette ligne, Android en faisait une cause inconnue.
internal fun absenceCause(raw: String): AbsenceCause = when (Normalizer.normalize(raw, Normalizer.Form.NFC)) {
    "témoin" -> AbsenceCause.TextLost
    "fichier" -> AbsenceCause.NoReusableEdition
    else -> AbsenceCause.Unknown(raw)
}

/** `key` ne vit pas dans l'objet : c'est la clé du dictionnaire qui le porte. */
internal fun WitnessFile.toDomain(key: String): Witness =
    Witness(key = key, name = name, language = SourceLanguage(language), attribution = attribution, degree = degree)

/** `rank` vient de la **position** dans le tableau : le fichier ne le porte pas. */
internal fun SourceWordFile.toDomain(rank: Int): SourceWord = SourceWord(
    rank = rank,
    text = t,
    lemma = lem,
    morphology = morph,
    transliteration = translit,
    target = cible?.versDomaine(),
)

internal fun SourceVerseFile.toDomain(rank: Int): SourceVerse = SourceVerse(
    rank = rank,
    number = n,
    text = t,
    words = words.mapIndexed { i, mot -> mot.toDomain(i) },
    block = bloc?.takeIf { it.isNotBlank() },
    blockLabel = label?.takeIf { it.isNotBlank() },
)

/**
 * Ce que le domaine sait d'un livre.
 *
 * **`temoins` vide devient [BookSources.None]** : au-delà d'ici, la liste vide
 * n'existe plus. L'ordre des témoins est celui des clés **triées** — le
 * pipeline émet une `BTreeMap`, et la feuille ne doit pas changer d'ordre d'un
 * lancement à l'autre.
 */
internal fun SourcesManifestFile.sources(book: String): BookSources {
    val entry = books[book] ?: return BookSources.None(null)
    val keys = entry.witnesses.keys.sorted()
    val transmission = entry.transmission?.let { Transmission(it, entry.cause?.let(::absenceCause)) }
    if (keys.isEmpty()) return BookSources.None(transmission)
    // La phrase suit les témoins quand le vault écrit les deux : elle n'est
    // pas réservée aux livres sans texte.
    return BookSources.Witnesses(keys.mapNotNull { key -> witnesses[key]?.toDomain(key) }, transmission)
}

/**
 * Un témoin que le manifeste nomme sans qu'aucun livre ne le porte n'est pas
 * distribué : il n'a pas à être crédité.
 */
internal fun SourcesManifestFile.witnessesInUse(): List<Witness> =
    books.values.flatMap { it.witnesses.keys }.toSortedSet().mapNotNull { key -> witnesses[key]?.toDomain(key) }

internal fun WitnessBookFile.unit(id: String, witness: Witness): SourceUnit? {
    val verses = units[id] ?: return null
    return SourceUnit(witness = witness, unit = id, verses = verses.mapIndexed { i, v -> v.toDomain(i) })
}

// ── Une source : le disque, ou le paquet ──────────────────────────────────

/**
 * Les langues sources d'**une** source — un dossier du disque, ou les assets.
 * Le pendant de ce que `BundleSourcesRepository` et `DiskSourcesRepository`
 * d'iOS font chacun de leur côté, écrit une fois.
 *
 * ## Le chemin du manifeste vaut des deux côtés
 *
 * `sources/he-wlc/bereshit.json` désigne le fichier sous la racine du corpus
 * téléchargé comme sous `assets/data/` : disque et paquet lisent la **même**
 * chaîne, il n'y a pas deux conventions à tenir d'accord.
 *
 * ## Le manifeste d'abord, le témoin à la demande
 *
 * Le manifeste fait deux kilo-octets ; *Bereshit* en hébreu, 476. La plupart
 * des lecteurs n'ouvriront jamais la feuille : le texte ne se lit qu'à sa
 * première demande, puis reste en cache **par chemin** — un livre a plusieurs
 * témoins, et le chemin est la clé qui les distingue.
 *
 * Aucune erreur ne remonte : un fichier absent est le cas normal (ce témoin
 * n'est pas embarqué), et un fichier illisible ne doit pas empêcher le reste.
 *
 * @param read rend le texte d'un fichier par son chemin relatif, ou `null`.
 */
internal class SourcesShelf(private val read: (String) -> String?) {

    // `lazy` mémorise aussi l'absence, comme `manifesteCharge` d'iOS : sans ça,
    // chaque appui long retenterait une lecture de fichier pour rien.
    private val manifest: SourcesManifestFile? by lazy(LazyThreadSafetyMode.SYNCHRONIZED) {
        decode<SourcesManifestFile>(MANIFEST)
    }

    private val files = ConcurrentHashMap<String, WitnessBookFile>()

    /** Vrai quand cette source porte un manifeste lisible. */
    fun hasManifest(): Boolean = manifest != null

    /** `null` quand la source n'a pas de manifeste — à l'appelant de choisir le repli. */
    fun sources(book: String): BookSources? = manifest?.sources(book)

    fun witnessesInUse(): List<Witness> = manifest?.witnessesInUse().orEmpty()

    fun unit(book: String, witness: String, unit: String): SourceUnit? {
        val m = manifest ?: return null
        val path = m.books[book]?.witnesses?.get(witness)?.path ?: return null
        val dto = m.witnesses[witness] ?: return null
        return file(path)?.unit(unit, dto.toDomain(witness))
    }

    // Un échec n'est pas retenu : seul ce qui s'est lu entre au cache.
    private fun file(path: String): WitnessBookFile? =
        files[path] ?: decode<WitnessBookFile>(path)?.also { files[path] = it }

    private inline fun <reified T> decode(path: String): T? = runCatching {
        read(path)?.let { ontJson.decodeFromString<T>(it) }
    }.getOrNull()

    companion object {
        const val MANIFEST: String = "sources/manifeste.json"
    }
}

/**
 * Les langues sources embarquées — **l'hébreu seul**, avec son manifeste.
 *
 * `corpus.sh` recopie `manifeste.json` et `he-wlc`, nommément : décision de
 * l'auteur du 11 septembre 2026, l'hébreu étant la langue de presque tout le
 * corpus. Le grec, le guèze et le latin sont donc **annoncés par le manifeste
 * sans être présents** — un état normal, d'où un `null` plutôt qu'une erreur.
 */
public class AssetSourcesRepository(private val context: Context) : SourcesRepository {

    private val shelf = SourcesShelf { path ->
        runCatching { context.assets.open("data/$path").bufferedReader().use { it.readText() } }.getOrNull()
    }

    override fun sources(book: String): BookSources = shelf.sources(book) ?: BookSources.None(null)

    override fun witnessesInUse(): List<Witness> = shelf.witnessesInUse()

    override fun unit(book: String, witness: String, unit: String): SourceUnit? =
        shelf.unit(book, witness, unit)
}

package com.labibleont.ont.data.account

import com.labibleont.ont.kit.account.ChangementDeDroits
import com.labibleont.ont.kit.account.DroitDuCompte
import com.labibleont.ont.kit.account.EchecDeDroits
import com.labibleont.ont.kit.account.EntreeDuRegistre
import com.labibleont.ont.kit.account.ErreurDeDroits
import com.labibleont.ont.kit.account.ResultatDAccord
import com.labibleont.ont.kit.account.RightsRepository
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * `GET /droits`, tel que le backend l'écrit (`backend/src/interface/mod.rs`).
 *
 * ```json
 * { "compte": "<uuid>", "droits": ["atelier", "administration"] }
 * ```
 */
@Serializable
internal data class DroitsPropresDto(
    val compte: String,
    val droits: List<String>,
)

/**
 * `GET /administration/droits`, tel que le backend l'écrit.
 *
 * ```json
 * { "sujets": [ { "sujet": "@gloiiire_", "nature": "nom",
 *                 "droits": ["atelier"], "designe": true } ] }
 * ```
 */
@Serializable
internal data class RegistreDto(
    val sujets: List<SujetDto>,
)

/**
 * Une ligne du registre, sur le fil.
 *
 * ## Les deux champs où le piège est tendu
 *
 * - **`designe` en `Boolean?`.** `null` veut dire « on n'a pas pu vérifier ».
 *   Le lire en `Boolean` le transformerait en `false` — une accusation sur une
 *   simple panne.
 * - **`nom_actuel` par `@SerialName`.** C'est le champ où iOS a trouvé le piège :
 *   son décodeur commun pose `convertFromSnakeCase`, aurait cherché
 *   `nomActuel`, et le champ facultatif serait retombé à `nil` **sans un mot**.
 *   Ici le nom du fil est écrit dans le type — et `ContratDesDroitsTest`
 *   l'éprouve sur une charge copiée du backend.
 */
@Serializable
internal data class SujetDto(
    val sujet: String,
    val nature: String,
    val droits: List<String>,
    val designe: Boolean? = null,
    /** Additif, et facultatif : un serveur d'avant ne l'écrit pas. */
    @SerialName("nom_actuel") val nomActuel: String? = null,
    /**
     * Additifs depuis #453 — lus en **facultatifs**, et non en listes vides
     * par défaut : `null` dit « serveur d'avant », une liste vide dirait
     * « rien d'accordé », et l'écran proposerait alors des interrupteurs qu'il
     * ne peut pas tenir.
     */
    val socle: List<String>? = null,
    val accordes: List<String>? = null,
)

/** Le corps de `PUT /administration/droits`. */
@Serializable
internal data class DemandeDeDroitsDto(
    val sujet: String,
    val droits: List<String>,
)

/** La réponse de `PUT /administration/droits`, telle que le backend l'écrit. */
@Serializable
internal data class AccordDto(
    val sujet: String,
    val nature: String,
    val avant: List<String>,
    val accordes: List<String>,
    val socle: List<String>,
)

/** `GET /administration/journal`. */
@Serializable
internal data class JournalDto(
    val entrees: List<EntreeDuJournalDto>,
)

@Serializable
internal data class EntreeDuJournalDto(
    val quand: String,
    val par: String,
    val sujet: String,
    val nature: String,
    val avant: List<String>,
    val apres: List<String>,
)

/** Le corps d'une erreur du backend : `{"error": "sujet refusé"}`. */
@Serializable
internal data class ErreurDto(
    val error: String = "",
)

/**
 * Demande au serveur les droits du compte, et le registre qui les accorde.
 *
 * ## Où cette couche vit
 *
 * Le port [RightsRepository] est dans `ontkit`, qui ne parle pas au réseau. Ce
 * type-ci tient le **transport** — quelle URL, quel jeton, comment lire la
 * réponse — et rien d'autre.
 *
 * ## Le jeton vient de `ServiceDeCompte.jetonValide()`
 *
 * Passé en fonction plutôt qu'en service : c'est ce qui permet de l'éprouver
 * contre un serveur local sans coffre Android. Et c'est le **seul** chemin de
 * rafraîchissement — un second aurait ses propres courses, et le backend
 * n'accepte qu'une présentation de chaque jeton long.
 *
 * ## Bloquant
 *
 * `HttpURLConnection`, comme le reste du module. Les deux méthodes sont
 * `suspend` pour le port, mais **ne changent pas de fil** : l'appelant les lance
 * hors du fil principal.
 */
public class ServiceDesDroits(
    private val racine: String,
    /**
     * Le jeton d'accès : `null` sans session ou sur un refus, et **lève**
     * [RenouvellementImpossible] quand il n'a pas pu être renouvelé. Kotlin
     * n'a pas d'exception vérifiée, donc le type ne le dit pas : ce commentaire
     * et `RegistreHorsLigneTest` le disent.
     */
    private val jeton: () -> String?,
) : RightsRepository {

    private val json = Json { ignoreUnknownKeys = true }

    override suspend fun droitsPropres(): Set<String> =
        DroitDuCompte.canonical(requete<DroitsPropresDto>("GET", "/droits").droits).toSet()

    override suspend fun registre(): List<EntreeDuRegistre> =
        requete<RegistreDto>("GET", "/administration/droits").sujets.map {
            EntreeDuRegistre(
                sujet = it.sujet,
                natureBrute = it.nature,
                droits = DroitDuCompte.canonical(it.droits),
                designe = it.designe,
                nomActuel = it.nomActuel,
                socle = it.socle?.let(DroitDuCompte::canonical),
                accordes = it.accordes?.let(DroitDuCompte::canonical),
            )
        }

    override suspend fun accorder(sujet: String, droits: Set<String>): ResultatDAccord {
        // Trié : l'ordre d'un ensemble n'est pas garanti, et un corps stable
        // se relit et s'éprouve mieux. Le serveur, lui, n'en dépend pas.
        val corps = json.encodeToString(DemandeDeDroitsDto(sujet.trim(), droits.sorted()))
        val dto = requete<AccordDto>("PUT", "/administration/droits", corps)
        return ResultatDAccord(
            dto.sujet,
            dto.nature,
            DroitDuCompte.canonical(dto.avant),
            DroitDuCompte.canonical(dto.accordes),
            DroitDuCompte.canonical(dto.socle),
        )
    }

    override suspend fun journal(): List<ChangementDeDroits> =
        requete<JournalDto>("GET", "/administration/journal").entrees.map {
            ChangementDeDroits(
                it.quand, it.par, it.sujet, it.nature,
                DroitDuCompte.canonical(it.avant), DroitDuCompte.canonical(it.apres),
            )
        }

    /**
     * Un `GET` authentifié, et la traduction de son statut.
     *
     * ## Un 404 n'est pas « aucun droit »
     *
     * C'est un serveur d'avant ces routes — le cas normal pendant la fenêtre où
     * l'app est en avance sur le backend, qui ne se déploie que depuis
     * `app-store`. On le rend comme une panne de serveur, et l'onglet masque la
     * section : ne rien montrer est vrai, inventer une liste vide le serait
     * moins.
     */
    private inline fun <reified T> requete(methode: String, chemin: String, corps: String? = null): T {
        // ## La table des issues du jeton — la même qu'iOS (#442)
        //
        // | le jeton | le registre |
        // |---|---|
        // | `null` : aucune session, ou refusée (401) | `NonConnecte` |
        // | coupure | `Injoignable` — « Réessayer » a un sens |
        // | statut serveur `n` | `Serveur(n)` |
        //
        // Avant, une coupure rendait `null` comme un refus, et le registre
        // disait « la session a expiré » à une session intacte.
        val jwt = try {
            jeton()
        } catch (e: RenouvellementImpossible) {
            throw ErreurDeDroits(e.statut?.let { EchecDeDroits.Serveur(it) } ?: EchecDeDroits.Injoignable)
        } ?: throw ErreurDeDroits(EchecDeDroits.NonConnecte)

        val connexion = try {
            (URL(racine + chemin).openConnection() as HttpURLConnection).apply {
                requestMethod = methode
                connectTimeout = 15_000
                readTimeout = 15_000
                setRequestProperty("Authorization", "Bearer $jwt")
                setRequestProperty("Accept", "application/json")
                if (corps != null) {
                    doOutput = true
                    setRequestProperty("Content-Type", "application/json")
                }
            }
        } catch (_: IOException) {
            throw ErreurDeDroits(EchecDeDroits.Injoignable)
        }

        try {
            if (corps != null) {
                try {
                    connexion.outputStream.use { it.write(corps.toByteArray()) }
                } catch (_: IOException) {
                    throw ErreurDeDroits(EchecDeDroits.Injoignable)
                }
            }
            val statut = try {
                connexion.responseCode
            } catch (_: IOException) {
                throw ErreurDeDroits(EchecDeDroits.Injoignable)
            }
            when (statut) {
                in 200..299 -> {
                    val texte = try {
                        connexion.inputStream.use { it.readBytes().decodeToString() }
                    } catch (_: IOException) {
                        throw ErreurDeDroits(EchecDeDroits.Injoignable)
                    }
                    // Un corps qu'on ne sait pas lire n'est pas une liste vide.
                    return runCatching { json.decodeFromString<T>(texte) }
                        .getOrElse { throw ErreurDeDroits(EchecDeDroits.Serveur(statut)) }
                }
                401 -> throw ErreurDeDroits(EchecDeDroits.NonConnecte)
                403 -> throw ErreurDeDroits(EchecDeDroits.Refuse)
                // **Rien n'a été écrit** — le serveur lit toutes les clés avant
                // d'écrire. Son message s'affiche tel quel sous le champ.
                422 -> {
                    val message = runCatching {
                        connexion.errorStream?.use { it.readBytes().decodeToString() }
                            ?.let { json.decodeFromString<ErreurDto>(it).error }
                    }.getOrNull().orEmpty()
                    throw ErreurDeDroits(EchecDeDroits.Invalide(message))
                }
                else -> throw ErreurDeDroits(EchecDeDroits.Serveur(statut))
            }
        } finally {
            connexion.disconnect()
        }
    }
}

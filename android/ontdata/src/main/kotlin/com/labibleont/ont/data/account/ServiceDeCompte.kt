package com.labibleont.ont.data.account

import com.labibleont.ont.kit.account.EchecDeConnexion
import com.labibleont.ont.kit.account.Fournisseur
import com.labibleont.ont.kit.account.Session
import com.labibleont.ont.kit.ports.AccountRepository
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * Ce que le backend rend à la connexion.
 *
 * ## Les `@SerialName` ne sont pas décoratifs
 *
 * Le backend écrit en `snake_case` **littéral**, sans aucun `rename` — le
 * `CLAUDE.md` de la racine en fait un contrat entre les clients. Sans ces
 * annotations, kotlinx.serialization chercherait `jetonDAcces` et lèverait sur
 * un champ manquant : la connexion échouerait, et le message parlerait de
 * sérialisation plutôt que d'authentification.
 *
 * iOS s'en tire autrement — `convertFromSnakeCase` sur son décodeur partagé —
 * ce qui veut dire que **le contrat n'est écrit nulle part dans un type**. Ici
 * il l'est, et c'est le seul endroit des deux plateformes où le compilateur en
 * garde une trace.
 */
@Serializable
internal data class SessionDto(
    @SerialName("access_token") val accessToken: String,
    @SerialName("refresh_token") val refreshToken: String,
    @SerialName("expires_in") val expiresIn: Long,
    val created: Boolean = false,
)

@Serializable
internal data class DemandeDeConnexion(
    val code: String,
    @SerialName("redirect_uri") val redirectUri: String,
    @SerialName("code_verifier") val codeVerifier: String?,
)

@Serializable
internal data class DemandeDeRafraichissement(
    @SerialName("refresh_token") val refreshToken: String,
)

/**
 * Une erreur qu'on peut montrer au lecteur.
 *
 * `motif` et non `cause` : `Throwable` a déjà un `cause`, qui désigne l'erreur
 * sous-jacente. Réemployer le mot ferait dire deux choses au même nom.
 */
public class ErreurDeCompte(public val motif: EchecDeConnexion) : Exception(motif.toString())

/**
 * Le jeton n'a pas pu être renouvelé, **et rien ne l'a refusé**.
 *
 * Distinct d'un `null` de `jetonValide()`, qui veut dire « pas de session » ou
 * « session refusée ». Ici, la session est intacte : on n'a simplement pas pu
 * demander.
 *
 * Pendant Kotlin du `throws` de la fermeture du jeton côté iOS (#442) — la
 * syntaxe diffère, la table des issues est la même.
 *
 * @property statut le statut rendu par le serveur, ou `null` pour une coupure
 *   (réseau, délai, corps illisible).
 */
public class RenouvellementImpossible(public val statut: Int?) :
    Exception(if (statut == null) "coupure" else "statut $statut")

/**
 * Le compte, contre le backend.
 *
 * `HttpURLConnection` comme l'actualiseur de corpus : une seule façon de parler
 * au réseau dans ce module, et aucune dépendance de plus pour trois requêtes.
 */
public class ServiceDeCompte(
    private val racine: String,
    private val coffre: CoffreDeSession,
    private val horloge: () -> Long = System::currentTimeMillis,
) : AccountRepository {

    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

    /**
     * Ce qui ne laisse passer qu'un rafraîchissement à la fois.
     *
     * Un moniteur JVM et non un `Mutex` de coroutines : le rafraîchissement est
     * une entrée-sortie **bloquante** (`HttpURLConnection`), sans aucun point de
     * suspension à l'intérieur du verrou. Le moniteur suffit, et `ontdata`
     * n'a pas à déclarer une dépendance de plus pour lui.
     */
    private val verrou = Any()

    override fun session(): Session? = coffre.lire()

    /**
     * Le jeton d'accès, rafraîchi s'il le faut — **l'unique chemin** pour en
     * obtenir un.
     *
     * ## Pourquoi un seul chemin, et pourquoi un verrou
     *
     * Le backend fait **tourner** le jeton long : chacun ne sert qu'une fois, et
     * une seconde présentation échoue — c'est sa défense contre une fuite
     * (`backend/src/domain/ports.rs`, `consume_refresh`). Ici, un
     * rafraîchissement qui échoue **efface le coffre**.
     *
     * Deux appelants qui rafraîchissent en même temps — la synchronisation au
     * lancement, l'onglet Compte qui demande ses droits — présentent donc le
     * même jeton long :
     *
     * ```text
     * A : rafraichir(R) → R consommé, R' écrit au coffre      ✓
     * B : rafraichir(R) → R déjà consommé → 401 → effacer()   ✗
     *                     et effacer() emporte aussi R'
     * ```
     *
     * Le lecteur se retrouve déconnecté alors qu'un des deux appels avait
     * réussi. iOS garde la même règle par un `refreshTask` unique dans
     * `APIClient.jetonValide()`.
     *
     * ## La seconde lecture, sous le verrou
     *
     * Celui qui attend le verrou relit la session **après** l'avoir obtenu : si
     * l'autre vient de rafraîchir, le jeton est bon et il n'y a rien à refaire.
     * Sans cette relecture, le verrou sérialiserait les deux rafraîchissements
     * au lieu d'en supprimer un — et le second échouerait quand même.
     *
     * ## Trois issues, et non deux
     *
     * | ce qui arrive | ce que rend `jetonValide()` |
     * |---|---|
     * | un jeton bon, ou renouvelé | le jeton |
     * | aucune session, ou renouvellement **refusé** (401) | `null` |
     * | coupure, ou autre statut du serveur | lève [RenouvellementImpossible] |
     *
     * Le troisième cas rendait `null` jusqu'au 10 décembre 2026, et
     * l'appelant ne pouvait pas le distinguer du deuxième : hors ligne, le
     * registre des droits disait « la session a expiré » à une session
     * intacte.
     *
     * Bloquant : à appeler hors du fil principal.
     */
    public fun jetonValide(): String? {
        session()?.takeIf { it.valide(horloge()) }?.let { return it.jetonDAcces }
        return synchronized(verrou) {
            session()?.takeIf { it.valide(horloge()) }?.jetonDAcces
                ?: rafraichirSousVerrou()?.jetonDAcces
        }
    }

    override suspend fun ouvrir(
        fournisseur: Fournisseur,
        code: String,
        adresseDeRetour: String,
        verificateur: String,
    ): Session {
        val corps = json.encodeToString(
            DemandeDeConnexion(code, adresseDeRetour, verificateur),
        )
        val dto = when (val r = poster("/auth/${fournisseur.cle}", corps)) {
            is Reponse.Recue -> r.dto
            // 502 « fournisseur injoignable », 503 « non configuré », 500 : rien
            // n'a été refusé. Le dire « refusée » ferait chercher la faute chez
            // le lecteur ou son compte.
            is Reponse.Statut -> throw ErreurDeCompte(
                if (r.code >= 500) EchecDeConnexion.Injoignable else EchecDeConnexion.Refusee,
            )
            Reponse.Coupure -> throw ErreurDeCompte(EchecDeConnexion.Injoignable)
        }
        return dto.versDomaine(horloge()).also(coffre::ecrire)
    }

    /**
     * Force un rafraîchissement — sous le même verrou que [jetonValide], pour
     * qu'aucun chemin ne présente le jeton long en parallèle d'un autre.
     */
    override suspend fun rafraichir(): Session? = synchronized(verrou) {
        // Le port promet `null` sur échec, sans exception : on tient sa
        // promesse ici. Le distinguo coupure/refus vit dans `jetonValide()`.
        try {
            rafraichirSousVerrou()
        } catch (_: RenouvellementImpossible) {
            null
        }
    }

    /** À n'appeler qu'en tenant [verrou]. */
    private fun rafraichirSousVerrou(): Session? {
        val actuelle = coffre.lire() ?: return null
        val corps = json.encodeToString(
            DemandeDeRafraichissement(actuelle.jetonDeRafraichissement),
        )
        return when (val r = poster("/auth/refresh", corps)) {
            is Reponse.Recue -> r.dto.versDomaine(horloge()).also(coffre::ecrire)
            // **Un 401, et lui seul, est un refus** : `consume_refresh` rend
            // `SessionInvalid` pour un jeton long inconnu, consommé ou expiré,
            // et le backend le traduit en 401. Garder ces jetons ferait boucler
            // chaque requête sur un rafraîchissement qui échoue : on oublie, et
            // le lecteur se reconnecte une fois.
            is Reponse.Statut -> {
                if (r.code != 401) throw RenouvellementImpossible(r.code)
                coffre.effacer()
                null
            }
            // ## Une coupure ne dit rien de ce qu'elle empêche de savoir
            //
            // Réseau coupé, 500 de la base, corps illisible : **rien n'a été
            // refusé**. Effacer ici déconnectait tout lecteur qui ouvrait l'app
            // hors ligne avec un jeton d'accès expiré — la synchronisation de
            // lancement demandait un jeton, et le coffre partait avec la panne.
            // Trouvé par la session iOS le 10 décembre 2026, qui avait le même
            // défaut par un autre chemin. On garde la session ; le prochain
            // appel réessaiera.
            Reponse.Coupure -> throw RenouvellementImpossible(statut = null)
        }
    }

    override fun fermer(): Unit = coffre.effacer()

    /**
     * Ce qu'un `POST` d'authentification a rendu — **trois** issues, pas deux.
     *
     * L'ancienne forme rendait `SessionDto?` : un `null` pour un refus comme
     * pour une coupure. C'est cette fusion qui déconnectait le lecteur hors
     * ligne — l'appelant ne pouvait plus distinguer « ce jeton ne vaut plus »
     * de « je n'ai pas pu demander ».
     */
    private sealed interface Reponse {
        data class Recue(val dto: SessionDto) : Reponse

        /** Le serveur a répondu, autre chose que 200. Le code dit quoi. */
        data class Statut(val code: Int) : Reponse

        /** Pas de réponse exploitable : réseau, délai, ou corps illisible. */
        data object Coupure : Reponse
    }

    private fun poster(chemin: String, corps: String): Reponse {
        val connexion = try {
            (URL(racine + chemin).openConnection() as HttpURLConnection).apply {
                requestMethod = "POST"
                connectTimeout = 15_000
                readTimeout = 30_000
                doOutput = true
                setRequestProperty("Content-Type", "application/json")
            }
        } catch (_: IOException) {
            return Reponse.Coupure
        }
        return try {
            connexion.outputStream.use { it.write(corps.toByteArray()) }
            val code = connexion.responseCode
            if (code != 200) return Reponse.Statut(code)
            val texte = connexion.inputStream.use { it.readBytes().decodeToString() }
            // Un 200 au corps illisible n'est pas un refus : le serveur a dit
            // oui, on n'a pas su le lire. On ne jette rien sur cette foi-là.
            runCatching { Reponse.Recue(json.decodeFromString<SessionDto>(texte)) }
                .getOrElse { Reponse.Coupure }
        } catch (_: IOException) {
            Reponse.Coupure
        } finally {
            connexion.disconnect()
        }
    }
}

/**
 * La durée reçue devient un instant, une fois pour toutes.
 *
 * Le backend rend `expires_in` en **secondes** ; tout le reste du projet compte
 * en millisecondes. La conversion vit ici plutôt qu'au point d'appel : écrite
 * deux fois, elle finirait par manquer d'un facteur mille quelque part, et le
 * jeton serait tenu pour expiré à la seconde ou valide pour un an.
 */
internal fun SessionDto.versDomaine(maintenant: Long): Session = Session(
    jetonDAcces = accessToken,
    jetonDeRafraichissement = refreshToken,
    expiration = maintenant + expiresIn * 1_000,
    creation = created,
)

package com.labibleont.ont.kit.account

import kotlin.coroutines.cancellation.CancellationException

/**
 * Les droits qu'un compte peut porter, tels que le serveur les nomme.
 *
 * Les clés sont celles de `Droit::cle()` côté backend
 * (`backend/src/domain/droits.rs`). **Elles sont un contrat** : le serveur les
 * écrit en minuscules, sans `rename`, et un renommage là-bas rendrait ici une
 * clé inconnue — donc un droit que l'app ne verrait plus.
 *
 * Une clé que cette version ne connaît pas n'est **pas** une erreur : c'est un
 * serveur plus récent que l'app. Elle reste lisible comme texte dans le
 * registre, et ne donne accès à rien ici.
 *
 * Le pendant exact de `AccountRight` côté iOS (`ONTKit/Account/Rights.swift`,
 * PR #440).
 */
public object DroitDuCompte {
    /** Lire le corpus de l'atelier — les unités en cours de rédaction. */
    public const val ATELIER: String = "atelier"

    /**
     * Lire le registre des droits — *qui* porte *quoi*.
     *
     * Distinct de l'atelier, et ce n'est pas un détail : l'atelier n'expose que
     * le texte de l'auteur, le registre expose des données **d'autres comptes**.
     */
    public const val ADMINISTRATION: String = "administration"
}

/**
 * Une ligne du registre des droits, telle que `GET /administration/droits` la
 * rend.
 *
 * ## La colonne qui justifie l'écran à elle seule
 *
 * [designe] dit si le sujet déclaré correspond à un compte réel. C'est la seule
 * façon de voir une faute que rien d'autre n'attrape : `@gloiiire=atelier` est
 * syntaxiquement parfait, entre dans le registre, et le serveur démarre en
 * annonçant `anomalies=0` — alors que le nom d'usage réel est `@gloiiire_`.
 *
 * ## Trois états, et le troisième n'est pas un détail
 *
 * | [designe] | ce que ça veut dire |
 * |---|---|
 * | `true`  | un compte porte ce sujet aujourd'hui |
 * | `false` | aucun — faute de frappe, ou nom pas encore choisi |
 * | `null`  | **on n'a pas pu vérifier** : la table n'a pas répondu |
 *
 * Un `Boolean` non nul forcerait à choisir entre deux mensonges pour le
 * troisième cas — et le plus probable serait `false`, c'est-à-dire **une
 * accusation sur une simple panne**. Le serveur l'a refusé ; le client aussi.
 */
public data class EntreeDuRegistre(
    /** Le sujet tel qu'il est écrit dans `ONT_DROITS`, sans réinterprétation. */
    public val sujet: String,
    /**
     * La nature telle que le serveur l'a écrite. Gardée brute pour pouvoir
     * afficher une nature que cette version ne connaît pas.
     */
    public val natureBrute: String,
    /**
     * Les clés de droits, dans l'ordre du serveur. Une clé inconnue reste là, en
     * texte : le registre dit ce qui est déclaré, pas ce que l'app comprend.
     */
    public val droits: List<String>,
    public val designe: Boolean?,
    /**
     * Le nom d'usage que porte aujourd'hui le compte désigné par un
     * identifiant, quand le serveur le dit. Champ **additif** : un serveur
     * d'avant ne l'écrit pas, et son absence ne change rien au reste.
     */
    public val nomActuel: String? = null,
) {
    /** Comment le sujet est déclaré dans `ONT_DROITS`. */
    public enum class Nature(public val cle: String) {
        /** Un nom d'usage — `@gloiiire_`. */
        NOM("nom"),

        /** L'identifiant interne d'un compte. */
        IDENTIFIANT("identifiant"),
    }

    /**
     * `null` quand le serveur nomme une nature que cette version ne connaît
     * pas. On affiche alors [natureBrute] plutôt que d'en deviner une.
     */
    public val nature: Nature? get() = Nature.entries.firstOrNull { it.cle == natureBrute }
}

/**
 * Ce qui peut empêcher de lire des droits — distinct d'une réponse vide.
 *
 * « Aucun droit » est une **réponse** : la liste vide que le serveur rend pour
 * presque tous les comptes. Ce type-ci dit l'autre chose — *on n'a pas pu
 * demander* —, pour que l'appelant ne confonde jamais les deux.
 *
 * L'écran du registre en a besoin : un refus et une panne n'appellent pas le
 * même geste. On ne propose pas « Réessayer » à qui n'a pas le droit.
 */
public sealed interface EchecDeDroits {
    /** Pas de session, ou une session que le serveur refuse (401). */
    public data object NonConnecte : EchecDeDroits

    /** Le compte n'a pas le droit de lire ce qu'il demande (403). */
    public data object Refuse : EchecDeDroits

    /** Le réseau n'a pas répondu. */
    public data object Injoignable : EchecDeDroits

    /** Le serveur a répondu autre chose, ou un corps illisible. */
    public data class Serveur(public val statut: Int) : EchecDeDroits
}

/**
 * Une lecture de droits qui n'a pas abouti.
 *
 * `motif` et non `cause`, pour la même raison que `ErreurDeCompte` :
 * `Throwable` a déjà un `cause`, qui désigne l'erreur sous-jacente.
 */
public class ErreurDeDroits(public val motif: EchecDeDroits) : Exception(motif.toString())

/**
 * Le port : demander au serveur les droits du compte, et le registre entier.
 *
 * `ontkit` ne parle pas au réseau — c'est la règle du module. L'adaptateur HTTP
 * vit dans `ontdata` (`ServiceDesDroits`), et une épreuve injecte le sien.
 */
public interface RightsRepository {
    /**
     * Les droits du **porteur du jeton** — `GET /droits`. Jamais ceux d'un
     * autre : nul n'a à connaître ceux d'un autre.
     *
     * Lève [ErreurDeDroits].
     */
    public suspend fun droitsPropres(): Set<String>

    /**
     * Le registre entier — `GET /administration/droits`. Exige le droit
     * [DroitDuCompte.ADMINISTRATION], et lève [EchecDeDroits.Refuse] sans lui.
     */
    public suspend fun registre(): List<EntreeDuRegistre>
}

/**
 * Ce que l'onglet Compte montre des droits — et surtout, quand il cesse de le
 * montrer.
 *
 * ## Ce n'est pas une garde
 *
 * Le serveur refuse le registre en 403 à qui n'a pas le droit, quoi que l'app
 * affiche. Cet objet ne fait que **ne pas proposer** ce qui serait refusé. D'où
 * son défaut : **vide sur toute panne**. Une panne de `/droits` ne peut donc que
 * masquer une entrée — jamais en ouvrir une.
 *
 * ## Pourquoi une fonction qui *rend*, et pas un état qu'elle *garde*
 *
 * iOS garde les droits dans `AccountModel`. Android n'a pas de modèle de compte :
 * l'état vit dans l'écran des onglets, en `mutableStateOf`. Une fonction qui
 * rend l'ensemble entier, et que l'appelant **assigne**, porte la règle qui
 * compte le plus par construction :
 *
 * > ==Une lecture qui échoue retire une entrée déjà affichée.==
 *
 * Il n'y a pas de chemin où l'ancien ensemble survit : chaque lecture le
 * remplace, et une panne le remplace par du vide.
 */
public object DroitsAffiches {

    /**
     * Les droits à montrer, après une lecture.
     *
     * Sans session, **rien n'est demandé** au serveur : un appel qui ne peut que
     * rendre 401 coûte un aller-retour et ne dit rien.
     */
    public suspend fun lire(connecte: Boolean, service: RightsRepository?): Set<String> {
        if (!connecte || service == null) return emptySet()
        return try {
            service.droitsPropres()
        } catch (annulation: CancellationException) {
            // Une annulation n'est pas une panne : l'écran est parti, ou une
            // lecture plus neuve a pris la place. La transformer en « aucun
            // droit » ferait assigner un vide après coup, par-dessus elle.
            throw annulation
        } catch (_: Exception) {
            emptySet()
        }
    }

    /** Vrai si l'ensemble ouvre le registre des droits. */
    public fun peutAdministrer(droits: Set<String>): Boolean =
        DroitDuCompte.ADMINISTRATION in droits
}

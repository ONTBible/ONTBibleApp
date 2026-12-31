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
    public const val WORKSHOP: String = "atelier"

    /**
     * Lire le registre des droits — *qui* porte *quoi*.
     *
     * Distinct de l'atelier, et ce n'est pas un détail : l'atelier n'expose que
     * le texte de l'auteur, le registre expose des données **d'autres comptes**.
     */
    public const val ADMINISTRATION: String = "administration"

    /**
     * Lire l'atelier **avant les testeurs** — le pendant de
     * `AccountRight.workshopPreview` d'iOS (#623, `Droit::PreviewWorkshop` au
     * backend).
     *
     * Connu pour être **nommé** (« Essai »), pas pour être accordé : il reste
     * hors de [GestionDesDroits.DROITS_CONNUS] tant que Gloire n'a pas décidé
     * que l'écran le propose.
     */
    public const val WORKSHOP_PREVIEW: String = "atelier-essai"

    // ## « atelier » devient « workshop » — en douceur (24 décembre 2026)
    //
    // Le backend accepte désormais les deux noms en entrée et continue
    // d'émettre les anciens, pour que les apps d'avant gardent l'accès. Le jour
    // où l'émission basculera — décision de Gloire, une fois toutes les
    // versions installées capables de lire les deux —, l'app doit déjà
    // reconnaître les nouveaux. Elle émet toujours les anciens : un backend non
    // redéployé refuserait `workshop` en 422.
    private val NEW_NAMES: Map<String, String> = mapOf(
        "workshop" to WORKSHOP,
        "workshop-preview" to WORKSHOP_PREVIEW,
    )

    /** Le nom qu'emploie l'app pour un droit reçu sous l'un ou l'autre nom. */
    public fun canonical(right: String): String = NEW_NAMES[right] ?: right

    /** [canonical] sur une liste reçue, sans doublon si le serveur portait les deux noms. */
    public fun canonical(rights: List<String>): List<String> = rights.map(::canonical).distinct()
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
    /**
     * Ce que `ONT_DROITS` donne à ce sujet — **intouchable depuis les apps**.
     * L'écran l'affiche comme acquis, cadenas et « socle », jamais comme un
     * interrupteur.
     *
     * `null` sur un serveur d'avant la gestion des droits (#453), qui ne
     * l'écrit pas. Ce n'est pas « aucun socle » : c'est « on ne sait pas », et
     * l'écran ne propose alors aucun interrupteur.
     */
    public val socle: List<String>? = null,
    /**
     * Ce qui a été accordé depuis les apps, et peut y être retiré. Même
     * réserve que [socle] : `null` veut dire « serveur d'avant », pas « rien ».
     */
    public val accordes: List<String>? = null,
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

    /**
     * Le serveur a refusé la demande elle-même (422) : sujet mal formé, ou
     * droit inconnu. **Rien n'a été écrit.** [message] est celui du serveur,
     * affiché tel quel sous le champ — « sujet refusé », « droit inconnu ».
     */
    public data class Invalide(public val message: String) : EchecDeDroits
}

/**
 * Ce que le serveur rend après un accord — `PUT /administration/droits`.
 *
 * C'est **cet** état que l'écran affiche ensuite, et non celui qu'il avait
 * demandé : le serveur ne retire jamais le [socle], quoi que dise la demande.
 */
public data class ResultatDAccord(
    public val sujet: String,
    public val natureBrute: String,
    public val avant: List<String>,
    public val accordes: List<String>,
    public val socle: List<String>,
)

/**
 * Une ligne du journal des droits — `GET /administration/journal`.
 *
 * Le serveur rend le journal **du plus récent au plus ancien** (contrat du port
 * `journal`, `backend/src/domain/ports.rs`) ; l'écran garde cet ordre.
 */
public data class ChangementDeDroits(
    /** RFC 3339, tel que le serveur l'écrit. */
    public val quand: String,
    /**
     * L'**identifiant** du compte qui a fait le changement — pas un nom
     * d'usage : le serveur écrit `par.0`. L'écran l'affiche tel quel, sans
     * inventer de nom.
     */
    public val par: String,
    public val sujet: String,
    public val natureBrute: String,
    public val avant: List<String>,
    public val apres: List<String>,
)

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

    /**
     * Pose ce que [sujet] porte **par accord** — `PUT /administration/droits`.
     *
     * [droits] est l'**état voulu**, pas un ajout : la requête est idempotente,
     * et une liste vide retire tout ce qui a été accordé. Le socle n'est jamais
     * retiré, quoi que contienne la liste.
     */
    public suspend fun accorder(sujet: String, droits: Set<String>): ResultatDAccord

    /** Les derniers changements, du plus récent au plus ancien. */
    public suspend fun journal(): List<ChangementDeDroits>
}

/**
 * Les règles de l'écran qui rend le registre modifiable — sans Compose, pour
 * qu'elles s'éprouvent seules.
 *
 * Choix de Gloire du 10 décembre 2026, validés au sélecteur (« Oui, comme
 * proposé ») et relayés par iOS : une ligne par droit connu ; le socle
 * verrouillé ; un interrupteur pour le reste ; et **aucun optimisme**.
 */
public object GestionDesDroits {

    /** Les droits que l'écran sait nommer — une ligne chacun, par personne. */
    public val DROITS_CONNUS: List<String> =
        listOf(DroitDuCompte.WORKSHOP, DroitDuCompte.ADMINISTRATION)

    /** Ce qu'une ligne de droit montre pour une personne donnée. */
    public sealed interface Ligne {
        /** Donné par `ONT_DROITS` : cadenas et « socle », jamais un interrupteur. */
        public data object DuSocle : Ligne

        /** Un interrupteur, dans l'état que le **serveur** a rendu. */
        public data class Interrupteur(public val accorde: Boolean) : Ligne

        /**
         * Le serveur ne dit ni le socle ni l'accordé (backend d'avant #453) :
         * on montre si le droit est porté, sans rien proposer de changer.
         */
        public data class Lecture(public val porte: Boolean) : Ligne
    }

    /** La ligne du [droit] pour [entree]. */
    public fun ligne(entree: EntreeDuRegistre, droit: String): Ligne {
        val socle = entree.socle
        val accordes = entree.accordes
        if (socle == null || accordes == null) return Ligne.Lecture(droit in entree.droits)
        if (droit in socle) return Ligne.DuSocle
        return Ligne.Interrupteur(droit in accordes)
    }

    /**
     * L'état voulu qu'envoie un interrupteur : `accordes ∪ {droit}` pour
     * activer, `accordes \ {droit}` pour retirer.
     *
     * Calculé depuis ce que le serveur a rendu ([accordes]), jamais depuis un
     * état local : c'est ce qui rend la requête juste même si l'écran a été
     * ouvert il y a longtemps — le `PUT` est idempotent.
     */
    public fun etatVoulu(accordes: Collection<String>, droit: String, activer: Boolean): Set<String> =
        if (activer) accordes.toSet() + droit else accordes.toSet() - droit

    /**
     * Ce qu'envoie « Ajouter une personne » : les droits cochés, **unis** à ce
     * que la personne a déjà reçu par accord si elle est dans le registre.
     *
     * ## Sans l'union, ajouter retirait
     *
     * La route pose un **état**, pas un ajout. « Ajouter l'administration » à
     * qui porte déjà l'atelier aurait envoyé `["administration"]` — et retiré
     * l'atelier. Règle d'iOS, alignée avant la fusion de #460.
     *
     * Le sujet se compare **sans la casse** : `@Lecteur` et `@lecteur` sont le
     * même nom pour le serveur, comme un identifiant en majuscules.
     */
    public fun droitsAEnvoyer(saisie: String, coches: Set<String>, registre: List<EntreeDuRegistre>): Set<String> {
        val existante = registre.firstOrNull { it.sujet.equals(saisie.trim(), ignoreCase = true) }
        return coches + existante?.accordes.orEmpty()
    }

    /**
     * Qui a fait un changement, lisiblement. `par` est un identifiant de
     * compte : on montre le **nom actuel** que le registre connaît déjà pour cet
     * identifiant — sans requête de plus —, sinon ses huit premiers caractères
     * suivis de « … ». Un UUID entier ne se lit pas. Règle d'iOS.
     */
    public fun auteur(par: String, registre: List<EntreeDuRegistre>): String {
        val nom = registre.firstOrNull {
            it.nature == EntreeDuRegistre.Nature.IDENTIFIANT && it.sujet.equals(par, ignoreCase = true)
        }?.nomActuel
        return nom ?: if (par.length > 8) par.take(8) + "…" else par
    }

    /**
     * Le journal, du plus récent au plus ancien. Le serveur le rend déjà ainsi
     * (contrat du port) ; trier coûte peu et ne change pas un journal juste —
     * iOS fait de même. Une date illisible part à la fin, dans son ordre.
     */
    public fun trierLeJournal(journal: List<ChangementDeDroits>): List<ChangementDeDroits> =
        journal.sortedByDescending { runCatching { java.time.Instant.parse(it.quand) }.getOrNull() }

    /**
     * L'entrée telle que le serveur l'a rendue après un accord : `droits` est
     * l'effectif, donc `socle ∪ accordés`.
     */
    public fun apresAccord(entree: EntreeDuRegistre, resultat: ResultatDAccord): EntreeDuRegistre =
        entree.copy(
            droits = (resultat.socle + resultat.accordes).distinct(),
            socle = resultat.socle,
            accordes = resultat.accordes,
        )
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

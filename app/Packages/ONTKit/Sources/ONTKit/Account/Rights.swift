import Foundation

// MARK: - Les droits d'un compte, et le registre qui les accorde

/// Un droit que le serveur accorde à un compte, tel qu'il le nomme.
///
/// Les clés sont celles de `Droit::cle()` côté backend
/// (`backend/src/domain/droits.rs`). Elles sont un **contrat** : le serveur les
/// écrit en minuscules, sans `rename`, et un renommage là-bas rendrait ici une
/// clé inconnue — donc un droit que l'app ne verrait plus.
///
/// Une clé que cette version ne connaît pas n'est **pas** une erreur : c'est un
/// serveur plus récent que l'app. Elle reste lisible comme texte dans le
/// registre, et ne donne accès à rien ici.
public enum AccountRight {
    /// Lire le corpus de l'atelier — les unités `in-writing/` qui ne sortent pas.
    public static let workshop = "atelier"
    /// Lire le registre des droits — *qui* porte *quoi*.
    ///
    /// Distinct de l'atelier, et ce n'est pas un détail : l'atelier n'expose que
    /// le texte de l'auteur, le registre expose des données **d'autres
    /// comptes**.
    public static let administration = "administration"
}

/// Une ligne du registre des droits, telle que `GET /administration/droits` la
/// rend.
///
/// # La colonne qui justifie l'écran à elle seule
///
/// `designates` dit si le sujet déclaré correspond à un compte réel. C'est la
/// seule façon de voir une faute que **rien d'autre ne peut attraper** :
/// `@gloiiire=atelier` est syntaxiquement parfait, entre dans le registre, et le
/// démarrage du serveur annonce `anomalies=0` — alors que le nom d'usage réel
/// est `@gloiiire_`.
///
/// # Trois états, et le troisième n'est pas un détail
///
/// | `designates` | ce que ça veut dire |
/// |---|---|
/// | `true` | un compte porte ce sujet aujourd'hui |
/// | `false` | aucun — faute de frappe, ou nom pas encore choisi |
/// | `nil` | **on n'a pas pu vérifier** : la table n'a pas répondu |
///
/// Un `Bool` non facultatif aurait forcé à choisir entre deux mensonges pour
/// le troisième cas. Le serveur l'a refusé ; le client le refuse aussi.
public struct RegistryEntry: Sendable, Equatable, Identifiable {
    /// Comment le sujet est déclaré dans `ONT_DROITS`.
    public enum Kind: String, Sendable, Equatable {
        /// Un nom d'usage — `@gloiiire_`.
        case name = "nom"
        /// L'identifiant interne d'un compte.
        case identifier = "identifiant"
    }

    /// Le sujet tel qu'il est écrit dans `ONT_DROITS`, sans réinterprétation.
    public let subject: String
    /// `nil` quand le serveur nomme une nature que cette version ne connaît pas.
    /// On affiche alors la valeur brute plutôt que d'en deviner une.
    public let kind: Kind?
    /// La nature telle que le serveur l'a écrite — gardée pour l'affichage d'une
    /// nature inconnue.
    public let rawKind: String
    /// Les clés de droits, dans l'ordre du serveur. Une clé inconnue reste là,
    /// en texte : le registre dit ce qui est déclaré, pas ce que l'app comprend.
    public let rights: [String]
    public let designates: Bool?
    /// Le nom d'usage que porte aujourd'hui le compte désigné par un
    /// identifiant, quand le serveur le dit. Champ **additif** : un serveur
    /// d'avant ne l'écrit pas, et son absence ne change rien au reste.
    public let currentName: String?

    public var id: String { "\(rawKind):\(subject)" }

    /// Le sujet tel qu'on l'écrirait dans `ONT_DROITS` — avec l'arobase pour un
    /// nom d'usage.
    ///
    /// Le serveur rend le nom **nu** (`gloiiire_`), alors que la configuration
    /// l'écrit `@gloiiire_` et que l'en-tête du profil l'affiche ainsi. Montrer
    /// la forme nue obligeait à comparer deux écritures d'une même chose ;
    /// montrer `@gloiiire_` se recopie tel quel dans la configuration.
    ///
    /// C'est la règle du site, `SujetDuRegistre::tel_qu_ecrit()` dans
    /// `ONTBibleWebapp/src/domaine/administration.rs` — l'app s'en écartait, et
    /// la capture de l'auteur du 10 décembre 2026 l'a montré.
    public var asWritten: String {
        kind == .name ? "@\(subject)" : subject
    }

    public init(
        subject: String,
        rawKind: String,
        rights: [String],
        designates: Bool?,
        currentName: String? = nil
    ) {
        self.subject = subject
        self.rawKind = rawKind
        self.kind = Kind(rawValue: rawKind)
        self.rights = rights
        self.designates = designates
        self.currentName = currentName
    }
}

/// Ce qui peut empêcher de lire des droits — distinct d'une réponse vide.
///
/// « Aucun droit » est une **réponse** : la liste vide que le serveur rend pour
/// presque tous les comptes. Ce type-ci dit l'autre chose — *on n'a pas pu
/// demander* —, pour que l'appelant ne confonde jamais les deux.
public enum RightsError: Error, Equatable, Sendable {
    /// Pas de session, ou une session que le serveur refuse (401).
    case notSignedIn
    /// Le compte n'a pas le droit de lire ce qu'il demande (403).
    case forbidden
    /// Le réseau n'a pas répondu.
    case offline
    /// Le serveur a répondu autre chose, ou un corps illisible.
    case server(Int)
}

/// Le port : demander au serveur les droits du compte, et le registre entier.
///
/// ONTKit ne connaît pas `URLSession` — c'est la règle du paquet. L'adaptateur
/// HTTP vit dans ONTData (`HTTPRightsService`), et une épreuve peut injecter le
/// sien sans réseau.
public protocol RightsService: Sendable {
    /// Les droits du **porteur du jeton** — `GET /droits`. Jamais ceux d'un
    /// autre : « nul n'a à connaître ceux d'un autre ».
    func ownRights() async throws -> Set<String>
    /// Le registre entier — `GET /administration/droits`. Exige le droit
    /// `administration`, et rend `RightsError.forbidden` sans lui.
    func registry() async throws -> [RegistryEntry]
}

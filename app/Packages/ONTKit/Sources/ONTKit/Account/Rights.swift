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
    /// Lire le canal **essai** de l'atelier — celui de l'auteur, en avance sur
    /// les testeurs (branche `lambda-atelier-essai` du dépôt privé).
    ///
    /// Absent de ``all`` : l'écran le nomme quand un compte le porte, sans
    /// proposer de l'accorder. L'accorder depuis l'app reste à décider par
    /// l'auteur.
    public static let workshopPreview = "atelier-essai"

    /// Les droits que l'écran du registre propose, dans l'ordre où il les
    /// montre.
    public static let all = [workshop, administration]

    /// Les noms que les clés prennent depuis le renommage atelier → workshop
    /// (#929). Le serveur les accepte en entrée mais émet encore les anciens ;
    /// le jour où il émettra les neufs, cette version doit les reconnaître.
    static let renamedKeys = ["workshop": workshop, "workshop-preview": workshopPreview]

    /// La clé sous le nom que cette version compare — l'ancien, celui qu'émet
    /// le serveur et qu'elle renvoie dans un `PUT` : un backend non redéployé
    /// refuserait le neuf.
    public static func canonical(_ key: String) -> String {
        renamedKeys[key] ?? key
    }

    /// Une liste de clés lue du serveur, ramenée aux noms comparés, sans
    /// doublon et dans l'ordre reçu.
    public static func canonical(_ keys: [String]) -> [String] {
        var seen = Set<String>()
        return keys.map(canonical).filter { seen.insert($0).inserted }
    }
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

    /// Les droits que le **socle** donne (`ONT_DROITS`) : aucun écran ne les
    /// retire.
    ///
    /// `nil` quand le serveur ne le dit pas, comme avant le 10 décembre 2026.
    /// « On ne sait pas » n'est pas « aucun » : le lire comme un ensemble vide
    /// ferait proposer de retirer ce que la route ne retirera pas. La ligne
    /// reste alors en lecture seule.
    public let baseRights: Set<String>?

    /// Les droits **accordés** depuis une app, en plus du socle. `nil` pour la
    /// même raison.
    public let grantedRights: Set<String>?

    public var id: String { "\(rawKind):\(subject)" }

    /// Le nom actuel tel qu'un nom d'usage s'écrit, avec son arobase. Le
    /// serveur le rend sans (`gloiiire_`, mesuré le 10 décembre 2026 sur
    /// l'écran de Gloire), alors que partout ailleurs on écrit `@gloiiire_`.
    public var currentNameAsWritten: String? {
        currentName.map { $0.hasPrefix("@") ? $0 : "@\($0)" }
    }

    /// La ligne dit d'où viennent ses droits : elle peut se modifier.
    public var isEditable: Bool { baseRights != nil && grantedRights != nil }

    /// Un droit du socle ne se bascule pas, ni celui d'une ligne qui ne dit
    /// pas son socle : la route ne le retirerait pas, et l'écran mentirait.
    public func canToggle(_ right: String) -> Bool {
        guard let baseRights, grantedRights != nil else { return false }
        return !baseRights.contains(right)
    }

    /// Les accords à envoyer pour que `right` vaille `on` : l'**état voulu**,
    /// pas un ajout. `nil` quand ce droit ne se bascule pas.
    public func grants(setting right: String, to on: Bool) -> Set<String>? {
        guard canToggle(right), let grantedRights else { return nil }
        return on ? grantedRights.union([right]) : grantedRights.subtracting([right])
    }

    /// La même ligne, telle que le serveur l'a rendue après un changement.
    public func applying(_ change: RightsChange) -> RegistryEntry {
        RegistryEntry(
            subject: subject,
            rawKind: rawKind,
            rights: change.base.union(change.granted).sorted(),
            designates: designates,
            currentName: currentName,
            baseRights: change.base,
            grantedRights: change.granted
        )
    }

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
        currentName: String? = nil,
        baseRights: Set<String>? = nil,
        grantedRights: Set<String>? = nil
    ) {
        self.subject = subject
        self.rawKind = rawKind
        self.kind = Kind(rawValue: rawKind)
        self.rights = rights
        self.designates = designates
        self.currentName = currentName
        self.baseRights = baseRights
        self.grantedRights = grantedRights
    }
}

/// Ce que le serveur rend après un changement de droits : l'état qui fait foi,
/// que l'écran affiche tel quel plutôt que ce qu'il espérait.
public struct RightsChange: Sendable, Equatable {
    public let subject: String
    public let rawKind: String
    public let before: Set<String>
    public let granted: Set<String>
    public let base: Set<String>

    public init(
        subject: String,
        rawKind: String,
        before: Set<String>,
        granted: Set<String>,
        base: Set<String>
    ) {
        self.subject = subject
        self.rawKind = rawKind
        self.before = before
        self.granted = granted
        self.base = base
    }
}

/// Une ligne du journal des droits : qui a changé quoi, pour qui, et quand.
public struct RightsJournalEntry: Sendable, Equatable, Identifiable {
    /// `nil` quand l'horodatage du serveur ne se lit pas. L'entrée reste, sans
    /// date, plutôt que de disparaître du journal.
    public let date: Date?
    /// L'identifiant du compte qui a fait le changement.
    public let author: String
    public let subject: String
    public let rawKind: String
    public let before: Set<String>
    public let after: Set<String>

    public init(
        date: Date?,
        author: String,
        subject: String,
        rawKind: String,
        before: Set<String>,
        after: Set<String>
    ) {
        self.date = date
        self.author = author
        self.subject = subject
        self.rawKind = rawKind
        self.before = before
        self.after = after
    }

    public var id: String {
        let instant = date.map { "\($0.timeIntervalSince1970)" } ?? "?"
        return "\(instant)|\(author)|\(rawKind):\(subject)|\(after.sorted().joined(separator: ","))"
    }

    /// Le sujet tel qu'on l'écrit : `@nom`, ou l'identifiant.
    public var subjectAsWritten: String {
        rawKind == RegistryEntry.Kind.name.rawValue ? "@\(subject)" : subject
    }

    public var added: [String] { after.subtracting(before).sorted() }
    public var removed: [String] { before.subtracting(after).sorted() }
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
    /// 422 : le serveur a refusé la demande, un sujet mal écrit ou un droit
    /// inconnu. Porte son message, que l'écran montre tel quel.
    case refused(String)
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
    /// Pose les droits **accordés** à un sujet (`@nom` ou identifiant) : l'état
    /// voulu, pas un ajout. Un ensemble vide retire tout ce qui a été accordé ;
    /// le socle, lui, ne bouge pas.
    func setGrantedRights(_ rights: Set<String>, for subject: String) async throws -> RightsChange
    /// Le journal des changements, le plus récent d'abord.
    func journal() async throws -> [RightsJournalEntry]
}

extension Array where Element == RegistryEntry {
    /// La ligne qu'un sujet saisi désigne déjà, au mieux de ce que l'app sait
    /// comparer : sans la casse, comme le serveur range les noms et les
    /// identifiants.
    public func entry(matching input: String) -> RegistryEntry? {
        let wanted = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return first { $0.asWritten.lowercased() == wanted }
    }

    /// Les accords à envoyer pour **ajouter** ces droits à un sujet.
    ///
    /// L'union avec ce qu'il a déjà : la route pose un état et non un ajout, et
    /// « ajouter l'administration » à qui a déjà l'atelier le lui aurait
    /// retiré.
    public func grants(adding rights: Set<String>, to input: String) -> Set<String> {
        rights.union(entry(matching: input)?.grantedRights ?? [])
    }
}

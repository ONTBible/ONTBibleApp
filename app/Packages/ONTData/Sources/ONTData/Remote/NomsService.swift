import Foundation
import ONTKit

/// Demande au serveur si un nom d'usage est libre.
///
/// # Où cette couche vit, et pourquoi
///
/// `VerificateurDeNom` (dans ONTKit) tient le **rythme** — quand demander,
/// quoi ignorer. Ce service-ci tient le **transport** — quelle URL, quel
/// jeton, comment lire la réponse. Les séparer n'est pas une élégance : c'est
/// ce qui permet d'éprouver le debounce sans réseau, en injectant une
/// fonction, et de mesurer qu'une requête **n'a pas** eu lieu.
///
/// > ONTKit ne connaît pas `URLSession`. C'est la règle du paquet, et c'est
/// > elle qui rend ses épreuves rapides et déterministes.
///
/// # La réponse du serveur
///
/// ```json
/// { "disponible": true, "le_mien": false, "refuse": null }
/// ```
///
/// `snake_case` littéral, sans `rename`. **C'est un contrat**, pas un détail de
/// sérialisation : le backend écrit ses champs tels quels, et un
/// `#[serde(rename_all)]` posé là-bas ne casserait ni sa compilation ni ses
/// tests — il rendrait à l'app une réponse qu'elle lirait comme un refus.
public struct NomsService: Sendable {
    private let origine: URL
    private let jeton: @Sendable () async -> String?
    private let session: URLSession

    public init(
        origine: URL,
        jeton: @escaping @Sendable () async -> String?,
        session: URLSession = .shared
    ) {
        self.origine = origine
        self.jeton = jeton
        self.session = session
    }

    /// Ce que le serveur rend, tel qu'il l'écrit.
    private struct Reponse: Decodable {
        let disponible: Bool
        let le_mien: Bool
        let refuse: String?
    }

    /// Interroge le serveur, et traduit sa réponse en état d'écran.
    ///
    /// ## Toute panne devient `.silence`, jamais un refus
    ///
    /// > **Le client guide, le serveur garde.**
    ///
    /// Un réseau coupé, un jeton expiré, un corps illisible : aucun ne dit que
    /// le nom est pris. Les traduire en `.pris` bloquerait le bouton d'un
    /// lecteur dont le nom est libre — et le serveur refusera de toute façon un
    /// nom pris, puisque c'est lui qui réserve.
    public func disponibilite(de nom: String) async -> DisponibiliteDuNom {
        // Le chemin est encodé : un nom valide n'a que des signes ASCII sûrs,
        // mais la règle peut changer, et un chemin non encodé casserait
        // silencieusement — l'URL deviendrait `nil` et l'appel ne partirait pas.
        guard let chemin = nom.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(.init(charactersIn: "._"))),
              let url = URL(string: "noms/\(chemin)", relativeTo: origine)
        else { return .silence }

        guard let jeton = await jeton() else {
            // Pas de session : on ne peut pas demander. Ce n'est pas un refus
            // — un lecteur non connecté n'a pas de profil à nommer.
            return .silence
        }

        var requete = URLRequest(url: url)
        requete.setValue("Bearer \(jeton)", forHTTPHeaderField: "Authorization")
        requete.timeoutInterval = 8

        do {
            let (corps, reponse) = try await session.data(for: requete)
            guard let http = reponse as? HTTPURLResponse else { return .silence }

            switch http.statusCode {
            case 200:
                let lu = try JSONDecoder().decode(Reponse.self, from: corps)

                // **Le refus de forme passe avant la disponibilité.**
                //
                // Le serveur rend `disponible: false` **et** un `refuse` quand
                // le nom est mal formé : lire la disponibilité d'abord ferait
                // dire « déjà pris » d'un nom que personne ne porte, et le
                // lecteur chercherait un autre nom au lieu de corriger celui-là.
                if let cle = lu.refuse {
                    return .malForme(Self.phrase(pour: cle))
                }
                if lu.le_mien { return .leMien }
                return lu.disponible ? .libre : .pris

            case 401:
                // Le jeton n'est plus bon. `.silence` et non un refus : le
                // lecteur doit pouvoir enregistrer sa bio, et la
                // synchronisation renouvellera son jeton de son côté.
                return .silence

            default:
                return .silence
            }
        } catch {
            return .silence
        }
    }

    /// Traduit la clé de refus du serveur en phrase française.
    ///
    /// ## Pourquoi une clé voyage, et non la phrase
    ///
    /// Le serveur porte déjà une phrase française — mais la faire voyager
    /// voudrait dire que **changer un mot d'interface demande un déploiement
    /// du backend**, et que l'app ne pourrait pas être traduite sans lui.
    ///
    /// La clé est le contrat, la phrase est à chaque liseuse. C'est le même
    /// partage que `Droit::cle()` côté droits.
    ///
    /// Le défaut inconnu retombe sur la règle entière : moins précis, mais
    /// jamais muet — et c'est le cas qui arrive quand un serveur plus neuf que
    /// l'app ajoute un refus.
    static func phrase(pour cle: String) -> String {
        switch cle {
        case "trop-court": String(localized: "Trois signes au moins.")
        case "trop-long": String(localized: "Trente signes au plus.")
        case "signe-interdit": String(localized: "Lettres sans accent, chiffres, point et tiret bas.")
        case "point-au-bord": String(localized: "Ne peut pas commencer ni finir par un point.")
        case "points-doubles": String(localized: "Pas deux points de suite.")
        default: String(localized: "Lettres sans accent, chiffres, point et tiret bas, de 3 à 30 signes.")
        }
    }
}

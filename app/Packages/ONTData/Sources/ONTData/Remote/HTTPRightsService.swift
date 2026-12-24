import Foundation
import ONTKit

/// Demande au serveur les droits du compte, et le registre qui les accorde.
///
/// # Où cette couche vit, et pourquoi
///
/// Le port `RightsService` est dans ONTKit, qui ne connaît pas `URLSession`.
/// Ce type-ci tient le **transport** — quelle URL, quel jeton, comment lire la
/// réponse — et rien d'autre. C'est ce qui permet à `AccountModel` d'être
/// éprouvé avec un service injecté, sans réseau.
///
/// # Les deux réponses, telles que le serveur les écrit
///
/// ```json
/// GET /droits                  { "compte": "<uuid>", "droits": ["atelier", "administration"] }
/// GET /administration/droits   { "sujets": [ { "sujet": "@gloiiire_", "nature": "nom",
///                                              "droits": ["atelier"], "designe": true } ] }
/// ```
///
/// `snake_case` littéral, sans `rename`. **C'est un contrat** : le backend
/// écrit ses champs tels quels (`backend/src/interface/mod.rs`, `droits` et
/// `administration_droits`). Un `#[serde(rename_all)]` posé là-bas ne
/// casserait ni sa compilation ni ses tests — il rendrait ici un corps illisible,
/// donc une section « Administrer » qui disparaît sans un mot.
///
/// # Le jeton vient d'`APIClient.jetonValide()`
///
/// Comme l'atelier et le service des noms, et pour la même raison : un second
/// chemin de rafraîchissement aurait ses propres courses, et le `refreshTask`
/// qui en garde une seule à la fois ne protégerait plus que la moitié des
/// appels.
public struct HTTPRightsService: RightsService {
    private let origin: URL
    /// Ce qui rend le jeton — `APIClient.jetonValide()`.
    ///
    /// **`throws`, et pas un `String?` qui écrase tout en `nil`.** La première
    /// forme recevait `{ try? await api.jetonValide() }` : une coupure pendant
    /// le renouvellement devenait `nil`, que ce service lisait comme « pas de
    /// session ». Hors ligne, jeton expiré, le registre disait donc « La
    /// session a expiré » à quelqu'un dont la session allait très bien.
    ///
    /// Trois issues, et chacune garde sa phrase : `nil` (pas de session), une
    /// coupure (`AccountError.offline`), un refus (`.unauthorized`).
    private let token: @Sendable () async throws -> String?
    private let session: URLSession

    public init(
        origin: URL,
        token: @escaping @Sendable () async throws -> String?,
        session: URLSession = .shared
    ) {
        self.origin = origin
        self.token = token
        self.session = session
    }

    private struct OwnRightsBody: Decodable {
        let compte: String
        let droits: [String]
    }

    private struct RegistryBody: Decodable {
        struct Line: Decodable {
            let sujet: String
            let nature: String
            let droits: [String]
            /// `null` veut dire « on n'a pas pu vérifier ». Le décoder en `Bool?`
            /// est ce qui le garde distinct de `false`.
            let designe: Bool?
            /// Additif, et facultatif : un serveur d'avant ne l'écrit pas.
            let nom_actuel: String?
            // Absents d'un serveur d'avant le 10 décembre 2026 : `nil`, et non
            // un ensemble vide. Voir `RegistryEntry.baseRights`.
            let socle: [String]?
            let accordes: [String]?
        }
        let sujets: [Line]
    }

    private struct ChangeBody: Decodable {
        let sujet: String
        let nature: String
        let avant: [String]
        let accordes: [String]
        let socle: [String]
    }

    private struct JournalBody: Decodable {
        struct Entry: Decodable {
            let quand: String
            let par: String
            let sujet: String
            let nature: String
            let avant: [String]
            let apres: [String]
        }
        let entrees: [Entry]
    }

    private struct ErrorBody: Decodable {
        let error: String
    }

    private struct GrantRequest: Encodable {
        let sujet: String
        let droits: [String]
    }

    // Chaque clé reçue passe par `AccountRight.canonical` : `workshop` se lit
    // comme `atelier` depuis #929, pour qu'un serveur qui émettra le nom neuf
    // ne retire rien à cette version.
    public func ownRights() async throws -> Set<String> {
        let body: OwnRightsBody = try await get("droits")
        return Set(AccountRight.canonical(body.droits))
    }

    public func registry() async throws -> [RegistryEntry] {
        let body: RegistryBody = try await get("administration/droits")
        return body.sujets.map {
            RegistryEntry(
                subject: $0.sujet,
                rawKind: $0.nature,
                rights: AccountRight.canonical($0.droits),
                designates: $0.designe,
                currentName: $0.nom_actuel,
                baseRights: $0.socle.map { Set(AccountRight.canonical($0)) },
                grantedRights: $0.accordes.map { Set(AccountRight.canonical($0)) }
            )
        }
    }

    public func setGrantedRights(_ rights: Set<String>, for subject: String) async throws -> RightsChange {
        // Triés : le même état voulu donne toujours la même requête.
        let json = try JSONEncoder().encode(GrantRequest(sujet: subject, droits: rights.sorted()))
        let body: ChangeBody = try await send("PUT", "administration/droits", json: json)
        return RightsChange(
            subject: body.sujet,
            rawKind: body.nature,
            before: Set(AccountRight.canonical(body.avant)),
            granted: Set(AccountRight.canonical(body.accordes)),
            base: Set(AccountRight.canonical(body.socle))
        )
    }

    public func journal() async throws -> [RightsJournalEntry] {
        let body: JournalBody = try await get("administration/journal")
        return body.entrees
            .map {
                RightsJournalEntry(
                    date: Self.date(fromRFC3339: $0.quand),
                    author: $0.par,
                    subject: $0.sujet,
                    rawKind: $0.nature,
                    before: Set(AccountRight.canonical($0.avant)),
                    after: Set(AccountRight.canonical($0.apres))
                )
            }
            // Le plus récent d'abord, quel que soit l'ordre du serveur ; une
            // entrée sans date lisible ferme la marche.
            .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }

    /// RFC 3339, avec la fraction de seconde que le backend écrit jusqu'à la
    /// nanoseconde. `ISO8601DateFormatter` ne lit pas neuf décimales : on les
    /// retire, une date d'affichage n'en a pas besoin.
    static func date(fromRFC3339 text: String) -> Date? {
        let withoutFraction = text.replacingOccurrences(
            of: #"\.[0-9]+"#, with: "", options: .regularExpression)
        return ISO8601DateFormatter().date(from: withoutFraction)
    }

    /// Un `GET` authentifié, et la traduction de son statut.
    ///
    /// ## Un 404 n'est pas « aucun droit »
    ///
    /// C'est un serveur d'avant ces routes — le cas normal pendant la fenêtre où
    /// l'app est en avance sur le backend, qui ne se déploie que depuis
    /// `app-store`. On le rend comme une panne de serveur, et l'appelant masque
    /// la section : ne rien montrer est vrai, inventer une liste vide le serait
    /// moins.
    private func get<Body: Decodable>(_ path: String) async throws -> Body {
        try await send("GET", path, json: nil)
    }

    private func send<Body: Decodable>(
        _ method: String, _ path: String, json: Data?
    ) async throws -> Body {
        let jwt: String?
        do {
            jwt = try await token()
        } catch AccountError.offline {
            throw RightsError.offline
        } catch AccountError.unauthorized {
            throw RightsError.notSignedIn
        } catch let erreur as AccountError {
            if case .server(let statut) = erreur { throw RightsError.server(statut) }
            throw RightsError.server(0)
        } catch {
            throw RightsError.server(0)
        }
        guard let jwt else { throw RightsError.notSignedIn }

        var request = URLRequest(url: origin.appending(path: path))
        request.httpMethod = method
        if let json {
            request.httpBody = json
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        request.timeoutInterval = 15
        request.setValue("Bearer \(jwt)", forHTTPHeaderField: "Authorization")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw RightsError.offline
        }

        guard let http = response as? HTTPURLResponse else { throw RightsError.server(0) }
        switch http.statusCode {
        case 200..<300:
            // **Un `JSONDecoder()` nu, et pas `APIClient.decoder`.** Celui-là
            // pose `.convertFromSnakeCase` : il chercherait `nomActuel` là où
            // nos propriétés s'écrivent `nom_actuel`, et le champ facultatif
            // retomberait à `nil` sans un mot. `NomsService` fait le même choix,
            // pour la même raison.
            do {
                return try JSONDecoder().decode(Body.self, from: data)
            } catch {
                // Un corps qu'on ne sait pas lire n'est pas une liste vide.
                throw RightsError.server(http.statusCode)
            }
        case 401:
            throw RightsError.notSignedIn
        case 403:
            throw RightsError.forbidden
        case 422:
            let message = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.error
            throw RightsError.refused(message ?? "")
        default:
            throw RightsError.server(http.statusCode)
        }
    }
}

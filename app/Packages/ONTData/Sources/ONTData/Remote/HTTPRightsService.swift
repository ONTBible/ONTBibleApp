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
        }
        let sujets: [Line]
    }

    public func ownRights() async throws -> Set<String> {
        let body: OwnRightsBody = try await get("droits")
        return Set(body.droits)
    }

    public func registry() async throws -> [RegistryEntry] {
        let body: RegistryBody = try await get("administration/droits")
        return body.sujets.map {
            RegistryEntry(
                subject: $0.sujet,
                rawKind: $0.nature,
                rights: $0.droits,
                designates: $0.designe,
                currentName: $0.nom_actuel
            )
        }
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
        request.httpMethod = "GET"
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
        default:
            throw RightsError.server(http.statusCode)
        }
    }
}

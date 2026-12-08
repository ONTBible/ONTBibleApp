import Foundation
import Testing

@testable import ONTKit

/// La date du profil suit l'écriture.
///
/// ## Le défaut que ces épreuves gardent
///
/// `updatedAt` arbitre entre deux appareils — dernier écrit gagné. Mais rien
/// ne le touchait : la vue écrit directement dans les champs, et l'horodatage
/// restait celui de la dernière connexion. Un profil modifié partait avec une
/// date ancienne, et l'autre appareil le jetait **en silence**.
///
/// Signalé par l'auteur : *« Quand je modifie mon profil sur mon iPhone, iPad
/// ou web, les infos se syncent pas. »*
///
/// ==La règle était pourtant écrite dans `AccountModel`, trente lignes avant
/// l'endroit où le lecteur écrit vraiment.==
struct ProfilDateTests {
    @Test("écrire un champ date le profil")
    func ecrireDate() {
        let avant = Date(timeIntervalSince1970: 0)
        var profil = Profil(prenom: "Gloire", updatedAt: avant)
        profil.prenom = "Yannis"
        #expect(
            profil.updatedAt > avant,
            "la date n'a pas bougé : l'autre appareil jettera ce profil.")
    }

    /// Les sept champs, un par un.
    ///
    /// Un seul oublié suffit à perdre la fusion pour ce champ-là, et le défaut
    /// serait invisible — le profil part, l'autre appareil le jette, rien ne
    /// le dit. ==Une garde qui ne couvre que les champs auxquels on a pensé
    /// est la même faute, un cran plus bas.==
    @Test("les sept champs datent, pas seulement celui qu'on a en tête")
    func lesSeptChamps() {
        let avant = Date(timeIntervalSince1970: 0)
        var vus: [String] = []

        func mesurer(_ nom: String, _ ecrire: (inout Profil) -> Void) {
            var p = Profil(updatedAt: avant)
            ecrire(&p)
            if p.updatedAt > avant { vus.append(nom) }
        }

        mesurer("nomDUsage") { $0.nomDUsage = "gloiiire" }
        mesurer("prenom") { $0.prenom = "Gloire" }
        mesurer("nom") { $0.nom = "Bikouta" }
        mesurer("bio") { $0.bio = "une ligne" }
        mesurer("courriel") { $0.courriel = "a@b.c" }
        mesurer("courrielsConsentis") { $0.courrielsConsentis = Date() }
        mesurer("portrait") { $0.portrait = "portrait.jpg" }

        #expect(
            vus.count == 7,
            "seuls \(vus.count) champs sur 7 datent — manquent ceux hors de \(vus)")
    }

    /// ## Décoder n'est pas modifier
    ///
    /// C'est la moitié qu'on oublierait, et elle est **plus dangereuse** que
    /// l'autre. Si décoder datait, un profil relu depuis le disque au lancement
    /// porterait l'instant présent — et ==écraserait au prochain échange celui
    /// que le lecteur a écrit sur un autre appareil==, sans que rien ne le dise.
    ///
    /// `didSet` ne se déclenche pas dans un initialiseur, ni le mémberwise ni
    /// `init(from:)`. Cette épreuve le fixe, pour qu'un refactor qui passerait
    /// par des affectations après `init` rougisse.
    @Test("décoder un profil ne change pas sa date")
    func decoderNeDatePas() throws {
        let json = #"""
        {"nom_d_usage":"gloiiire","prenom":"Gloire","nom":"Bikouta","bio":"",
         "courriel":"","portrait":null,"updated_at":"2020-01-01T00:00:00Z"}
        """#
        let decodeur = JSONDecoder()
        decodeur.dateDecodingStrategy = .iso8601
        decodeur.keyDecodingStrategy = .convertFromSnakeCase

        let profil = try decodeur.decode(Profil.self, from: Data(json.utf8))
        let attendu = ISO8601DateFormatter().date(from: "2020-01-01T00:00:00Z")!
        #expect(
            abs(profil.updatedAt.timeIntervalSince(attendu)) < 1,
            "décoder a redaté le profil : il écraserait celui d'un autre appareil.")
    }

    /// Construire non plus.
    @Test("construire un profil garde la date qu'on lui donne")
    func construireGardeLaDate() {
        let quand = Date(timeIntervalSince1970: 1_000_000)
        let profil = Profil(prenom: "Gloire", updatedAt: quand)
        #expect(profil.updatedAt == quand)
    }
}

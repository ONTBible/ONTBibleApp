import Foundation
import Testing

@testable import ONTKit

/// Les adresses du site que l'app ne doit **pas** prendre.
///
/// # Ce que cette épreuve garde, et ce qu'elle ne peut pas garder
///
/// Signalé par la session du site, le 9 décembre 2026 : le fichier
/// d'association d'`ontbible.com` donnait à l'app le dernier saut de la
/// connexion web.
///
/// ```text
/// appleid.apple.com → 302 /fr/compte/retour?code=…  non réclamé
///                   → 302 /fr/compte                non réclamé
///                   → 308 /fr/liseuse/compte        RÉCLAMÉ par /fr/liseuse/*
/// ```
///
/// > ==Une autorisation donnée à un préfixe est donnée à tout ce qui finira
/// > dessous.== `/fr/liseuse/*` a été écrit pour des liens de lecture ; il a
/// > avalé une route d'authentification qui n'existait pas à cet endroit quand
/// > on l'a écrit.
///
/// ## La borne qui compte est côté fichier, pas ici
///
/// Il faut le dire nettement, parce que l'inverse serait rassurant et faux :
/// **cette épreuve ne répare pas l'ouverture de l'app.** Sur iOS, le système
/// décide d'ouvrir l'app à partir du seul fichier `apple-app-site-association`,
/// et le code de l'app ne s'exécute qu'**après** la mise au premier plan. Rendre
/// `false` empêche la navigation, pas l'interruption.
///
/// Le correctif réel est donc celui du site — trois exclusions en tête des
/// composants. Ce qui se garde ici est plus modeste et reste utile :
///
/// | | |
/// |---|---|
/// | ce qui est gardé | l'app ne *navigue* pas vers un écran faux |
/// | ce qui ne l'est pas | l'app passe quand même au premier plan |
///
/// Sans ce refus, un lien de compte ferait ouvrir un chapitre nommé
/// « compte » — une erreur silencieuse, par-dessus l'interruption.
@MainActor
@Suite("Les liens du site qui ne sont pas à l'app")
struct LiensQuiNeSontPasALAppTests {

    /// Le domaine, imposé pour l'épreuve.
    ///
    /// ## Sans lui, l'épreuve se serait trompée de vert
    ///
    /// `Router.webBase` lit `ONTWebBaseURL` dans l'`Info.plist` du bundle
    /// principal. Un paquet de tests n'en a pas : `webBase` rend `nil`,
    /// `openWeb` refuse **tout**, et les cinq refus ci-dessous passaient sans
    /// mesurer quoi que ce soit.
    ///
    /// ==Seuls les témoins positifs l'ont dit.== Sans eux, j'aurais commité
    /// cinq épreuves vertes qui gardaient un refus que le code ne faisait pas.
    ///
    /// > Un contrôle qui refuse tout a l'air de marcher jusqu'à ce qu'on lui
    /// > présente ce qu'il devait laisser passer.
    private func ouvre(_ adresse: String) -> Bool {
        Router.webBaseImpose = URL(string: "https://ontbible.com")
        defer { Router.webBaseImpose = nil }

        let routeur = Router()
        guard let url = URL(string: adresse) else {
            Issue.record("adresse illisible : \(adresse)")
            return false
        }
        return routeur.open(url)
    }

    /// **Les trois routes de compte sont refusées.**
    ///
    /// Ce sont celles que la redirection d'Apple traverse. Chacune a sa raison
    /// d'exister côté site, et aucune n'a d'écran correspondant dans l'app.
    @Test("Les routes de compte sont refusées", arguments: [
        "https://ontbible.com/fr/compte",
        "https://ontbible.com/fr/compte/retour?code=abc123",
        "https://ontbible.com/fr/liseuse/compte",
        "https://ontbible.com/fr/webapp/compte",
        "https://ontbible.com/fr/liseuse/compte?state=xyz",
    ])
    func lesRoutesDeCompteSontRefusees(adresse: String) {
        #expect(
            !ouvre(adresse),
            "l'app a pris \(adresse) — elle ouvrira un écran faux"
        )
    }

    /// **Et les liens de lecture passent toujours.**
    ///
    /// Le témoin positif, sans lequel l'épreuve ci-dessus ne mesure rien : un
    /// refus qui refuserait *tout* la rendrait verte en cassant la
    /// fonctionnalité entière.
    ///
    /// > Un contrôle qui ne peut pas distinguer ne mesure pas, il interdit.
    @Test("Les liens de lecture passent", arguments: [
        "https://ontbible.com/fr/lire/bereshit",
        "https://ontbible.com/fr/lire/bereshit/1",
        "https://ontbible.com/fr/lire/bereshit/1?v=3",
    ])
    func lesLiensDeLecturePassent(adresse: String) {
        #expect(
            ouvre(adresse),
            "l'app a refusé \(adresse) — le refus est trop large"
        )
    }

    /// Un domaine qui n'est pas le nôtre n'entre jamais.
    ///
    /// `labibleont.com` redirige vers `ontbible.com` côté web, mais l'app ne
    /// connaît qu'un seul hôte : accepter l'autre ferait prendre un lien que
    /// le fichier d'association ne nous a jamais donné.
    @Test("Un autre domaine n'entre pas")
    func unAutreDomaineNEntrePas() {
        #expect(!ouvre("https://exemple.test/fr/lire/bereshit/1"))
        #expect(!ouvre("https://ontbible.com.exemple.test/fr/lire/bereshit/1"))
    }

    /// Un chemin qui **commence** comme un lien de lecture sans en être un.
    ///
    /// C'est la même forme de défaut que celle du site, retournée : un contrôle
    /// par préfixe laisserait passer `/fr/lirelesnotes/…`.
    @Test("Un préfixe qui ressemble ne suffit pas")
    func unPrefixeQuiRessembleNeSuffitPas() {
        #expect(!ouvre("https://ontbible.com/fr/lirelesnotes/bereshit/1"))
        #expect(!ouvre("https://ontbible.com/fr/li/bereshit/1"))
    }
}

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
        // Les trois arbres de lecture : l'ancien canonique, le nouveau (#204
        // du site, 10 décembre 2026), et l'habillage « application ».
        "https://ontbible.com/fr/liseuse/bible/bereshit/bereshit-1",
        "https://ontbible.com/fr/reader/bible/bereshit/bereshit-1?v=1-3",
        "https://ontbible.com/fr/webapp/bible/bereshit/bereshit-1",
        // La langue n'est pas comparée : les éditions d'interface à venir.
        "https://ontbible.com/en/reader/bible/bereshit/bereshit-1",
        "https://ontbible.com/zh/reader/bible/bereshit",
        // La webapp sur son hôte propre, sans arbre (23 décembre 2026).
        "https://app.ontbible.com/fr/bible/bereshit/bereshit-1?v=2",
        "https://app.ontbible.com/fr/bible/bereshit",
        "https://app.ontbible.com/fr/webapp/bible/bereshit/bereshit-1",
    ])
    func lesLiensDeLecturePassent(adresse: String) {
        #expect(
            ouvre(adresse),
            "l'app a refusé \(adresse) — le refus est trop large"
        )
    }

    /// **Un arbre ne suffit pas, et un préfixe non plus.**
    ///
    /// `reader` seul dit qu'on est dans l'app web, pas qu'on lit : sa page de
    /// compte, son lexique, sa recherche doivent rester au navigateur. Et
    /// `readerx` ne doit pas passer pour `reader` — c'est l'égalité de segment
    /// qui le refuse, et ce cas la garde.
    @Test("Un arbre de lecture sans « bible » n'ouvre rien", arguments: [
        "https://ontbible.com/fr/reader/account",
        "https://ontbible.com/fr/reader/lexicon/bara",
        "https://ontbible.com/en/reader/search",
        "https://ontbible.com/fr/readerx/bible/bereshit/bereshit-1",
        "https://ontbible.com/fr/reader/biblex/bereshit/bereshit-1",
        "https://ontbible.com/fr/autre/bible/bereshit/bereshit-1",
    ])
    func unArbreSansBibleNOuvreRien(adresse: String) {
        #expect(!ouvre(adresse), "l'app a pris \(adresse), qui n'est pas un passage")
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

    /// **La forme canonique ouvre l'app.**
    ///
    /// C'est l'adresse réelle de la page depuis le déménagement du
    /// 29 septembre 2026 : celle qu'on copie d'une barre d'adresse, celle d'un
    /// résultat de moteur, celle d'un aperçu de messagerie.
    ///
    /// Mesuré par la session du site le 9 décembre 2026 : chaque verset
    /// partagé depuis le site produisait un lien qui, chez un lecteur ayant
    /// l'app, **ouvrait l'app sur rien**.
    @Test("La forme canonique du site ouvre l'app", arguments: [
        "https://ontbible.com/fr/liseuse/bible/bereshit",
        "https://ontbible.com/fr/liseuse/bible/bereshit/bereshit-1",
        "https://ontbible.com/fr/liseuse/bible/bereshit/bereshit-1?v=1-3",
        "https://ontbible.com/en/liseuse/bible/bereshit/bereshit-1",
    ])
    func laFormeCanoniqueOuvreLApp(adresse: String) {
        #expect(ouvre(adresse), "l'app a refusé \(adresse) — la forme canonique du site")
    }

    /// **Et `/fr/liseuse/` tout court n'ouvre rien.**
    ///
    /// C'est exactement le préfixe qui a avalé `/fr/liseuse/compte` dans le
    /// fichier d'association, et qui a fait s'ouvrir l'app au milieu d'une
    /// connexion web.
    ///
    /// > ==Une autorisation donnée à un préfixe est donnée à tout ce qui
    /// > finira dessous.==
    ///
    /// Le témoin qui compte : sans lui, « accepter `liseuse` » passerait aussi
    /// bien que « accepter `liseuse/bible` », et la correction serait une
    /// régression.
    @Test("Les autres branches de /liseuse/ restent dehors", arguments: [
        "https://ontbible.com/fr/liseuse/compte",
        "https://ontbible.com/fr/liseuse/lexique/bara",
        "https://ontbible.com/fr/liseuse/rechercher?q=bereshit",
        "https://ontbible.com/fr/liseuse/qahal",
        "https://ontbible.com/fr/liseuse/chuqqot",
    ])
    func lesAutresBranchesDeLiseuseRestentDehors(adresse: String) {
        #expect(!ouvre(adresse), "l'app a pris \(adresse) — ce n'est pas de la lecture")
    }

    /// Les deux formes mènent **au même endroit**.
    ///
    /// C'est l'invariant que les trois plateformes partagent : un passage
    /// partagé depuis un téléphone doit ouvrir le même endroit sur l'autre.
    /// Deux parseurs qui acceptent les deux formes mais les lisent différemment
    /// seraient pires que celui qui en refusait une.
    @Test("Les deux formes désignent le même passage")
    func lesDeuxFormesDesignentLeMemePassage() {
        let ancienne = Router.lectureVisee(["fr", "lire", "bereshit", "bereshit-1"])
        let canonique = Router.lectureVisee(["fr", "liseuse", "bible", "bereshit", "bereshit-1"])

        #expect(ancienne?.livre == canonique?.livre)
        #expect(ancienne?.unite == canonique?.unite)
        #expect(ancienne?.livre == "bereshit")
        #expect(ancienne?.unite == "bereshit-1")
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

    @Test("Ni un autre hôte, ni un préfixe de « bible »", arguments: [
        "https://evil.ontbible.com/fr/bible/bereshit",
        "https://app.example.com/fr/bible/bereshit",
        "https://app.ontbible.com/fr/bibliotheque/bereshit",
        "https://app.ontbible.com/fr/compte",
    ])
    func niUnAutreHoteNiUnPrefixe(adresse: String) {
        #expect(!ouvre(adresse), "l'app a pris \(adresse)")
    }

    @Test("Une base déjà sous app. lit encore le site")
    func uneBaseSousAppLitLeSite() throws {
        let base = try #require(URL(string: "https://app.ontbible.com"))
        #expect(Router.hotesDuSite(base) == ["ontbible.com", "app.ontbible.com"])
    }
}

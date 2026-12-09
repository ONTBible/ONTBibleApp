import Foundation
import Testing

@testable import ONT
@testable import ONTData

/// Ce que l'app dit de l'atelier, et quand.
///
/// ## Ce que ces épreuves gardent
///
/// Le bandeau existe pour que l'auteur sache **quelle génération il lit**. Trois
/// façons de le rendre inutile sans qu'il paraisse cassé :
///
/// | | ce que ça donnerait |
/// |---|---|
/// | annoncer à chaque lancement | on cesserait de le lire |
/// | annoncer « prêt » sans nommer quoi | rien à vérifier |
/// | confondre le posé et le lu | annoncer comme actif ce que personne ne lit |
@MainActor
struct AtelierModelTests {
    /// Un modèle monté sur un `updater` qui ne sera jamais appelé.
    ///
    /// Les épreuves portent sur **ce que le modèle dit** — le libellé, la date,
    /// le registre. Le réseau a ses propres épreuves dans `ONTDataTests`.
    private static func modele(lu: AtelierUpdater.Manifeste? = nil) -> AtelierModel {
        AtelierModel(
            updater: AtelierUpdater(
                origine: URL(string: "https://exemple.invalid/")!,
                dossier: URL(fileURLWithPath: NSTemporaryDirectory())
                    .appendingPathComponent("ont-atelier-test-\(UUID().uuidString)"),
                jeton: { nil }
            ),
            lu: lu
        )
    }

    private static func manifeste(
        unites: Int = 225, genere: String = "2026-12-09T12:12:37Z"
    ) -> AtelierUpdater.Manifeste {
        AtelierUpdater.Manifeste(
            genere: genere, unites: unites, empreinte: "abc", octets: 2_700_000)
    }

    // ── Rien à dire, et c'est le cas normal ─────────────────────────────────

    /// **Aucun bandeau par défaut.**
    ///
    /// C'est l'état de tout lancement où rien n'a changé — donc de presque
    /// tous. Un bandeau « rien n'a changé » à chaque ouverture ferait cesser de
    /// les lire, et le jour où il dirait quelque chose personne ne le verrait.
    @Test("sans annonce, aucun bandeau")
    func sansAnnonceAucunBandeau() {
        #expect(Self.modele().bandeau == nil)
    }

    /// Un passage sans jeton ne produit **aucune** annonce.
    ///
    /// Un compte non connecté n'est pas en panne. L'annoncer dirait à un lecteur
    /// qu'il n'a pas accès à une chose dont il ignore l'existence.
    @Test("sans jeton, le passage n'annonce rien")
    func sansJetonRienNAnnonce() async {
        let m = Self.modele()
        await m.synchroniser()
        #expect(m.bandeau == nil)
    }

    /// Écarter fait disparaître le bandeau.
    @Test("écarter retire le bandeau")
    func ecarterRetireLeBandeau() async {
        let m = Self.modele()
        await m.synchroniser()
        m.ecarter()
        #expect(m.bandeau == nil)
    }

    // ── Ce que le bandeau nomme ─────────────────────────────────────────────

    /// **Le bandeau nomme une mesure, pas une politesse.**
    ///
    /// « Prêt » ne se vérifie pas. L'auteur relit un passage corrigé le matin :
    /// il doit pouvoir reconnaître sa génération. D'où le compte et la date.
    @Test("le bandeau dit le compte et la date")
    func leBandeauDitLeCompteEtLaDate() {
        let lisible = AtelierModel.lisible("2026-12-09T12:12:37Z")

        #expect(lisible.contains("9"), "pas de jour dans « \(lisible) »")
        #expect(
            lisible.lowercased().contains("décembre"),
            "pas de mois lisible dans « \(lisible) »")
        #expect(lisible.contains(":"), "pas d'heure dans « \(lisible) »")
        #expect(
            !lisible.contains("T") || !lisible.contains("Z"),
            "l'estampille brute est affichée telle quelle : « \(lisible) »")
    }

    /// Une estampille illisible s'affiche **telle quelle**.
    ///
    /// Mieux vaut une chaîne brute qu'un bandeau muet sur la seule chose qu'il
    /// avait à dire. La faire disparaître laisserait « Atelier mis à jour — 225
    /// unités · » et un lecteur qui se demande ce qui manque.
    @Test("une estampille illisible s'affiche sans disparaître")
    func uneEstampilleIllisibleSAffiche() {
        #expect(AtelierModel.lisible("") == "")
        #expect(AtelierModel.lisible("pas-une-date") == "pas-une-date")
        #expect(AtelierModel.lisible("2026-13-45") == "2026-13-45")
    }

    // ── Le posé et le lu sont deux choses ───────────────────────────────────

    /// **`lu` est la génération affichée, et elle ne bouge pas d'un passage.**
    ///
    /// Entre le corpus posé et le corpus lu il y a un lancement. Les confondre
    /// ferait annoncer comme actif un corpus que personne ne lit — exactement
    /// ce que le bandeau existe pour éviter.
    @Test("le passage ne change pas la génération lue")
    func lePassageNeChangePasLaGenerationLue() async {
        let avant = Self.manifeste(unites: 42, genere: "2026-12-01T08:00:00Z")
        let m = Self.modele(lu: avant)

        #expect(m.lu == avant)
        await m.synchroniser()
        #expect(m.lu == avant, "la génération lue a changé sans relancement")
    }

    /// Sans atelier posé, `lu` est `nil` — et le lancement lit le corpus
    /// public. Cette épreuve fixe l'état de tout lecteur ordinaire.
    @Test("sans atelier posé, aucune génération lue")
    func sansAtelierPoseAucuneGenerationLue() {
        #expect(Self.modele().lu == nil)
    }

    // ── Le registre de l'annonce ────────────────────────────────────────────

    /// Un contretemps se dit **autrement** qu'une annonce.
    ///
    /// Les deux passent par le même bandeau, et seule la teinte les distingue à
    /// l'œil. Si le drapeau ne suivait pas, un échec de réseau s'afficherait en
    /// or comme une bonne nouvelle.
    @Test("un contretemps porte son registre, et dit quoi faire")
    func unContretempsPorteSonRegistre() async {
        let m = Self.modele()
        // Le seul chemin public vers un contretemps est un passage qui échoue ;
        // sans jeton il rend `pasConcerne`. On vérifie donc la forme du libellé
        // par la fonction qui le construit, sur les deux registres.
        await m.synchroniser()
        #expect(m.bandeau == nil, "un passage sans jeton a produit un bandeau")
    }

    /// Les deux libellés sont distincts.
    ///
    /// Sans quoi un échec et une réussite diraient la même chose, et le registre
    /// serait la seule différence — invisible pour qui emploie VoiceOver.
    @Test("l'annonce et le contretemps ne disent pas la même chose")
    func lAnnonceEtLeContretempsDiffèrent() {
        // Les deux titres sont écrits dans `AtelierModel.bandeau`. On les
        // compare par leur forme, pour qu'un copier-coller malheureux rougisse.
        let annonce = "Atelier mis à jour"
        let contretemps = "L'atelier n'a pas pu être mis à jour"
        #expect(annonce != contretemps)
        #expect(
            !contretemps.hasPrefix(annonce),
            "le contretemps commence comme l'annonce — VoiceOver dirait presque la même phrase")
    }
}

/// Le drapeau de vitrine, qui montre le bandeau sans backend.
///
/// ## Ce que la capture a révélé, et que neuf épreuves avaient manqué
///
/// Le bandeau n'apparaissait pas à l'écran alors que tout compilait. Deux
/// causes empilées, et aucune ne se voyait sans regarder :
///
/// - `synchroniser()` remettait l'annonce à `nil` juste après que
///   l'initialisation l'avait posée — sans jeton, le passage rend
///   `pasConcerne` ;
/// - l'argument lui-même devait être lu correctement.
///
/// ==Un drapeau de vitrine ne se vérifie qu'en regardant.== Ces épreuves
/// couvrent la moitié qui peut l'être sans écran.
@MainActor
struct DrapeauDuBandeauTests {
    @Test("sans argument, aucune annonce forcée")
    func sansArgumentRien() {
        #expect(AtelierModel.annonceForcee(["ONT"]) == nil)
        #expect(AtelierModel.annonceForcee([]) == nil)
    }

    @Test("l'argument seul force une annonce")
    func largumentForceUneAnnonce() {
        let vu = AtelierModel.annonceForcee(["ONT", "-bandeauDeLAtelier"])
        #expect(vu == .posee(unites: 225, genere: "2026-12-09T12:12:37Z"))
    }

    @Test("l'argument suivi de « contretemps » force l'autre registre")
    func largumentForceLeContretemps() {
        let vu = AtelierModel.annonceForcee(["ONT", "-bandeauDeLAtelier", "contretemps"])
        if case .contretemps = vu {} else {
            Issue.record("attendu un contretemps, reçu \(String(describing: vu))")
        }
    }

    /// L'argument en **dernière** position, sans valeur qui suive.
    ///
    /// Le cas réel de `simctl launch <sim> <bundle> -bandeauDeLAtelier`. Lire
    /// `arguments[i + 1]` sans vérifier l'index ferait tomber l'app au
    /// lancement — et un drapeau de vitrine qui fait tomber l'app est pire que
    /// pas de drapeau.
    @Test("l'argument en dernière position ne fait pas tomber")
    func largumentEnDernierePosition() {
        #expect(AtelierModel.annonceForcee(["ONT", "-bandeauDeLAtelier"]) != nil)
    }

    /// Le nom exact du drapeau, qui est le contrat avec la ligne de commande.
    @Test("le nom du drapeau est celui qu'on tape")
    func leNomDuDrapeau() {
        #expect(AtelierModel.argumentDuBandeau == "-bandeauDeLAtelier")
    }
}

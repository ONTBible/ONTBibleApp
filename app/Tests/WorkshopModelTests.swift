import Foundation
import Testing

@testable import ONT
@testable import ONTData
import ONTKit

/// Ce que l'app dit de l'atelier, et quand.
///
/// ## Ce que ces épreuves gardent
///
/// La notification existe pour que l'auteur sache **quelle génération il lit**. Trois
/// façons de le rendre inutile sans qu'il paraisse cassé :
///
/// | | ce que ça donnerait |
/// |---|---|
/// | annoncer à chaque lancement | on cesserait de le lire |
/// | annoncer « prêt » sans nommer quoi | rien à vérifier |
/// | confondre le posé et le lu | annoncer comme actif ce que personne ne lit |
@MainActor
struct WorkshopModelTests {
    /// Un modèle monté sur un `updater` qui ne sera jamais appelé.
    ///
    /// Les épreuves portent sur **ce que le modèle dit** — le libellé, la date,
    /// le registre. Le réseau a ses propres épreuves dans `ONTDataTests`.
    private static func modele(
        lu: WorkshopUpdater.Manifeste? = nil,
        notifier: @escaping @MainActor (WorkshopModel.Notification) async -> Void = { _ in }
    ) -> WorkshopModel {
        WorkshopModel(
            updater: WorkshopUpdater(
                origine: URL(string: "https://exemple.invalid/")!,
                dossier: URL(fileURLWithPath: NSTemporaryDirectory())
                    .appendingPathComponent("ont-atelier-test-\(UUID().uuidString)"),
                jeton: { nil }
            ),
            lu: lu,
            notifier: notifier
        )
    }

    /// Ce que le port a reçu — une doublure qui enregistre au lieu de poser.
    @MainActor
    private final class Posees {
        var toutes: [WorkshopModel.Notification] = []
    }

    private static func manifeste(
        unites: Int = 225, genere: String = "2026-12-09T12:12:37Z"
    ) -> WorkshopUpdater.Manifeste {
        WorkshopUpdater.Manifeste(
            genere: genere, unites: unites, empreinte: "abc", octets: 2_700_000)
    }

    // ── Rien à dire, et c'est le cas normal ─────────────────────────────────

    /// **Aucune notification par défaut.**
    ///
    /// C'est l'état de tout lancement où rien n'a changé — donc de presque
    /// tous. Une notification « rien n'a changé » à chaque ouverture ferait cesser de
    /// les lire, et le jour où il dirait quelque chose personne ne le verrait.
    @Test("sans annonce, aucune notification")
    func sansAnnonceAucuneNotification() {
        #expect(Self.modele().notification == nil)
    }

    /// Un passage sans jeton ne produit **aucune** annonce.
    ///
    /// Un compte non connecté n'est pas en panne. L'annoncer dirait à un lecteur
    /// qu'il n'a pas accès à une chose dont il ignore l'existence.
    @Test("sans jeton, le passage n'annonce rien")
    func sansJetonRienNAnnonce() async {
        let posees = Posees()
        let m = Self.modele(notifier: { posees.toutes.append($0) })
        await m.synchroniser()
        #expect(m.notification == nil)
        #expect(posees.toutes.isEmpty, "un passage sans jeton a posé une notification")
    }

    // ── Ce que la notification nomme ─────────────────────────────────────────────

    /// **La notification nomme une mesure, pas une politesse.**
    ///
    /// « Prêt » ne se vérifie pas. L'auteur relit un passage corrigé le matin :
    /// il doit pouvoir reconnaître sa génération. D'où le compte et la date.
    @Test("la notification dit le compte et la date")
    func laNotificationDitLeCompteEtLaDate() {
        let n = WorkshopModel.notification(for: .posee(unites: 215, genere: "2026-12-10T19:02:00Z"))
        #expect(n?.title == "Atelier mis à jour")
        #expect(n?.body.contains("215 unités") == true, "le compte manque : « \(n?.body ?? "") »")
        #expect(n?.body.contains("actif à la prochaine ouverture") == true)
        // L'identifiant porte la génération : annoncée deux fois, elle se
        // remplace au lieu de s'empiler dans le centre de notifications.
        #expect(n?.id == "atelier-2026-12-10T19:02:00Z")

        let lisible = WorkshopModel.lisible(
            "2026-12-09T12:12:37Z", locale: Locale(identifier: "fr_FR"))

        #expect(lisible.contains("9"), "pas de jour dans « \(lisible) »")
        #expect(
            lisible.lowercased().contains("décembre"),
            "pas de mois lisible dans « \(lisible) »")
        #expect(lisible.contains(":"), "pas d'heure dans « \(lisible) »")
        #expect(
            !lisible.contains("T") || !lisible.contains("Z"),
            "l'estampille brute est affichée telle quelle : « \(lisible) »")
    }

    /// **La date suit la langue du lecteur.**
    ///
    /// La locale était fixée à `fr_FR` : un appareil en anglais lisait
    /// « 9 décembre » au milieu d'un bandeau anglais. L'épreuve en anglais est
    /// celle qui rougit contre le code d'avant ; celle du dessus ne le pouvait
    /// pas, puisqu'elle demandait du français à un code qui n'en rendait pas
    /// d'autre.
    @Test("la date de la notification suit la langue du lecteur")
    func laDateSuitLaLangue() {
        let anglais = WorkshopModel.lisible(
            "2026-12-09T12:12:37Z", locale: Locale(identifier: "en_US"))

        #expect(anglais.contains("December"), "pas de mois anglais dans « \(anglais) »")
        #expect(
            !anglais.lowercased().contains("décembre"),
            "le mois est resté français : « \(anglais) »")
    }

    /// Une estampille illisible s'affiche **telle quelle**.
    ///
    /// Mieux vaut une chaîne brute qu'une notification muette sur la seule chose qu'il
    /// avait à dire. La faire disparaître laisserait « Atelier mis à jour — 225
    /// unités · » et un lecteur qui se demande ce qui manque.
    @Test("une estampille illisible s'affiche sans disparaître")
    func uneEstampilleIllisibleSAffiche() {
        #expect(WorkshopModel.lisible("") == "")
        #expect(WorkshopModel.lisible("pas-une-date") == "pas-une-date")
        #expect(WorkshopModel.lisible("2026-13-45") == "2026-13-45")
    }

    // ── Le posé et le lu sont deux choses ───────────────────────────────────

    /// **`lu` est la génération affichée, et elle ne bouge pas d'un passage.**
    ///
    /// Entre le corpus posé et le corpus lu il y a un lancement. Les confondre
    /// ferait annoncer comme actif un corpus que personne ne lit — exactement
    /// ce que l'annonce existe pour éviter.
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
    func noInstalledWorkshopReadsNoGeneration() {
        #expect(Self.modele().lu == nil)
    }

    // ── Le registre de l'annonce ────────────────────────────────────────────

    /// **Un contretemps ne notifie pas.**
    ///
    /// Le bandeau le disait. En notification, un iPhone hors ligne en recevrait
    /// une à chaque ouverture, et le lecteur apprendrait à les ignorer toutes —
    /// celles qui comptent comprises. L'échec reste tracé, pour nous.
    @Test("un contretemps ne notifie pas, et le silence non plus")
    func unContretempsNeNotifiePas() {
        #expect(WorkshopModel.notification(for: .contretemps("Le réseau n'a pas répondu.")) == nil)
        #expect(WorkshopModel.notification(for: nil) == nil)
    }
}

/// Le drapeau de vitrine, qui pose la notification sans backend.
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
        #expect(WorkshopModel.annonceForcee(["ONT"]) == nil)
        #expect(WorkshopModel.annonceForcee([]) == nil)
    }

    @Test("l'argument seul force une annonce")
    func largumentForceUneAnnonce() {
        let vu = WorkshopModel.annonceForcee(["ONT", "-workshopNotification"])
        #expect(vu == .posee(unites: 225, genere: "2026-12-09T12:12:37Z"))
    }

    @Test("l'argument suivi de « contretemps » force l'autre registre")
    func largumentForceLeContretemps() {
        let vu = WorkshopModel.annonceForcee(["ONT", "-workshopNotification", "contretemps"])
        if case .contretemps = vu {} else {
            Issue.record("attendu un contretemps, reçu \(String(describing: vu))")
        }
    }

    /// L'argument en **dernière** position, sans valeur qui suive.
    ///
    /// Le cas réel de `simctl launch <sim> <bundle> -workshopNotification`. Lire
    /// `arguments[i + 1]` sans vérifier l'index ferait tomber l'app au
    /// lancement — et un drapeau de vitrine qui fait tomber l'app est pire que
    /// pas de drapeau.
    @Test("l'argument en dernière position ne fait pas tomber")
    func largumentEnDernierePosition() {
        #expect(WorkshopModel.annonceForcee(["ONT", "-workshopNotification"]) != nil)
    }

    /// Le nom exact du drapeau, qui est le contrat avec la ligne de commande.
    @Test("le nom du drapeau est celui qu'on tape")
    func leNomDuDrapeau() {
        #expect(WorkshopModel.forcedNotificationArgument == "-workshopNotification")
    }
}

/// La demande d'autorisation **se tait sous automatisation**.
///
/// Une alerte système au lancement couvrirait l'écran : les épreuves hébergées,
/// les tests d'interface — sur des simulateurs jetables, donc sans réponse en
/// mémoire — et les captures de la vitrine la rencontreraient à chaque passage.
@MainActor
struct DemandeAuLancementTests {
    @Test("un lancement ordinaire demande")
    func unLancementOrdinaireDemande() {
        #expect(SystemNotifications.shouldAskAtLaunch(arguments: ["ONT"], environment: [:]))
    }

    @Test("les épreuves hébergées dans l'app ne demandent pas")
    func lesEpreuvesHebergeesNeDemandentPas() {
        #expect(
            !SystemNotifications.shouldAskAtLaunch(
                arguments: ["ONT"], environment: ["XCTestConfigurationFilePath": "/x.xctestconfiguration"]))
    }

    @Test("les tests d'interface ne demandent pas")
    func lesTestsDInterfaceNeDemandentPas() {
        #expect(
            !SystemNotifications.shouldAskAtLaunch(
                arguments: ["ONT", SystemNotifications.noPromptArgument], environment: [:]))
    }

    @Test("la vitrine ne demande pas")
    func laVitrineNeDemandePas() {
        #expect(
            !SystemNotifications.shouldAskAtLaunch(
                arguments: ["ONT", Registre.argumentDeLaVitrine], environment: [:]))
    }
}

/// Un atelier neuf arrivé **sous la montagne** est lu dès cette ouverture.
///
/// Gloire, le 10 décembre 2026, devant « ouvre l'app deux fois » : « pas moyen
/// de régler ça ? c'est horrible en termes d'UX ». Ces épreuves tiennent les
/// trois issues d'une arrivée : relue tout de suite, remise à la prochaine
/// ouverture parce que la montagne est partie, ou remise faute de lecteurs qui
/// tiennent l'atelier.
@MainActor
struct WorkshopUnderOpeningTests {
    @MainActor
    private final class Recorder {
        var reloads = 0
        var notifications: [WorkshopModel.Notification] = []
    }

    private static let current = WorkshopUpdater.Manifeste(
        genere: "2026-12-10T19:43:50Z", unites: 215, empreinte: "ancienne", octets: 2_700_000)
    private static let arriving = WorkshopUpdater.Manifeste(
        genere: "2026-12-10T21:43:43Z", unites: 215, empreinte: "neuve", octets: 2_700_000)

    private static func model(
        recorder: Recorder, canReload: Bool = true
    ) -> WorkshopModel {
        // Typées à part : en ternaire avec `nil`, la fermeture faisait renoncer
        // le compilateur, comme dans `Composition`.
        let reload: @MainActor () -> Void = { recorder.reloads += 1 }
        let fetch: @MainActor () async throws -> WorkshopUpdater.Resultat = {
            WorkshopUpdater.Resultat.posee(arriving)
        }
        return WorkshopModel(
            updater: WorkshopUpdater(
                origine: URL(string: "https://exemple.invalid/")!,
                dossier: URL(fileURLWithPath: NSTemporaryDirectory())
                    .appendingPathComponent("ont-atelier-test-\(UUID().uuidString)"),
                jeton: { nil }
            ),
            lu: current,
            notifier: { recorder.notifications.append($0) },
            reloadFromDisk: canReload ? reload : nil,
            fetch: fetch
        )
    }

    @Test("sous la montagne, l'atelier neuf est lu tout de suite, sans notification")
    func underTheOpeningItIsReadAtOnce() async {
        let recorder = Recorder()
        let m = Self.model(recorder: recorder)
        m.setCoveredByOpening(true)

        await m.synchroniser()

        #expect(recorder.reloads == 1, "les lecteurs n'ont pas relu le disque")
        #expect(m.lu == Self.arriving, "la génération lue n'est pas la neuve")
        #expect(m.annonce == nil)
        #expect(recorder.notifications.isEmpty, "une notification annonce ce qu'on voit déjà")
    }

    @Test("la montagne partie, il attend la prochaine ouverture et le dit")
    func afterTheOpeningItWaitsForTheNextLaunch() async {
        let recorder = Recorder()
        let m = Self.model(recorder: recorder)
        m.setCoveredByOpening(true)
        m.setCoveredByOpening(false)

        await m.synchroniser()

        #expect(recorder.reloads == 0, "un rechargement a eu lieu sous les yeux du lecteur")
        #expect(m.lu == Self.current)
        #expect(m.annonce == .posee(unites: 215, genere: Self.arriving.genere))
        #expect(recorder.notifications.count == 1)
    }

    /// Gloire, 16/12/26 : « en cliquant sur la notif l'app se restart ». Le
    /// toucher rejoue l'ouverture ; l'atelier neuf est relu **sous** elle, pas
    /// avant — sinon le lecteur verrait le texte changer sous ses yeux.
    @Test("toucher la notification rejoue l'ouverture et relit l'atelier sous elle")
    func tappingTheNotificationReplaysTheOpening() async {
        let recorder = Recorder()
        let m = Self.model(recorder: recorder)
        m.setCoveredByOpening(true)
        m.setCoveredByOpening(false)
        await m.synchroniser()
        #expect(recorder.notifications.first?.relance == true, "la notification ne promet pas la relance")

        m.relancer()
        #expect(m.relances == 1, "l'ouverture n'est pas rejouée")
        #expect(recorder.reloads == 0, "relu avant que la montagne couvre l'écran")

        m.setCoveredByOpening(true)
        #expect(recorder.reloads == 1, "l'atelier n'est pas relu sous la montagne")
        #expect(m.annonce == nil)

        m.setCoveredByOpening(false)
        m.setCoveredByOpening(true)
        #expect(recorder.reloads == 1, "une seconde couverture relit encore")
    }

    @Test("sans lecteurs qui tiennent l'atelier, le toucher ne rejoue rien et la notification ne le promet pas")
    func withoutReadersTheTapDoesNothing() async {
        let recorder = Recorder()
        let m = Self.model(recorder: recorder, canReload: false)
        await m.synchroniser()
        #expect(recorder.notifications.first?.relance == false)
        #expect(recorder.notifications.first?.body.contains("prochaine ouverture") == true)
        m.relancer()
        #expect(m.relances == 0)
    }

    @Test("sans lecteurs qui tiennent l'atelier, il attend la prochaine ouverture")
    func withoutWorkshopReadersItWaits() async {
        let recorder = Recorder()
        let m = Self.model(recorder: recorder, canReload: false)
        m.setCoveredByOpening(true)

        await m.synchroniser()

        #expect(m.lu == Self.current)
        #expect(recorder.notifications.count == 1)
    }
}

import Foundation
import ONTData
import ONTKit
import OSLog
import SwiftUI

/// Ce que l'app a à dire de l'atelier, et quand.
///
/// # Le cycle
///
/// ```text
/// lancement       le dossier est choisi une fois, ici              ← figé
///     │           et la montagne couvre l'écran (5,5 s)
///     └─ en tâche de fond : le manifeste, puis les octets s'il faut
///                │
///                └─ bascule atomique dans Application Support/atelier
///                         │
///          la montagne couvre-t-elle encore l'écran ?
///            oui → les lecteurs relisent `actif` : lu dès cette ouverture
///            non → notification : « actif à la prochaine ouverture »
/// ```
///
/// # Pourquoi tout de suite, et seulement sous la montagne
///
/// Gloire, le 10 décembre 2026, devant « ouvre l'app deux fois » : « pas moyen
/// de régler ça ? c'est horrible en termes d'UX ».
///
/// `Composition` choisit toujours le dossier du corpus **une fois**, au
/// démarrage. Mais la bascule remplace `actif` d'un bloc (`replaceItemAt`,
/// atomique sur APFS) : le dossier des sept lecteurs reste le même, seul son
/// contenu change. Il suffit donc de leur faire oublier leurs caches et de le
/// dire aux vues — le geste que la mise à jour du corpus public fait déjà au
/// lancement.
///
/// Le risque que l'ancienne règle écartait reste écarté — deux versions d'un
/// même verset à l'écran : le rechargement n'a lieu **que** tant que la
/// montagne couvre l'écran. Passé ce moment, la règle d'avant revient.
///
/// ==Un état qu'on ne recharge que sous la montagne est un état qu'on ne voit
/// jamais à moitié rechargé.==
///
/// Deux cas gardent la règle d'avant, faute de rechargement possible : un
/// premier atelier (le lancement lisait le corpus public, un autre dossier),
/// et le Mac, qui n'a pas de montagne.
///
/// # La notification informe, elle n'exige pas
///
/// iOS ne permet pas à une app de se relancer, et une app qui *demande* à son
/// lecteur de le faire fait porter un geste qu'elle ne sait pas faire. La
/// notification dit donc ce qui est prêt et nomme la génération.
///
/// # Une notification d'iOS, et non plus un bandeau
///
/// Le bandeau se posait en haut de l'app et poussait tout l'écran vers le bas.
/// Gloire, le 10 décembre 2026 : « elle peut utiliser le système natif iOS
/// comme toutes les apps ». Bannière, centre de notifications et fermeture
/// sont maintenant ceux du système — voir `SystemNotifications`.
@MainActor
@Observable
public final class WorkshopModel {
    /// Ce que l'app doit annoncer, ou `nil` quand il n'y a rien à dire.
    public enum Annonce: Equatable, Sendable {
        /// Un atelier neuf est posé, et sera lu au prochain lancement.
        case posee(unites: Int, genere: String)
        /// Le passage a échoué. Sans conséquence : l'atelier déjà posé reste lu.
        case contretemps(String)
    }

    public private(set) var annonce: Annonce?

    /// Le manifeste de l'atelier **actuellement lu**, relevé au lancement.
    ///
    /// Distinct de celui que `synchroniser` vient de poser : entre les deux il y
    /// a un lancement — sauf sous la montagne, où le rechargement les fait
    /// coïncider. Les confondre ferait annoncer comme actif un corpus que
    /// personne ne lit encore — exactement ce que l'annonce existe pour éviter.
    public private(set) var lu: WorkshopUpdater.Manifeste?

    /// Vrai tant que la montagne couvre l'écran — `AvecOuverture` le dit.
    /// Faux par défaut : un modèle qu'on n'a pas prévenu, comme celui du Mac,
    /// garde la règle d'avant.
    public private(set) var isCoveredByOpening = false

    /// **Le nombre de fois qu'on a demandé de rejouer l'ouverture** — `AvecOuverture`
    /// la rejoue à chaque changement. Décision de Gloire du 16 décembre 2026 :
    /// « en cliquant sur la notif l'app se restart ». iOS interdit à une app de
    /// se relancer ; elle fait le geste visible d'une relance : la montagne
    /// revient, l'atelier neuf est relu sous elle, l'écran revient avec lui.
    public private(set) var relances = 0

    /// Un atelier posé attend d'être relu à la prochaine couverture de la
    /// montagne — celle qu'une relance vient de demander.
    private var relireSousLaMontagne = false

    /// L'abonnement au toucher de la notification.
    @ObservationIgnored private var relanceDemandee: (any NSObjectProtocol)?

    /// Ce qui fait relire le disque aux lecteurs et le dit aux vues ; `nil`
    /// quand le lancement ne lit pas l'atelier.
    private let reloadFromDisk: (@MainActor () -> Void)?

    /// Le passage auprès du serveur — l'`updater`, ou une doublure qui rend un
    /// résultat sans réseau dans les épreuves.
    private let fetch: @MainActor () async throws -> WorkshopUpdater.Resultat

    private let updater: WorkshopUpdater

    /// Une notification, telle que l'app la pose.
    public struct Notification: Equatable, Sendable {
        public let id: String
        public let title: String
        public let body: String
        /// Le toucher relance : il rejoue l'ouverture et relit l'atelier.
        public var relance: Bool = false
    }

    /// Ce que porte la notification pour que son toucher relance — lu par
    /// `NotificationPresenter`.
    nonisolated static let actionDeRelance = "relancer-atelier"  // ne se traduit pas : identifiant d'action

    /// Ce qui pose la notification : iOS, et une doublure dans les épreuves.
    ///
    /// Un port plutôt qu'un appel direct : sans lui, « une réussite notifie, un
    /// contretemps non » ne s'éprouverait qu'en regardant un iPhone.
    private let notifier: @MainActor (Notification) async -> Void

    // `internal` et non `public` : la valeur par défaut nomme `SystemNotifications`,
    // qui l'est, et rien hors de l'app ne construit ce modèle.
    init(
        updater: WorkshopUpdater,
        lu: WorkshopUpdater.Manifeste? = nil,
        notifier: @escaping @MainActor (Notification) async -> Void = { notification in
            await SystemNotifications.post(
                id: notification.id, title: notification.title, body: notification.body,
                userInfo: notification.relance ? ["action": WorkshopModel.actionDeRelance] : [:])
        },
        reloadFromDisk: (@MainActor () -> Void)? = nil,
        fetch: (@MainActor () async throws -> WorkshopUpdater.Resultat)? = nil
    ) {
        self.updater = updater
        self.lu = lu ?? WorkshopUpdater.manifestePose()
        self.notifier = notifier
        self.reloadFromDisk = reloadFromDisk
        self.fetch = fetch ?? { [updater] in try await updater.synchroniser() }
        // Le toucher de la notification arrive par le délégué des
        // notifications, qui ne connaît pas ce modèle.
        relanceDemandee = NotificationCenter.default.addObserver(
            forName: .ontRelaunchWorkshop, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.relancer() }
        }
        if let force = Self.annonceForcee() {
            annonce = force
            Logger(subsystem: "com.labibleont.ONT", category: "workshop")
                .info("notification forcée par argument de lancement")
        }
    }

    /// L'argument de lancement qui pose la notification sans backend.
    ///
    /// ## Pourquoi il existe
    ///
    /// La notification ne part qu'après une synchronisation réussie — donc
    /// derrière un déploiement portant le droit **et** le corpus. Le regarder
    /// demanderait de monter toute la chaîne, et personne ne le ferait pour
    /// vérifier un alignement.
    ///
    /// C'est le patron des trois drapeaux de la vitrine — `-les-deux-registres`,
    /// `-corpusDuBundle`, `-lecteurJetable` — et pour la même raison : ==ce
    /// qu'on ne peut pas regarder sans tout monter ne se regarde jamais.==
    ///
    ///     xcrun simctl launch <sim> com.labibleont.ONT -workshopNotification
    ///     xcrun simctl launch <sim> com.labibleont.ONT -workshopNotification contretemps
    ///
    /// Le second ne pose **rien** : un contretemps ne notifie pas. Il sert à
    /// vérifier précisément ce silence.
    ///
    /// ## Il ne force **que** l'affichage
    ///
    /// Aucun corpus n'est posé, aucun dossier n'est choisi, `lu` n'est pas
    /// touché. Un drapeau qui changerait aussi la donnée ferait regarder un
    /// écran que l'app ne produit pas — et c'est exactement ce qu'une vitrine
    /// doit éviter.
    public static let forcedNotificationArgument = "-workshopNotification"

    static func annonceForcee(
        _ arguments: [String] = ProcessInfo.processInfo.arguments
    ) -> Annonce? {
        guard let i = arguments.firstIndex(of: forcedNotificationArgument) else { return nil }
        let suivant = arguments.indices.contains(i + 1) ? arguments[i + 1] : ""
        if suivant == "contretemps" {
            return .contretemps(String(localized: "Le réseau n'a pas répondu."))
        }
        return .posee(unites: 225, genere: "2026-12-09T12:12:37Z")
    }

    /// Un passage, et ce qu'il faut en dire.
    ///
    /// ## Ce qui ne produit **aucune** annonce
    ///
    /// - `pasConcerne` — pas de droit, ou pas d'atelier sur ce déploiement.
    ///   C'est l'état de presque tous les comptes, et l'annoncer serait dire à
    ///   un lecteur qu'il n'a pas accès à une chose dont il ignore l'existence ;
    /// - `dejaAJour` — le cas normal de tous les lancements suivants. Une notification
    ///   « rien n'a changé » à chaque ouverture ferait cesser de les lire.
    public func synchroniser() async {
        // **Le drapeau fige l'affichage.**
        //
        // Sans ceci, l'annonce posée à l'initialisation est effacée trois
        // lignes plus bas : sans jeton, le passage rend `pasConcerne`, qui
        // remet `annonce` à `nil`. Le bandeau apparaissait et disparaissait
        // dans le même lancement.
        //
        // Mesuré à la capture, et **seulement** à la capture : la compilation
        // passait, les neuf épreuves passaient, et l'écran était vide. Un
        // drapeau de vitrine ne se vérifie qu'en regardant.
        if Self.annonceForcee() != nil {
            if let notification { await notifier(notification) }
            return
        }

        do {
            switch try await fetch() {
            case .pasConcerne, .dejaAJour:
                annonce = nil
            case .posee(let manifeste):
                // **Sous la montagne, l'atelier neuf est lu tout de suite.** Les
                // lecteurs relisent `actif`, que la bascule vient de remplacer
                // d'un bloc, et personne ne voit l'entre-deux. Rien à annoncer :
                // le lecteur le verra en ouvrant.
                if isCoveredByOpening, let reloadFromDisk {
                    reloadFromDisk()
                    lu = manifeste
                    annonce = nil
                    Logger(subsystem: "com.labibleont.ONT", category: "workshop")
                        .info("atelier \(manifeste.genere, privacy: .public) lu dès cette ouverture")
                    return
                }
                // Le cas où le corpus posé est **celui qu'on lit déjà** : il
                // vient d'être réécrit à l'identique — même empreinte, donc
                // `dejaAJour` l'aurait intercepté. S'il arrive ici, c'est que
                // quelque chose a changé, et le dire est juste.
                annonce = .posee(unites: manifeste.unites, genere: manifeste.genere)
                if let notification { await notifier(notification) }
            }
        } catch {
            // **Un échec ne remplace pas ce qui est posé.**
            //
            // L'atelier déjà sur le disque reste lu : un réseau coupé ne doit
            // pas priver l'auteur de son texte, et la tentative reprendra au
            // prochain lancement.
            //
            // **Et il ne notifie pas.** Le bandeau le disait ; en notification,
            // un iPhone hors ligne en recevrait une à chaque ouverture. Il reste
            // tracé pour nous.
            annonce = .contretemps(error.localizedDescription)
            Logger(subsystem: "com.labibleont.ONT", category: "workshop")
                .warning("atelier non mis à jour : \(error.localizedDescription, privacy: .public)")
        }
    }

    /// `AvecOuverture` dit quand la montagne couvre l'écran, et quand elle cesse.
    public func setCoveredByOpening(_ covered: Bool) {
        isCoveredByOpening = covered
        guard covered, relireSousLaMontagne, let reloadFromDisk else { return }
        relireSousLaMontagne = false
        reloadFromDisk()
        lu = WorkshopUpdater.manifestePose() ?? lu
        annonce = nil
        Logger(subsystem: "com.labibleont.ONT", category: "workshop")
            .info("atelier relu sous la montagne rejouée")
    }

    /// **Le toucher de la notification** : rejouer l'ouverture, et relire
    /// l'atelier neuf sous elle. Sans effet quand rien n'attend, ou quand les
    /// lecteurs ne tiennent pas l'atelier (un premier atelier, le Mac) : là, la
    /// prochaine ouverture reste la seule voie, et la notification le dit.
    public func relancer() {
        guard case .posee = annonce, reloadFromDisk != nil else { return }
        relireSousLaMontagne = true
        relances += 1
    }

    /// Une relance est-elle possible ? — ce que la notification promet.
    var peutRelancer: Bool { reloadFromDisk != nil }

    /// La notification à poser, ou `nil` quand il n'y a rien à dire.
    ///
    /// **Seule la réussite notifie** — voir le `catch` de `synchroniser`.
    ///
    /// Construite ici et non au moment de poser : le libellé dit **une mesure**
    /// — le compte d'unités, la date de génération —, et c'est ce qui le rend
    /// éprouvable sans iPhone. L'identifiant porte la génération : une même
    /// génération annoncée deux fois remplace la première au lieu de s'empiler.
    public var notification: Notification? { Self.notification(for: annonce, relancable: peutRelancer) }

    /// `relancable` : le toucher rejouera l'ouverture et lira l'atelier neuf.
    /// Sinon la notification promet seulement la prochaine ouverture — elle ne
    /// dit jamais un geste que l'app ne sait pas faire.
    static func notification(for annonce: Annonce?, relancable: Bool = false) -> Notification? {
        guard case .posee(let unites, let genere) = annonce else { return nil }
        let quand = bidiIsolated(Self.lisible(genere))
        return Notification(
            id: "atelier-\(genere)",
            title: String(localized: "Atelier mis à jour"),
            body: relancable
                ? String(localized: "\(unites) unités · \(quand) — touchez pour l'ouvrir maintenant")
                : String(localized: "\(unites) unités · \(quand) — actif à la prochaine ouverture"),
            relance: relancable
        )
    }

    /// `2026-12-09T12:12:37Z` → `9 décembre, 12:12`.
    ///
    /// ## Pourquoi pas la chaîne brute
    ///
    /// Elle est exacte et illisible. La notification existe pour que l'auteur
    /// reconnaisse **sa** génération — « c'est bien celle de ce matin » — et un
    /// `2026-12-09T12:12:37Z` demande de la déchiffrer au lieu de la lire.
    ///
    /// ## Et pourquoi l'heure locale
    ///
    /// L'estampille est en UTC, par contrainte du corpus : « en UTC, terminée
    /// par `Z`, et c'est une contrainte, pas un goût ». Mais l'auteur écrit à
    /// Paris : lui montrer 12:12 pour un commit de 13:12 lui ferait croire que
    /// le corpus date d'une heure plus tôt qu'il ne date.
    ///
    /// La donnée reste en UTC ; seul l'affichage est local.
    ///
    /// ## La langue du lecteur, et non le français
    ///
    /// La locale était fixée à `fr_FR` : un appareil en anglais lisait
    /// « 9 décembre, 12:12 » au milieu d'un bandeau anglais. Le gabarit
    /// `d MMMM, HH:mm` s'adapte de lui-même — ordre, mois, séparateurs. Le
    /// paramètre ne sert qu'aux épreuves, qui doivent nommer leur langue.
    static func lisible(_ estampille: String, locale: Locale = .autoupdatingCurrent) -> String {
        let iso = ISO8601DateFormatter()
        guard let date = iso.date(from: estampille) else {
            // Une estampille illisible s'affiche telle quelle plutôt que de
            // disparaître : mieux vaut une chaîne brute qu'une notification muette sur
            // la seule chose qu'il avait à dire.
            return estampille
        }
        let f = DateFormatter()
        f.locale = locale
        f.setLocalizedDateFormatFromTemplate("d MMMM, HH:mm")
        return f.string(from: date)
    }
}

extension Foundation.Notification.Name {
    /// Le toucher d'une notification d'atelier neuf : rejouer l'ouverture.
    static let ontRelaunchWorkshop = Foundation.Notification.Name("ont.relancer-atelier")  // ne se traduit pas : identifiant
}

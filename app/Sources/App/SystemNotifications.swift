import Foundation
import ONTKit
import OSLog
import UserNotifications

#if canImport(UIKit)
    import UIKit
#elseif canImport(AppKit)
    import AppKit
#endif

/// Les notifications comme toutes les apps les montrent : le système demande,
/// le système affiche.
///
/// ## Pourquoi l'app demande au lancement
///
/// Gloire, le 10 décembre 2026, devant le bandeau de l'atelier qui poussait
/// tout l'écran vers le bas : « il faut que l'app demande d'avoir le droit
/// d'envoyer des notifs lorsqu'on l'ouvre […] elle peut utiliser le système
/// natif iOS comme toutes les apps ».
///
/// Jusque-là, la demande ne partait que d'un réglage — le verset du jour, le
/// push distant. La plupart des lecteurs ne la voyaient donc jamais, et les
/// nouveautés du corpus (`NouveautesNotifications`) comme la mise à jour de
/// l'atelier n'atteignaient personne.
///
/// **La demande n'envoie rien nulle part** : c'est iOS qui interroge le lecteur.
/// Le push distant reste un choix explicite dans les réglages (`PushDistant`),
/// parce que lui enregistre un jeton auprès de notre serveur.
///
/// ## Ce que le compromis coûte, et pourquoi il est pris
///
/// Apple conseille de demander **en contexte** : un « non » donné avant d'avoir
/// rien vu est définitif, seul un détour par Réglages le défait. C'est la
/// raison que `DailyVerseNotifications` donnait pour ne pas demander au
/// lancement. Gloire a tranché pour le lancement, comme les apps qu'il utilise.
@MainActor
enum SystemNotifications {
    /// L'argument qui fait taire la demande : les tests d'interface le passent.
    ///
    /// Une alerte système au lancement couvrirait l'écran et avalerait les
    /// premiers touchers d'un test — sur un simulateur jetable, donc à chaque
    /// passage, puisqu'aucun n'a encore de réponse en mémoire.
    nonisolated static let noPromptArgument = "-noNotificationPrompt"

    private static let log = Logger(subsystem: "com.labibleont.ONT", category: "notifications")

    /// Faut-il demander à ce lancement ?
    ///
    /// Non sous automatisation : les épreuves hébergées dans l'app
    /// (`XCTestConfigurationFilePath`), les tests d'interface (l'argument
    /// ci-dessus) et la vitrine, dont une capture ne doit montrer que l'app.
    nonisolated static func shouldAskAtLaunch(
        arguments: [String] = ProcessInfo.processInfo.arguments,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> Bool {
        if environment["XCTestConfigurationFilePath"] != nil { return false }
        if arguments.contains(noPromptArgument) { return false }
        if arguments.contains(Registre.argumentDeLaVitrine) { return false }
        return true
    }

    /// La demande, une fois pour toutes.
    ///
    /// iOS retient la réponse et ne montre jamais l'alerte deux fois : passé la
    /// première, cet appel ne fait que lire l'état. C'est ce qui permet de le
    /// poser à chaque lancement sans rien compter nous-mêmes.
    static func askAtLaunch(center: UNUserNotificationCenter = .current()) async {
        guard shouldAskAtLaunch() else { return }
        guard await center.notificationSettings().authorizationStatus == .notDetermined else {
            return
        }
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        log.info("autorisation des notifications demandée au lancement : \(granted)")
    }

    /// Pose une notification **maintenant**, si le lecteur les a acceptées.
    ///
    /// Sans autorisation, rien : il n'y a pas de repli, et c'est voulu. Le
    /// bandeau maison qu'elle remplace poussait l'écran entier vers le bas.
    static func post(
        id: String, title: String, body: String, userInfo: [String: String] = [:],
        center: UNUserNotificationCenter = .current()
    ) async {
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: break
        default: return
        }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.userInfo = userInfo
        content.sound = .default
        // `nil` : livrée tout de suite — voir `NouveautesNotifications`.
        try? await center.add(
            UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }
}

/// Ce qui montre une notification **l'app ouverte**, et ce qui suit un toucher.
///
/// ## Sans délégué, iOS cache tout ce qui arrive au premier plan
///
/// C'est son comportement par défaut, et rien ne le signale. Or l'atelier se
/// met à jour au lancement — précisément quand l'app est devant : sa
/// notification serait partie droit dans le centre de notifications, sans
/// bannière, et personne ne l'aurait vue arriver.
///
/// ## Et le toucher ouvre ce que la notification désigne
///
/// `NouveautesNotifications` posait déjà le livre dans `userInfo` « pour que
/// toucher la notification mène au texte et non à l'écran d'accueil » — et
/// personne ne le lisait. Le toucher passe maintenant par `ont://read/<livre>`,
/// le chemin que le routeur sert déjà aux liens et aux raccourcis : un seul
/// chemin de navigation, celui qui est déjà éprouvé.
///
/// `Sendable` : finale et sans état, elle peut être partagée d'un fil à l'autre
/// — c'est ce qu'exige un `static let` en concurrence stricte.
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = NotificationPresenter()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    /// **La forme à `completionHandler`, et jamais la forme `async`.**
    ///
    /// Swift achève la forme `async` depuis un fil de travail, et UIKit exige
    /// d'être rappelé sur le fil principal : il lève une exception, et toucher
    /// une notification fermait l'app. Quatre plantages relevés sur l'iPhone
    /// de Gloire, du 20 au 24/12/26.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let target = NotificationTarget(userInfo: response.notification.request.content.userInfo)
        Self.follow(target, completionHandler: completionHandler)
    }

    /// Suit la notification, puis rend la main à iOS, le tout sur le fil principal.
    static func follow(_ target: NotificationTarget?, completionHandler: @escaping () -> Void) {
        nonisolated(unsafe) let complete = completionHandler
        Task { @MainActor in
            switch target {
            case .workshopRelaunch:
                NotificationCenter.default.post(name: .ontRelaunchWorkshop, object: nil)
            case .book(let url):
                #if canImport(UIKit)
                    UIApplication.shared.open(url)
                #elseif canImport(AppKit)
                    NSWorkspace.shared.open(url)
                #endif
            case nil: break
            }
            complete()
        }
    }
}

/// Ce que désigne une notification qu'on touche.
enum NotificationTarget: Equatable, Sendable {
    /// Un atelier neuf : le modèle rejoue l'ouverture et relit l'atelier sous
    /// elle.
    case workshopRelaunch
    case book(URL)

    init?(userInfo: [AnyHashable: Any]) {
        if userInfo["action"] as? String == WorkshopModel.actionDeRelance {
            self = .workshopRelaunch
        } else if let book = userInfo["livre"] as? String, let url = URL(string: "ont://read/\(book)") {
            self = .book(url)
        } else {
            return nil
        }
    }
}

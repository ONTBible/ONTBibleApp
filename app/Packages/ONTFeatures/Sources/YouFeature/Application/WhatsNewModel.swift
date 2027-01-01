import Foundation
import Observation

/// Ce qu'une version apporte, en quelques lignes.
///
/// Chaque version livrée a les siennes : `WhatsNewTests` rougit si celle de
/// `project.yml` n'en a pas.
public struct ReleaseNotes: Sendable {
    struct Highlight: Identifiable, Sendable {
        let symbol: String
        let title: String
        let text: String
        var id: String { symbol }
    }

    public let version: String
    let highlights: [Highlight]

    public static func of(_ version: String) -> ReleaseNotes? { all.first { $0.version == version } }

    static var running: ReleaseNotes? { of(runningVersion) }

    public static var runningVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    /// La page du site qui garde les mises à jour de toutes les versions, dans
    /// la langue de l'app.
    static func archive(localizations: [String] = Bundle.main.preferredLocalizations) -> URL? {
        // Le site écrit `/zh`, le système `zh-Hans`.
        let language = localizations.first?.split(separator: "-").first ?? "fr"
        return URL(string: "https://ontbible.com/\(language)/updates")
    }

    static var all: [ReleaseNotes] { [ReleaseNotes(version: "1.1.0", highlights: v1_1_0)] }

    private static var v1_1_0: [Highlight] {
        var highlights = [
            Highlight(
                symbol: "character.book.closed",
                title: String(localized: "Le Lexique parle grec"),
                text: String(localized: "Près de cinq mille mots du Nouveau Testament ont leur fiche.")),
            Highlight(
                symbol: "line.3.horizontal.decrease.circle",
                title: String(localized: "Des filtres pour le Lexique"),
                text: String(
                    localized: "Triez par langue, par sorte de mot ou par thème, et retrouvez les fiches du dernier mois.")),
            Highlight(
                symbol: "text.alignleft",
                title: String(localized: "Une lecture en paragraphes"),
                text: String(localized: "Sans les gloses, les lignes ne se coupent plus au milieu d'une phrase.")),
            Highlight(
                symbol: "globe",
                title: String(localized: "Sept langues d'interface"),
                text: String(localized: "L'app parle votre langue. Le texte de l'ONT, lui, reste en français.")),
        ]
        #if os(iOS)
            highlights += [
                Highlight(
                    symbol: "square.on.square",
                    title: String(localized: "Des groupes dans Lectures"),
                    text: String(localized: "Rangez vos lectures en groupes, et remettez à sa place celle que vous avez retirée par erreur.")),
                Highlight(
                    symbol: "camera.viewfinder",
                    title: String(localized: "La fiche entière en une capture"),
                    text: String(localized: "Une capture d'écran peut prendre toute la fiche, même ce qui dépasse de l'écran.")),
            ]
        #endif
        return highlights
    }
}

/// L'écran « Nouveautés », une fois par version, à la première ouverture qui
/// suit la mise à jour (#1195).
@MainActor
@Observable
public final class WhatsNewModel {
    static let lastSeenKey = "last-release-seen"

    /// Ce que la version apporte, si le lecteur ne l'a pas encore lu.
    public private(set) var pending: ReleaseNotes?
    public internal(set) var isShown = false

    @ObservationIgnored private var wasClosed = false
    @ObservationIgnored private let version: String
    @ObservationIgnored private let defaults: UserDefaults

    /// - Parameter hasReadBefore: l'app avait déjà servi avant ce lancement.
    ///   Qui vient de l'installer n'a pas d'avant : tout lui est nouveau.
    /// - Parameter mayInterrupt: faux pendant les épreuves et les captures. Rien
    ///   n'est alors montré **ni retenu** : sur le Mac, les captures tournent
    ///   sur les réglages réels de l'auteur.
    public init(
        version: String = ReleaseNotes.runningVersion, hasReadBefore: Bool,
        mayInterrupt: Bool = true, defaults: UserDefaults = .standard
    ) {
        self.version = version
        self.defaults = defaults
        guard mayInterrupt else { return }
        let lastSeen = defaults.string(forKey: Self.lastSeenKey)
        if lastSeen != version, hasReadBefore || lastSeen != nil, let notes = ReleaseNotes.of(version) {
            pending = notes
        } else {
            markSeen()
        }
    }

    /// À appeler une fois l'ouverture jouée. Rend `true` s'il y a quelque chose
    /// à lire.
    public func showIfPending() -> Bool {
        isShown = pending != nil && !wasClosed
        return isShown
    }

    /// Retenu à la fermeture, et non à l'affichage : une app quittée avant n'a
    /// peut-être rien montré.
    func close() {
        isShown = false
        wasClosed = true
        markSeen()
    }

    private func markSeen() { defaults.set(version, forKey: Self.lastSeenKey) }
}

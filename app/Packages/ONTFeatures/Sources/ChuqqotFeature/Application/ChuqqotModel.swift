import Foundation
import ONTKit
import Observation

/// Le modèle de l'onglet **Chuqqot**.
///
/// ## Ce qu'il sait, et tout ce qu'il ne sait pas
///
/// Un seul port : `ChuqqotRepository`. L'onglet n'a aucune raison de pouvoir
/// lire le corpus, le lexique ou le compte, et ne le peut donc pas — c'est la
/// même règle que `LexiconModel`, qui ne connaît que le glossaire.
///
/// Elle se paiera le jour où une chuqqah renverra à un verset : il faudra alors
/// une dépendance, et elle se déclarera. Une dépendance qu'on prend « au cas
/// où » ne se retire jamais, parce que personne ne sait plus si elle sert.
///
/// ## Pourquoi un modèle pour si peu
///
/// Il n'orchestre qu'une lecture, et la vue pourrait appeler le dépôt
/// elle-même. Deux raisons de ne pas le faire, et la seconde est la vraie :
///
/// - **le rechargement**. Une chuqqah validée arrive par le corpus, en cours de
///   route. Vider le cache du dépôt ne change aucune propriété observée : sans
///   un `@Observable` entre les deux, la vue ne relit rien et la chuqqah neuve
///   attend le prochain lancement. C'est le défaut exact qu'ont connu la table
///   des matières et le lexique, deux fois ;
/// - **l'épreuve**. Un modèle se construit sur un dépôt de papier, sans écran,
///   sans simulateur. C'est ce qui permet de vérifier l'ordre de lecture en
///   quelques millisecondes plutôt qu'en montant une hiérarchie de vues.
@MainActor
@Observable
public final class ChuqqotModel {
    private let depot: any ChuqqotRepository
    private let arrivals: any ArrivalsRepository
    private let now: @Sendable () -> Date

    /// Les chuqqot publiées, **dans l'ordre de lecture**.
    ///
    /// Vide est la réponse normale aujourd'hui : les sept écrites sont en
    /// brouillon, et la garde du pipeline les retient — un énoncé permanent
    /// « en attente de validation » se contredirait lui-même. L'écran le dit
    /// en toutes lettres au lieu de laisser croire à une panne.
    public private(set) var chuqqot: [Chuqqah] = []

    /// Arrivées chez ce lecteur depuis moins d'un mois. Voir `Arrivals`.
    private var newIds: Set<String> = []
    func isNew(_ id: String) -> Bool { newIds.contains(id) }

    public init(
        depot: any ChuqqotRepository, arrivals: any ArrivalsRepository = NoArrivals(),
        now: @escaping @Sendable () -> Date = { .now }
    ) {
        self.depot = depot
        self.arrivals = arrivals
        self.now = now
        charger()
    }

    /// La ḥuqqah à l'écran, et le bloc en haut de la page — `nil` tant qu'on
    /// n'a pas défilé. C'est ce que Récents retient.
    public struct Position: Equatable, Sendable {
        public let id: String
        public let block: Int?
    }
    public private(set) var position: Position?

    func reading(_ id: String, block: Int?) { position = Position(id: id, block: block) }
    func stoppedReading(_ id: String) { if position?.id == id { position = nil } }

    public func chuqqah(_ id: String) -> Chuqqah? { chuqqot.first { $0.id == id } }

    /// Le titre sans ses marques Markdown.
    public func title(_ id: String) -> String? { chuqqah(id).map { TitreDeChuqqah.brut($0.titre) } }

    /// Le texte à partir d'un bloc, assez pour remplir une vignette.
    public func excerpt(_ id: String, from block: Int) -> String {
        (chuqqah(id)?.blocs ?? []).dropFirst(block).prefix(6)
            .map { $0.proseText }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    private func charger() {
        chuqqot = depot.chuqqot()
        newIds = arrivals.newAfterRecording(["chuqqot": chuqqot.map(\.id)], at: now())
    }

    /// À appeler quand le corpus sur disque a changé.
    ///
    /// Jumelle de `LexiconModel.glossaryChanged()`, et pour la même raison :
    /// le dépôt a oublié son cache, encore faut-il que quelqu'un le relise et
    /// que la vue l'apprenne.
    public func corpusChanged() {
        charger()
    }
}

extension Block {
    /// Le texte de ce bloc, gloses et hébreu compris : une ḥuqqah n'est pas le
    /// corpus — voir `ONTTheme.horsCorpus`.
    fileprivate var proseText: String {
        switch self {
        case .heading(_, let nodes), .paragraph(let nodes), .quote(let nodes): Self.prose(nodes)
        case .list(_, let items): items.map(Self.prose).joined(separator: "\n")
        case .verses(let verses): verses.map { Self.prose($0.nodes) }.joined(separator: " ")
        case .table, .rule: ""
        }
    }

    private static func prose(_ nodes: [Inline]) -> String {
        nodes.plainText(gloss: true, level3: true).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

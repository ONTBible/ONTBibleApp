import Foundation
import ONTKit
import Observation

/// Le modèle du lexique.
///
/// Ne dépend que de `GlossaryRepository` : la feature n'a aucune raison de
/// pouvoir lire le corpus, et ne le peut donc pas.
@MainActor
@Observable
public final class LexiconModel {
    private let glossary: any GlossaryRepository
    private let shemot: any ShemotRepository
    private let feuilles: any PrononciationRepository

    /// Le dépôt lui-même, pour la feuille — elle recharge la fiche entière,
    /// définition comprise, et n'a que faire de la liste allégée.
    public var depotDesNoms: any ShemotRepository { shemot }

    public private(set) var entries: [GlossaryEntry] = []
    private var byLemma: [String: GlossaryEntry] = [:]

    /// Les fiches des noms propres — **273 contre 61 termes**.
    ///
    /// Elles vivent dans `shemot.json`, un port à part et une feuille à part :
    /// un Shem désigne un porteur, un terme désigne un concept. Le Lexique les
    /// montre côte à côte parce qu'un lecteur qui cherche un mot ne sait pas
    /// d'avance dans quelle couche il tombe — mais il ne les mélange pas.
    public private(set) var noms: [ShemEntry] = []

    /// La feuille de prononciation, ou `nil` tant que le vault ne la porte pas.
    ///
    /// Lue une fois comme le reste : elle change quand le corpus change, et
    /// `recharger()` la reprend avec lui.
    public private(set) var prononciation: FeuilleDePrononciation?

    public init(
        glossary: any GlossaryRepository,
        shemot: any ShemotRepository,
        feuilles: any PrononciationRepository
    ) {
        self.glossary = glossary
        self.shemot = shemot
        self.feuilles = feuilles
        load()
    }

    @ObservationIgnored private var catalog: LexiconCatalog?
    @ObservationIgnored private var preparation: Task<Void, Never>?

    /// Les rangées que l'écran montre, par lettre.
    public func sections(scope: Scope, search: String) -> [TrancheAlphabetique<LexiconRow>] {
        // Lues même quand le catalogue est prêt : c'est ce qui fait redessiner
        // l'écran quand le corpus change.
        let (entries, noms) = (entries, noms)
        let current = catalog ?? LexiconCatalog(entries: entries, names: noms)
        catalog = current
        return current.sections(scope: scope, search: search)
    }

    /// Hors du fil principal : l'onglet s'ouvre déjà prêt.
    private func prepareCatalog() {
        preparation?.cancel()
        catalog = nil
        let (entries, noms) = (entries, noms)
        preparation = Task {
            let prepared = await Task.detached { LexiconCatalog(entries: entries, names: noms) }.value
            guard !Task.isCancelled, catalog == nil else { return }
            catalog = prepared
        }
    }

    private func load() {
        entries = (try? glossary.entries()) ?? []
        noms = (try? shemot.entries()) ?? []
        prononciation = feuilles.feuille()
        byLemma = Dictionary(entries.map { ($0.lemma, $0) }, uniquingKeysWith: { first, _ in first })
        prepareCatalog()
    }

    /// À appeler quand le lexique sur disque a changé.
    ///
    /// `entries` est chargé une fois, à la construction. Une entrée corrigée en
    /// cours de route restait donc invisible jusqu'au lancement suivant, alors
    /// même qu'elle était déjà écrite sur le disque.
    public func glossaryChanged() {
        load()
    }

    public func entry(_ lemma: String) -> GlossaryEntry? { byLemma[lemma] }

    /// Les passages où un intraduisible paraît.
    ///
    /// `bodyOnly` répond à « où ce mot est dans le texte », par opposition à
    /// « où on l'explique » — deux questions distinctes (§2.1), et la fiche
    /// doit pouvoir poser l'une sans l'autre.
    public func occurrences(_ lemma: String, bodyOnly: Bool) -> [Occurrence] {
        let all = glossary.occurrences(of: lemma)
        return bodyOnly ? all.filter { $0.level == .body } : all
    }

    /// Le filtre du catalogue.
    public enum Scope: String, CaseIterable, Sendable {
        case all = "Tout"  // ne se traduit pas : identifiant, le libellé est `label`
        case tagged = "Intraduisibles"  // ne se traduit pas : identifiant, le libellé est `label`
        case fixed = "Vocabulaire fixé"  // ne se traduit pas : identifiant, le libellé est `label`
        case shemot = "Shemot"  // ne se traduit pas : identifiant, le libellé est `label`

        /// Le libellé affiché, dans la langue du lecteur.
        public var label: String {
            switch self {
            case .tagged: String(localized: "Intraduisibles")
            case .fixed: String(localized: "Vocabulaire fixé")
            case .all: String(localized: "Tout")
            case .shemot: String(localized: "Shemot")
            }
        }

        // **L'ordre des segments est celui de `allCases`.** « Tout » avait été
        // retiré, puis rendu à la demande de Gloire : il montre tout le
        // vocabulaire du glossaire, pas les Shemot, qui vivent dans un autre
        // fichier. Le 16/12/26, Gloire a fait passer Shemot en troisième :
        // « ce n'est pas logique de le mettre après Tout ». Le 23/12/26, « Tout »
        // passe en tête, et devient le filtre d'ouverture : « c'est bizarre de
        // devoir aller chercher le tout ». Suivent les trois espèces.
    }
}

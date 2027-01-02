import Foundation

// **Les onglets de lecture — « Récents ».**
//
// Gloire, le 11 décembre 2026, devant Bible Strong : un onglet de la barre qui
// garde plusieurs passages ouverts, chaque résultat de recherche en ouvrant un
// nouveau, et des **groupes** — un jeu d'onglets par sujet d'étude. Toucher
// une carte rouvre son passage dans l'onglet Bible. C'était le chantier
// convenu le 15 août 2026 (« plusieurs unités ouvertes, à la Safari »).
//
// Le domaine est une valeur : chaque opération est une mutation pure,
// éprouvée sans disque ni interface. Le modèle de l'app la porte, le dépôt la
// garde.

/// Un passage ouvert : un livre, une unité, et le verset où l'on en est.
///
/// **Une ḥuqqah aussi** (#1098, Gloire, 30/12/26). Elle prend l'adresse
/// qu'elle a sur le site, `chuqqot/{id}`, et son « verset » est la place du
/// bloc où l'on s'est arrêté : le fichier des onglets ne change pas de forme.
public struct ReadingTab: Codable, Hashable, Sendable, Identifiable {
    public let id: UUID
    public var bookId: String
    public var chapterId: String
    public var verse: Int?
    /// Voir `ReadingPosition.depth`.
    public var depth: Double?
    public var openedAt: Date
    /// La dernière fois qu'on y est entré. `nil` : jamais rouvert depuis
    /// `openedAt`, ou un fichier d'avant ce tri (#1270).
    public var reopenedAt: Date?
    public var lastOpenedAt: Date { reopenedAt ?? openedAt }
    /// Épinglé : rangé en tête, à part, et épargné par « Fermer les autres ».
    public var isPinned: Bool

    static let chuqqotShelf = "chuqqot"

    /// La ḥuqqah que cet onglet tient, ou `nil` pour un passage de la Bible.
    public var chuqqahId: String? { bookId == Self.chuqqotShelf ? chapterId : nil }

    /// La Bible ne reprend qu'un chapitre : une ḥuqqah n'est jamais l'onglet
    /// actif d'un groupe.
    var canBeActive: Bool { chuqqahId == nil }
    /// Une ḥuqqah a une seule carte par groupe : la seconde ne suivrait rien.
    public var canBeDuplicated: Bool { chuqqahId == nil }

    public init(
        id: UUID = UUID(), bookId: String, chapterId: String, verse: Int?, depth: Double? = nil, openedAt: Date,
        reopenedAt: Date? = nil, isPinned: Bool = false
    ) {
        self.id = id
        self.bookId = bookId
        self.chapterId = chapterId
        self.verse = verse
        self.depth = depth
        self.openedAt = openedAt
        self.reopenedAt = reopenedAt
        self.isPinned = isPinned
    }

    /// `isPinned` est arrivé après les premiers fichiers : son absence vaut
    /// « non épinglé », pas un fichier illisible.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        bookId = try c.decode(String.self, forKey: .bookId)
        chapterId = try c.decode(String.self, forKey: .chapterId)
        verse = try c.decodeIfPresent(Int.self, forKey: .verse)
        depth = try c.decodeIfPresent(Double.self, forKey: .depth)
        openedAt = try c.decode(Date.self, forKey: .openedAt)
        reopenedAt = try c.decodeIfPresent(Date.self, forKey: .reopenedAt)
        isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
    }
}

/// L'ordre dans lequel « Trier par » range les onglets, et les garde.
public enum ReadingTabOrder: String, Codable, CaseIterable, Sendable {
    /// L'ordre des livres du corpus, puis des unités, puis des versets.
    case canon
    /// Le dernier où l'on est entré en premier.
    case lastOpened
    /// La carte créée le plus récemment en premier, rouverte depuis ou non.
    case dateAdded
    /// L'ordre du lecteur : celui où il a posé ses cartes à la main.
    case manual
}

/// Un jeu d'onglets, autour d'un sujet d'étude — ou le groupe principal.
public struct ReadingTabGroup: Codable, Hashable, Sendable, Identifiable {
    public let id: UUID
    /// Vide pour le groupe principal, qui porte un nom traduit à l'affichage.
    public var name: String
    public var tabs: [ReadingTab]
    /// L'onglet que l'onglet Bible montre quand ce groupe est le courant.
    public var activeTabId: UUID?
    public let createdAt: Date
    /// Le tri que le groupe garde — « Dernière ouverture » tant que le lecteur
    /// n'en a pas choisi un autre (Gloire, 1/01/27).
    public var order: ReadingTabOrder

    public var isMain: Bool { name.isEmpty }

    public init(
        id: UUID = UUID(), name: String, tabs: [ReadingTab] = [], activeTabId: UUID? = nil,
        createdAt: Date, order: ReadingTabOrder = .lastOpened
    ) {
        self.id = id
        self.name = name
        self.tabs = tabs
        self.activeTabId = activeTabId
        self.createdAt = createdAt
        self.order = order
    }

    /// Un fichier d'avant le tri n'en porte pas : il prend celui par défaut.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        tabs = try c.decode([ReadingTab].self, forKey: .tabs)
        activeTabId = try c.decodeIfPresent(UUID.self, forKey: .activeTabId)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        order = (try? c.decodeIfPresent(ReadingTabOrder.self, forKey: .order)) ?? .lastOpened
    }

    /// **La ḥuqqah en lecture** : la dernière ouverte. Rien à retenir de plus
    /// que les dates, et la fermer désigne d'elle-même la précédente.
    public var chuqqahInReading: ReadingTab? {
        tabs.filter { $0.chuqqahId != nil }.max { $0.lastOpenedAt < $1.lastOpenedAt }
    }

    public var activeTab: ReadingTab? {
        tabs.first { $0.id == activeTabId }
    }

    var firstTabForTheBible: UUID? { tabs.first(where: \.canBeActive)?.id }

    /// Une ḥuqqah appelle ceci à chaque bloc : tant que la carte est déjà la
    /// dernière ouverte, rien ne change, donc rien ne s'enregistre.
    mutating func markOpened(at t: Int, now: Date) {
        let opened = tabs[t].lastOpenedAt
        let others = tabs.indices.filter { $0 != t }.map { tabs[$0].lastOpenedAt }
        guard let latest = others.max(), opened <= latest else { return }
        tabs[t].reopenedAt = now
    }

    mutating func sort(bookRank: [String: Int]) {
        switch order {
        case .manual: return
        case .lastOpened:
            tabs.sort { $0.lastOpenedAt > $1.lastOpenedAt }
        case .dateAdded:
            tabs.sort { $0.openedAt > $1.openedAt }
        case .canon:
            // Sans la place des livres, trier mélangerait tout.
            guard !bookRank.isEmpty else { return }
            tabs.sort { a, b in
                let ra = bookRank[a.bookId] ?? .max, rb = bookRank[b.bookId] ?? .max
                if ra != rb { return ra < rb }
                if a.chapterId != b.chapterId {
                    return a.chapterId.localizedStandardCompare(b.chapterId) == .orderedAscending
                }
                return (a.verse ?? 0) < (b.verse ?? 0)
            }
        }
    }
}

/// Tous les groupes, et celui qu'on regarde.
public struct ReadingTabs: Codable, Hashable, Sendable {
    public private(set) var groups: [ReadingTabGroup]
    public private(set) var currentGroupId: UUID

    /// Un seul groupe, le principal, sans onglet.
    public static func initial(now: Date = .now) -> ReadingTabs {
        let main = ReadingTabGroup(name: "", createdAt: now)
        return ReadingTabs(groups: [main], currentGroupId: main.id)
    }

    private init(groups: [ReadingTabGroup], currentGroupId: UUID) {
        self.groups = groups
        self.currentGroupId = currentGroupId
    }

    /// **Toujours un groupe courant qui existe.** Un fichier abîmé — groupe
    /// courant disparu, aucun groupe — est réparé à la lecture plutôt que de
    /// faire tomber l'écran : on retombe sur le premier groupe, ou sur un
    /// principal neuf.
    ///
    /// **Et un groupe qui a des onglets en a un actif, qui est l'un des
    /// siens** : sans quoi, en changeant de groupe, la lecture retombait sur
    /// le sommaire au lieu de reprendre sa carte (« Bokutachi », relevé le
    /// 16/12/26). On reprend le premier.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        var groups = try c.decodeIfPresent([ReadingTabGroup].self, forKey: .groups) ?? []
        if groups.isEmpty { groups = [ReadingTabGroup(name: "", createdAt: .now)] }
        for g in groups.indices where groups[g].activeTab == nil {
            groups[g].activeTabId = groups[g].firstTabForTheBible
        }
        let wanted = try c.decodeIfPresent(UUID.self, forKey: .currentGroupId)
        self.groups = groups
        self.currentGroupId = groups.contains { $0.id == wanted } ? wanted ?? groups[0].id : groups[0].id
    }

    private enum CodingKeys: String, CodingKey { case groups, currentGroupId }

    private var currentIndex: Int {
        groups.firstIndex { $0.id == currentGroupId } ?? 0
    }

    public var current: ReadingTabGroup { groups[currentIndex] }

    // MARK: - Les onglets du groupe courant

    /// **Un nouvel onglet, toujours** — un résultat de recherche ne remplace
    /// jamais la lecture en cours (décision de Gloire). Il devient l'actif.
    @discardableResult
    public mutating func open(
        bookId: String, chapterId: String, verse: Int?, depth: Double? = nil, now: Date = .now
    ) -> UUID {
        let tab = ReadingTab(bookId: bookId, chapterId: chapterId, verse: verse, depth: depth, openedAt: now)
        groups[currentIndex].tabs.append(tab)
        groups[currentIndex].activeTabId = tab.id
        return tab.id
    }

    /// **L'onglet actif suit la lecture**, comme dans Bible Strong : la Bible
    /// est l'un des onglets. Sans onglet actif, la lecture en devient un.
    ///
    /// Ce n'est pas une ouverture : la place s'écrit aussi au lancement, ou
    /// quand une page se prépare sans se montrer. Voir `enterActiveTab`.
    public mutating func follow(
        bookId: String, chapterId: String, verse: Int?, depth: Double? = nil, now: Date = .now
    ) {
        let i = currentIndex
        guard let id = groups[i].activeTabId,
            let t = groups[i].tabs.firstIndex(where: { $0.id == id })
        else {
            open(bookId: bookId, chapterId: chapterId, verse: verse, depth: depth, now: now)
            return
        }
        groups[i].tabs[t].bookId = bookId
        groups[i].tabs[t].chapterId = chapterId
        groups[i].tabs[t].verse = verse
        groups[i].tabs[t].depth = depth
    }

    /// **Une ḥuqqah lue a sa carte**, une seule par groupe : la relire la
    /// retrouve. `block` est `nil` à l'ouverture, avant tout défilement — la
    /// place d'avant est alors gardée. L'onglet actif ne bouge pas : c'est
    /// celui de la Bible.
    public mutating func follow(chuqqah id: String, block: Int?, now: Date = .now) {
        let i = currentIndex
        guard let t = groups[i].tabs.firstIndex(where: { $0.chuqqahId == id }) else {
            groups[i].tabs.append(
                ReadingTab(bookId: ReadingTab.chuqqotShelf, chapterId: id, verse: block, openedAt: now))
            return
        }
        if let block { groups[i].tabs[t].verse = block }
        groups[i].markOpened(at: t, now: now)
    }

    public mutating func activate(_ tabId: UUID) {
        let i = currentIndex
        guard groups[i].tabs.contains(where: { $0.id == tabId && $0.canBeActive }) else { return }
        groups[i].activeTabId = tabId
    }

    /// **Le lecteur entre dans la page de l'onglet actif** : elle est à
    /// l'écran. C'est la seule chose que « Dernière ouverture » retient.
    public mutating func enterActiveTab(now: Date = .now) {
        let i = currentIndex
        guard let t = groups[i].tabs.firstIndex(where: { $0.id == groups[i].activeTabId }) else { return }
        groups[i].markOpened(at: t, now: now)
    }

    /// Fermer l'actif désigne son voisin — le suivant, sinon le précédent —,
    /// pour que la Bible ait toujours un onglet à montrer tant qu'il en reste.
    public mutating func close(_ tabId: UUID) {
        let i = currentIndex
        guard let t = groups[i].tabs.firstIndex(where: { $0.id == tabId }) else { return }
        groups[i].tabs.remove(at: t)
        guard groups[i].activeTabId == tabId else { return }
        let tabs = groups[i].tabs
        let neighbor = tabs[t...].first(where: \.canBeActive) ?? tabs[..<t].last(where: \.canBeActive)
        groups[i].activeTabId = neighbor?.id
    }

    public mutating func closeAll() {
        groups[currentIndex].tabs.removeAll()
        groups[currentIndex].activeTabId = nil
    }

    /// Fermer une sélection — la sélection multiple, comme dans Safari. Elle
    /// peut couvrir plusieurs groupes : on la cherche dans chacun. Dans chaque
    /// groupe, l'actif fermé passe la main au premier onglet qui reste.
    public mutating func close(_ tabIds: Set<UUID>) {
        for g in groups.indices { remove(tabIds, fromGroupAt: g) }
    }

    /// Retire ces onglets d'un groupe, et les rend dans leur ordre.
    @discardableResult
    private mutating func remove(_ tabIds: Set<UUID>, fromGroupAt g: Int) -> [ReadingTab] {
        let removed = groups[g].tabs.filter { tabIds.contains($0.id) }
        guard !removed.isEmpty else { return [] }
        let wasActive = groups[g].activeTabId.map(tabIds.contains) ?? false
        groups[g].tabs.removeAll { tabIds.contains($0.id) }
        if wasActive { groups[g].activeTabId = groups[g].firstTabForTheBible }
        return removed
    }

    /// **Les épinglés survivent**, comme dans Safari : épingler, c'est
    /// justement dire « celui-là reste ». `shown` : ceux que le lecteur a sous
    /// les yeux ; il ne ferme pas ce qu'il ne voit pas.
    public mutating func closeOthers(than tabId: UUID, among shown: Set<UUID>) {
        let i = currentIndex
        guard let kept = groups[i].tabs.first(where: { $0.id == tabId }) else { return }
        groups[i].tabs.removeAll { $0.id != tabId && !$0.isPinned && shown.contains($0.id) }
        if let active = groups[i].activeTabId, !groups[i].tabs.contains(where: { $0.id == active }) {
            groups[i].activeTabId = kept.canBeActive ? tabId : groups[i].firstTabForTheBible
        }
    }

    /// Dans le groupe de l'onglet, quel qu'il soit : une sélection couvre
    /// plusieurs groupes.
    public mutating func setPinned(_ tabId: UUID, _ isPinned: Bool) {
        for g in groups.indices {
            guard let t = groups[g].tabs.firstIndex(where: { $0.id == tabId }) else { continue }
            groups[g].tabs[t].isPinned = isPinned
            return
        }
    }

    /// La copie se range juste après l'original, sans lui voler l'actif.
    @discardableResult
    public mutating func duplicate(_ tabId: UUID, now: Date = .now) -> UUID? {
        let i = currentIndex
        guard let t = groups[i].tabs.firstIndex(where: { $0.id == tabId && $0.canBeDuplicated }) else { return nil }
        let original = groups[i].tabs[t]
        let copy = ReadingTab(
            bookId: original.bookId, chapterId: original.chapterId, verse: original.verse,
            depth: original.depth, openedAt: now,
            reopenedAt: original.lastOpenedAt)
        groups[i].tabs.insert(copy, at: t + 1)
        return copy.id
    }

    /// Glisser-déposer : l'onglet prend la place `destination` dans la liste
    /// **après** son retrait — la convention d'un tableau qu'on réordonne.
    /// Ranger à la main met fin au tri.
    public mutating func move(_ tabId: UUID, to destination: Int) {
        let i = currentIndex
        guard let t = groups[i].tabs.firstIndex(where: { $0.id == tabId }) else { return }
        let tab = groups[i].tabs.remove(at: t)
        let place = max(0, min(destination, groups[i].tabs.count))
        groups[i].tabs.insert(tab, at: place)
        // Reposée là où elle était, elle n'a rien rangé.
        guard place != t else { return }
        groups[i].order = .manual
    }

    /// Déplacer vers un groupe. La sélection peut venir de plusieurs groupes,
    /// le courant compris, et aller vers n'importe lequel : ceux qui y sont
    /// déjà ne bougent pas, les autres s'ajoutent à la fin, dans l'ordre des
    /// groupes puis le leur. Le courant ne change pas.
    public mutating func move(_ tabIds: Set<UUID>, toGroup groupId: UUID) {
        guard let destination = groups.firstIndex(where: { $0.id == groupId }) else { return }
        let moving = groups.indices
            .filter { $0 != destination }
            .flatMap { remove(tabIds, fromGroupAt: $0) }
        guard !moving.isEmpty else { return }
        groups[destination].tabs.append(contentsOf: moving)
        if groups[destination].activeTabId == nil {
            groups[destination].activeTabId = moving.first(where: \.canBeActive)?.id
        }
    }

    /// Trier le groupe courant, et garder ce tri. `bookRank` donne la place de chaque livre dans le corpus ; un
    /// livre inconnu passe après les autres.
    public mutating func arrange(by order: ReadingTabOrder, bookRank: [String: Int] = [:]) {
        groups[currentIndex].order = order
        groups[currentIndex].sort(bookRank: bookRank)
    }

    /// Chaque groupe trié le reste, quoi qu'on y ait ouvert ou déplacé.
    public mutating func keepSorted(bookRank: [String: Int]) {
        for g in groups.indices { groups[g].sort(bookRank: bookRank) }
    }

    // MARK: - Les groupes

    /// Un groupe neuf, vide, qui devient le courant. Un nom vide est refusé :
    /// il est réservé au groupe principal.
    @discardableResult
    public mutating func addGroup(named name: String, now: Date = .now) -> UUID? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let group = ReadingTabGroup(name: trimmed, createdAt: now)
        groups.append(group)
        currentGroupId = group.id
        return group.id
    }

    public mutating func select(group groupId: UUID) {
        guard groups.contains(where: { $0.id == groupId }) else { return }
        currentGroupId = groupId
    }

    public mutating func rename(group groupId: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let g = groups.firstIndex(where: { $0.id == groupId }),
            !groups[g].isMain
        else { return }
        groups[g].name = trimmed
    }

    /// Réordonner les groupes — les poignées de « Gérer les groupes ». Le
    /// groupe principal reste en tête, quoi qu'on fasse : c'est là que Safari
    /// garde le sien.
    public mutating func moveGroups(fromOffsets source: IndexSet, toOffset destination: Int) {
        // La sémantique de `List.onMove` : la destination se compte avant le
        // retrait. Écrite à la main — `move(fromOffsets:)` est à SwiftUI, et
        // le domaine n'en dépend pas.
        let moving = source.map { groups[$0] }
        let before = source.filter { $0 < destination }.count
        for index in source.sorted(by: >) { groups.remove(at: index) }
        groups.insert(contentsOf: moving, at: max(0, min(destination - before, groups.count)))
        if let main = groups.firstIndex(where: \.isMain), main != 0 {
            groups.insert(groups.remove(at: main), at: 0)
        }
    }

    /// Le groupe principal ne se supprime pas : il faut toujours un endroit où
    /// les résultats de recherche arrivent. Supprimer le courant ramène au
    /// principal.
    public mutating func delete(group groupId: UUID) {
        guard let g = groups.firstIndex(where: { $0.id == groupId }), !groups[g].isMain else { return }
        groups.remove(at: g)
        if currentGroupId == groupId {
            currentGroupId = groups.first(where: \.isMain)?.id ?? groups[0].id
        }
    }
}

extension ReadingTabs {
    var tabIds: Set<UUID> { Set(groups.flatMap(\.tabs).map(\.id)) }

    /// **Rouvrir ce qu'un geste a fermé** (#1123) : les groupes à leur rang,
    /// les onglets à leur place, l'onglet en lecture et le groupe courant
    /// d'avant.
    ///
    /// Les deux derniers ne reviennent que s'ils sont encore ceux que le geste
    /// avait désignés : le lecteur qui a changé de groupe ou ouvert un onglet
    /// depuis garde son choix.
    public mutating func reopen(_ removal: ReadingTabsRemoval) {
        for (rank, group) in removal.before.groups.enumerated()
        where removal.deletedGroupIds.contains(group.id) && !groups.contains(where: { $0.id == group.id }) {
            groups.insert(group, at: min(rank, groups.count))
        }
        for group in removal.before.groups where !removal.deletedGroupIds.contains(group.id) {
            guard let g = groups.firstIndex(where: { $0.id == group.id }) else { continue }
            for (place, tab) in group.tabs.enumerated() where removal.closedTabIds.contains(tab.id) {
                guard !holds(tab, inGroupAt: g) else { continue }
                groups[g].tabs.insert(tab, at: min(place, groups[g].tabs.count))
            }
            let designated = removal.after.groups.first { $0.id == group.id }?.activeTabId
            if groups[g].activeTabId == designated,
                groups[g].tabs.contains(where: { $0.id == group.activeTabId })
            {
                groups[g].activeTabId = group.activeTabId
            }
        }
        if currentGroupId == removal.after.currentGroupId { select(group: removal.before.currentGroupId) }
    }

    /// **Défaire un déplacement** : chaque onglet revient dans son groupe, à sa
    /// place, tel qu'il est maintenant. Un onglet parti ailleurs depuis y
    /// reste.
    public mutating func undo(_ move: ReadingTabsMove) {
        for origin in move.before.groups where origin.id != move.destinationId {
            guard let g = groups.firstIndex(where: { $0.id == origin.id }) else { continue }
            for (place, tab) in origin.tabs.enumerated() where move.movedTabIds.contains(tab.id) {
                guard let d = groups.firstIndex(where: { $0.id == move.destinationId }),
                    !holds(tab, inGroupAt: g),
                    let returning = remove([tab.id], fromGroupAt: d).first
                else { continue }
                groups[g].tabs.insert(returning, at: min(place, groups[g].tabs.count))
            }
            let designated = move.after.groups.first { $0.id == origin.id }?.activeTabId
            if groups[g].activeTabId == designated,
                groups[g].tabs.contains(where: { $0.id == origin.activeTabId })
            {
                groups[g].activeTabId = origin.activeTabId
            }
        }
        if move.createsItsGroup, groups.first(where: { $0.id == move.destinationId })?.tabs.isEmpty == true {
            delete(group: move.destinationId)
        }
    }

    /// Une ḥuqqah n'a qu'une carte par groupe : relue entre-temps, la sienne
    /// est déjà là, sous un autre identifiant.
    private func holds(_ tab: ReadingTab, inGroupAt g: Int) -> Bool {
        groups[g].tabs.contains { $0.id == tab.id || ($0.chuqqahId != nil && $0.chuqqahId == tab.chuqqahId) }
    }
}

/// Où les onglets survivent au redémarrage.
public protocol ReadingTabsRepository: AnyObject {
    var tabs: ReadingTabs { get }
    func save(_ tabs: ReadingTabs)
}

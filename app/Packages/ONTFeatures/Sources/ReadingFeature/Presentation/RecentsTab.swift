import ChuqqotFeature
import ONTDesignSystem
import ONTKit
import SwiftUI
import UniformTypeIdentifiers

#if os(iOS)
    import UIKit
#endif

/// **L'onglet « Récents »** — les passages ouverts, en cartes, groupe par groupe.
///
/// Toucher une carte rouvre son passage dans l'onglet Bible, comme Bible
/// Strong ; un résultat de recherche en ouvre toujours une nouvelle. Le titre
/// est le groupe courant, et c'est par lui qu'on change de groupe — le menu de
/// titre du système.
///
/// **Et la grille se manie comme celle de Safari** (#629, Gloire, 11 décembre
/// 2026, vidéo à l'appui) : un appui long soulève la carte et ouvre son menu,
/// on la glisse pour la ranger ailleurs, on en sélectionne plusieurs, on en
/// épingle. Tout reste en SwiftUI : son menu contextuel *est* celui de Safari
/// (`UIContextMenuInteraction`), et le glisser-déposer s'y enchaîne seul.
public struct RecentsTab: View {
    @Environment(RecentsModel.self) private var recents
    @Environment(Router.self) private var router
    @Environment(ReadingModel.self) private var reading
    @Environment(ChuqqotModel.self) private var chuqqot
    @Environment(BriefMessages.self) private var messages: BriefMessages?
    @Environment(\.ontTabFilter) private var tabFilter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.ontTheme) private var theme
    @Environment(\.ontOpenDrawer) private var openDrawer
    /// Tout l'environnement, pour le rendre aux cartes : logées dans une vue
    /// UIKit (`CardHost`), elles ne l'héritent plus.
    @Environment(\.self) private var environment
    @Environment(\.displayScale) private var displayScale
    private var spacing = ONTSpacing()
    @AppStorage("recentsShelf") private var shelf = RecentsShelf.corpus

    @State private var isNamingGroup = false
    @State private var newGroupName = ""
    /// **Renommer sur place, comme Safari** : le titre du groupe devient un
    /// champ, son nom sélectionné et le clavier ouvert ; la barre porte ✕ et ✓.
    @State private var isRenamingGroup = false
    @State private var renamedGroupName = ""
    @State private var renameSelection: TextSelection?
    @FocusState private var isTitleFocused: Bool
    /// Les onglets qui partiront dans le groupe qu'on est en train de nommer —
    /// « Déplacer vers › Nouveau groupe… ». Vide pour un groupe créé seul.
    @State private var movingToNewGroup: Set<UUID> = []
    @State private var isShowingGroups = false
    /// Le cadre de chaque carte **dans sa page**, et non à l'écran : à l'écran
    /// il changeait à chaque image d'un défilement, et toutes les cartes se
    /// redessinaient avec lui (#1305). `screenFrame` le rend à l'écran.
    @State private var cardFrames: [UUID: CGRect] = [:]
    #if os(iOS)
        @State private var openingStage = CardOpeningStage()
        @State private var pictures = CardPictures()
    #else
        /// L'ouverture en cours : la surface née sur la carte, et si elle
        /// couvre déjà l'écran.
        @State private var opening: (card: CardID, isCovering: Bool)?
    #endif
    /// La sélection multiple : `nil` hors du mode, un ensemble (vide compris)
    /// dedans.
    @State private var selection: Set<UUID>?
    /// La carte qu'on est en train de glisser pour la ranger.
    @State private var dragging: UUID?
    /// D'où elle est partie, à l'écran.
    @State private var dragOrigin: CGRect?
    /// L'instant du dernier échange de places — hors de l'état observé : le
    /// noter ne doit rien rafraîchir.
    @State private var dragBox = DragBox()
    /// Le défilement de chaque page de groupe — ce que l'*autoscroll* d'un
    /// glisser fait avancer.
    @State private var pageScrolls: [UUID: ScrollPosition] = [:]
    /// Où le sélecteur se pose dans chaque page quand rien n'a défilé.
    @State private var selectorRests: [UUID: CGFloat] = [:]
    private nonisolated static let pinnedGap: CGFloat = 8
    private static let pageSpace = "recents-page"
    /// Lâchée, la vignette du système glisse encore vers sa case : la carte
    /// reste cachée dessous, mais son titre peut déjà revenir.
    @State private var isHeldCardDropped = false
    /// **Le titre de la carte qu'on vient de poser**, encore en chemin : chez
    /// Safari il revient avec un temps de retard, en partant de l'ancienne
    /// place (vidéo de Gloire, 20 h 50, 60 i/s : carte posée à 3,83 s, titre
    /// de 3,97 à 4,10 s). Le vecteur va de la nouvelle place à l'ancienne.
    @State private var landing: (tab: UUID, from: CGSize)?
    /// La page montrée, et son mouvement.
    @State private var pager = GroupPager()
    @State private var places = GroupPlaces()
    /// **Tirer après le dernier groupe en crée un** : la carte découverte est
    /// devenue la page, et l'on écrit son nom (#1305).
    @State private var isCreatingGroup = false
    @State private var createdGroupName = ""
    @FocusState private var isCreatedNameFocused: Bool
    @Environment(\.layoutDirection) private var layoutDirection
    /// La carte soulevée par un glissement : elle passe au-dessus de ses
    /// voisines, qu'elle survole en allant vers la gauche.
    @State private var lifted: UUID?
    /// La carte que son menu a soulevée : sa case se vide le temps du menu,
    /// sans quoi son liseré restait en bas quand sa page montait.
    @State private var raisedByMenu: UUID?
    /// La carte vers laquelle le liseré glisse : elle attend qu'il arrive
    /// pour porter le sien.
    @State private var outlineDestination: UUID?
    /// Ce qui fait vibrer la copie — un compteur, pour que deux copies de
    /// suite vibrent deux fois.
    @State private var copies = 0
    /// **La recherche dans les onglets, comme Safari** : la loupe du haut
    /// ouvre un champ à la place de la barre des groupes, posé sur le clavier.
    @State private var isSearchingTabs = false
    /// Les boutons du haut, partis par le haut le temps de la recherche — un
    /// état à part, animé explicitement : l'animation implicite sur
    /// `isSearchingTabs` attendait la mise en page du clavier, 0,17 s.
    @State private var areTopButtonsAway = false
    /// **Du cadre du titre au haut des cartes : 17 pt**, soit ~90 px (30 pt)
    /// entre le bas des glyphes du titre et les cartes — le double de Safari.
    /// À ses 44 px, c'était « beaucoup trop proche » sur l'iPhone de Gloire ;
    /// au départ, à 185 px, trop loin (11/12/26). Mesuré au milieu des cartes,
    /// sur ONT TEST. Il suit le Dynamic Type, comme le titre.
    @ScaledMetric(relativeTo: .largeTitle) private var titleToGrid: CGFloat = 17
    private var barButton = ONTBarButtonMetrics()
    @State private var tabQuery = ""
    @FocusState private var isTabQueryFocused: Bool

    /// Une carte d'onglet, ou la carte « + ».
    enum CardID: Hashable { case tab(UUID), new }

    public init() {}

    public var body: some View {
        NavigationStack {
            content
                .ontScreen()
                // Hors sélection, le titre est dans la page et glisse avec
                // elle ; la barre n'en porte pas.
                .ontTitreDEcran(selection == nil ? "" : screenTitle)
                .toolbarTitleMenu { groupsMenu }
                .toolbar { toolbarContent }
                .ontDrawerButton(isHidden: isRenamingGroup || isCreatingGroup || isSearchingTabs)
                #if os(iOS)
                    // **Pas de barre de navigation, dans aucun mode** : ses
                    // boutons flottent sur la page, comme ceux de Safari. Le
                    // champ de recherche que la `TabView` déroulait dans cette
                    // barre part avec elle — ni `.toolbar(removing: .search)`
                    // ni `.hidden()` ne l'ôtaient (mesuré sur ONT TEST).
                    //
                    // La sélection et le renommage la gardaient : y entrer
                    // ramenait la barre, donc le champ, et la page sautait
                    // sous deux titres superposés (vidéo de Gloire, 20 h 25,
                    // 11/12/26).
                    .toolbar(hasFloatingButtons ? .hidden : .automatic, for: .navigationBar)
                #endif
                .alert("Nouveau groupe", isPresented: $isNamingGroup) {
                    TextField("Nom du groupe", text: $newGroupName)
                    Button("Créer") {
                        ONTMouvement.avec(reduceMotion, ONTMouvement.ressort) {
                            confirm(recents.addGroup(named: newGroupName, moving: movingToNewGroup))
                        }
                        if !movingToNewGroup.isEmpty { selection = nil }
                        newGroupName = ""
                        movingToNewGroup = []
                    }
                    Button("Annuler", role: .cancel) {
                        newGroupName = ""
                        movingToNewGroup = []
                    }
                }
                .ontFeuille(presentee: $isShowingGroups, titre: String(localized: "Groupes")) {
                    GroupsList(
                        references: { group in group.tabs.map(reference).joined(separator: "\n\n") },
                        label: { tab in shortReference(tab) },
                        open: { group, tab in
                            recents.select(group: group.id)
                            shelf = RecentsShelf(of: tab)
                            isShowingGroups = false
                            selection = nil
                            Task { @MainActor in
                                // La feuille descend d'abord : l'ouverture
                                // part d'une image de l'écran, et l'y
                                // garderait.
                                try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 420))
                                enter(.tab(tab.id))
                            }
                        })
                }
                .onAppear(perform: adoptTheOpenReading)
                .onChange(of: reading.allBooks.map(\.id), initial: true) { rankTheBooks() }
                // La carte qu'on vient d'ouvrir est passée en tête : on revient
                // là où elle est.
                // Changer de groupe change aussi la première carte : là, rien ne
                // remonte.
                .onChange(of: shownHead, initial: true) { _, head in
                    guard places.hasNewFirstCard(head.card, on: head.page),
                        recents.current.order == .lastOpened, dragging == nil
                    else { return }
                    pageScrolls[head.page.group, default: ScrollPosition()].scrollTo(edge: .top)
                }
                .onChange(of: drawnGroups) { before, now in keepPlaces(of: before.filter { !now.contains($0) }) }
                .onChange(of: shelf) { before, now in turnOtherGroups(from: before, to: now) }
                .onChange(of: recents.current.id) { readTheCurrentGroup() }
                .sensoryFeedback(.success, trigger: copies)
        }
    }

    // MARK: - Ce qu'on voit

    private func shelved(_ group: ReadingTabGroup) -> [ReadingTab] { group.tabs.filter(shelf.holds) }

    /// Les cartes du groupe courant que le sélecteur montre : **les gestes qui
    /// valent pour toutes ne touchent qu'elles**. Fermer ou copier ce qu'on ne
    /// voit pas serait une surprise.
    private var shownTabs: [ReadingTab] { shelved(recents.current) }

    private struct ShownHead: Equatable {
        let page: GroupPlaces.Page
        let card: UUID?
    }

    private var shownHead: ShownHead {
        ShownHead(page: .init(group: recents.current.id, shelf: shelf), card: shownTabs.first?.id)
    }

    /// Les groupes dont la page est dessinée.
    private var drawnGroups: [UUID] {
        recents.tabs.groups.enumerated().filter { pager.mounted.contains($0.offset) }.map(\.element.id)
    }

    /// Ces pages ne sont plus dessinées : leur place les attend.
    private func keepPlaces(of groups: [UUID]) {
        for group in groups {
            let page = GroupPlaces.Page(group: group, shelf: shelf)
            leave(page)
            pageScrolls[group] = ScrollPosition(y: places.offset(of: page))
            dragBox.scrolls[group] = nil
        }
    }

    /// Le sélecteur vaut pour tous les groupes : chacun retrouve sa place de
    /// ce côté-là. Le groupe courant, lui, montre ses premières cartes.
    private func turnOtherGroups(from before: RecentsShelf, to now: RecentsShelf) {
        for group in recents.tabs.groups.map(\.id) where group != recents.current.id {
            leave(.init(group: group, shelf: before))
            pageScrolls[group] = ScrollPosition(y: places.offset(of: .init(group: group, shelf: now)))
        }
    }

    private func leave(_ page: GroupPlaces.Page) {
        guard let geometry = dragBox.scrolls[page.group] else { return }
        places.leave(page, at: geometry.contentOffset.y + geometry.contentInsets.top)
    }

    /// Changer d'étagère vide la sélection : elle garderait des cartes qu'on
    /// ne voit plus.
    private var shelfChoice: Binding<RecentsShelf> {
        Binding {
            shelf
        } set: { chosen in
            shelf = chosen
            if selection != nil { selection = [] }
            showFirstCards()
        }
    }

    /// L'autre côté commence à ses premières cartes, sans que le sélecteur
    /// quitte le doigt qui vient de le toucher.
    private func showFirstCards() {
        let page = recents.current.id
        guard let geometry = dragBox.scrolls[page], let rest = selectorRests[page] else { return }
        let pinned = max(0, rest - Self.pinnedGap)
        guard geometry.contentOffset.y + geometry.contentInsets.top > pinned else { return }
        pageScrolls[page, default: ScrollPosition()].scrollTo(y: pinned)
    }

    /// Les cartes que le champ de la barre laisse voir — par le nom du livre,
    /// comme dans la Bible (voir `ONTTabFilter`).
    private func visibleTabs(_ group: ReadingTabGroup) -> [ReadingTab] {
        let query = isSearchingTabs ? tabQuery : tabFilter
        return shelved(group).filter { tab in
            if let title = tab.chuqqahId.flatMap(chuqqot.title) { return ONTTabFilter.matches(query, title) }
            guard let book = reading.outline(tab.bookId) else { return true }
            return ONTTabFilter.matches(query, in: book.searchableNames)
        }
    }

    /// Tant que rien n'est tapé, la grille est floutée et assombrie, comme
    /// chez Safari ; dès le premier caractère, elle se montre, filtrée.
    private var isGridVeiled: Bool { isSearchingTabs && tabQuery.isEmpty }

    private func openTabSearch() {
        // Safari : le flou et le champ sont là dès l'image suivante, sans
        // fondu ; le champ monte ensuite avec le clavier.
        isSearchingTabs = true
        withAnimation(reduceMotion ? nil : .easeIn(duration: 0.12)) { areTopButtonsAway = true }
        isTabQueryFocused = true
    }

    private func closeTabSearch() {
        isTabQueryFocused = false
        // Safari : le champ part d'un coup ; le flou se dissipe et la barre
        // des groupes remonte de ~52 pt en ~0,3 s, sans rebond.
        withAnimation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0)) {
            isSearchingTabs = false
            tabQuery = ""
        }
        withAnimation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.15)) { areTopButtonsAway = false }
    }

    private func pinnedTabs(_ group: ReadingTabGroup) -> [ReadingTab] { visibleTabs(group).filter(\.isPinned) }
    private func gridTabs(_ group: ReadingTabGroup) -> [ReadingTab] { visibleTabs(group).filter { !$0.isPinned } }

    /// On ne range pas une liste filtrée : la place d'une carte n'y dit rien
    /// de sa place réelle.
    private var canReorder: Bool { selection == nil && !ONTTabFilter.isActive(tabFilter) }

    private var screenTitle: String {
        guard selection != nil else { return Self.title(of: recents.current) }
        return selectedTabs.isEmpty
            ? String(localized: "Sélectionner des lectures")
            : String(localized: "Sélection : \(selectedTabs.count)")
    }

    /// **La grille, toujours — la carte « + » avec elle.** Vide, Récents
    /// montrait un écran « Aucun onglet » sans carte « + » : plus moyen d'en
    /// ouvrir un (relevé par Gloire). Le mot d'aide passe sous la grille.
    private var content: some View {
        // **Les groupes sont des pages posées côte à côte**, dans l'ordre de
        // la capsule — relevé image par image sur Safari (Gloire, 11/12/26).
        // La rangée se décale d'un indice *fractionnaire* que tient le doigt,
        // sur la page ou sur la capsule : les deux pages glissent ensemble, en
        // continu, puis se posent avec leur élan (`GroupPager`).
        GeometryReader { screen in
            let groups = recents.tabs.groups
            ZStack(alignment: .topLeading) {
                NewGroupReveal(
                    pager: pager, pageWidth: screen.size.width,
                    screenInsets: screen.safeAreaInsets, isNaming: isCreatingGroup, name: $createdGroupName, isFocused: $isCreatedNameFocused,
                    create: createNamedGroup)
                HStack(spacing: 0) {
                    ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                        Group {
                            // Seules les pages proches sont dessinées.
                            if pager.mounted.contains(index) {
                                groupPage(group)
                            } else {
                                Color.clear
                            }
                        }
                        .frame(width: screen.size.width)
                        .modifier(TouchableWhenHeaded(pager: pager, rank: index))
                    }
                }
                .modifier(FollowsGroupPager(pager: pager, pageWidth: screen.size.width))
                .frame(width: screen.size.width, alignment: .leading)
            }
            .contentShape(.rect)
            #if os(iOS)
                .gesture(pageSwipe(across: screen.size.width))
            #endif
        }
        // Le fond plus sombre de Safari vient d'`ontScreen()` : né ici, il est
        // devenu le jeton `screenVeil` de tous les écrans d'onglet.
        #if os(iOS)
            // La place des boutons du haut, réservée : ils sont dessinés plus
            // bas, hors du flou de la page.
            .safeAreaInset(edge: .top, spacing: 0) {
                if hasFloatingButtons { floatingButtons.hidden() }
            }
        #endif
        // **Le voile de la recherche** : la grille floutée et assombrie tant
        // que rien n'est tapé ; un toucher dessus referme la recherche.
        .blur(radius: isGridVeiled ? 16 : 0)
        #if os(iOS)
            // **Safari : les boutons du haut sortent par le haut** en même
            // temps que le flou arrive — 0,12 s, en accélérant — et reviennent
            // en 0,2 s, avec un point de dépassement (vidéo de 19 h 07,
            // 60 i/s). Hors du `.blur` de la page : il dessine dans un calque
            // borné à son cadre, et les boutons s'y effaçaient sur place au
            // lieu de monter (prise 38).
            .overlay(alignment: .top) {
                if hasFloatingButtons {
                    floatingButtons
                        .blur(radius: areTopButtonsAway ? 16 : 0)
                        .offset(y: areTopButtonsAway ? -120 : 0)
                }
            }
        #endif
        .overlay {
            if isGridVeiled {
                Color.black.opacity(theme.mode.isDark ? 0.35 : 0.15)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture(perform: closeTabSearch)
                    .transition(.opacity)
            }
        }
        #if os(iOS)
            // La barre des groupes de Safari, posée au-dessus de la barre
            // d'onglets — sauf en sélection, où la barre du bas porte les
            // actions.
            .safeAreaInset(edge: .bottom) {
                if isSearchingTabs {
                    TabSearchBar(query: $tabQuery, isFocused: $isTabQueryFocused, close: closeTabSearch)
                        .transition(.identity)
                } else {
                    // Elle reste en sélection, comme celle de Safari : élargie,
                    // ses deux boutons partis sur les côtés.
                    GroupSwitcherBar(
                        pager: pager,
                        newTab: { enter(.new) }, done: backToReading,
                        manageGroups: { isShowingGroups = true },
                        releasePastTheLast: { release(velocity: 0) },
                        isSelecting: selection != nil
                    ) { capsuleMenu }
                    .lensMenu(lensUIMenu)
                    // Le clavier prend sa place le temps de nommer un groupe.
                    .opacity(isCreatingGroup ? 0 : 1)
                    .allowsHitTesting(!isCreatingGroup)
                    .accessibilityHidden(isCreatingGroup)
                    // **Une taille fixe, marges comprises** : ses noms et sa
                    // hauteur ne suivent pas la taille du texte, mais ses
                    // marges et ses symboles la suivaient. Au plus grand
                    // réglage, elles mangeaient toute la largeur et la
                    // pastille restait vide. Le nom du groupe se lit en
                    // grand dans le titre.
                    .dynamicTypeSize(.large)
                    // Safari : la barre part d'un coup quand la recherche
                    // s'ouvre, et remonte de ~52 pt quand elle se ferme.
                    .transition(.asymmetric(insertion: .offset(y: 52).combined(with: .opacity), removal: .identity))
                }
            }
            // **Hors recherche, la barre ne suit pas le clavier** : à la
            // fermeture, elle remonte à sa place pendant que le clavier
            // descend, au lieu de descendre avec lui.
            .ignoresSafeArea(.keyboard, edges: isSearchingTabs ? [] : .bottom)
        #endif
        #if os(macOS)
            .overlay { openingSurface }
        #endif
        #if os(iOS)
            .background { CardOpeningAnchor(stage: openingStage).ignoresSafeArea() }
            .task(id: wantedPictures) { await takePictures() }
            // **Le récepteur du dépôt, par-dessus tout, le temps d'un
            // glisser** — voir `DropCatcher`.
            .overlay {
                DropCatcher(
                    isActive: dragging != nil,
                    moved: { finger in
                        dragBox.finger = finger
                        moveHeldCard(fingerAt: finger)
                        autoscrollIfNeeded()
                    },
                    slotCenter: { heldSlotCenter },
                    dropped: { dropHeldCard() },
                    landed: { endDragging() }
                )
                .ignoresSafeArea()
                .allowsHitTesting(dragging != nil)
            }
        #endif
        .onChange(of: recents.tabs.groups.count, initial: true) { _, count in pager.lastGroup = count - 1 }
        .onChange(of: reduceMotion, initial: true) { _, reduces in pager.reduceMotion = reduces }
        .onAppear { if !isCreatingGroup { pager.jump(to: currentIndex) } }
        // Hors du doigt — menu de titre, « Gérer les groupes », groupe neuf —,
        // la page rejoint le groupe courant en ressort. Sur l'indice, et non
        // sur le groupe : supprimer un groupe placé avant lui le décale sans
        // en changer.
        .onChange(of: currentIndex) {
            guard pager.heading != currentIndex else { return }
            pager.settle(on: currentIndex)
        }
        .onChange(of: pager.landed) { adoptTheLandedGroup() }
    }

    /// La page est posée : son groupe devient le courant.
    private func adoptTheLandedGroup() {
        let groups = recents.tabs.groups
        guard groups.indices.contains(pager.heading), groups[pager.heading].id != recents.current.id else { return }
        recents.select(group: groups[pager.heading].id)
    }

    private var currentIndex: Int {
        recents.tabs.groups.firstIndex { $0.id == recents.current.id } ?? 0
    }

    #if os(iOS)
        private func pageSwipe(across width: CGFloat) -> GroupSwipe {
            GroupSwipe(
                canBegin: { isForward in
                    guard dragging == nil, !isRenamingGroup, !isCreatingGroup, !isSearchingTabs else { return false }
                    if isForward { return currentIndex < recents.tabs.groups.count - 1 || selection == nil }
                    // Rien avant le premier groupe : ce geste ouvre Qahal. Sans
                    // panneau, la page résiste.
                    return currentIndex > 0 || openDrawer == nil
                },
                isRightToLeft: layoutDirection == .rightToLeft,
                onBegin: {
                    pager.beginPageSwipe()
                    dragBox.swipeOrigin = pager.position
                },
                onChange: { translation in
                    pager.move(to: swipedPosition(translation, across: width))
                },
                onEnd: { translation, velocity in
                    pager.move(to: swipedPosition(translation, across: width))
                    release(velocity: Double(velocity / max(width, 1)))
                })
        }
    #endif

    private func swipedPosition(_ translation: CGFloat, across width: CGFloat) -> Double {
        let wanted = GroupPaging.resisted(dragBox.swipeOrigin + Double(translation / max(width, 1)))
        let last = Double(recents.tabs.groups.count - 1)
        // En sélection, rien ne se crée : le dernier groupe résiste aussi.
        guard selection != nil, wanted > last else { return min(wanted, last + 1) }
        return last + (wanted - last) * 0.3
    }

    private func release(velocity: Double) {
        let groups = recents.tabs.groups
        let landing = GroupPaging.landing(
            heading: pager.heading, position: pager.position, velocity: velocity, count: groups.count,
            isAttracted: pager.isAttracted, canCreate: selection == nil)
        if landing == groups.count {
            isCreatingGroup = true
            pager.settle(on: landing, velocity: velocity, duration: 0.6) {
                isCreatedNameFocused = true
            }
        } else {
            pager.settle(on: landing, velocity: velocity)
        }
        pager.endPageSwipe()
    }

    /// Le groupe naît sous son nom, exactement là où est sa carte. Sans nom, il
    /// prend celui qu'on lisait.
    private func createNamedGroup() {
        let typed = createdGroupName.trimmingCharacters(in: .whitespacesAndNewlines)
        recents.addGroup(named: typed.isEmpty ? NewGroupReveal.defaultName : typed)
        // Dans la même image : le neuf est le dernier, et non plus « après ».
        pager.lastGroup = recents.tabs.groups.count - 1
        endCreatingGroup()
    }

    private func cancelCreatingGroup() {
        pager.settle(on: currentIndex)
        endCreatingGroup()
    }

    private func endCreatingGroup() {
        isCreatedNameFocused = false
        createdGroupName = ""
        ONTMouvement.avec(reduceMotion, ONTMouvement.ressort) { isCreatingGroup = false }
    }

    /// Le cadre d'une carte à l'écran, là où sa page est en ce moment.
    private func screenFrame(of card: CardID) -> CGRect? {
        let id: UUID
        let group: UUID?
        switch card {
        case .tab(let tab):
            id = tab
            group = recents.tabs.groups.first { $0.tabs.contains { $0.id == tab } }?.id
        case .new:
            id = recents.current.id
            group = id
        }
        guard let frame = cardFrames[id], let origin = group.flatMap({ dragBox.pageOrigins[$0] }) else { return nil }
        return frame.offsetBy(dx: origin.x, dy: origin.y)
    }

    /// Une page : les épinglés, la grille, la carte « + ».
    /// **Le liseré de l'onglet actif, dessiné par la page et non par la carte**
    /// — et c'est tout le point. Chaque carte vit dans son propre
    /// `UIHostingController` (`CardHost`) : deux cartes sont deux arborescences
    /// SwiftUI, et un `matchedGeometryEffect` ne relie rien de l'une à
    /// l'autre — le liseré sautait. Ici, un seul liseré, posé sur le cadre de
    /// la carte active : quand elle change, c'est sa position qui s'anime, et
    /// il glisse de l'ancienne carte à la nouvelle (Gloire, 16/12/26).
    ///
    /// **Le temps du trajet seulement.** Posé, il est à la carte : elle cède
    /// sous le doigt, se glisse, se soulève, et un liseré resté à la page n'en
    /// suivait rien (« le liseré est immobile », Gloire, 1/01/27).
    @ViewBuilder
    private func activeOutline(of group: ReadingTabGroup) -> some View {
        if selection == nil, let active = shelf.tabInReading(of: group), dragging != active.id,
            let frame = cardFrames[active.id]
        {
            GeometryReader { page in
                let bounds = page.frame(in: .named(Self.pageSpace))
                // `offset` compte depuis le début de la ligne, à droite en hébreu.
                let start = layoutDirection == .rightToLeft ? bounds.maxX - frame.maxX : frame.minX - bounds.minX
                // Épinglée, la carte est une capsule.
                let height = active.isPinned ? frame.height : frame.width / TabCard.pageRatio
                let isTravelling = outlineDestination == active.id
                ReadingOutline(
                    shape: RoundedRectangle(
                        cornerRadius: active.isPinned ? height / 2 : ONTRadius.card, style: .continuous)
                )
                    .frame(width: frame.width, height: height)
                    .offset(x: start, y: frame.minY - bounds.minY)
                    .animation(reduceMotion ? nil : .spring(duration: 0.6, bounce: 0.25), value: active.id)
                    .opacity(isTravelling ? 1 : 0)
                    .animation(nil, value: isTravelling)
                    .onChange(of: active.id) { _, destination in sendOutline(to: destination) }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            // D'un côté à l'autre, c'est un autre liseré : il ne traverse pas.
            .id(shelf)
        }
    }

    private func sendOutline(to card: UUID) {
        guard !reduceMotion else { return }
        outlineDestination = card
        Task {
            // Un ressort de 0,6 s dépasse et revient : on le laisse se poser.
            try? await Task.sleep(for: .milliseconds(900))
            if outlineDestination == card { outlineDestination = nil }
        }
    }

    private var shelfSelector: some View {
        let segments = RecentsShelf.allCases.map { ($0, $0.label) }
        #if os(iOS)
            return ONTGlassSegments(selection: shelfChoice, segments: segments)
        #else
            return ONTSegments(
                selection: shelfChoice, segments: segments, title: String(localized: "Lectures à montrer"))
        #endif
    }

    private var emptyShelfHint: Text {
        switch shelf {
        case .corpus: Text("Les résultats de recherche s'ouvrent ici, à côté de la lecture en cours.")
        case .chuqqot: Text("Les ḥuqqot que l'on ouvre se retrouvent ici.")
        }
    }

    private func groupPage(_ group: ReadingTabGroup) -> some View {
        ScrollView {
          // **Pas d'espacement implicite** entre le titre et la grille : celui
          // de la pile par défaut et la marge de la grille faisaient 70 pt sous
          // le titre, contre 15 chez Safari (captures de Gloire, 11/12/26).
          VStack(spacing: 0) {
            // **Le titre du groupe, dans sa page** : il glisse avec elle d'un
            // groupe à l'autre, comme « Bokutachi » dans Safari — dans la
            // barre de navigation, il changeait d'un coup.
            // En sélection, il dit la sélection — « Sélectionner des
            // onglets », puis leur nombre —, à la même place.
            if hasFloatingButtons || selection == nil {
                Group {
                    if isRenamingGroup && group.id == recents.current.id {
                        TextField("Nom du groupe", text: $renamedGroupName, selection: $renameSelection)
                            .focused($isTitleFocused)
                            .submitLabel(.done)
                            .onSubmit(commitRenaming)
                    } else {
                        Text(Self.title(of: group))
                            .lineLimit(1)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("group-title")
                            // Toucher le nom le renomme, comme dans Safari.
                            .onTapGesture { if group.id == recents.current.id { startRenaming() } }
                    }
                }
                .font(ONTUI.grandTitre)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                // La marge du grand titre du système, fixe : `spacing.l`
                // suit la taille du texte, et le titre glissait de 3 pt à
                // droite de celui des autres onglets au curseur XXL.
                .padding(.horizontal, ONTLayout.largeTitleMargin)
                // **Le compte de la sélection, posé sur le titre** — la
                // pastille « 1 selected » de Safari, à 143 pt du bord, par-
                // dessus la fin du nom du groupe (capture de Gloire, 22 h 46).
                .overlay(alignment: .leading) {
                    if selection != nil, !selectedTabs.isEmpty, group.id == recents.current.id {
                        Text("Sélection : \(selectedTabs.count)")
                            .font(.body.weight(.medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, spacing.m)
                            .padding(.vertical, spacing.xs + 2)
                            .modifier(GlassShape(shape: Capsule(), isInteractive: false))
                            // 143 pt du bord de l'écran, marge du titre déduite.
                            .padding(.leading, 143 - ONTLayout.largeTitleMargin)
                            .transition(.opacity.combined(with: .scale(scale: 0.9)))
                            .accessibilityIdentifier("selection-count")
                    }
                }
            }
            shelfSelector
                .padding(.horizontal, ONTLayout.largeTitleMargin)
                // **Le titre défile, le sélecteur reste**, sous les boutons du
                // haut, et les cartes passent derrière son verre : celui
                // d'Apple Music (vidéo de Gloire, 1/01/27).
                .visualEffect { selector, place in
                    selector.offset(y: max(0, Self.pinnedGap - place.frame(in: .scrollView).minY))
                }
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.pageSpace)).minY } action: {
                    selectorRests[group.id] = $0
                }
                .padding(.top, spacing.m)
                .zIndex(1)
            VStack(spacing: 0) {
            if !pinnedTabs(group).isEmpty { pinnedRow(group) }
            LazyVGrid(
                // Par le haut : sous les cartes d'une même rangée, les titres
                // n'ont pas tous la même hauteur aux grandes tailles.
                columns: [GridItem(.adaptive(minimum: TabCard.minimumWidth), spacing: spacing.m, alignment: .top)],
                spacing: spacing.m
            ) {
                // Dans l'ordre des onglets, la carte « + » en dernier — comme
                // les onglets de Safari.
                ForEach(Array(gridTabs(group).enumerated()), id: \.element.id) { rang, tab in
                    card(tab)
                        // Les cartes arrivent en cascade, comme les rangées
                        // des autres onglets.
                        .ontApparition(rang)
                }
                // Ni en sélection, ni en recherche : la carte « + » n'est pas
                // un résultat.
                if selection == nil && !isSearchingTabs {
                    NewTabCard(shelf: shelf) { enter(.new) }
                        .ontApparition(gridTabs(group).count)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.pageSpace)) } action: {
                            cardFrames[group.id] = $0
                        }
                }
            }
            .padding(.horizontal, spacing.l)
            // En sélection, pas de titre dans la page : la marge d'avant.
            .padding(.top, hasFloatingButtons || selection == nil ? titleToGrid : spacing.m)
            .padding(.bottom, spacing.m)

            if shelved(group).isEmpty {
                emptyShelfHint
                    .font(ONTUI.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, spacing.xxl)
                    .padding(.top, spacing.s)
            }
            }
            // Sur les cartes seules : le sélecteur passe devant.
            .overlay(alignment: .topLeading) { activeOutline(of: group) }
          }
          .coordinateSpace(.named(Self.pageSpace))
          .onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).origin } action: {
              dragBox.pageOrigins[group.id] = $0
          }
        }
        .scrollPosition(
            Binding(
                get: { pageScrolls[group.id] ?? ScrollPosition() },
                set: { pageScrolls[group.id] = $0 }))
        // Hors de l'état observé : relu à chaque image de l'autoscroll, sans
        // redessiner l'écran à chaque défilement.
        .onScrollGeometryChange(for: ScrollGeometry.self) { $0 } action: { _, geometry in
            dragBox.scrolls[group.id] = geometry
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
            dragBox.viewports[group.id] = $0
        }
    }


    /// Le titre devient un champ, son nom tout sélectionné, le clavier ouvert.
    /// Le groupe principal ne se renomme pas.
    private func startRenaming() {
        guard !recents.current.isMain, selection == nil else { return }
        renamedGroupName = recents.current.name
        renameSelection = TextSelection(range: renamedGroupName.startIndex..<renamedGroupName.endIndex)
        ONTMouvement.avec(reduceMotion, ONTMouvement.ressort) { isRenamingGroup = true }
        Task { @MainActor in isTitleFocused = true }
    }

    private func commitRenaming() {
        recents.rename(group: recents.current.id, to: renamedGroupName)
        endRenaming()
    }

    private func endRenaming() {
        isTitleFocused = false
        ONTMouvement.avec(reduceMotion, ONTMouvement.ressort) { isRenamingGroup = false }
    }

    /// Le `✓` de Safari : refermer la grille et retrouver sa lecture — l'onglet
    /// actif s'il y en a un, sinon la Bible telle qu'on l'a laissée.
    private func backToReading() {
        if shelf == .chuqqot {
            router.tab = .chuqqot
            return
        }
        if let active = recents.current.activeTabId {
            enter(.tab(active))
        } else {
            router.tab = .bible
        }
    }

    private func picture(of tab: ReadingTab) -> Image? {
        #if os(iOS)
            pictures.faces[tab.id].map { Image(uiImage: $0) }
        #else
            nil
        #endif
    }

    private func card(_ tab: ReadingTab) -> some View {
        let card = TabCard(
            tab: tab,
            isSelected: selection.map { $0.contains(tab.id) },
            open: { tapped(tab) },
            close: { close([tab.id]) },
            lift: { isLifted in lifted = isLifted ? tab.id : (lifted == tab.id ? nil : lifted) },
            referenceLanding: landing?.tab == tab.id ? landing?.from : nil,
            isActive: tabIdsInReading.contains(tab.id),
            // Hors sélection seulement : l'or ne doit pas se confondre avec le
            // contour des cartes choisies.
            showsActive: selection == nil,
            isOutlineArriving: outlineDestination == tab.id,
            isHeld: dragging == tab.id || raisedByMenu == tab.id,
            isReferenceHidden: dragging == tab.id && !isHeldCardDropped,
            picture: picture(of: tab)
        )
        return Group {
            #if os(iOS)
                // Le menu et le glisser de la carte sont ceux de UIKit, posés
                // sur une vue à elle — voir `CardHost`.
                CardHost(
                    tab: tab.id, canDrag: canReorder,
                    image: { liftImage(of: tab) },
                    menu: { selection == nil ? cardUIMenu(tab) : nil },
                    menuRaised: { isRaised in
                        if isRaised { raisedByMenu = tab.id } else if raisedByMenu == tab.id { raisedByMenu = nil }
                    },
                    lifted: { touch in
                        // Du doigt au centre de la vignette : où on l'a saisie.
                        if let center = faceCenter(of: tab.id) {
                            dragBox.grab = CGSize(width: center.x - touch.x, height: center.y - touch.y)
                        }
                    },
                    began: { beginDragging(tab.id) },
                    ended: { endDragging(of: tab.id) },
                    slotCenter: { faceCenter(of: tab.id) }
                ) {
                    card.environment(\.self, environment)
                }
            #else
                card.contextMenu { if selection == nil { cardMenu(tab) } }
            #endif
        }
        .zIndex(lifted == tab.id ? 1 : 0)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.pageSpace)) } action: {
            cardFrames[tab.id] = $0
        }
        // Fermée, la carte file hors de l'écran, à gauche — dans le sens du
        // glissement, depuis là où le doigt l'a laissée — et les autres se
        // resserrent en ressort derrière elle.
        .transition(
            .asymmetric(
                insertion: .scale(scale: 0.92).combined(with: .opacity),
                removal: .offset(x: layoutDirection == .rightToLeft ? TabCard.flight : -TabCard.flight).combined(with: .opacity)))
    }

    private func beginDragging(_ tab: UUID) {
        guard dragging != tab else { return }
        dragging = tab
        dragOrigin = screenFrame(of: .tab(tab))
        landing = nil
        isHeldCardDropped = false
    }

    #if os(iOS)
    /// **L'image de la vignette, à la taille de la carte** : ce que le doigt
    /// emporte et ce que le menu soulève — sans la croix, comme la carte
    /// soulevée de Safari. La vue elle-même garderait la sienne. iOS seul :
    /// le glisser UIKit qui l'emploie n'existe pas sur le Mac.
    private func liftImage(of tab: ReadingTab) -> UIImage? {
        let renderer = ImageRenderer(
            content:
                TabCard(
                    tab: tab, isSelected: nil, open: {}, close: {}, lift: { _ in },
                    isActive: tabIdsInReading.contains(tab.id), showsActive: selection == nil, isLiftImage: true,
                    picture: picture(of: tab))
                .frame(width: cardFrames[tab.id]?.width ?? TabCard.minimumWidth)
                .environment(\.self, environment))
        renderer.scale = displayScale
        return renderer.uiImage
    }
    #endif

    /// Le centre, à l'écran, de la vignette d'une carte, là où elle est rangée.
    private func faceCenter(of tab: UUID) -> CGPoint? {
        guard let frame = screenFrame(of: .tab(tab)) else { return nil }
        return CGPoint(x: frame.midX, y: frame.minY + frame.width / TabCard.pageRatio / 2)
    }

    /// **La case la plus proche de la vignette tenue lui revient** : dès que
    /// son centre est plus près d'une autre case que de la sienne, la carte
    /// qui s'y trouve lui cède sa place — en 0,3 s, sans dépassement (~0,27 s
    /// chez Safari, vidéo de 20 h 50).
    ///
    /// La vignette, et non le doigt. On saisit rarement une carte par son
    /// centre, et on la porte à moitié sur sa voisine : jugé au doigt,
    /// l'échange n'arrivait jamais — la carte revenait à sa place (vidéo de
    /// Gloire, 22 h 57, 11/12/26).
    private func moveHeldCard(fingerAt finger: CGPoint) {
        guard let held = dragging else { return }
        // Les cadres bougent pendant l'échange : on attend qu'il soit posé
        // avant d'en déclencher un autre, sans quoi deux cartes se
        // renverraient la place.
        if let swapped = dragBox.swappedAt, ContinuousClock.now - swapped < .milliseconds(250) { return }
        let center = CGPoint(x: finger.x + dragBox.grab.width, y: finger.y + dragBox.grab.height)
        func distance(_ id: UUID) -> CGFloat {
            faceCenter(of: id).map { hypot($0.x - center.x, $0.y - center.y) } ?? .infinity
        }
        let slots = shownTabs.filter { !$0.isPinned }
        guard let nearest = slots.min(by: { distance($0.id) < distance($1.id) }), nearest.id != held,
            let place = recents.current.tabs.firstIndex(where: { $0.id == nearest.id })
        else { return }
        dragBox.swappedAt = .now
        withAnimation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0)) { recents.move(held, to: place) }
    }

    /// Le centre, à l'écran, de la vignette de la carte qu'on tient — là où
    /// elle est rangée maintenant : c'est là que le lâcher l'envoie.
    private var heldSlotCenter: CGPoint? { dragging.flatMap { faceCenter(of: $0) } }

    // MARK: L'autoscroll

    /// **La grille défile quand on porte une carte au bord** — en haut ou en
    /// bas, comme dans toute liste d'iPhone (Gloire, 16/12/26). Une liste
    /// UIKit le fait d'elle-même ; notre grille SwiftUI, sous le receveur du
    /// dépôt, non.
    private static let edgeZone: CGFloat = 72
    /// Points par seconde, le doigt tout contre le bord.
    private static let fastestScroll: CGFloat = 1200

    /// La vitesse que le doigt demande : négative vers le haut, nulle hors
    /// des bords. **Quadratique** : lente à l'entrée de la bande, elle
    /// s'emballe contre le bord — on garde la main sur un petit déplacement.
    private func edgeSpeed() -> CGFloat {
        // **Le cadre de la page est déjà la zone visible** — entre les boutons
        // du haut et la barre des groupes. Y retirer encore les marges du
        // défilement plaçait la bande du bas 156 pt trop haut (trace du
        // 16/12/26).
        guard let finger = dragBox.finger, let viewport = dragBox.viewports[recents.current.id] else { return 0 }
        let top = viewport.minY
        let bottom = viewport.maxY
        let zone = Self.edgeZone
        if finger.y < top + zone {
            let depth = min(1, (top + zone - finger.y) / zone)
            return -Self.fastestScroll * depth * depth
        }
        if finger.y > bottom - zone {
            let depth = min(1, (finger.y - (bottom - zone)) / zone)
            return Self.fastestScroll * depth * depth
        }
        return 0
    }

    /// Lance la boucle, une seule à la fois. Elle avance à chaque image tant
    /// que le doigt reste au bord, et s'arrête d'elle-même en butée, au
    /// lâcher, ou quand le doigt revient vers le milieu.
    private func autoscrollIfNeeded() {
        guard dragBox.autoscroll == nil, edgeSpeed() != 0 else { return }
        dragBox.autoscroll = Task { @MainActor in
            var previous = ContinuousClock.now
            while !Task.isCancelled, dragging != nil {
                try? await Task.sleep(for: .milliseconds(16))
                let now = ContinuousClock.now
                let elapsed = (now - previous) / .seconds(1)
                previous = now
                let page = recents.current.id
                let speed = edgeSpeed()
                guard speed != 0, let geometry = dragBox.scrolls[page] else { break }
                // **Compté comme `ScrollPosition` le compte : 0 au repos.** Le
                // décalage d'UIKit, lui, vaut alors moins la marge du haut ;
                // le donner tel quel demandait une place où la grille était
                // déjà, et rien ne bougeait (trace du 16/12/26).
                let current = geometry.contentOffset.y + geometry.contentInsets.top
                let highest = max(0, geometry.contentSize.height - geometry.containerSize.height)
                let next = min(max(current + speed * CGFloat(elapsed), 0), highest)
                guard next != current else { break }
                var position = pageScrolls[page] ?? ScrollPosition()
                position.scrollTo(y: next)
                pageScrolls[page] = position
                // Les cartes glissent sous un doigt immobile : la case sous la
                // vignette change, l'échange suit.
                if let finger = dragBox.finger { moveHeldCard(fingerAt: finger) }
            }
            dragBox.autoscroll = nil
        }
    }

    /// **Le doigt lâche.** La vignette du système part vers sa case ; le
    /// titre, lui, n'attend pas qu'elle ait fini : chez Safari il revient
    /// 0,27 s après le lâcher, depuis l'ancienne place (vidéo de 20 h 50 :
    /// lâcher à 3,70 s, titre de 3,97 à 4,10 s).
    private func dropHeldCard() {
        guard let tab = dragging, !isHeldCardDropped else { return }
        dragBox.stopAutoscroll()
        isHeldCardDropped = true
        returnReference(of: tab)
    }

    private func returnReference(of tab: UUID) {
        // Même revenue à sa case de départ, la carte n'y est pas encore : le
        // titre attend, puis reparaît sur place.
        guard let origin = dragOrigin, let now = screenFrame(of: .tab(tab)), !reduceMotion else { return }
        var instantly = Transaction()
        instantly.disablesAnimations = true
        withTransaction(instantly) {
            landing = (tab, CGSize(width: origin.minX - now.minX, height: origin.minY - now.minY))
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            guard landing?.tab == tab else { return }
            ONTMouvement.avec(reduceMotion, .spring(duration: 0.2, bounce: 0)) { landing = nil }
        }
    }

    /// **La vignette est arrivée** : la carte reparaît d'un coup, exactement
    /// sous elle. Pas avant — rendue à la fin du geste, elle se montrait dans
    /// sa case, titre compris, pendant que la vignette y revenait encore
    /// (vidéo de Gloire, 23 h 09, 11/12/26).
    ///
    /// `of:` : la fin d'une carte ne clôt pas le geste d'une autre, repris
    /// entre-temps.
    private func endDragging(of card: UUID? = nil) {
        guard let tab = dragging, card == nil || card == tab else { return }
        dragBox.stopAutoscroll()
        // Abandonné sans dépôt : le titre n'est pas encore parti.
        if !isHeldCardDropped { returnReference(of: tab) }
        var instantly = Transaction()
        instantly.disablesAnimations = true
        withTransaction(instantly) {
            dragging = nil
            dragOrigin = nil
            isHeldCardDropped = false
        }
    }

    /// **Les épinglés, en tête**, à part de la grille — la rangée de Safari.
    private func pinnedRow(_ group: ReadingTabGroup) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: spacing.s) {
                ForEach(pinnedTabs(group)) { tab in
                    PinnedPill(
                        tab: tab,
                        isSelected: selection.map { $0.contains(tab.id) },
                        isOutlined: selection == nil && tabIdsInReading.contains(tab.id)
                            && outlineDestination != tab.id,
                        open: { tapped(tab) }
                    )
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.pageSpace)) } action: {
                        cardFrames[tab.id] = $0
                    }
                    .contextMenu { if selection == nil { cardMenu(tab) } }
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
                }
            }
            .padding(.horizontal, spacing.l)
            .padding(.top, spacing.s)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: - Les menus

    @ViewBuilder
    private var groupsMenu: some View {
        ForEach(recents.tabs.groups) { group in
            Button {
                recents.select(group: group.id)
            } label: {
                if group.id == recents.current.id {
                    Label(Self.title(of: group), systemImage: "checkmark")
                } else {
                    Text(Self.title(of: group))
                }
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if isRenamingGroup {
            if !hasFloatingButtons {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler", systemImage: "xmark") { endRenaming() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if #available(iOS 26.0, macOS 26.0, *) {
                        Button(role: .confirm, action: commitRenaming)
                    } else {
                        Button("OK", action: commitRenaming)
                    }
                }
            }
        } else if let selection {
            if !hasFloatingButtons {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Terminé", action: endSelecting)
                }
            }
            // Sur iPhone et iPad, les actions sont dans la capsule du haut,
            // comme chez Safari.
            if !hasFloatingButtons {
                ToolbarItemGroup(placement: .automatic) { selectionActions(selection) }
            }
        } else if !hasFloatingButtons {
            ToolbarItem(placement: ONTPlacement.principale) { optionsMenu }
        }
    }

    /// Sur iPhone et iPad, les boutons du haut flottent sur la page — dans
    /// tous les modes.
    private var hasFloatingButtons: Bool {
        #if os(iOS)
            true
        #else
            false
        #endif
    }

    private func endSelecting() {
        ONTMouvement.avec(reduceMotion, ONTMouvement.ressort) { selection = nil }
    }

    /// **☰ à gauche ; la loupe et « … » dans un même verre, à droite**
    /// (Gloire, 11/12/26) — aux mesures des boutons de la barre du système
    /// qu'ils remplacent, relevées sur ONT TEST à deux tailles de texte : le
    /// rond de 44 pt à 16 pt du bord, le trait à l'échelle du texte courant
    /// (`.body`, ×1,25 de la taille par défaut à XXL), et sous eux une marge
    /// **fixe** — celle qui suivait le curseur décalait le titre de 2 pt.
    ///
    /// La barre du système ne peut pas les porter : elle déroule dans Récents
    /// le champ de recherche de la `TabView`, et rien ne l'en retire —
    /// `.toolbar(removing: .search)`, `.hidden()`, un champ local en
    /// `.sidebar`, en `.toolbar` réduit, ou le titre en `.inline`, tous
    /// essayés (11/12/26). Sa loupe réduite, interceptée, lançait quand même
    /// l'animation du système.
    private var floatingButtons: some View {
        HStack {
            if isRenamingGroup || isCreatingGroup {
                // Nommer, comme Safari : ✕ à gauche, ✓ à droite.
                roundBarButton(
                    String(localized: "Annuler"), systemImage: "xmark",
                    action: isCreatingGroup ? cancelCreatingGroup : endRenaming)
                Spacer()
                roundBarButton(
                    String(localized: "OK"), systemImage: "checkmark", isProminent: true,
                    action: isCreatingGroup ? createNamedGroup : commitRenaming)
            } else {
                if let openDrawer {
                    roundBarButton(String(localized: "Qahal"), systemImage: "line.3.horizontal") { openDrawer() }
                }
                Spacer()
                // **Safari, en sélection** (captures de Gloire, 22 h 45,
                // 11/12/26) : une capsule « Retirer · Déplacer · … » et un `✓`
                // plein tout à droite — d'une image à l'autre, sans animation.
                HStack(spacing: 12) {
                    if let selection {
                        selectionButtons(selection)
                        roundBarButton(String(localized: "Terminé"), systemImage: "checkmark", isProminent: true, action: endSelecting)
                            .accessibilityIdentifier("done-selecting-button")
                    } else {
                        browsingButtons
                    }
                }
                .animation(nil, value: selection == nil)
            }
        }
        // Le rond du système grandit autour de son centre ; celui-ci, vers le
        // bas — on le remonte de la moitié de ce qu'il a pris.
        .offset(y: -barButton.growthBeyondBase / 2)
        .font(.body.weight(.medium))
        .imageScale(.large)
        // Le système aussi arrête là ses symboles : au-delà, ils débordaient
        // de leur rond.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        // **L'encre des boutons de la barre du système**, mesurée
        // (`ONTColors.barButtonInk`) : l'or d'`accent`, posé ici avant, les
        // rendait plus ternes qu'ailleurs sur la nuit, et dorés au lieu de
        // bordeaux sur le parchemin (Gloire, 11/12/26).
        .foregroundStyle(ONTColors.barButtonInk(theme.mode))
        .tint(ONTColors.barButtonInk(theme.mode))
        .padding(.horizontal, ONTLayout.largeTitleMargin)
        // 10 pt sous un rond de 44 : quand le rond grandit, le titre du
        // système ne descend pas — la marge rend ce que le rond a pris.
        .padding(.bottom, 10 - barButton.growthBeyondBase)
    }

    /// Un bouton rond de la barre flottante. `isProminent` : plein, à l'encre
    /// des boutons — le ✓ qui confirme.
    /// `title` arrive traduit — `String(localized:)` à l'appel, comme le veut
    /// `check-translations.py`, qui ne lit pas les types.
    private func roundBarButton(
        _ title: String, systemImage: String, isProminent: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .foregroundStyle(isProminent ? AnyShapeStyle(theme.background) : AnyShapeStyle(ONTColors.barButtonInk(theme.mode)))
                .frame(width: barButton.size, height: barButton.size)
                .background { if isProminent { Circle().fill(ONTColors.barButtonInk(theme.mode)) } }
                .contentShape(Circle())
        }
        .buttonStyle(.ontPresse)
        .modifier(GlassShape(shape: Circle(), isInteractive: true))
    }

    /// Hors sélection et renommage : la loupe et « … » dans un même verre
    /// (Gloire, 11/12/26). « Sélectionner » est dans le menu, comme chez
    /// Safari.
    private var browsingButtons: some View {
        HStack(spacing: 0) {
            Button(action: openTabSearch) {
                Label("Rechercher dans les lectures", systemImage: "magnifyingglass")
                    .labelStyle(.iconOnly)
                    .frame(width: barButton.size + 11, height: barButton.size)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.ontPresse)
            .disabled(shownTabs.isEmpty)
            .opacity(shownTabs.isEmpty ? 0.4 : 1)
            .accessibilityIdentifier("tab-search-button")
            optionsMenu
                .accessibilityIdentifier("options-menu")
        }
        .modifier(GlassShape(shape: Capsule(), isInteractive: true))
    }

    /// **En sélection : « Retirer · Déplacer · … »**, la capsule de Safari.
    /// Grisée tant que rien n'est choisi ; ce qu'elle fait porte sur les
    /// cartes choisies.
    private func selectionButtons(_ ids: Set<UUID>) -> some View {
        HStack(spacing: 0) {
            Button {
                close(ids)
                selection = nil
            } label: {
                Text("Retirer")
                    .padding(.horizontal, spacing.m)
                    .frame(height: barButton.size)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.ontPresse)
            Menu {
                moveDestinations(ids)
            } label: {
                Text("Déplacer")
                    .padding(.horizontal, spacing.m)
                    .frame(height: barButton.size)
                    .contentShape(Rectangle())
            }
            Menu {
                let arePinned = allTabs.filter { ids.contains($0.id) }.allSatisfy(\.isPinned)
                Button(arePinned ? "Désépingler" : "Épingler", systemImage: arePinned ? "pin.slash" : "pin") {
                    ONTMouvement.avec(reduceMotion, ONTMouvement.ressort) { ids.forEach { recents.setPinned($0, !arePinned) } }
                }
                Button("Copier les références", systemImage: "doc.on.doc") { copy(ids) }
            } label: {
                Label("Options", systemImage: "ellipsis")
                    .labelStyle(.iconOnly)
                    .frame(width: barButton.size + 4, height: barButton.size)
                    .contentShape(Rectangle())
            }
        }
        .disabled(ids.isEmpty)
        .opacity(ids.isEmpty ? 0.35 : 1)
        .padding(.horizontal, spacing.xs)
        .modifier(GlassShape(shape: Capsule(), isInteractive: true))
        .accessibilityIdentifier("selection-actions")
    }

    /// **« Déplacer vers… », comme le menu de Safari** : tous les groupes sous
    /// leur icône, une coche devant celui qui tient déjà toute la sélection ;
    /// puis un groupe neuf. La sélection pouvant couvrir plusieurs groupes, la
    /// coche n'est pas forcément sur le courant.
    @ViewBuilder
    private func moveDestinations(_ ids: Set<UUID>) -> some View {
        Section("Déplacer vers…") {
            ForEach(recents.tabs.groups) { group in
                if holdsAll(of: ids, group) {
                    Toggle(Self.title(of: group), systemImage: "square.on.square", isOn: .constant(true))
                } else {
                    Button(Self.title(of: group), systemImage: "square.on.square") {
                        move(ids, to: group)
                        selection = nil
                    }
                }
            }
        }
        Button("Nouveau groupe…", systemImage: "plus") {
            movingToNewGroup = ids
            isNamingGroup = true
        }
    }

    /// **L'appui long sur la capsule des groupes, comme chez Safari** (capture
    /// de Gloire, 16/12/26) : gérer les groupes, sélectionner ; trier ; copier
    /// les références. Safari y met aussi son profil et ses signets, que l'app
    /// n'a pas encore. « Fermer tous les onglets » reste en dernier : c'était
    /// le seul endroit de l'iPhone où le faire.
    @ViewBuilder
    private var capsuleMenu: some View {
        let all = Set(shownTabs.map(\.id))
        Button("Gérer les groupes", systemImage: "list.bullet") { isShowingGroups = true }
        Button("Sélectionner des lectures", systemImage: "checkmark.circle") { startSelecting(with: nil) }
            .disabled(all.isEmpty)
        Divider()
        sortMenu
        Button("Copier les références", systemImage: "doc.on.doc") { copy(all) }
            .disabled(all.isEmpty)
        Divider()
        Button(role: .destructive) {
            closeAll()
        } label: {
            Label {
                Text("Tout retirer")
            } icon: {
                dangerIcon("xmark")
            }
        }
        .disabled(all.isEmpty)
    }

    /// Le même tri dans la capsule et dans le menu « … ».
    private var sortMenu: some View {
        Menu {
            Toggle("Dernière ouverture", systemImage: "clock", isOn: isArranged(by: .lastOpened))
            Toggle("Date d'ajout", systemImage: "calendar", isOn: isArranged(by: .dateAdded))
            Toggle("Ordre du canon", systemImage: "book", isOn: isArranged(by: .canon))
            Toggle("Manuel", systemImage: "hand.draw", isOn: isArranged(by: .manual))
        } label: {
            Label("Trier par", systemImage: "arrow.up.arrow.down")
        }
        .disabled(shownTabs.count < 2)
    }

    /// Le menu « … » — celui de la barre de Safari, à nos mesures.
    private var optionsMenu: some View {
        // **Dans l'ordre du menu de Safari** (capture de Gloire, 11/12/26) :
        // gérer les groupes, sélectionner ; renommer le groupe (hors groupe
        // principal), partager, trier, copier.
        Menu {
            let all = Set(shownTabs.map(\.id))
            Button("Gérer les groupes", systemImage: "list.bullet") { isShowingGroups = true }
            Button("Sélectionner des lectures", systemImage: "checkmark.circle") { startSelecting(with: nil) }
                .disabled(all.isEmpty)
            Divider()
            if !recents.current.isMain {
                Button("Renommer le groupe", systemImage: "pencil") { startRenaming() }
            }
            ShareLink(item: shownTabs.map(reference).joined(separator: "\n\n")) {
                Label("Partager", systemImage: "square.and.arrow.up")
            }
            .disabled(all.isEmpty)
            sortMenu
            Button("Copier les références", systemImage: "doc.on.doc") { copy(all) }
                .disabled(all.isEmpty)
            #if os(macOS)
            // Le Mac n'a pas la capsule : son appui long et « Gérer les
            // groupes » portent ces deux-là sur iPhone.
            Divider()
            Button("Nouveau groupe", systemImage: "plus.square.on.square") { isNamingGroup = true }
            Button(role: .destructive) {
                closeAll()
            } label: {
                // **L'icône en rouge, comme le texte.** Le menu est dessiné
                // par UIKit, qui repeint chaque icône à la teinte de l'app et
                // ignore un `foregroundStyle` : la croix restait dorée
                // (Gloire, deux essais). Une image « d'origine » n'est pas
                // repeinte.
                Label {
                    Text("Tout retirer")
                } icon: {
                    dangerIcon("xmark")
                }
            }
            .disabled(all.isEmpty)
            #endif
        } label: {
            // **La zone de toucher dans l'étiquette, pas autour du menu** : un
            // `Menu` ne répond qu'à son étiquette, et le cadre posé dehors
            // laissait le seul glyphe — il fallait s'y reprendre à plusieurs
            // fois (Gloire, 16/12/26). La loupe voisine porte le sien dedans.
            #if os(iOS)
                Label("Options", systemImage: "ellipsis")
                    .labelStyle(.iconOnly)
                    .frame(width: barButton.size + 11, height: barButton.size)
                    .contentShape(Rectangle())
            #else
                Label("Options", systemImage: "ellipsis")
            #endif
        }
    }

    /// Le menu de l'appui long sur une carte — celui de Safari, dans son ordre.
    @ViewBuilder
    private func cardMenu(_ tab: ReadingTab) -> some View {
        if tab.id != recents.current.activeTabId, tab.chuqqahId == nil {
            Button("En faire la lecture en cours", systemImage: "book.fill") { makeActive(tab) }
        }
        Button("Copier la référence", systemImage: "doc.on.doc") { copy([tab.id]) }
        if tab.isPinned {
            Button("Désépingler", systemImage: "pin.slash") {
                ONTMouvement.avec(reduceMotion, ONTMouvement.ressort) { recents.setPinned(tab.id, false) }
            }
        } else {
            Button("Épingler", systemImage: "pin") {
                ONTMouvement.avec(reduceMotion, ONTMouvement.ressort) { recents.setPinned(tab.id, true) }
            }
        }
        if tab.canBeDuplicated {
            Button("Dupliquer", systemImage: "plus.square.on.square") {
                ONTMouvement.avec(reduceMotion, ONTMouvement.ressort) { recents.duplicate(tab.id) }
            }
        }
        Button("Sélectionner des lectures", systemImage: "checkmark.circle") { startSelecting(with: tab.id) }
        moveMenu([tab.id])
        Divider()
        Button(role: .destructive) {
            close([tab.id])
        } label: {
            Label {
                Text("Retirer la lecture")
            } icon: {
                dangerIcon("xmark")
            }
        }
        Button(role: .destructive) {
            closeOthers(than: tab)
        } label: {
            Label {
                Text("Retirer les autres lectures")
            } icon: {
                dangerIcon("xmark.square")
            }
        }
        .disabled(shownTabs.count < 2)
    }

    #if os(iOS)
        /// `title` arrive traduit, par `String(localized:)` à l'appel.
        private func action(
            _ title: String, _ symbol: String, attributes: UIMenuElement.Attributes = [],
            state: UIMenuElement.State = .off, _ run: @escaping @MainActor () -> Void
        ) -> UIAction {
            UIAction(
                title: title, image: menuSymbol(symbol, attributes: attributes), attributes: attributes, state: state
            ) { _ in run() }
        }

        /// **Doré, comme dans les menus de SwiftUI** : ceux-ci prennent la
        /// teinte de l'app, un `UIMenu` laisse ses icônes blanches, et les deux
        /// menus de l'écran ne se ressemblaient pas (Gloire, 1/01/27). Ce qui
        /// retire reste rouge.
        private func menuSymbol(_ name: String, attributes: UIMenuElement.Attributes = []) -> UIImage? {
            guard !attributes.contains(.destructive) else { return UIImage(systemName: name) }
            let accent = UIColor(ONTColors.accent(theme.mode))
            return UIImage(systemName: name)?.withTintColor(
                attributes.contains(.disabled) ? accent.withAlphaComponent(0.35) : accent, renderingMode: .alwaysOriginal)
        }

        /// `capsuleMenu`, pour le bouton de la pastille : toute entrée ajoutée
        /// à l'un va dans l'autre.
        private func lensUIMenu() -> UIMenu {
            let all = Set(shownTabs.map(\.id))
            let needsCards: UIMenuElement.Attributes = all.isEmpty ? .disabled : []
            func sort(_ title: String, _ symbol: String, by order: ReadingTabOrder) -> UIAction {
                let isArranged = isArranged(by: order)
                return action(
                    title, symbol, attributes: all.count < 2 ? .disabled : [],
                    state: isArranged.wrappedValue ? .on : .off
                ) { isArranged.wrappedValue = true }
            }
            return UIMenu(children: [
                UIMenu(
                    options: .displayInline,
                    children: [
                        action(String(localized: "Gérer les groupes"), "list.bullet") { isShowingGroups = true },
                        action(
                            String(localized: "Sélectionner des lectures"), "checkmark.circle", attributes: needsCards
                        ) { startSelecting(with: nil) },
                    ]),
                UIMenu(
                    options: .displayInline,
                    children: [
                        UIMenu(
                            title: String(localized: "Trier par"), image: menuSymbol("arrow.up.arrow.down"),
                            children: [
                                sort(String(localized: "Dernière ouverture"), "clock", by: .lastOpened),
                                sort(String(localized: "Date d'ajout"), "calendar", by: .dateAdded),
                                sort(String(localized: "Ordre du canon"), "book", by: .canon),
                                sort(String(localized: "Manuel"), "hand.draw", by: .manual),
                            ]),
                        action(String(localized: "Copier les références"), "doc.on.doc", attributes: needsCards) { copy(all) },
                    ]),
                UIMenu(
                    options: .displayInline,
                    children: [
                        action(
                            String(localized: "Tout retirer"), "xmark",
                            attributes: all.isEmpty ? [.destructive, .disabled] : .destructive
                        ) { closeAll() }
                    ]),
            ])
        }

        /// **Le même menu, pour UIKit** — mêmes entrées, même ordre que
        /// `cardMenu`. Il existe en double parce que le menu et le glisser
        /// d'une carte doivent être deux interactions de la même vue (voir
        /// `CardLift`) ; toute entrée ajoutée à l'un va dans l'autre.
        private func cardUIMenu(_ tab: ReadingTab) -> UIMenu {
            let ids: Set<UUID> = [tab.id]
            let groups = recents.tabs.groups.filter { $0.id != recents.current.id }.map { group in
                UIAction(title: Self.title(of: group)) { _ in
                    move(ids, to: group)
                    selection = nil
                }
            }
            let newGroup = UIMenu(
                options: .displayInline,
                children: [
                    action(String(localized: "Nouveau groupe…"), "plus") {
                        movingToNewGroup = ids
                        isNamingGroup = true
                    }
                ])
            let pin =
                tab.isPinned
                ? action(String(localized: "Désépingler"), "pin.slash") {
                    ONTMouvement.avec(reduceMotion, ONTMouvement.ressort) { recents.setPinned(tab.id, false) }
                }
                : action(String(localized: "Épingler"), "pin") {
                    ONTMouvement.avec(reduceMotion, ONTMouvement.ressort) { recents.setPinned(tab.id, true) }
                }
            let closing = UIMenu(
                options: .displayInline,
                children: [
                    action(String(localized: "Retirer la lecture"), "xmark", attributes: .destructive) { close([tab.id]) },
                    action(String(localized: "Retirer les autres lectures"), "xmark.square",
                        attributes: shownTabs.count < 2 ? [.destructive, .disabled] : .destructive
                    ) {
                        closeOthers(than: tab)
                    },
                ])
            let reading: [UIMenuElement] =
                tab.id == recents.current.activeTabId || tab.chuqqahId != nil
                ? [] : [action(String(localized: "En faire la lecture en cours"), "book.fill") { makeActive(tab) }]
            let duplicating: [UIMenuElement] =
                tab.canBeDuplicated
                ? [
                    action(String(localized: "Dupliquer"), "plus.square.on.square") {
                        ONTMouvement.avec(reduceMotion, ONTMouvement.ressort) { recents.duplicate(tab.id) }
                    }
                ] : []
            return UIMenu(children: reading + [
                action(String(localized: "Copier la référence"), "doc.on.doc") { copy([tab.id]) },
                pin,
            ] + duplicating + [
                action(String(localized: "Sélectionner des lectures"), "checkmark.circle") { startSelecting(with: tab.id) },
                UIMenu(
                    title: String(localized: "Déplacer vers"), image: menuSymbol("arrow.right.square"),
                    children: groups + [newGroup]),
                closing,
            ])
        }
    #endif

    /// « Déplacer vers » : les autres groupes, puis un groupe neuf.
    private func moveMenu(_ ids: Set<UUID>) -> some View {
        Menu {
            ForEach(recents.tabs.groups.filter { !holdsAll(of: ids, $0) }) { group in
                Button(Self.title(of: group)) {
                    move(ids, to: group)
                    selection = nil
                }
            }
            Divider()
            Button("Nouveau groupe…", systemImage: "plus") {
                movingToNewGroup = ids
                isNamingGroup = true
            }
        } label: {
            Label("Déplacer vers", systemImage: "arrow.right.square")
        }
        .disabled(ids.isEmpty)
    }

    /// La barre du bas, en sélection : copier, déplacer, retirer.
    @ViewBuilder
    private func selectionActions(_ ids: Set<UUID>) -> some View {
        Button("Copier", systemImage: "doc.on.doc") { copy(ids) }
            .disabled(ids.isEmpty)
        moveMenu(ids)
        Spacer()
        Button(role: .destructive) {
            close(ids)
            selection = nil
        } label: {
            Label {
                Text("Retirer")
            } icon: {
                dangerIcon("xmark")
            }
        }
        .disabled(ids.isEmpty)
    }

    // MARK: - Les gestes

    private func tapped(_ tab: ReadingTab) {
        // Touchée pendant que sa page se pose encore.
        adoptTheLandedGroup()
        guard var current = selection else { return enter(.tab(tab.id)) }
        if current.contains(tab.id) { current.remove(tab.id) } else { current.insert(tab.id) }
        selection = current
    }

    /// Dans chaque groupe, l'onglet que la Bible reprend et la ḥuqqah en
    /// lecture.
    private var tabIdsInReading: Set<UUID> {
        Set(recents.tabs.groups.flatMap { group in
            RecentsShelf.allCases.compactMap { $0.tabInReading(of: group)?.id }
        })
    }

    /// Tous les onglets, groupe après groupe — une sélection les couvre tous.
    private var allTabs: [ReadingTab] { recents.tabs.groups.flatMap(\.tabs) }

    /// Les onglets choisis, dans l'ordre des groupes puis le leur. Ce qui a
    /// été fermé ailleurs entre-temps n'y compte plus.
    private var selectedTabs: [ReadingTab] {
        guard let selection else { return [] }
        return allTabs.filter { selection.contains($0.id) }
    }

    /// Ce groupe tient-il déjà tous ces onglets ? Alors y déplacer ne fait rien.
    private func holdsAll(of ids: Set<UUID>, _ group: ReadingTabGroup) -> Bool {
        ids.isSubset(of: Set(group.tabs.map(\.id)))
    }

    private func startSelecting(with tabId: UUID?) {
        ONTMouvement.avec(reduceMotion, ONTMouvement.ressort) { selection = tabId.map { [$0] } ?? [] }
    }

    private func close(_ ids: Set<UUID>) {
        // Le ressort de Pinkha, qui donne aux cartes restantes leur rebond en
        // se resserrant.
        ONTMouvement.avec(reduceMotion, .spring(duration: 0.55, bounce: 0.28)) {
            confirm(ids.count == 1 ? ids.first.flatMap { recents.close($0) } : recents.close(ids))
        }
        leaveTheBibleIfNothingIsOpen()
    }

    private func closeOthers(than tab: ReadingTab) {
        ONTMouvement.avec(reduceMotion, ONTMouvement.ressort) { confirm(recents.closeOthers(than: tab.id, among: Set(shownTabs.map(\.id)))) }
    }

    private func closeAll() {
        ONTMouvement.avec(reduceMotion, ONTMouvement.ressort) {
            confirm(recents.close(Set(shownTabs.map(\.id))))
        }
        leaveTheBibleIfNothingIsOpen()
    }

    /// La Bible revient au sommaire : une lecture restée affichée sans onglet
    /// n'en recréait pas.
    private func leaveTheBibleIfNothingIsOpen() {
        if !recents.current.tabs.contains(where: RecentsShelf.corpus.holds) { router.biblePath = [] }
    }

    private func confirm(_ removal: ReadingTabsRemoval?) {
        guard let removal else { return }
        messages?.show(
            .closed(removal) { [recents, router, reduceMotion] in
                ONTMouvement.avec(reduceMotion, ONTMouvement.ressort) { recents.reopen(removal) }
                // Fermer le dernier onglet avait vidé la Bible : elle reprend
                // celui qui revient.
                guard router.biblePath.isEmpty, let active = recents.current.activeTab else { return }
                router.prepareReading(book: active.bookId, chapter: active.chapterId, verse: active.verse, depth: active.depth)
            })
    }

    private func move(_ ids: Set<UUID>, to group: ReadingTabGroup) {
        ONTMouvement.avec(reduceMotion, ONTMouvement.ressort) { confirm(recents.move(ids, toGroup: group.id)) }
    }

    /// La carte quitte l'écran pour un groupe qu'on ne voit pas : sans un mot,
    /// un déplacement ressemble à une perte.
    private func confirm(_ move: ReadingTabsMove?) {
        guard let move, let group = recents.tabs.groups.first(where: { $0.id == move.destinationId }) else { return }
        messages?.show(
            .moved(to: Self.title(of: group)) { [recents, reduceMotion] in
                ONTMouvement.avec(reduceMotion, ONTMouvement.ressort) { recents.undo(move) }
            })
    }

    /// La coche dit le tri que le groupe garde ; en choisir un autre la déplace.
    private func isArranged(by order: ReadingTabOrder) -> Binding<Bool> {
        Binding {
            recents.current.order == order
        } set: { _ in
            ONTMouvement.avec(reduceMotion, .spring(duration: 0.55, bounce: 0.2)) {
                recents.arrange(by: order)
            }
        }
    }

    private func rankTheBooks() {
        recents.bookRank = Dictionary(
            reading.allBooks.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// **Copier, c'est copier une référence qui se relit ailleurs** : le nom du
    /// livre dans le registre du lecteur, l'adresse, et le lien public quand il
    /// y en a un — dans l'ordre des onglets.
    private func copy(_ ids: Set<UUID>) {
        let lines = allTabs.filter { ids.contains($0.id) }.map(reference)
        guard !lines.isEmpty else { return }
        ONTPressePapier.poser(lines.joined(separator: "\n\n"))
        copies += 1
        messages?.show(.copied)
    }

    /// Le nom du livre et l'adresse, sans lien — l'intitulé d'un onglet dans
    /// un menu.
    private func shortReference(_ tab: ReadingTab) -> String {
        if let id = tab.chuqqahId { return chuqqot.title(id) ?? id }
        let unit = tab.chapterId.replacingOccurrences(of: "\(tab.bookId)-", with: "")
        let locator = verse(of: tab).map { ReferenceStyle.chapterVerse(unit, "\($0)") } ?? unit
        let name = reading.outline(tab.bookId).map {
            Registre.title(ont: $0.ontName(reading.preferences.bookNaming), french: $0.french, receivedFrench: reading.preferences.french)
        } ?? tab.bookId
        return isIntroduction(tab) ? name : "\(name) \(locator)"
    }

    /// Une introduction n'a pas de versets : sa place ne s'écrit pas.
    private func verse(of tab: ReadingTab) -> Int? { isIntroduction(tab) ? nil : tab.verse }

    private func isIntroduction(_ tab: ReadingTab) -> Bool {
        reading.isIntroduction(book: tab.bookId, unit: tab.chapterId)
    }

    private func reference(_ tab: ReadingTab) -> String {
        if tab.chuqqahId != nil { return shortReference(tab) }
        let unit = tab.chapterId.replacingOccurrences(of: "\(tab.bookId)-", with: "")
        let locator = verse(of: tab).map { ReferenceStyle.chapterVerse(unit, "\($0)") } ?? unit
        let name = reading.outline(tab.bookId).map {
            Registre.title(ont: $0.ontName(reading.preferences.bookNaming), french: $0.french, receivedFrench: reading.preferences.french)
        } ?? tab.bookId
        let link = Router.webLink(book: tab.bookId, chapter: tab.chapterId, verses: verse(of: tab).map { "\($0)" })
        return Partage.avecLien(isIntroduction(tab) ? name : "\(name) \(locator)", link)
    }

    /// **Entrer dans une carte** : sa vignette grandit jusqu'à l'écran, et la
    /// lecture se compose dessous — voir `CardOpeningStage`. Le Mac garde la
    /// surface unie d'avant. Sous Reduce Motion, on y va tout droit.
    private func enter(_ card: CardID) {
        guard !reduceMotion else { return land(card) }
        #if os(iOS)
            openingStage.open(
                openingContent(of: card), from: openingOrigin(of: card), background: theme.background
            ) { arrival in
                // Le sommaire d'un onglet neuf n'a rien à rejoindre.
                if card == .new { arrival.settled() } else { router.coveredArrival = arrival }
                // Cachée, la pile n'a pas à glisser : sa poussée défaisait la
                // position visée.
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { land(card) }
            }
        #else
            guard screenFrame(of: card) != nil else { return land(card) }
            opening = (card, false)
            Task { @MainActor in
                // Un tour pour que la surface soit posée sur la carte avant de
                // grandir : sans lui, elle naîtrait déjà grande.
                try? await Task.sleep(for: .milliseconds(16))
                ONTMouvement.avec(reduceMotion, ONTMouvement.arrivee) { opening = (card, true) }
                try? await Task.sleep(for: .milliseconds(380))
                land(card)
                // La surface appartient à Récents, désormais caché : on la
                // retire sans animation, pour la prochaine visite.
                try? await Task.sleep(for: .milliseconds(250))
                opening = nil
            }
        #endif
    }

    #if os(iOS)
        private func openingContent(of card: CardID) -> OpeningContent {
            switch card {
            case .tab(let id): .page(pictures.fullSize(id))
            case .new: .newTab(accent: UIColor(ONTColors.accent(theme.mode)))
            }
        }

        /// Ce qui change l'image d'une carte : son passage, sa place, et tout
        /// ce qui règle l'aspect d'une page.
        private func pictureSubject(of tab: ReadingTab) -> String {
            "\(tab.bookId)|\(tab.chapterId)|\(tab.verse ?? 0)|\(tab.depth ?? -1)|\(pageLook)"
        }

        private var pageLook: String {
            var preferences = reading.preferences
            // Sans effet sur la page, et son ordre change à chaque lancement.
            preferences.haptiques = []
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            let settings = (try? encoder.encode(preferences)).map { String(decoding: $0, as: UTF8.self) } ?? ""
            let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
            return "\(PagePhotographer.edition)|\(environment.dynamicTypeSize)|\(environment.colorScheme)|\(reading.corpusRevision)|\(build)|\(settings)"
        }

        private struct WantedPictures: Equatable {
            let tabs: [UUID]
            let subjects: [String]
            /// Redresser le téléphone reprend les photos qui attendaient.
            let isUpright: Bool
        }

        private var wantedPictures: WantedPictures {
            let tabs = picturedTabs
            return WantedPictures(
                tabs: tabs.map(\.id), subjects: tabs.map(pictureSubject),
                isUpright: environment.verticalSizeClass != .compact)
        }

        /// Celles qu'on regarde d'abord, puis le reste du groupe, puis **les
        /// groupes voisins** : on y arrive en glissant, leurs cartes doivent
        /// déjà être là (#1305).
        private var picturedTabs: [ReadingTab] {
            let groups = recents.tabs.groups
            let here = currentIndex
            let beside = [here + 1, here - 1].filter(groups.indices.contains).flatMap { groups[$0].tabs }
            return shownTabs + recents.current.tabs.filter { !shelf.holds($0) } + beside
        }

        /// **Met les cartes à jour**, l'une après l'autre et jamais pendant un
        /// mouvement : une page coûte quelques images.
        private func takePictures() async {
            pictures.forget(allBut: Set(recents.tabs.groups.flatMap(\.tabs).map(\.id)))
            let tabs = picturedTabs
            await pictures.load(tabs.map(\.id))
            let stale = tabs.filter { !pictures.isCurrent($0.id, subject: pictureSubject(of: $0)) }
            guard !stale.isEmpty else { return }
            // Ce qui a mené ici finit d'abord de bouger.
            try? await Task.sleep(for: .milliseconds(250))
            for tab in stale {
                while openingStage.isRunning || dragging != nil || pager.isMoving, !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(120))
                }
                guard !Task.isCancelled, let window = openingStage.anchor?.window else { return }
                let arrival = CoveredArrival()
                let picture = await PagePhotographer.picture(
                    of: photographedPage(tab, arrival: arrival)
                        .environment(\.self, environment)
                        .environment(Router()),
                    arrival: arrival, paper: theme.background, in: window)
                guard !Task.isCancelled else { return }
                if let picture { pictures.keep(picture, for: tab.id, subject: pictureSubject(of: tab)) }
                try? await Task.sleep(for: .milliseconds(60))
            }
        }

        @ViewBuilder
        private func photographedPage(_ tab: ReadingTab, arrival: CoveredArrival) -> some View {
            if let id = tab.chuqqahId {
                PhotographedChuqqahPage(id: id, block: tab.verse, arrival: arrival)
            } else if let chapter = reading.chapter(book: tab.bookId, id: tab.chapterId) {
                // Comme la page (`ChapterSwipe`) : le texte ne se renverse pas
                // avec une interface hébraïque.
                ChapterView(chapter: chapter, photographed: (tab.verse, tab.depth, arrival))
                    .environment(\.layoutDirection, .leftToRight)
            }
        }

        /// La vignette seule : le cadre d'une carte compte aussi son titre.
        private func openingOrigin(of card: CardID) -> CGRect? {
            screenFrame(of: card).map {
                CGRect(x: $0.minX, y: $0.minY, width: $0.width, height: $0.width / TabCard.pageRatio)
            }
        }
    #endif

    /// Un symbole déjà peint au **rouge système** — celui dont UIKit peint le
    /// texte d'un bouton destructif dans un menu, `#FF453A` en sombre.
    ///
    /// Pas le rouge de marque (`ONTColors.danger`) : le texte du menu, on ne le
    /// colore pas, et une terre cuite à côté de ce rouge faisait deux rouges
    /// (Gloire, 11 décembre 2026). `.systemRed` est dynamique, l'image suit le
    /// passage clair/sombre. Correctif repris de Pinkha (PR #152).
    private func dangerIcon(_ name: String) -> Image {
        #if os(iOS)
            let symbole = UIImage(
                systemName: name, withConfiguration: UIImage.SymbolConfiguration(textStyle: .body)) ?? UIImage()
            return Image(uiImage: symbole.withTintColor(.systemRed, renderingMode: .alwaysOriginal))
        #else
            return Image(systemName: name)
        #endif
    }

    /// **Un chapitre ouvert a toujours sa carte.** Sans onglet actif — tout
    /// fermé, groupe vidé —, la lecture que la Bible montre encore devient une
    /// carte en arrivant ici : sa position n'ayant pas bougé, rien d'autre ne
    /// l'aurait signalée (relevé par Gloire, 11 décembre 2026).
    private func adoptTheOpenReading() {
        guard recents.current.activeTabId == nil,
            router.biblePath.contains(where: { if case .chapter = $0 { true } else { false } }),
            let position = reading.position
        else { return }
        recents.follow(
            bookId: position.bookId, chapterId: position.chapterId, verse: position.verse, depth: position.depth)
    }

    /// **La lecture suit le groupe courant** : en changer, c'est reprendre son
    /// onglet actif — ou, s'il est vide, la Bible à son sommaire. On reste
    /// dans Récents ; la Bible le montrera quand on y reviendra.
    private func readTheCurrentGroup() {
        guard let active = recents.current.activeTab else {
            router.prepareContents()
            return
        }
        router.prepareReading(book: active.bookId, chapter: active.chapterId, verse: active.verse, depth: active.depth)
    }

    /// **Mettre une carte en lecture** sans l'ouvrir : elle devient l'onglet
    /// actif, et la Bible la reprendra (Gloire, 16/12/26).
    ///
    /// **Après la fermeture du menu**, pas pendant : le changement tombait à
    /// l'instant où l'aperçu de la carte revenait à sa place par-dessus la
    /// grille, et le liseré glissait sous lui sans qu'on le voie partir —
    /// relevé au film (« l'anim est toujours pas ouf », Gloire, 16/12/26).
    private func makeActive(_ tab: ReadingTab) {
        Task { @MainActor in
            if !reduceMotion { try? await Task.sleep(for: .milliseconds(400)) }
            withAnimation(reduceMotion ? nil : .spring(duration: 0.6, bounce: 0.25)) { recents.activate(tab.id) }
            readTheCurrentGroup()
        }
    }

    /// Ce que fait l'ouverture : la carte devient la lecture en cours.
    private func land(_ card: CardID) {
        switch card {
        case .tab(let id):
            guard let tab = recents.current.tabs.first(where: { $0.id == id }) else { return }
            if let chuqqah = tab.chuqqahId { return router.openChuqqah(chuqqah, block: tab.verse) }
            recents.activate(id)
            // Une carte porte son verset : il s'allume à l'arrivée, comme une
            // recherche (Gloire, 11 décembre 2026).
            router.resume(book: tab.bookId, chapter: tab.chapterId, place: tab.verse, depth: tab.depth)
        case .new where shelf == .chuqqot:
            router.openChuqqotList()
        case .new:
            // Un onglet neuf part du sommaire : le prochain passage ouvert
            // le remplit (voir `Router.opensInNewTab`).
            router.opensInNewTab = true
            router.biblePath = []
            router.tab = .bible
        }
    }

    #if os(macOS)
    @ViewBuilder
    private var openingSurface: some View {
        if let opening, let from = screenFrame(of: opening.card) {
            GeometryReader { screen in
                let full = screen.frame(in: .global)
                let target = opening.isCovering ? full : from
                RoundedRectangle(cornerRadius: opening.isCovering ? 0 : ONTRadius.card, style: .continuous)
                    .fill(theme.background)
                    .frame(width: target.width, height: target.height)
                    .position(x: target.midX - full.minX, y: target.midY - full.minY)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }
    #endif

    /// Le groupe principal porte un nom traduit ; les autres, celui qu'on leur
    /// a donné.
    static func title(of group: ReadingTabGroup) -> String {
        group.isMain ? String(localized: "Lectures") : group.name
    }
}

/// Une carte : le livre comme dans la recherche, l'adresse, et le début du
/// verset où l'on en est — de quoi reconnaître un passage sans l'ouvrir.
struct TabCard: View {
    let tab: ReadingTab
    /// `nil` hors de la sélection ; sinon, si cette carte en fait partie.
    let isSelected: Bool?
    let open: () -> Void
    let close: () -> Void
    /// Dit à la grille que la carte est soulevée — elle la passe au-dessus.
    let lift: (Bool) -> Void
    /// Le titre revient d'ailleurs — de l'ancienne place d'une carte qu'on
    /// vient de poser — et n'est pas encore là. `nil` : il est à sa place.
    var referenceLanding: CGSize?
    /// **L'onglet que la Bible reprend, ou la ḥuqqah en lecture** : sa référence passe en or et en gras,
    /// sous un livre plein, et la vignette porte un liseré doré de 2 pt.
    /// Le liseré, retiré le 11 décembre, revient fin le 16, avec le titre
    /// doré : les deux choix de Gloire, au sélecteur.
    var isActive = false
    /// Le repère se montre — pas en sélection. À part d'`isActive`, pour
    /// qu'entrer ou sortir de la sélection ne fasse pas rebondir la carte
    /// comme si on venait de la choisir.
    var showsActive = true
    /// Le liseré glisse encore vers elle, dessiné par la page.
    var isOutlineArriving = false
    /// La vignette seule — ni croix, ni titre, ni ombre : l'image que le
    /// système soulève.
    var isLiftImage = false
    /// La carte est tenue — sous le doigt, ou en route vers sa case. Elle
    /// perd sa croix et son ombre : la vignette du système, qui la reflète,
    /// a les siennes.
    var isHeld = false
    var isReferenceHidden = false
    /// La photo de la page ; `nil` tant qu'elle n'est pas prise, et sur le Mac.
    var picture: Image?

    @Environment(ReadingModel.self) private var model
    @Environment(ChuqqotModel.self) private var chuqqot
    @Environment(\.ontTheme) private var theme
    private var spacing = ONTSpacing()

    /// Assez loin pour sortir de l'écran depuis n'importe quelle colonne.
    static let flight: CGFloat = 900

    /// Une carte ne descend pas sous cette largeur : la grille en range autant
    /// qu'il en tient — deux sur un iPhone, davantage sur un iPad.
    static let minimumWidth: CGFloat = 150
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Le déplacement du doigt vers la gauche, pendant un glissement.
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var swipe: CGFloat = 0
    @State private var width: CGFloat = 0
    /// Au-delà du seuil, lâcher ferme : on le sent passer, comme dans Safari.
    @State private var isPastThreshold = false
    /// **Soulevée dès le contact**, comme dans Safari (relevé image par image
    /// sur une vidéo de Gloire) : un peu plus grande, une ombre, au-dessus de
    /// ses voisines — et pleinement opaque, jamais estompée.
    @State private var isLifted = false
    /// La hauteur du titre sous la vignette — ce que le soulèvement laisse.
    @State private var referenceHeight: CGFloat = 0

    /// **Il faut vraiment la pousser**, comme dans Safari (Gloire, vidéo du
    /// 11 décembre 2026) : poussée aux trois quarts sur sa voisine, ou à moitié
    /// hors de l'écran, elle revient. Seul un lancer la ferme — ou une carte
    /// menée plus loin que sa propre largeur.
    private static let closingFraction: CGFloat = 1.1
    private static let flingSpeed: CGFloat = 700

    /// Le contour d'une carte choisie, en sélection : 3 pt, comme le contour
    /// des onglets choisis de Safari.
    private var outline: Color {
        isSelected == true ? ONTColors.accent(theme.mode) : .clear
    }

    /// L'onglet actif, repère montré.
    private var isMarkedActive: Bool { isActive && showsActive }

    @Environment(\.ontReceivedFrench) private var receivedFrench
    @Environment(\.dynamicTypeSize) private var typeSize
    /// **Aux grandes tailles, l'adresse passe sous le nom** : côte à côte,
    /// elle ne laissait du livre que « Gen… » (#1304).
    private var isReferenceStacked: Bool { typeSize >= .xxxLarge }
    /// Le rond de la croix, qui suit la taille du texte.
    @ScaledMetric(relativeTo: .caption) private var closeDiameter: CGFloat = 28

    var body: some View {
        // **La référence sous la carte, comme le titre d'une page sous sa
        // vignette dans Safari** (Gloire, 11 décembre 2026). Elle bouge avec
        // la carte : on glisse l'onglet entier, pas sa seule vignette.
        VStack(alignment: .leading, spacing: spacing.s) {
            // **Sa place paraît vide tant qu'on la tient**, comme chez Safari :
            // la vignette est simplement invisible. Ce que le doigt emporte
            // est une image à part (`CardHost`), que rien ici n'éteint.
            //
            // Pas un cache à la couleur du fond posé sur la case : pendant un
            // échange, il passait devant la carte qui la croise, noire un
            // instant (vidéo de Gloire, 23 h 28, 11/12/26) — et `zIndex` ne
            // l'en empêchait pas, l'ordre s'inversant à mi-parcours dans la
            // grille (relevé en rafale sur un échange ralenti à 3 s).
            face.opacity(isHeld ? 0 : 1)
                .overlay(alignment: .topTrailing) { if !isLiftImage { corner.opacity(isHeld ? 0 : 1) } }
            if !isLiftImage {
                reference
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { referenceHeight = $0 }
                    .offset(referenceLanding ?? .zero)
                    .opacity(referenceLanding == nil && !isReferenceHidden ? 1 : 0)
            }
        }
        // **Seule la vignette se soulève**, comme chez Safari : ni le titre,
        // ni l'espace sous elle ne partent avec le doigt.
        .contentShape(
            Self.liftedShapes,
            FaceOnly(below: referenceHeight + spacing.s, cornerRadius: ONTRadius.card))
        .accessibilityElement(children: .contain)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .scaleEffect(isLifted ? 1.05 : 1)
        .shadow(color: .black.opacity(isLifted ? 0.35 : 0), radius: 18, y: 10)
        // `offset` suit le sens de lecture, le doigt non.
        .offset(x: layoutDirection == .rightToLeft ? -swipe : swipe)
        .sensoryFeedback(.impact(weight: .medium), trigger: isPastThreshold) { _, now in now }
        #if os(iOS)
            .gesture(swipeToClose)
        #endif
    }

    /// Le nom du livre selon le registre et l'adresse, sur une ligne — le nom
    /// se coupe par « … » avant l'adresse, qui ne rétrécit jamais. Aux grandes
    /// tailles, sur deux lignes (`isReferenceStacked`).
    private var reference: some View {
        let layout = isReferenceStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))
        return layout {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: (tab.chuqqahId != nil ? "books.vertical" : "book") + (isMarkedActive ? ".fill" : ""))
                    .font(ONTUI.caption)
                    .foregroundStyle(ONTColors.accent(theme.mode))
                    .accessibilityHidden(true)
                referenceName
                    .truncationMode(.tail)
                    .minimumScaleFactor(isReferenceStacked ? 0.5 : 1)
                    .accessibilityIdentifier("tab-card-name")
            }
            if tab.chuqqahId == nil, !locator.isEmpty {
                Text(locator)
                    .monospacedDigit()
                    .foregroundStyle(ONTColors.accent(theme.mode))
                    .fixedSize()
                    .layoutPriority(1)
                    .accessibilityIdentifier("tab-card-locator")
            }
        }
        // Un cran sous le corps : « moins gros le texte sous la carte »,
        // Gloire, 11 décembre 2026.
        .font(ONTUI.subheadline.weight(isMarkedActive ? .bold : .semibold))
        .foregroundStyle(isMarkedActive ? AnyShapeStyle(ONTColors.accent(theme.mode)) : AnyShapeStyle(.primary))
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: isMarkedActive)
        .padding(.horizontal, spacing.xs)
    }

    @ViewBuilder
    private var referenceName: some View {
        if let id = tab.chuqqahId {
            Text(chuqqot.title(id) ?? id)
                .font(ONTUI.etiquetteTranslitteree)
                .lineLimit(isReferenceStacked ? 2 : 1)
        } else if let book = model.outline(tab.bookId) {
            Text(Registre.title(ont: book.ontName(model.preferences.bookNaming), french: book.french, receivedFrench: receivedFrench))
                // **En Jost, l'exception voulue** à l'hébreu en Literata
                // italique : Gloire, 16 décembre 2026, « remets en Jost
                // dans la tab Récents les noms des livres ». Une carte se
                // repère, elle ne se lit pas. La Jost complétée, depuis le
                // 23/12/26 : l'originale n'a ni ə, ni ʾ ʿ, ni ḥ.
                .font(ONTUI.etiquetteTranslitteree)
                .lineLimit(1)
        } else {
            Text(tab.bookId).lineLimit(1)
        }
    }

    /// **La vignette : la page en miniature**, comme celles de Safari — le
    /// second nom du livre en tête, puis les versets à partir de celui où l'on
    /// en est, dans la fonte de lecture, numéros dorés. Plus haute que large,
    /// comme un écran : la proportion des vignettes de Safari.
    private var face: some View {
        Button(action: open) {
            Color.clear
                .aspectRatio(Self.pageRatio, contentMode: .fit)
                .overlay(alignment: .topLeading) {
                    pageFace
                }
                .background(theme.background)
                .clipShape(.rect(cornerRadius: ONTRadius.card, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: ONTRadius.card, style: .continuous)
                        .strokeBorder(outline, lineWidth: 3)
                }
                .overlay {
                    ReadingOutline(shape: RoundedRectangle(cornerRadius: ONTRadius.card, style: .continuous))
                        .opacity(isMarkedActive && !isOutlineArriving ? 1 : 0)
                        .animation(nil, value: isOutlineArriving)
                }
                .shadow(color: .black.opacity(isHeld || isLiftImage ? 0 : 0.25), radius: 8, y: 4)
                .contentShape(.rect(cornerRadius: ONTRadius.card))
        }
        .buttonStyle(.ontPresse(dans: .rect(cornerRadius: ONTRadius.card, style: .continuous)))
        // **« Sélectionné » sur la face, le bouton qu'on touche** : posé sur
        // le conteneur, la voix ne l'annonçait pas — elle lit l'élément
        // qu'on active (relevé par l'épreuve à deux groupes, 15/12/26).
        .accessibilityLabel(Text(verbatim: excerpt))
        .accessibilityAddTraits(isSelected == true ? .isSelected : [])
        .accessibilityValue(isMarkedActive ? Text("En lecture") : Text(verbatim: ""))
        .accessibilityIdentifier("tab-card")
        // Sans croix à l'écran, la voix garde un moyen de fermer la carte.
        .accessibilityAction(named: Text("Retirer la lecture"), close)
    }

    /// Largeur sur hauteur — celle des vignettes de Safari, relevée sur la
    /// capture de Gloire.
    static let pageRatio: CGFloat = 0.72

    /// Ce qui se soulève à la forme de la vignette. Le Mac n'a pas d'aperçu
    /// de menu contextuel.
    #if os(iOS)
    static let liftedShapes: ContentShapeKinds = [.dragPreview, .contextMenuPreview]
    #else
    static let liftedShapes: ContentShapeKinds = [.dragPreview]
    #endif

    /// La page elle-même, en petit (#1274) : sa photo, prise là où l'on
    /// lisait. Le Mac garde sa page composée.
    @ViewBuilder
    private var pageFace: some View {
        #if os(iOS)
            if let picture {
                picture.resizable().interpolation(.high).scaledToFill()
                    .transition(.opacity)
            }
        #else
            composedPage
        #endif
    }

    #if os(macOS)
    private var composedPage: some View {
        VStack(alignment: .leading, spacing: spacing.s) {
            if let book = model.outline(tab.bookId),
                let second = Registre.subtitle(
                    ont: book.ontName(model.preferences.bookNaming), french: book.french, gloss: book.glose,
                    receivedFrench: receivedFrench)
            {
                Text(second)
                    .font(ONTUI.nom(.legende, hebreu: Registre.frenchIsTitle(french: book.french, receivedFrench: receivedFrench)))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    // En sélection, la coche flotte dans le coin :
                    // la ligne du haut lui laisse sa place.
                    .padding(.trailing, isSelected == nil ? 0 : spacing.xl)
            }
            if tab.chuqqahId != nil {
                Text(verbatim: "Ḥuqqah")
                    .font(ONTUI.nom(.legende, hebreu: true))
                    .foregroundStyle(.tertiary)
                    .padding(.trailing, isSelected == nil ? 0 : spacing.xl)
            }
            page
                .font(ONTUI.vignette)
                .foregroundStyle(theme.ink.opacity(0.85))
        }
        .padding(spacing.m)
    }

    /// Les versets de la page, à partir du verset de l'onglet — assez pour
    /// remplir la vignette, qui coupe le reste.
    private var page: Text {
        if let id = tab.chuqqahId { return Text(verbatim: chuqqot.excerpt(id, from: tab.verse ?? 0)) }
        guard let chapter = model.chapter(book: tab.bookId, id: tab.chapterId) else { return Text(verbatim: "") }
        let start = chapter.verses.firstIndex { $0.n == tab.verse } ?? 0
        return chapter.verses[start...].prefix(8).reduce(Text(verbatim: "")) { page, verse in
            page
                + Text(verbatim: "\(verse.n)\u{2009}").foregroundStyle(ONTColors.accent(theme.mode))
                + Text(verbatim: verse.nodes.plainText() + " ")
        }
    }
    #endif

    #if os(iOS)
        private var swipeToClose: LeftSwipe {
                LeftSwipe(
                    isEnabled: isSelected == nil,
                    onChange: { translation in
                        if !isLifted {
                            lift(true)
                            ONTMouvement.avec(reduceMotion, .spring(duration: 0.25, bounce: 0.2)) { isLifted = true }
                        }
                        swipe = min(translation, 0)
                        isPastThreshold = -swipe > width * Self.closingFraction
                    },
                    onEnd: { translation, velocity in
                        isPastThreshold = false
                        let projected = translation + velocity * 0.25
                        let isFlung = velocity < -Self.flingSpeed && -projected > width * 0.5
                        guard isFlung || -translation > width * Self.closingFraction else {
                            settle()
                            return
                        }
                        // **Retirée tout de suite** (leçon de Pinkha) : la
                        // carte quitte la grille pendant que les autres se
                        // resserrent, et sa transition de sortie la fait
                        // filer depuis là où le doigt l'a laissée.
                        close()
                    },
                    onCancel: {
                        isPastThreshold = false
                        settle()
                    })
        }
    #endif

    /// **Le retour de Safari** : tranquille, presque sans rebond, pendant que
    /// la carte redescend.
    private func settle() {
        ONTMouvement.avec(reduceMotion, .spring(duration: 0.5, bounce: 0.12)) {
            swipe = 0
            isLifted = false
        } completion: {
            lift(false)
        }
    }

    /// **En sélection, la coche ; au repos, rien.** La croix qui fermait la
    /// carte est retirée à la demande de Gloire (11/12/26), comme sur les
    /// onglets de son Safari : une carte se ferme d'un balayage vers la
    /// gauche, ou par le menu de l'appui long.
    @ViewBuilder
    private var corner: some View {
        if let isSelected {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(ONTUI.body)
                .symbolRenderingMode(.palette)
                .foregroundStyle(
                    isSelected ? theme.background : .secondary,
                    isSelected ? ONTColors.accent(theme.mode) : .clear
                )
                .frame(width: closeDiameter, height: closeDiameter)
                .padding(spacing.s)
                .contentTransition(.symbolEffect(.replace))
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
    }

    private var locator: String {
        let unit = tab.chapterId.replacingOccurrences(of: "\(tab.bookId)-", with: "")
        guard !model.isIntroduction(book: tab.bookId, unit: tab.chapterId) else { return "" }
        return tab.verse.map { ReferenceStyle.chapterVerse(unit, "\($0)") } ?? unit
    }

    /// Ce que la voix lit d'une carte : sa page n'est qu'une image.
    private var excerpt: String {
        if let id = tab.chuqqahId { return chuqqot.excerpt(id, from: tab.verse ?? 0) }
        guard let chapter = model.chapter(book: tab.bookId, id: tab.chapterId) else { return "" }
        let verse = chapter.verses.first { $0.n == tab.verse } ?? chapter.verses.first
        return verse?.nodes.plainText() ?? chapter.title
    }
}

/// **Le liseré de la lecture en cours.** Une lueur dorée l'accompagne : le
/// relief d'un objet qui se déplace, plutôt que d'un trait qui saute.
private struct ReadingOutline<Outline: InsettableShape>: View {
    @Environment(\.ontTheme) private var theme
    let shape: Outline

    var body: some View {
        shape
            .strokeBorder(ONTColors.accent(theme.mode), lineWidth: 2)
            .shadow(color: ONTColors.accent(theme.mode).opacity(0.55), radius: 8)
            .allowsHitTesting(false)
    }
}

/// Un onglet épinglé : une pastille en tête de grille, le nom court du livre
/// et l'adresse — comme les onglets épinglés de Safari.
private struct PinnedPill: View {
    let tab: ReadingTab
    let isSelected: Bool?
    /// La lecture en cours.
    let isOutlined: Bool
    let open: () -> Void

    @Environment(ReadingModel.self) private var model
    @Environment(ChuqqotModel.self) private var chuqqot
    @Environment(\.ontTheme) private var theme
    private var spacing = ONTSpacing()
    @ScaledMetric(relativeTo: .caption) private var pinDiameter: CGFloat = 26

    /// Un liseré pour les cartes choisies, en sélection.
    private var outline: Color {
        isSelected == true ? ONTColors.accent(theme.mode) : .clear
    }

    var body: some View {
        Button(action: open) {
            // **La capsule de Safari : pleine, à contre-thème**, le nom en
            // demi-gras, l'épingle dans un rond à droite. L'encre devient le
            // fond et le fond l'encre : sombre sur parchemin, claire la nuit.
            // **Aucun doré dessus** : sur le crème de la nuit, l'adresse ne se
            // lisait plus.
            HStack(spacing: spacing.s) {
                Image(systemName: tab.chuqqahId == nil ? "book.closed.fill" : "books.vertical.fill")
                    .font(ONTUI.caption)
                Text(name).lineLimit(1)
                if tab.chuqqahId == nil, !locator.isEmpty {
                    Text(locator)
                        .monospacedDigit()
                }
                Image(systemName: isSelected == true ? "checkmark" : "pin.fill")
                    .font(ONTUI.caption2.weight(.bold))
                    .frame(width: pinDiameter, height: pinDiameter)
                    .background(theme.background.opacity(0.18), in: Circle())
            }
            .font(ONTUI.body.weight(.semibold))
            .foregroundStyle(theme.background)
            .padding(.leading, spacing.m)
            .padding(.trailing, spacing.xs)
            .padding(.vertical, spacing.xs)
            .background(Capsule().fill(theme.ink))
            .overlay(Capsule().strokeBorder(outline, lineWidth: 2))
            .overlay { if isOutlined { ReadingOutline(shape: Capsule()).transition(.identity) } }
            .contentShape(Capsule())
        }
        .buttonStyle(.ontPresse(dans: .capsule))
        .accessibilityAddTraits(isSelected == true ? .isSelected : [])
    }

    private var name: String {
        if let id = tab.chuqqahId { return chuqqot.title(id) ?? id }
        guard let book = model.outline(tab.bookId) else { return tab.bookId }
        return book.ontName(model.preferences.bookNaming)
    }

    private var locator: String {
        let unit = tab.chapterId.replacingOccurrences(of: "\(tab.bookId)-", with: "")
        guard !model.isIntroduction(book: tab.bookId, unit: tab.chapterId) else { return "" }
        return tab.verse.map { ReferenceStyle.chapterVerse(unit, "\($0)") } ?? unit
    }
}

@MainActor
private final class DragBox {
    /// L'instant du dernier échange de places.
    var swappedAt: ContinuousClock.Instant?
    /// Du doigt au centre de la vignette, au moment où on l'a saisie.
    var grab: CGSize = .zero
    /// Le doigt, à l'écran, au dernier mouvement.
    var finger: CGPoint?
    /// Le défilement et le cadre à l'écran de chaque page de groupe.
    var scrolls: [UUID: ScrollGeometry] = [:]
    var viewports: [UUID: CGRect] = [:]
    /// Où commence chaque page à l'écran, défilée comme elle l'est.
    var pageOrigins: [UUID: CGPoint] = [:]
    /// Où était la rangée des groupes quand le doigt l'a prise.
    var swipeOrigin: Double = 0
    /// La boucle de l'autoscroll, s'il tourne.
    var autoscroll: Task<Void, Never>?

    func stopAutoscroll() {
        autoscroll?.cancel()
        autoscroll = nil
        finger = nil
    }
}

#if os(iOS)
    /// **Une carte, logée dans une vue UIKit à elle** — pour que son menu et
    /// son glisser soient ceux de Safari : deux interactions de UIKit sur la
    /// vue de la cellule.
    ///
    /// **Pourquoi UIKit.** L'`onDrag` de SwiftUI ne laisse pas la main sur la
    /// vignette : avec un aperçu à part, elle rétrécissait, sautait sous le
    /// doigt et clignotait à chaque rafraîchissement ; sans, le système la
    /// réduisait à 60 % dès que le doigt partait (vidéos de Gloire, 22 h 09 et
    /// 22 h 10, 11/12/26 ; prise 71). Chez Safari, la carte se soulève là où
    /// elle est et garde sa taille : c'est `prefersFullSizePreviews`, que
    /// SwiftUI n'expose pas.
    ///
    /// **Pourquoi sur la même vue.** C'est ce qui permet au système de passer
    /// de l'un à l'autre : l'appui long soulève la carte et ouvre le menu ; si
    /// le doigt part, le menu se referme et la carte suit. Le menu de SwiftUI
    /// à côté d'un glisser de UIKit gardait la main (prise 72).
    ///
    /// **Pourquoi une vue à elle.** SwiftUI n'en donne pas : un reconnaisseur
    /// de UIKit y est attaché à la vue racine de l'écran, où ces interactions
    /// ne sont jamais sollicitées (prise 74). La carte est donc rendue par un
    /// contrôleur d'hébergement, dans une vue qui porte les deux interactions
    /// — le montage d'une cellule SwiftUI dans une grille UIKit.
    private struct CardHost<Content: View>: UIViewRepresentable {
        let tab: UUID
        let canDrag: Bool
        /// L'image de la vignette, à sa taille et sans sa croix.
        let image: @MainActor () -> UIImage?
        /// Le menu de la carte ; `nil` quand elle n'en a pas — en sélection.
        let menu: @MainActor () -> UIMenu?
        /// Le menu a soulevé la vignette, ou l'a reposée.
        let menuRaised: @MainActor (Bool) -> Void
        /// La carte se soulève ; le doigt est là, à l'écran. **Au soulèvement,
        /// pas au départ du glisser** : le système ne déclare celui-ci
        /// commencé qu'après un bon bout de chemin — une centaine de points
        /// sur ONT TEST —, et la prise mesurée là plaçait la vignette du
        /// mauvais côté du doigt.
        let lifted: @MainActor (CGPoint) -> Void
        let began: @MainActor () -> Void
        /// La vignette est revenue à sa case, où que le doigt ait lâché.
        let ended: @MainActor () -> Void
        /// Le centre de la vignette à l'écran, là où la carte est rangée.
        let slotCenter: @MainActor () -> CGPoint?
        @ViewBuilder let content: () -> Content

        func makeCoordinator() -> Coordinator { Coordinator(self) }

        func makeUIView(context: Context) -> UIView {
            let hosting = UIHostingController(rootView: content())
            hosting.view.backgroundColor = .clear
            // La carte n'a pas de zone sûre à elle : sans ça, le contrôleur la
            // décale sous l'encoche comme s'il tenait l'écran.
            hosting.safeAreaRegions = []
            hosting.sizingOptions = .intrinsicContentSize
            context.coordinator.hosting = hosting

            let view = UIView()
            view.backgroundColor = .clear
            hosting.view.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(hosting.view)
            NSLayoutConstraint.activate([
                hosting.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                hosting.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                hosting.view.topAnchor.constraint(equalTo: view.topAnchor),
                hosting.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            ])
            let drag = UIDragInteraction(delegate: context.coordinator)
            // Sur iPhone, une interaction de glisser naît éteinte.
            drag.isEnabled = canDrag
            context.coordinator.drag = drag
            view.addInteraction(UIContextMenuInteraction(delegate: context.coordinator))
            view.addInteraction(drag)
            return view
        }

        func updateUIView(_ view: UIView, context: Context) {
            context.coordinator.host = self
            context.coordinator.hosting?.rootView = content()
            context.coordinator.drag?.isEnabled = canDrag
        }

        func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIView, context: Context) -> CGSize? {
            guard let hosting = context.coordinator.hosting else { return nil }
            let width = proposal.width ?? TabCard.minimumWidth
            return hosting.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
        }

        @MainActor
        final class Coordinator: NSObject, UIDragInteractionDelegate, UIContextMenuInteractionDelegate {
            var host: CardHost
            var hosting: UIHostingController<Content>?
            var drag: UIDragInteraction?

            init(_ host: CardHost) { self.host = host }

            /// **L'image de la vignette, posée exactement sur elle** : elle se
            /// soulève de là où est la carte, à sa taille.
            private func lifted(from view: UIView?) -> (face: UIImageView, path: UIBezierPath, center: CGPoint)? {
                guard let view, view.window != nil, let image = host.image() else { return nil }
                let face = UIImageView(image: image)
                face.frame = CGRect(origin: .zero, size: image.size)
                return (
                    face, UIBezierPath(roundedRect: face.bounds, cornerRadius: ONTRadius.card),
                    CGPoint(x: view.bounds.midX, y: image.size.height / 2)
                )
            }

            // MARK: Le menu

            func contextMenuInteraction(
                _ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint
            ) -> UIContextMenuConfiguration? {
                guard host.menu() != nil else { return nil }
                return UIContextMenuConfiguration(actionProvider: { [weak self] _ in self?.host.menu() })
            }

            func contextMenuInteraction(
                _ interaction: UIContextMenuInteraction, configuration: UIContextMenuConfiguration,
                highlightPreviewForItemWithIdentifier identifier: any NSCopying
            ) -> UITargetedPreview? {
                menuPreview(of: interaction.view)
            }

            func contextMenuInteraction(
                _ interaction: UIContextMenuInteraction, configuration: UIContextMenuConfiguration,
                dismissalPreviewForItemWithIdentifier identifier: any NSCopying
            ) -> UITargetedPreview? {
                menuPreview(of: interaction.view)
            }

            func contextMenuInteraction(
                _ interaction: UIContextMenuInteraction, willDisplayMenuFor configuration: UIContextMenuConfiguration,
                animator: (any UIContextMenuInteractionAnimating)?
            ) {
                host.menuRaised(true)
            }

            func contextMenuInteraction(
                _ interaction: UIContextMenuInteraction, willEndFor configuration: UIContextMenuConfiguration,
                animator: (any UIContextMenuInteractionAnimating)?
            ) {
                guard let animator else { return host.menuRaised(false) }
                animator.addCompletion { [weak self] in self?.host.menuRaised(false) }
            }

            private func menuPreview(of view: UIView?) -> UITargetedPreview? {
                guard let view, let lifted = lifted(from: view) else { return nil }
                let parameters = UIPreviewParameters()
                parameters.backgroundColor = .clear
                parameters.visiblePath = lifted.path
                return UITargetedPreview(
                    view: lifted.face, parameters: parameters,
                    target: UIPreviewTarget(container: view, center: lifted.center))
            }

            // MARK: Le glisser

            func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: any UIDragSession)
                -> [UIDragItem]
            {
                if let view = interaction.view {
                    host.lifted(view.convert(session.location(in: view), to: nil))
                }
                let item = UIDragItem(itemProvider: NSItemProvider(object: host.tab.uuidString as NSString))
                item.localObject = host.tab
                return [item]
            }

            /// **La carte elle-même se soulève**, là où elle est.
            func dragInteraction(
                _ interaction: UIDragInteraction, previewForLifting item: UIDragItem, session: any UIDragSession
            ) -> UITargetedDragPreview? {
                guard let view = interaction.view, let lifted = lifted(from: view) else { return nil }
                let parameters = UIDragPreviewParameters()
                parameters.backgroundColor = .clear
                parameters.visiblePath = lifted.path
                return UITargetedDragPreview(
                    view: lifted.face, parameters: parameters,
                    target: UIDragPreviewTarget(container: view, center: lifted.center))
            }

            /// Annulé, elle revient à sa case — celle d'à présent, pas celle du
            /// départ : les cartes ont pu s'échanger entre-temps.
            func dragInteraction(
                _ interaction: UIDragInteraction, previewForCancelling item: UIDragItem,
                withDefault defaultPreview: UITargetedDragPreview
            ) -> UITargetedDragPreview? {
                guard let window = interaction.view?.window, let center = host.slotCenter() else {
                    return defaultPreview
                }
                return defaultPreview.retargetedPreview(with: UIDragPreviewTarget(container: window, center: center))
            }

            /// **La vignette garde la taille de la carte**, comme chez Safari.
            func dragInteraction(
                _ interaction: UIDragInteraction, prefersFullSizePreviewsFor session: any UIDragSession
            ) -> Bool { true }

            func dragInteraction(_ interaction: UIDragInteraction, sessionWillBegin session: any UIDragSession) {
                host.began()
            }

            /// Annulé : la carte est rendue quand la vignette est rentrée.
            func dragInteraction(
                _ interaction: UIDragInteraction, item: UIDragItem, willAnimateCancelWith animator: any UIDragAnimating
            ) {
                animator.addCompletion { [weak self] _ in self?.host.ended() }
            }

            /// **La fin du geste n'est pas l'arrivée de la vignette** : elle
            /// vole encore vers sa case. Ce sont les animations — celle du
            /// dépôt, côté `DropCatcher`, celle de l'annulation, ci-dessus —
            /// qui rendent la carte. Ici, seulement le filet, pour le cas où
            /// aucune n'aurait eu lieu.
            func dragInteraction(
                _ interaction: UIDragInteraction, session: any UIDragSession, didEndWith operation: UIDropOperation
            ) {
                Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .milliseconds(900))
                    self?.host.ended()
                }
            }
        }
    }
#endif

#if os(iOS)
    /// **Ce qui reçoit la carte qu'on range** — un récepteur UIKit posé
    /// par-dessus la grille le temps d'un glisser, parce que SwiftUI n'expose
    /// pas la seule chose qui compte au lâcher : **où le système envoie la
    /// vignette**.
    ///
    /// Avec `onDrop`, la vignette se résorbait sur place et la carte
    /// reparaissait ensuite. Chez Safari, elle glisse dans sa case (vidéo de
    /// Gloire, 20 h 50 : 3,70 → 3,83 s). C'est `previewForDropping` qui le
    /// permet : on rend au système la vignette, visée sur la case, et c'est
    /// lui qui l'y mène.
    ///
    /// Il suit aussi le doigt, pour que les cartes survolées cèdent leur
    /// place : posé par-dessus, il reçoit le survol à leur place.
    private struct DropCatcher: UIViewRepresentable {
        /// Vrai le temps d'un glisser : hors de là, il ne reçoit rien et ne
        /// gêne aucun toucher.
        let isActive: Bool
        /// Le doigt, à l'écran.
        let moved: @MainActor (CGPoint) -> Void
        /// Le centre, à l'écran, de la case où poser la vignette.
        let slotCenter: @MainActor () -> CGPoint?
        /// Le doigt a lâché : la vignette part vers sa case.
        let dropped: @MainActor () -> Void
        /// La vignette est posée.
        let landed: @MainActor () -> Void

        func makeCoordinator() -> Coordinator { Coordinator(self) }

        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            view.backgroundColor = .clear
            view.isUserInteractionEnabled = isActive
            view.addInteraction(UIDropInteraction(delegate: context.coordinator))
            return view
        }

        func updateUIView(_ view: UIView, context: Context) {
            context.coordinator.catcher = self
            view.isUserInteractionEnabled = isActive
        }

        @MainActor
        final class Coordinator: NSObject, UIDropInteractionDelegate {
            var catcher: DropCatcher

            init(_ catcher: DropCatcher) { self.catcher = catcher }

            func dropInteraction(_ interaction: UIDropInteraction, canHandle session: any UIDropSession) -> Bool {
                // Les cartes de l'app seulement : rien de ce qui vient d'ailleurs.
                session.localDragSession != nil
            }

            func dropInteraction(
                _ interaction: UIDropInteraction, sessionDidUpdate session: any UIDropSession
            ) -> UIDropProposal {
                if let view = interaction.view {
                    catcher.moved(view.convert(session.location(in: view), to: nil))
                }
                // La vignette garde sa taille au-dessus de la cible aussi : le
                // système la réduit par défaut, côté dépôt comme côté source
                // (WWDC17, « Mastering Drag and Drop »).
                let proposal = UIDropProposal(operation: .move)
                proposal.prefersFullSizePreview = true
                return proposal
            }

            func dropInteraction(_ interaction: UIDropInteraction, performDrop session: any UIDropSession) {
                catcher.dropped()
            }

            func dropInteraction(
                _ interaction: UIDropInteraction, previewForDropping item: UIDragItem,
                withDefault defaultPreview: UITargetedDragPreview
            ) -> UITargetedDragPreview? {
                guard let view = interaction.view, let center = catcher.slotCenter() else { return defaultPreview }
                return defaultPreview.retargetedPreview(
                    with: UIDragPreviewTarget(container: view, center: view.convert(center, from: nil)))
            }

            func dropInteraction(
                _ interaction: UIDropInteraction, item: UIDragItem, willAnimateDropWith animator: any UIDragAnimating
            ) {
                animator.addCompletion { [weak self] _ in self?.catcher.landed() }
            }

            /// Le filet : si le système n'a rien animé, la carte est rendue
            /// quand même.
            func dropInteraction(_ interaction: UIDropInteraction, concludeDrop session: any UIDropSession) {
                catcher.landed()
            }
        }
    }
#endif

/// La vignette d'une carte, sans ce qui est dessous : la forme de ce qui se
/// soulève.
private struct FaceOnly: Shape {
    let below: CGFloat
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let face = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: max(0, rect.height - below))
        return Path(roundedRect: face, cornerRadius: cornerRadius, style: .continuous)
    }
}

/// La liste des groupes — choisir, supprimer. Le groupe principal ne se
/// supprime pas.
private struct GroupsList: View {
    /// Les références d'un groupe, prêtes à partager ou copier.
    let references: (ReadingTabGroup) -> String
    /// L'intitulé d'un onglet dans le menu d'un groupe.
    let label: (ReadingTab) -> String
    /// Ouvrir un onglet d'un groupe — depuis la liste du menu.
    let open: (ReadingTabGroup, ReadingTab) -> Void

    @Environment(RecentsModel.self) private var recents
    @Environment(Router.self) private var router
    @Environment(BriefMessages.self) private var messages: BriefMessages?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.ontTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isNaming = false
    @State private var name = ""
    /// Le groupe neuf emporte-t-il les onglets ouverts ?
    @State private var takesOpenTabs = false
    /// **« Modifier », comme Safari** : la coche passe à gauche, chaque groupe
    /// reçoit un « … » et une poignée pour le ranger.
    @State private var isEditing = false
    /// Le groupe qu'on renomme, et son nouveau nom.
    @State private var renaming: ReadingTabGroup?
    @State private var newName = ""

    // **L'écran « Gérer les groupes » de Safari** (Gloire, 11 décembre 2026,
    // captures à l'appui) : « Modifier » à gauche, le titre, la coche ronde à
    // droite ; le groupe principal sous l'icône du téléphone avec son nombre
    // d'onglets, les autres sous les deux carrés, une coche sur le courant.
    var body: some View {
        NavigationStack {
            List {
                ForEach(recents.tabs.groups) { group in
                    Button {
                        recents.select(group: group.id)
                        dismiss()
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: group.isMain ? "iphone" : "square.on.square")
                                .font(ONTUI.title3)
                                .foregroundStyle(ONTColors.accent(theme.mode))
                                .frame(width: 32)
                                .accessibilityHidden(true)
                            HStack(spacing: 0) {
                                Text(RecentsTab.title(of: group))
                                if group.isMain {
                                    Text(verbatim: " — \(group.tabs.count)")
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                }
                            }
                            .font(ONTUI.body)
                            .lineLimit(1)
                            Spacer()
                            if isEditing {
                                Menu {
                                    groupMenu(group, withTabs: false)
                                } label: {
                                    Image(systemName: "ellipsis.circle")
                                        .font(ONTUI.title3)
                                        .foregroundStyle(ONTColors.accent(theme.mode))
                                }
                                .accessibilityLabel(Text("Options"))
                            } else if group.id == recents.current.id {
                                Image(systemName: "checkmark")
                                    .font(ONTUI.body.weight(.semibold))
                                    .foregroundStyle(ONTColors.accent(theme.mode))
                            }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.ontLigne)
                    .disabled(isEditing)
                    .accessibilityAddTraits(group.id == recents.current.id ? .isSelected : [])
                    .moveDisabled(group.isMain)
                    .contextMenu { if !isEditing { groupMenu(group, withTabs: true) } }
                    // **Balayer vers la gauche supprime le groupe**, comme dans
                    // toute liste d'iPhone (Gloire, 16/12/26) — sans
                    // confirmation, comme « Supprimer » dans son menu. Le
                    // groupe principal ne se supprime pas.
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        if !group.isMain {
                            Button(role: .destructive) {
                                delete(group)
                            } label: {
                                Label("Supprimer", systemImage: "trash")
                            }
                            // Le rouge du danger, pas l'or de l'app (Gloire,
                            // 16/12/26) — celui des entrées destructives des
                            // menus.
                            .tint(.red)
                            // À côté, « Renommer », en gris : la liste de
                            // Safari (capture de Gloire, 1/01/27). Son gris
                            // foncé : sur `.gray`, le blanc se lit mal.
                            Button("Renommer", systemImage: "pencil") { startRenaming(group) }
                                .tint(Color(white: 0.29))
                        }
                    }
                }
                .onMove { source, destination in
                    recents.moveGroups(fromOffsets: source, toOffset: destination)
                }

                // Les boutons de Safari, sous la liste (Gloire, 11/12/26).
                Section {
                    Button {
                        takesOpenTabs = false
                        isNaming = true
                    } label: {
                        newGroupLabel(Text("Nouveau groupe vide"))
                    }
                    Button {
                        takesOpenTabs = true
                        isNaming = true
                    } label: {
                        newGroupLabel(Text("Nouveau groupe avec ces lectures"))
                    }
                    .disabled(recents.current.tabs.isEmpty)
                }

                // Le « Profil » de Safari : chez nous, le compte. La feuille se
                // referme, puis l'onglet Vous ouvre le compte — sur iPhone,
                // sa feuille (voir `routeToPanel`).
                Section {
                    Button {
                        dismiss()
                        router.tab = .you
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "person.crop.rectangle.stack")
                                .font(ONTUI.title3)
                                .foregroundStyle(ONTColors.accent(theme.mode))
                                .frame(width: 32)
                                .accessibilityHidden(true)
                            Text("Compte").font(ONTUI.body).foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(ONTUI.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                        }
                        .contentShape(.rect)
                    }
                }
            }
            .alert(
                "Renommer le groupe",
                isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })
            ) {
                TextField("Nom du groupe", text: $newName)
                Button("Renommer") {
                    if let group = renaming { recents.rename(group: group.id, to: newName) }
                    renaming = nil
                }
                Button("Annuler", role: .cancel) { renaming = nil }
            }
            .alert("Nouveau groupe", isPresented: $isNaming) {
                TextField("Nom du groupe", text: $name)
                Button("Créer") {
                    let ids = takesOpenTabs ? Set(recents.current.tabs.map(\.id)) : []
                    recents.addGroup(named: name, moving: ids, andOpen: true)
                    name = ""
                    dismiss()
                }
                Button("Annuler", role: .cancel) { name = "" }
            }
            .navigationTitle("Groupes")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
            #if os(iOS)
                .environment(\.editMode, .constant(isEditing ? .active : .inactive))
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if isEditing {
                        if #available(iOS 26.0, macOS 26.0, *) {
                            Button(role: .confirm) { ONTMouvement.avec(reduceMotion, .default) { isEditing = false } }
                        } else {
                            Button("OK") { ONTMouvement.avec(reduceMotion, .default) { isEditing = false } }
                        }
                    } else {
                        Button("Modifier") { ONTMouvement.avec(reduceMotion, .default) { isEditing = true } }
                    }
                }
                if !isEditing {
                ToolbarItem(placement: .confirmationAction) {
                    // La coche ronde et pleine d'iOS 26 ; avant, un « OK ».
                    if #available(iOS 26.0, macOS 26.0, *) {
                        Button(role: .confirm) { dismiss() }
                    } else {
                        Button("OK") { dismiss() }
                    }
                }
                }
            }
        }
        .ontBriefMessagesInSheet(messages)
    }
}

extension GroupsList {
    private func startRenaming(_ group: ReadingTabGroup) {
        newName = group.name
        renaming = group
    }

    private func delete(_ group: ReadingTabGroup) {
        ONTMouvement.avec(reduceMotion, ONTMouvement.ressort) {
            guard let removal = recents.delete(group: group.id) else { return }
            messages?.show(
                .closed(removal) { [recents, reduceMotion] in
                    ONTMouvement.avec(reduceMotion, ONTMouvement.ressort) { recents.reopen(removal) }
                })
        }
    }

    /// **Le menu de l'appui long sur un groupe**, celui de Safari : partager,
    /// copier les références ; renommer, supprimer ; puis les onglets du
    /// groupe, à ouvrir d'un toucher. Le groupe principal ne se renomme ni ne
    /// se supprime. (« Déplacer vers un profil » viendra avec les profils.)
    @ViewBuilder
    fileprivate func groupMenu(_ group: ReadingTabGroup, withTabs: Bool) -> some View {
        let text = references(group)
        ShareLink(item: text) {
            Label("Partager", systemImage: "square.and.arrow.up")
        }
        .disabled(group.tabs.isEmpty)
        Button("Copier les références", systemImage: "doc.on.doc") {
            ONTPressePapier.poser(text)
            messages?.show(.copied)
        }
            .disabled(group.tabs.isEmpty)
        if !group.isMain {
            Divider()
            Button("Renommer", systemImage: "pencil") { startRenaming(group) }
            Button(role: .destructive) {
                delete(group)
            } label: {
                Label {
                    Text("Supprimer")
                } icon: {
                    #if os(iOS)
                        Image(
                            uiImage: (UIImage(
                                systemName: "trash",
                                withConfiguration: UIImage.SymbolConfiguration(textStyle: .body)) ?? UIImage())
                                .withTintColor(.systemRed, renderingMode: .alwaysOriginal))
                    #else
                        Image(systemName: "trash")
                    #endif
                }
            }
        }
        if withTabs && !group.tabs.isEmpty {
            Divider()
            ForEach(group.tabs) { tab in
                Button(label(tab)) { open(group, tab) }
            }
        }
    }

    fileprivate func newGroupLabel(_ title: Text) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "plus")
                .font(ONTUI.title3)
                .foregroundStyle(ONTColors.accent(theme.mode))
                .frame(width: 32)
                .accessibilityHidden(true)
            title.font(ONTUI.body).foregroundStyle(.primary)
        }
        .contentShape(.rect)
    }
}

/// La carte « + » : un onglet neuf, qui part du sommaire de la Bible.
private struct NewTabCard: View {
    let shelf: RecentsShelf
    let open: () -> Void
    @Environment(\.ontTheme) private var theme

    var body: some View {
        Button(action: open) {
            // De la proportion des vignettes : la carte « + » tient sa place
            // dans la grille comme un onglet de plus.
            Color.clear
                .aspectRatio(TabCard.pageRatio, contentMode: .fit)
                .overlay {
                    Image(systemName: "plus")
                        .font(ONTUI.title.weight(.light))
                        .foregroundStyle(ONTColors.accent(theme.mode))
                }
                .background(
                    RoundedRectangle(cornerRadius: ONTRadius.card, style: .continuous)
                        .strokeBorder(theme.ink.opacity(0.18), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                )
                .contentShape(.rect(cornerRadius: ONTRadius.card))
        }
        .buttonStyle(.ontPresse(dans: .rect(cornerRadius: ONTRadius.card, style: .continuous)))
        .accessibilityLabel(shelf == .corpus ? Text("Nouvelle lecture") : Text("Choisir une ḥuqqah"))
        .accessibilityIdentifier("new-tab-card")
    }
}

#if os(iOS)
    /// **Glisser une carte vers la gauche la ferme** — comme la grille d'onglets
    /// de Safari ; demandé par Gloire le 11 décembre 2026.
    ///
    /// Vers la gauche seulement : vers la droite, le même geste ouvre le panneau
    /// de Qahal. Un geste UIKit plutôt qu'un `DragGesture` : il ne démarre que
    /// pour un mouvement nettement horizontal, et un défilement vertical attend
    /// son verdict — la grille défile comme avant.
    private struct LeftSwipe: UIGestureRecognizerRepresentable {
        /// Coupé en sélection : toucher choisit, glisser ne ferme rien.
        let isEnabled: Bool
        let onChange: (CGFloat) -> Void
        let onEnd: (_ translation: CGFloat, _ velocity: CGFloat) -> Void
        let onCancel: () -> Void

        func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
            let recognizer = QuickPan()
            recognizer.delegate = context.coordinator
            recognizer.isEnabled = isEnabled
            return recognizer
        }

        func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
            recognizer.isEnabled = isEnabled
        }

        func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
            let translation = recognizer.translation(in: nil).x
            switch recognizer.state {
            case .began, .changed: onChange(translation)
            case .ended: onEnd(translation, recognizer.velocity(in: nil).x)
            case .cancelled, .failed: onCancel()
            default: break
            }
        }

        func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

        final class Coordinator: NSObject, UIGestureRecognizerDelegate {
            func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
                guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
                // **Un balayage part tout de suite.** Un doigt qui a tenu la
                // carte la soulève — menu, puis glisser — et ne la balaie
                // pas : sans ça, la vraie carte filait à gauche avec son
                // titre pendant que la vignette partait sous le doigt (vidéo
                // de Gloire, 22 h 57, 11/12/26).
                if let quick = pan as? QuickPan, quick.hasBeenHeld { return false }
                let v = pan.velocity(in: nil)
                return v.x < 0 && abs(v.x) > abs(v.y) * 1.5
            }

            /// Le défilement de la grille attend notre verdict.
            func gestureRecognizer(
                _ gestureRecognizer: UIGestureRecognizer,
                shouldBeRequiredToFailBy other: UIGestureRecognizer
            ) -> Bool {
                guard let scroll = other.view as? UIScrollView else { return false }
                return other === scroll.panGestureRecognizer
            }
        }
    }

    /// Un glissement qui sait depuis quand le doigt est posé.
    final class QuickPan: UIPanGestureRecognizer {
        private var touchedAt: TimeInterval?

        /// Le doigt est là depuis plus de 0,25 s : c'est un appui, plus un
        /// balayage — le soulèvement du système commence vers 0,3 s.
        var hasBeenHeld: Bool {
            touchedAt.map { ProcessInfo.processInfo.systemUptime - $0 > 0.25 } ?? false
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            if touchedAt == nil { touchedAt = touches.first?.timestamp }
            super.touchesBegan(touches, with: event)
        }

        override func reset() {
            touchedAt = nil
            super.reset()
        }
    }
#endif

extension BookOutline {
    /// **Les noms sous lesquels on cherche un livre** : l'hébreu, le pont
    /// français, le pont dans la langue de l'interface — celui que la carte
    /// affiche — et le nom court. Sans le pont traduit, « life » ne trouvait
    /// pas « Life of Adam and Eve » dans l'app en anglais (Gloire, 11/12/26).
    var searchableNames: [String] {
        [title, french, Registre.bridge(french), short].compactMap { $0 }
    }
}

import ONTDesignSystem
import ONTKit
import SwiftUI

#if os(iOS)
    import UIKit
#endif

/// **L'onglet « Récents »** — les passages ouverts, en cartes, groupe par groupe.
///
/// Toucher une carte rouvre son passage dans l'onglet Bible, comme Bible
/// Strong ; un résultat de recherche en ouvre toujours une nouvelle. Le titre
/// est le groupe courant, et c'est par lui qu'on change de groupe — le menu de
/// titre du système.
public struct RecentsTab: View {
    @Environment(RecentsModel.self) private var recents
    @Environment(Router.self) private var router

    @State private var isNamingGroup = false
    @State private var newGroupName = ""
    @State private var isShowingGroups = false
    /// Le cadre, à l'écran, de chaque carte — d'où part l'agrandissement.
    @State private var cardFrames: [CardID: CGRect] = [:]
    /// L'ouverture en cours : la surface née sur la carte, et si elle couvre
    /// déjà l'écran.
    @State private var opening: (card: CardID, isCovering: Bool)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.ontTheme) private var theme
    private var spacing = ONTSpacing()

    /// Une carte d'onglet, ou la carte « + ».
    enum CardID: Hashable { case tab(UUID), new }

    public init() {}

    public var body: some View {
        NavigationStack {
            content
                .ontScreen()
                .ontTitreDEcran(Self.title(of: recents.current))
                .toolbarTitleMenu {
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
                .toolbar {
                    ToolbarItem(placement: ONTPlacement.principale) {
                        Menu {
                            Button("Nouveau groupe", systemImage: "plus.square.on.square") {
                                isNamingGroup = true
                            }
                            Button("Mes groupes", systemImage: "square.stack") {
                                isShowingGroups = true
                            }
                            Divider()
                            Button(role: .destructive) {
                                recents.closeAll()
                                // La Bible revient au sommaire : une lecture
                                // restée affichée sans onglet n'en recréait pas.
                                router.biblePath = []
                            } label: {
                                // **L'icône en rouge, comme le texte.** Le menu
                                // est dessiné par UIKit, qui repeint chaque
                                // icône à la teinte de l'app et ignore un
                                // `foregroundStyle` : la croix restait dorée
                                // (Gloire, deux essais). Une image « d'origine »
                                // n'est pas repeinte.
                                Label {
                                    Text("Fermer tous les onglets")
                                } icon: {
                                    dangerIcon("xmark")
                                }
                            }
                            .disabled(recents.current.tabs.isEmpty)
                        } label: {
                            Label("Options", systemImage: "ellipsis")
                        }
                    }
                }
                .ontDrawerButton()
                .alert("Nouveau groupe", isPresented: $isNamingGroup) {
                    TextField("Nom du groupe", text: $newGroupName)
                    Button("Créer") {
                        recents.addGroup(named: newGroupName)
                        newGroupName = ""
                    }
                    Button("Annuler", role: .cancel) { newGroupName = "" }
                }
                .ontFeuille(presentee: $isShowingGroups, titre: String(localized: "Mes groupes")) {
                    GroupsList()
                }
                .onAppear(perform: adoptTheOpenReading)
        }
    }

    @Environment(ReadingModel.self) private var reading
    @Environment(\.ontTabFilter) private var tabFilter

    /// Les cartes que le champ de la barre laisse voir — par le nom du livre,
    /// comme dans la Bible (voir `ONTTabFilter`).
    private var visibleTabs: [ReadingTab] {
        recents.current.tabs.filter { tab in
            guard let book = reading.outline(tab.bookId) else { return true }
            return ONTTabFilter.matches(tabFilter, book.title, book.french)
        }
    }

    /// **La grille, toujours — la carte « + » avec elle.** Vide, Récents
    /// montrait un écran « Aucun onglet » sans carte « + » : plus moyen d'en
    /// ouvrir un (relevé par Gloire). Le mot d'aide passe sous la grille.
    private var content: some View {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: TabCard.minimumWidth), spacing: spacing.m)], spacing: spacing.m) {
                    // Dans l'ordre d'ouverture, la carte « + » en dernier —
                    // comme les onglets de Safari.
                    ForEach(Array(visibleTabs.enumerated()), id: \.element.id) { rang, tab in
                        TabCard(
                            tab: tab,
                            isActive: tab.id == recents.current.activeTabId,
                            open: { enter(.tab(tab.id)) },
                            close: { withAnimation(ONTMouvement.ressort) { recents.close(tab.id) } })
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                            cardFrames[.tab(tab.id)] = $0
                        }
                        // Les cartes arrivent en cascade, comme les rangées des
                        // autres onglets — absente au premier essai, relevé
                        // par Gloire.
                        .ontApparition(rang)
                    }
                    NewTabCard { enter(.new) }
                        .ontApparition(visibleTabs.count)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                            cardFrames[.new] = $0
                        }
                }
                .padding(.horizontal, spacing.l)
                .padding(.vertical, spacing.m)

                if recents.current.tabs.isEmpty {
                    Text("Les résultats de recherche s'ouvrent ici, à côté de la lecture en cours.")
                        .font(ONTUI.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, spacing.xxl)
                        .padding(.top, spacing.s)
                }
            }
            .overlay { openingSurface }
    }

    /// **Entrer dans une carte.** La surface naît sur la carte, s'agrandit en
    /// ressort jusqu'à couvrir l'écran, puis la Bible prend la main dessous —
    /// de la même couleur, on a l'impression d'entrer dans la carte. Gloire,
    /// le 11 décembre 2026 : « de jolies anim, que ce soit quand j'ouvre une
    /// carte déjà là ou une nouvelle ». Sous Reduce Motion, on y va tout droit.
    private func enter(_ card: CardID) {
        guard !reduceMotion, cardFrames[card] != nil else {
            land(card)
            return
        }
        opening = (card, false)
        Task { @MainActor in
            // Un tour pour que la surface soit posée sur la carte avant de
            // grandir : sans lui, elle naîtrait déjà grande.
            try? await Task.sleep(for: .milliseconds(16))
            withAnimation(ONTMouvement.arrivee) { opening = (card, true) }
            try? await Task.sleep(for: .milliseconds(380))
            land(card)
            // La surface appartient à Récents, désormais caché : on la retire
            // sans animation, pour la prochaine visite.
            try? await Task.sleep(for: .milliseconds(250))
            opening = nil
        }
    }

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
        recents.follow(bookId: position.bookId, chapterId: position.chapterId, verse: position.verse)
    }

    /// Ce que fait l'ouverture, une fois l'écran couvert.
    private func land(_ card: CardID) {
        switch card {
        case .tab(let id):
            guard let tab = recents.current.tabs.first(where: { $0.id == id }) else { return }
            recents.activate(id)
            // Une carte porte son verset : il s'allume à l'arrivée, comme une
            // recherche (Gloire, 11 décembre 2026).
            router.openWithSpotlight(book: tab.bookId, chapter: tab.chapterId, verse: tab.verse)
        case .new:
            // Un onglet neuf part du sommaire : le prochain passage ouvert
            // le remplit (voir `Router.opensInNewTab`).
            router.opensInNewTab = true
            router.biblePath = []
            router.tab = .bible
        }
    }

    @ViewBuilder
    private var openingSurface: some View {
        if let opening, let from = cardFrames[opening.card] {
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

    /// Le groupe principal porte un nom traduit ; les autres, celui qu'on leur
    /// a donné.
    static func title(of group: ReadingTabGroup) -> String {
        group.isMain ? String(localized: "Récents") : group.name
    }
}

/// Une carte : le livre comme dans la recherche, l'adresse, et le début du
/// verset où l'on en est — de quoi reconnaître un passage sans l'ouvrir.
private struct TabCard: View {
    let tab: ReadingTab
    let isActive: Bool
    let open: () -> Void
    let close: () -> Void

    @Environment(ReadingModel.self) private var model
    @Environment(\.ontTheme) private var theme
    private var spacing = ONTSpacing()

    /// Une carte ne descend pas sous cette largeur : la grille en range autant
    /// qu'il en tient — deux sur un iPhone, davantage sur un iPad.
    static let minimumWidth: CGFloat = 150
    /// Assez haut pour le nom, la ref et cinq lignes d'extrait, et qui suit
    /// Dynamic Type comme le texte qu'il porte.
    @ScaledMetric(relativeTo: .footnote) private var minimumHeight: CGFloat = 170
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Le déplacement du doigt vers la gauche, pendant un glissement.
    @State private var swipe: CGFloat = 0
    @State private var width: CGFloat = 0

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: spacing.s) {
                if let book = model.outline(tab.bookId) {
                    ONTBookName(ont: book.title, french: book.french, gloss: book.glose, style: .label) {
                        Text(locator)
                            .font(ONTUI.etiquette)
                            .monospacedDigit()
                            .foregroundStyle(ONTColors.accent(theme.mode))
                    }
                } else {
                    Text(tab.bookId).font(ONTUI.body)
                }
                Text(excerpt)
                    .font(ONTUI.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(5)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(spacing.m)
            // La croix de fermeture flotte dans le coin : le texte lui laisse sa place.
            .padding(.trailing, spacing.l)
            .frame(maxWidth: .infinity, minHeight: minimumHeight, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: ONTRadius.card, style: .continuous).fill(theme.surface))
            .overlay {
                // L'onglet que montre la Bible porte un liseré doré.
                RoundedRectangle(cornerRadius: ONTRadius.card, style: .continuous)
                    .strokeBorder(isActive ? ONTColors.accent(theme.mode) : .clear, lineWidth: 2)
            }
            .contentShape(.rect(cornerRadius: ONTRadius.card))
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            Button(action: close) {
                Image(systemName: "xmark.circle.fill")
                    .font(ONTUI.body)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.secondary)
                    .padding(spacing.xs + 2)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Fermer l'onglet"))
        }
        .accessibilityElement(children: .contain)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .offset(x: swipe)
        .opacity(width > 0 ? 1 - min(-swipe / width, 1) * 0.6 : 1)
        #if os(iOS)
            .gesture(
                LeftSwipe(
                    onChange: { swipe = min($0, 0) },
                    onEnd: { translation, velocity in
                        let closes = -translation > width * 0.35 || velocity < -600
                        guard closes else {
                            withAnimation(ONTMouvement.ressort) { swipe = 0 }
                            return
                        }
                        guard !reduceMotion else { return close() }
                        withAnimation(.easeOut(duration: 0.18)) { swipe = -width * 1.2 }
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(180))
                            close()
                        }
                    },
                    onCancel: { withAnimation(ONTMouvement.ressort) { swipe = 0 } }))
        #endif
    }

    private var locator: String {
        let unit = tab.chapterId.replacingOccurrences(of: "\(tab.bookId)-", with: "")
        return tab.verse.map { ReferenceStyle.chapterVerse(unit, "\($0)") } ?? unit
    }

    private var excerpt: String {
        guard let chapter = model.chapter(book: tab.bookId, id: tab.chapterId) else { return "" }
        let verse = chapter.verses.first { $0.n == tab.verse } ?? chapter.verses.first
        return verse?.nodes.plainText() ?? chapter.title
    }
}

/// La liste des groupes — choisir, supprimer. Le groupe principal ne se
/// supprime pas.
private struct GroupsList: View {
    @Environment(RecentsModel.self) private var recents
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(recents.tabs.groups) { group in
                    Button {
                        recents.select(group: group.id)
                        dismiss()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(RecentsTab.title(of: group)).font(ONTUI.body)
                                Text(verbatim: "\(group.tabs.count)")
                                    .font(ONTUI.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .accessibilityHidden(true)
                            }
                            Spacer()
                            if group.id == recents.current.id {
                                Image(systemName: "checkmark").foregroundStyle(.tint)
                            }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .deleteDisabled(group.isMain)
                }
                .onDelete { offsets in
                    for i in offsets { recents.delete(group: recents.tabs.groups[i].id) }
                }
            }
            .navigationTitle("Mes groupes")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }
}

/// La carte « + » : un onglet neuf, qui part du sommaire de la Bible.
private struct NewTabCard: View {
    let open: () -> Void
    @Environment(\.ontTheme) private var theme
    @ScaledMetric(relativeTo: .footnote) private var minimumHeight: CGFloat = 170

    var body: some View {
        Button(action: open) {
            Image(systemName: "plus")
                .font(ONTUI.title.weight(.light))
                .foregroundStyle(ONTColors.accent(theme.mode))
                .frame(maxWidth: .infinity, minHeight: minimumHeight)
                .background(
                    RoundedRectangle(cornerRadius: ONTRadius.card, style: .continuous)
                        .strokeBorder(theme.ink.opacity(0.18), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                )
                .contentShape(.rect(cornerRadius: ONTRadius.card))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Nouvel onglet"))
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
        let onChange: (CGFloat) -> Void
        let onEnd: (_ translation: CGFloat, _ velocity: CGFloat) -> Void
        let onCancel: () -> Void

        func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
            let recognizer = UIPanGestureRecognizer()
            recognizer.delegate = context.coordinator
            return recognizer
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
#endif

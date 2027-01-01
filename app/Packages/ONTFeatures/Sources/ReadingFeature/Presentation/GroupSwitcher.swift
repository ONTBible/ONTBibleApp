import ONTDesignSystem
import ONTKit
import SwiftUI

#if os(iOS)
    import UIKit
#endif

/// **La barre des groupes de Safari, au-dessus de la barre d'onglets** (#629).
///
/// Relevée image par image sur une vidéo de Gloire, le 11 décembre 2026 :
///
/// - au repos, `[+]`, une capsule de verre où le groupe courant est centré et
///   ses voisins coupés en fondu aux bords, puis `[✓]` ;
/// - dès que le doigt glisse sur la capsule, `+` et `✓` s'effacent, la capsule
///   prend toute la largeur, et une lentille de verre suit le doigt ;
/// - le groupe sous la lentille devient le courant **en direct** — la grille
///   change sous le doigt ;
/// - au lâcher, la lentille se pose sur lui et la capsule se rétracte.
struct GroupSwitcherBar<CapsuleMenu: View>: View {
    /// La page montrée : la barre la mène pendant son geste, et la suit quand
    /// le doigt glisse sur la page elle-même.
    let pager: GroupPager
    let newTab: () -> Void
    let done: () -> Void
    /// Toucher le groupe déjà choisi ouvre « Gérer les groupes », comme Safari.
    let manageGroups: () -> Void
    /// Lâchée après le dernier groupe : Récents y fait naître le suivant, ou
    /// ramène la page.
    let releasePastTheLast: () -> Void
    /// **En sélection, la barre reste, élargie** : son `+` et son `✓` partent
    /// sur les côtés, le groupe courant au centre — exactement l'état du
    /// défilement, et aux mêmes temps (vidéo de Gloire, 20 h 45, 60 i/s : le
    /// `+` y revient de 49 à 187 px en 0,6 s, la courbe du lâcher).
    let isSelecting: Bool
    /// Le menu de l'appui long, que Récents compose — en actions pour
    /// VoiceOver, et tel quel sur Mac.
    let capsuleMenu: () -> CapsuleMenu
    #if os(iOS)
        /// Le même, pour le bouton de la pastille.
        private var lensMenu: @MainActor () -> UIMenu = { UIMenu() }
    #endif

    @Environment(RecentsModel.self) private var recents
    @Environment(\.ontTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    private var spacing = ONTSpacing()

    init(
        pager: GroupPager,
        newTab: @escaping () -> Void, done: @escaping () -> Void, manageGroups: @escaping () -> Void,
        releasePastTheLast: @escaping () -> Void = {},
        isSelecting: Bool = false, @ViewBuilder capsuleMenu: @escaping () -> CapsuleMenu
    ) {
        self.pager = pager
        self.newTab = newTab
        self.done = done
        self.manageGroups = manageGroups
        self.releasePastTheLast = releasePastTheLast
        self.isSelecting = isSelecting
        self.capsuleMenu = capsuleMenu
    }

    #if os(iOS)
        func lensMenu(_ menu: @escaping @MainActor () -> UIMenu) -> Self {
            var bar = self
            bar.lensMenu = menu
            return bar
        }
    #endif

    /// Entrer en sélection ouvre la barre comme un geste ; en sortir la
    /// referme comme un lâcher — la capsule d'abord, la translation ensuite.
    private func followSelection(_ selecting: Bool) {
        if selecting { open() } else { close(after: 0) }
    }

    private func open() {
        gestureNumber += 1
        withAnimation(spring) {
            isExpanded = true
            isCentered = true
        }
    }

    /// **Trois temps, pas un** — mesurés à 60 i/s sur la vidéo de Gloire
    /// (18 h 23) : au lâcher (4,78 s) le groupe se pose au centre ; la capsule
    /// se rétracte de 5,70 à 6,30 s, le groupe toujours au centre ; puis la
    /// rangée glisse de 6,15 à 6,83 s (mi-course en 0,13 s, 90 % en 0,32 s :
    /// ressort de 0,52 s).
    ///
    /// Des changements d'état **successifs**, à échéances absolues comptées
    /// depuis le lâcher : `withAnimation(…delay:)` change l'état tout de suite
    /// et ne retarde que le dessin, et la translation se mêlait à la
    /// rétractation ; des `sleep` mis bout à bout, eux, dérivaient.
    private func close(after pause: Int = 720) {
        // En sélection, elle reste élargie : rien ne se rétracte.
        guard !isSelecting else { return }
        gestureNumber += 1
        guard isExpanded else {
            // Touchée entre deux temps : il ne reste que le dernier.
            withAnimation(reduceMotion ? nil : .spring(duration: 0.52, bounce: 0)) { isCentered = false }
            return
        }
        let number = gestureNumber
        let release = ContinuousClock.now
        Task { @MainActor in
            try? await Task.sleep(until: release + .milliseconds(reduceMotion ? 0 : pause))
            guard number == gestureNumber else { return }
            withAnimation(reduceMotion ? nil : .spring(duration: 0.53, bounce: 0)) { isExpanded = false }
            try? await Task.sleep(until: release + .milliseconds(reduceMotion ? 0 : pause + 650))
            guard number == gestureNumber else { return }
            withAnimation(reduceMotion ? nil : .spring(duration: 0.52, bounce: 0)) { isCentered = false }
        }
    }

    /// **Le geste de Safari sur la capsule**, relevé à 60 i/s : dès que le
    /// doigt glisse, la pastille gonfle sur place en lentille de verre, **qui
    /// reste au centre** ; ce sont les noms qui défilent dessous, en suivant
    /// le doigt. Un simple toucher choisit le groupe touché ; l'appui long
    /// ouvre le menu.
    /// Où était la rangée quand le doigt a commencé à glisser ; `nil` hors du
    /// glissement.
    @State private var dragStart: CGFloat?
    /// Le geste part du dernier groupe : tirer plus loin en crée un. Parti
    /// d'un autre, un grand geste s'arrête au dernier, comme avant.
    @State private var canPullPastTheLast = false
    /// Ce que la rangée dépasse, freinée, au bout des groupes.
    @State private var overscroll: CGFloat = 0
    /// Vrai tant que le doigt est posé ; revient à faux même quand le système
    /// annule le geste.
    @GestureState private var isTouching = false
    /// Le doigt posé, su **un dixième de seconde avant** `isTouching` : ce qui
    /// se voit part d'ici, ce qui agit part du geste.
    @State private var isFingerDown = false
    /// **Un toucher bref se voit en entier** : le doigt parti, la pastille
    /// finit de gonfler avant de se rétracter (Gloire, 1/01/27). Chaque
    /// contact prend un numéro ; un autre doigt annule la rétractation.
    @State private var isDeflating = false
    /// Le doigt tient en place depuis assez longtemps pour vouloir le menu.
    @State private var isHoldConfirmed = false
    @State private var touchNumber = 0
    @State private var inflatedAt = ContinuousClock.now
    /// **Deux temps, dans l'ordre de Safari** (60 i/s) : la pastille gonfle
    /// d'abord en lentille, puis la capsule s'élargit ; au lâcher, la lentille
    /// se dégonfle, puis la capsule se rétracte.
    @State private var isLensShown = false
    /// Le doigt encore posé a ouvert le menu.
    @State private var isMenuOpened = false
    #if os(iOS)
        @State private var menuPresenter = LensMenu.Presenter()
    #endif
    private static var menuAnchorHeight: CGFloat { 12 }
    @State private var isExpanded = false
    /// **La capsule reste large ~1 s après le lâcher**, mesuré sur les trois
    /// gestes de la vidéo de Safari (0,7 à 1,3 s) ; un nouveau geste pendant
    /// ce temps la garde ouverte. Chaque geste prend un numéro : la
    /// rétractation attendue n'a lieu que si aucun autre n'a commencé.
    @State private var gestureNumber = 0
    /// **Le groupe tenu au centre**, pendant un geste et un moment après ; au
    /// repos, la rangée se cale contre ses bords.
    @State private var isCentered = false
    /// La largeur de toute la barre, boutons compris : de quoi borner la
    /// capsule au repos et élargie.
    @State private var barWidth: CGFloat = 0
    /// Où tombe son milieu à l'écran, pour lire un toucher.
    @State private var barMiddle: CGFloat = 0
    /// **La taille du verre**, distincte du grossissement des noms : au
    /// lâcher, chez Safari, le verre passe 6 % sous sa taille de repos et
    /// revient (369 → 211 → 225 px en 0,43 s, vidéo de 18 h 40), alors que les
    /// noms se rétractent d'un trait.
    @State private var glassLift: CGFloat = 1
    /// Le doigt, depuis le milieu de la barre et dans le sens de la lecture.
    @State private var touchPoint: CGFloat = 0
    /// **La pastille s'étire comme une goutte** vers où va le doigt, de −1 à
    /// 1, et reprend sa forme dès qu'il s'arrête (Gloire, 1/01/27 : « une
    /// interface organique »).
    @State private var stretch: CGFloat = 0
    @State private var stretchRelease: Task<Void, Never>?

    /// **×1,14** : la pastille et le nom qu'elle porte grossissent ensemble
    /// au départ du geste — mesuré sur Safari, la pastille passe de 370 à
    /// 420 px et « Bokutachi » de 285 à 325 px, en 0,13 s.
    private static var lift: CGFloat { GroupSwitcherMetrics.lift }
    private static var minimumLensWidth: CGFloat { GroupSwitcherMetrics.minimumLensWidth }
    private var lift: CGFloat { isLensShown ? Self.lift : 1 }
    /// **La largeur de chaque libellé — et rien d'autre.** Mesurer leur
    /// position bouclait : la position réécrivait un état, qui redessinait la
    /// rangée, qui se remesurait ; l'app se figeait au lancement, et iOS la
    /// tuait (Gloire, 11 décembre 2026). Une largeur ne dépend que du texte ;
    /// les centres se calculent.
    @State private var widths: [UUID: CGFloat] = [:]
    /// **46 pt, fixes — la barre de Safari**, mesurée sur la capture de
    /// Gloire : 137 px à l'échelle 3. Elle ne grandit pas avec la taille du
    /// texte ; ses libellés, si. À 48 pt suivant Dynamic Type, la nôtre
    /// montait à 55 (« ma barre est grande en hauteur », 11/12/26).
    private let height: CGFloat = Self.barHeight
    static var barHeight: CGFloat { GroupSwitcherMetrics.barHeight }

    /// Le doigt glisse : la capsule s'élargit et chasse `+` et `✓`.
    private var isScrubbing: Bool { isExpanded }

    private let buttonDiameter: CGFloat = Self.buttonDiameter
    /// 140 px à l'échelle 3 sur la capture de Safari : un peu plus que la
    /// capsule, qu'ils encadrent.
    static var buttonDiameter: CGFloat { GroupSwitcherMetrics.buttonDiameter }  // 146 px chez Safari, au repos

    /// Le ressort de la barre — l'élargissement, la lentille, le retour.
    private var spring: Animation? { reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.18) }

    /// **Les boutons sortent tout à fait de l'écran** : chez Safari, le
    /// centre du `+` part à −21 pt (ajusté sur sa trajectoire de retour, vidéo
    /// de 18 h 23), à quelques points près ; on le pousse à −27 pt pour que ni
    /// le bord ni l'ombre du verre ne dépassent. Avant, ils ne reculaient que
    /// de 73 pt et restaient à moitié visibles.
    private var hiddenButtonShift: CGFloat { barInset + Self.buttonDiameter / 2 + 27 }
    private var barInset: CGFloat { spacing.xxl + spacing.xs }

    var body: some View {
        // **La capsule recouvre les boutons en s'élargissant**, et ils glissent
        // hors de l'écran par les bords — ni fondu, ni rétrécissement : c'est
        // ce que montrent les images de Safari. Au retour, ils rentrent par
        // les mêmes bords.
        ZStack {
            HStack {
                RoundGlassButton(systemImage: "plus", label: Text("Nouvelle lecture"), action: newTab)
                    // Dans la cascade d'apparition de Récents : `+`, la
                    // capsule, puis `✓`.
                    .ontApparition(0)
                    .offset(x: isScrubbing ? -hiddenButtonShift : 0)
                Spacer(minLength: 0)
                RoundGlassButton(
                    systemImage: "checkmark", label: Text("Terminé"), isProminent: true, action: done
                )
                .ontApparition(2)
                .offset(x: isScrubbing ? hiddenButtonShift : 0)
            }
            capsule
                // **La capsule épouse ce qu'elle montre**, comme Safari : sur
                // les premiers groupes elle finit juste après la pastille, et la
                // navigation rétrécit ; élargie pendant le geste, elle garde
                // 40 pt du bord (40,7 mesurés).
                .frame(width: barWidth > 0 ? capsuleWidth : nil)
                .ontApparition(1)
                .zIndex(1)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { barWidth = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midX } action: { barMiddle = $0 }
        // **36 pt du bord**, comme Safari (le `+` y est centré à 60 pt) :
        // à 16, la barre était plus large que la sienne.
        .padding(.horizontal, barInset)
        // Un peu au-dessus de la barre d'onglets : à 8 pt, elle la touchait
        // presque (« monte un peu cette ligne », Gloire, 11/12/26).
        .padding(.bottom, spacing.l)
        // Pas d'animation implicite ici : elle écrasait les deux temps
        // explicites, mesurés sur Safari — le retour durait 0,2 s au lieu de 0,6.
        .sensoryFeedback(.selection, trigger: pager.nearest) { _, _ in dragStart != nil || pager.isSwipingPage }
        .onChange(of: pager.isSwipingPage) { _, isSwiping in if isSwiping { open() } else { close() } }
    }

    // MARK: - La capsule

    /// Le fondu des bords, en part de la largeur. Au repos il est court : un
    /// fondu de 12 % noyait tout ce qu'on voit d'un voisin (#1096).
    private func edgeFade(in width: CGFloat) -> CGFloat {
        guard !isScrubbing, width > 0 else { return 0.12 }
        return min(0.12, GroupRowLayout.restingFade / width)
    }

    /// **L'appui long** : un demi-seconde sans glisser, et le menu sort de la
    /// pastille, qui se dégonfle (0,55 s chez Safari).
    private func waitForLongPress() {
        #if os(iOS)
            let number = gestureNumber
            var isHeld: Bool { isFingerDown && isLensShown && dragStart == nil && number == gestureNumber }
            menuPresenter.prepareFeedback()
            Task { @MainActor in
                // Assez pour ne pas vibrer à chaque toucher, assez peu pour
                // répondre aussitôt à qui maintient (Gloire, 1/01/27).
                try? await Task.sleep(for: .milliseconds(120))
                guard isHeld else { LensTrace.note("no hold: down=\(isFingerDown) lens=\(isLensShown) drag=\(dragStart != nil) same=\(number == gestureNumber)"); return }
                isHoldConfirmed = true
                menuPresenter.confirmHold()
                // Elle continue de se remplir jusqu'au menu : tant que le
                // doigt tient, quelque chose avance.
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.42)) {
                    glassLift = GroupSwitcherMetrics.fullestLift
                }
                try? await Task.sleep(for: .milliseconds(380))
                guard isHeld else { LensTrace.note("no menu: down=\(isFingerDown) lens=\(isLensShown) drag=\(dragStart != nil) same=\(number == gestureNumber)"); return }
                isMenuOpened = true
                menuPresenter.present()
                settle(on: pager.heading)
            }
        #endif
    }

    /// Rend la barre à son repos, quel que soit le geste resté en suspens.
    ///
    /// Sans cela, une position tenue sous le doigt survivait à la liste qui
    /// l'avait vue naître : après un groupe créé ou supprimé, la pastille se
    /// dessinait sur le `+` ou sur le `✓` (#1095).
    private func settle(on rank: Int) {
        gestureNumber += 1
        touchNumber += 1
        isDeflating = false
        pager.settle(on: rank)
        withAnimation(spring) {
            dragStart = nil
            overscroll = 0
            isLensShown = false
            isExpanded = isSelecting
            isCentered = isSelecting
        }
        relax()
        withAnimation(glassRebound) { glassLift = 1 }
    }

    /// Le verre qui se dégonfle : 0,24 s jusqu'au creux, sous sa taille de
    /// repos, posé à 0,43 s.
    private var glassRebound: Animation? { reduceMotion ? nil : .spring(duration: 0.5, bounce: 0.41) }

    /// **Le doigt se pose : la lentille gonfle** — chez Safari, avant tout
    /// défilement. Un simple toucher la fait gonfler puis dégonfler : c'est le
    /// rebond de la pastille.
    private func inflate() {
        gestureNumber += 1
        touchNumber += 1
        isDeflating = false
        inflatedAt = .now
        // La page encore en route s'arrête sous le doigt.
        pager.hold()
        withAnimation(reduceMotion ? nil : .spring(duration: 0.13, bounce: 0)) { isLensShown = true }
        withAnimation(reduceMotion ? nil : .spring(duration: 0.22, bounce: 0.45)) {
            glassLift = GroupSwitcherMetrics.contactLift
        }
    }

    /// **Un toucher bref** : elle gonfle jusqu'au bout, se rétracte sous sa
    /// taille, puis revient. Rien de tel après un glissement, où l'élan dit
    /// déjà que le geste est compris.
    private func deflateAfterTap() {
        let number = touchNumber
        isDeflating = true
        Task { @MainActor in
            try? await Task.sleep(until: inflatedAt + .milliseconds(reduceMotion ? 0 : 190))
            guard number == touchNumber else { return }
            isDeflating = false
            withAnimation(reduceMotion ? nil : .spring(duration: 0.2, bounce: 0)) { isLensShown = false }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.15)) {
                glassLift = GroupSwitcherMetrics.shrunkLift
            }
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 140))
            guard number == touchNumber else { return }
            withAnimation(reduceMotion ? nil : .spring(duration: 0.42, bounce: 0.55)) { glassLift = 1 }
        }
    }

    private func fingerMoved(isDown: Bool, to location: CGPoint) {
        LensTrace.note("finger \(isDown ? "down" : "up") touching=\(isTouching) menu=\(isMenuOpened) lens=\(isLensShown) drag=\(dragStart != nil)")
        isFingerDown = isDown
        guard isDown else {
            // Un toucher que le système a pris pour lui n'arrive jamais au
            // geste : sans cela, la pastille resterait gonflée.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(250))
                guard !isFingerDown, !isTouching, isLensShown else { return }
                settle(on: pager.heading)
            }
            return
        }
        touchPoint = readingDirection * (location.x - barMiddle)
        // **Un doigt neuf repart de zéro.** Le système annonce parfois la fin
        // d'un geste en retard, au toucher suivant : la barre se croyait encore
        // sous son menu, et un appui long sur deux ne comptait pas.
        isMenuOpened = false
        isHoldConfirmed = false
        dragStart = nil
        inflate()
        waitForLongPress()
    }

    private func follow(_ value: DragGesture.Value) {
        touchPoint = readingDirection * (value.location.x - barMiddle)
        guard !reduceMotion, dragStart != nil else { return }
        let pace = readingDirection * value.velocity.width / GroupSwitcherMetrics.fullStretchVelocity
        withAnimation(.interactiveSpring(duration: 0.16)) { stretch = min(max(pace, -1), 1) }
        stretchRelease?.cancel()
        // Un doigt arrêté n'envoie plus rien : sans cette attente, la goutte
        // resterait étirée.
        stretchRelease = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(60))
            guard !Task.isCancelled else { return }
            relax()
        }
    }

    private func relax() {
        stretchRelease?.cancel()
        guard stretch != 0 else { return }
        withAnimation(.spring(duration: 0.45, bounce: 0.5)) { stretch = 0 }
    }

    /// Ce dont la pastille penche vers le doigt.
    private var lean: CGFloat { stretch * GroupSwitcherMetrics.farthestLean }

    private var currentRank: Int {
        recents.tabs.groups.firstIndex { $0.id == recents.current.id } ?? 0
    }

    /// Du milieu de la barre au milieu de la pastille.
    private func lensOffset(in width: CGFloat) -> CGFloat {
        isCentered ? 0 : interpolated { $0.restingOffset(in: width) } - (width / 2 - rowCenter(at: pager.position))
    }

    private var capsule: some View {
        // **La capsule est une fenêtre, et rien n'est accroché à ses bords** :
        // la rangée tient sur toute la barre, centrée comme elle. Posés depuis
        // le bord, les noms sautaient de 40 pt quand le doigt reprenait la
        // barre en pleine fermeture (film du 1/01/27).
        let width = barWidth > 0 ? capsuleWidth : 0
        return Color.clear.overlay {
            // **Tout découle de la position de la page** : les noms, la
            // pastille et la page avancent du même pas, qu'on les mène de la
            // barre ou de la page, sous le doigt comme dans l'élan (#1305).
            let center = rowCenter(at: pager.position)
            let held = -center
            // À part, pour s'animer seul quand la rangée se centre ou se cale.
            let rest = lensOffset(in: width)
            // **La lentille prend la largeur du nom qui est dessous**, et en
            // change quand il change — d'un ressort qui rebondit, pas en
            // continu avec le doigt (vidéo de 18 h 58).
            let lensLabelWidth = pager.nearest < names.count ? names[pager.nearest] : Self.newGroupLens
            row(measured: true, held: held)
                .frame(width: barWidth, height: height)
                // **Placée comme sa copie dans la loupe**, en un seul bloc :
                // sans quoi elle saute à sa place pendant que la copie y
                // glisse, et le nom se voit en double au bord.
                .geometryGroup()
                .modifier(AnimatedShift(x: rest))
            // Les voisins coupés en fondu aux bords, comme Safari.
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: edgeFade(in: width)),
                        .init(color: .black, location: 1 - edgeFade(in: width)),
                        .init(color: .clear, location: 1),
                    ], startPoint: .leading, endPoint: .trailing
                )
                // **La pastille est une loupe** : elle seule montre ce qu'elle
                // recouvre, grossi. Autour, rien ne change de taille (Safari,
                // vidéo de Gloire du 1/01/27, 19 h 37).
                .overlay {
                    lensShape(selectedWidth: lensLabelWidth)
                        .modifier(LensPlace(rest: rest, lean: lean))
                        .blendMode(.destinationOut)
                }
                .compositingGroup()
                .frame(width: width)
            )
            // **La lentille, fixe au centre**, hors du masque : un peu plus
            // haute que la capsule, du verre, et dessus la rangée elle-même,
            // grossie et découpée à sa forme — elle grossit ce qui passe.
            .overlay {
                // **Toujours là, gonflée ou dégonflée** : une vue retirée se
                // fige dans son dernier état pendant sa sortie, et la copie des
                // noms restait en arrière de la rangée — les noms se doublaient.
                lens(held: held, rest: rest, selectedWidth: lensLabelWidth)
                    .allowsHitTesting(false)
            }
            // Le doigt ne la prend que sur elle-même : au-delà, `+` et `✓`.
            .frame(width: width, height: height)
            .contentShape(Capsule())
            // **En sélection aussi, on change de groupe** : la sélection
            // couvre plusieurs groupes et survit au passage de l'un à
            // l'autre, comme chez Safari (Gloire, 15/12/26).
            .gesture(gestures(rowMiddle: held + overscroll + rest))
            #if os(iOS)
                .gesture(ONTTouchDown { fingerMoved(isDown: $0, to: $1) })
            #endif
            // Un geste annulé par le système n'appelle jamais `onEnded`.
            .onChange(of: isTouching) { _, touching in
                // Une fin annoncée en retard ne défait pas le toucher en cours.
                guard !touching, !isFingerDown else { return }
                isMenuOpened = false
                Task { @MainActor in if isLensShown, !isDeflating { settle(on: pager.heading) } }
            }
            .onChange(of: recents.tabs.groups.map(\.id)) { settle(on: currentRank) }
            #if os(macOS)
                .contextMenu { capsuleMenu() }
            #endif
            .onAppear { if isSelecting { isExpanded = true; isCentered = true } }
            .onChange(of: isSelecting) { _, selecting in followSelection(selecting) }
        }
        .frame(height: height)
        .background {
            TouchGlow(x: touchPoint, isLit: (isTouching || isFingerDown || isDeflating) && !isMenuOpened)
                .frame(width: width, height: height)
                .clipShape(Capsule())
        }
        .modifier(GlassShape(shape: Capsule(), isInteractive: false))
        #if os(iOS)
            .overlay(alignment: .top) {
                // Au-dessus de la barre : le menu s'aligne sur le bas de son
                // bouton, et la couvrirait.
                LensMenu(presenter: menuPresenter, menu: lensMenu)
                    .frame(width: (names.indices.contains(currentRank) ? names[currentRank] : 0) + spacing.xl,
                        height: Self.menuAnchorHeight)
                    .offset(x: lensOffset(in: width), y: -Self.menuAnchorHeight - 8)
                    .allowsHitTesting(false)
            }
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Groupes"))
        .accessibilityIdentifier("group-switcher")
        .accessibilityValue(Text(RecentsTab.title(of: recents.current)))
        .accessibilityAdjustableAction { direction in
            step(direction == .increment ? 1 : -1)
        }
        .accessibilityActions { capsuleMenu() }
    }

    /// **Ce qui passe sous la lentille devient blanc**, même un nom à moitié
    /// dessous : seule sa part sous le verre s'éclaire, pendant tout le
    /// défilement, le doigt encore posé (vidéo de 18 h 58). Hors de la
    /// lentille, du gris. Au repos comme pendant la pause, le nom choisi est
    /// à 80 % du blanc — chez Safari, 134 au repos contre 154 sous la lentille
    /// et 92 pour ses voisins.
    private func labelStyle(isCurrent: Bool, isInLens: Bool) -> AnyShapeStyle {
        guard isInLens else { return AnyShapeStyle(.secondary) }
        return isLensShown || !isCurrent ? AnyShapeStyle(.primary) : AnyShapeStyle(.primary.opacity(0.8))
    }

    /// La rangée, placée depuis le milieu de la barre.
    private func row(measured: Bool, held: CGFloat) -> some View {
        labels(measured: measured)
            .fixedSize()
            .frame(width: 0, alignment: .leading)
            .offset(x: held)
            .modifier(AnimatedShift(x: overscroll))
    }

    /// La rangée des noms. Seule la rangée de fond mesure ses largeurs ; la
    /// copie grossie de la lentille ne fait que la redessiner.
    private func labels(measured: Bool) -> some View {
        HStack(spacing: layout.gap) {
            ForEach(Array(recents.tabs.groups.enumerated()), id: \.element.id) { rank, group in
                let isCurrent = rank == pager.nearest
                let isTooLong = (widths[group.id] ?? 0) > layout.longestName
                let name = Text(RecentsTab.title(of: group))
                    .font(ONTUI.barreDeGroupes)
                    .lineLimit(1)
                name
                    .foregroundStyle(labelStyle(isCurrent: isCurrent, isInLens: !measured))
                    .opacity(!measured && pager.isAttracted ? 0 : 1)
                    .fixedSize(horizontal: !isTooLong, vertical: true)
                    .frame(width: isTooLong ? layout.longestName : nil)
                    // **La largeur entière du nom, jamais celle du nom coupé** :
                    // mesurée sur ce qui s'affiche, elle passerait sous le
                    // plafond, rendrait le nom entier, et ainsi de suite.
                    .background {
                        if measured {
                            name.fixedSize().hidden()
                                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                                    guard widths[group.id] != width else { return }
                                    widths[group.id] = width
                                }
                        }
                    }
            }
            // **Le groupe à venir** : un « + » qui paraît quand on tire après
            // le dernier.
            Image(systemName: "plus")
                .font(ONTUI.barreDeGroupes)
                .foregroundStyle(labelStyle(isCurrent: pager.nearest == recents.tabs.groups.count, isInLens: !measured))
                .frame(width: Self.newGroupWidth)
                .offset(x: newGroupDistance - newGroupSlot)
                .opacity(min(1, pager.pull * 3))
                .accessibilityHidden(true)
        }
        .padding(.horizontal, spacing.l)
    }

    private static var newGroupWidth: CGFloat { GroupSwitcherMetrics.newGroupWidth }
    private static var newGroupLens: CGFloat { GroupSwitcherMetrics.newGroupLens }

    /// Du milieu du dernier nom à la place du « + » dans la rangée.
    private var newGroupSlot: CGFloat {
        (layout.nameWidths.last ?? 0) / 2 + layout.gap + Self.newGroupWidth / 2
    }

    /// Ce que la rangée parcourt du dernier nom au « + » : **plus le nom est
    /// long, plus il faut tirer**, pour qu'il sorte en entier de la pastille.
    private var newGroupSpan: CGFloat {
        max(newGroupSlot, (layout.nameWidths.last ?? 0) / 2 + GroupSwitcherMetrics.newGroupReach)
    }

    /// **Le « + » attend au bout de la capsule et traîne derrière le doigt**,
    /// où que finisse le nom ; passé le cran, il rejoint sa place sous la
    /// lentille de lui-même, puis suit le doigt (Safari, 60 i/s, vidéos de
    /// Gloire du 1/01/27).
    private var newGroupDistance: CGFloat {
        let farthest = capsuleWidth / 2 - Self.newGroupWidth
        let waiting = min(GroupSwitcherMetrics.newGroupWait, farthest) - 40 * pager.pull
        let trailing = newGroupSpan * pager.pull + waiting
        return trailing + (newGroupSpan - trailing) * pager.attraction
    }

    /// **Un seul verre, de la pastille à la lentille.** Au repos, il est la
    /// pastille du groupe courant, transparente comme chez Safari ; sous le
    /// doigt, il gonfle et devient la lentille, fixe au centre ; au lâcher, il
    /// se dégonfle en rebondissant. Deux objets en fondu l'un dans l'autre —
    /// une pastille teintée, une lentille de verre — faisaient un cran.
    private func lens(held: CGFloat, rest: CGFloat, selectedWidth: CGFloat) -> some View {
        // **La lentille ne descend pas sous 112 pt** : chez Safari, elle fait
        // 335 px sur « 2 Tabs » et 418 px sur « Bokutachi » (×1,14 la
        // pastille) — vidéo de 18 h 58, le doigt immobile sur chacun. D'où,
        // sur un nom court, un grand dégonflement et un rebond bien visible.
        // Autour du « + », 87 pt, sans plancher.
        ZStack {
            Color.clear
                .modifier(LensGlass(size: glassSize(selectedWidth: selectedWidth)))
                .animation(lensResize, value: pager.nearest)
            // La rangée, grossie, nette par dessus le verre et découpée à sa
            // forme. Elle ne penche pas avec lui : on l'en retranche.
            row(measured: false, held: held)
                .frame(width: barWidth, height: height)
                .scaleEffect(lift, anchor: .center)
                .modifier(AnimatedShift(x: -lean))
                .mask(lensShape(selectedWidth: selectedWidth))
        }
        .frame(width: barWidth, height: height)
        // **Le verre et sa découpe se déplacent ensemble** : chacun de son
        // côté, la découpe traînait, et le début du nom se rognait.
        .modifier(LensPlace(rest: rest, lean: lean))
    }

    private func glassSize(selectedWidth: CGFloat) -> CGSize {
        let restWidth = selectedWidth + spacing.xl
        let minimum = pager.isAttracted ? 0 : Self.minimumLensWidth
        let lensWidth = max(restWidth * Self.lift, minimum)
        let inflation = (glassLift - 1) / (Self.lift - 1)
        // Étirée, elle s'affine : la goutte garde son volume.
        return CGSize(
            width: (restWidth + (lensWidth - restWidth) * inflation) * (1 + 0.12 * abs(stretch)),
            height: (height - 7) * glassLift * (1 - 0.1 * abs(stretch)))
    }

    private func lensShape(selectedWidth: CGFloat) -> some View {
        let size = glassSize(selectedWidth: selectedWidth)
        return Capsule()
            .frame(width: size.width, height: size.height)
            .animation(lensResize, value: pager.nearest)
    }

    /// La rangée telle qu'elle se cale au repos sur ce groupe.
    private func layout(selected: Int) -> GroupRowLayout {
        GroupRowLayout(
            nameWidths: recents.tabs.groups.map { widths[$0.id] ?? 0 },
            selected: selected,
            margin: spacing.l, idealGap: spacing.xxl, pillOverhang: spacing.xl / 2,
            // Entre les deux boutons.
            maxWidth: max(0, barWidth - 2 * (buttonDiameter + spacing.s)),
            minWidth: height * 2)
    }

    private var layout: GroupRowLayout { layout(selected: currentRank) }
    private var names: [CGFloat] { layout.nameWidths }

    /// Une mesure de la rangée au repos, entre les deux groupes que la page
    /// montre.
    private func interpolated(_ measure: (GroupRowLayout) -> CGFloat) -> CGFloat {
        let last = Double(recents.tabs.groups.count - 1)
        let position = min(max(pager.position, 0), last)
        let before = position.rounded(.down)
        let from = measure(layout(selected: Int(before)))
        guard position > before else { return from }
        return from + (measure(layout(selected: Int(before) + 1)) - from) * (position - before)
    }

    /// Les milieux des noms, et du « + » qui les suit.
    private var stops: [CGFloat] {
        let layout = layout
        return layout.centers + [(layout.centers.last ?? 0) + newGroupSpan]
    }

    /// Le point de la rangée qui répond à cette position de la page.
    private func rowCenter(at position: Double) -> CGFloat {
        let stops = stops
        let bounded = min(max(position, 0), Double(stops.count - 1))
        let i = min(Int(bounded), stops.count - 2)
        guard i >= 0 else { return stops.first ?? 0 }
        return stops[i] + (stops[i + 1] - stops[i]) * (bounded - Double(i))
    }

    private var capsuleWidth: CGFloat {
        isScrubbing ? max(0, barWidth - 2 * spacing.xs) : interpolated(\.capsuleWidth)
    }

    /// **Le ressort du verre quand le nom dessous change** : chez Safari,
    /// 392 → 292 → 305 px puis 301 → 401 → 391 px — l'extrême à 0,2 s, posé à
    /// 0,4 s, ~12 % de dépassement (vidéo de 18 h 58, 60 i/s).
    private var lensResize: Animation? { reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.4) }

    // MARK: - Le glissement

    /// La rangée compte depuis son début, à droite en hébreu ; le doigt, lui,
    /// se mesure toujours depuis la gauche de l'écran.
    private var readingDirection: CGFloat { layoutDirection == .rightToLeft ? -1 : 1 }

    private func gestures(rowMiddle: CGFloat) -> some Gesture {
        // **Mesuré dans l'espace de l'écran.** La capsule s'élargit vers la
        // gauche pendant le geste : lu dans son propre repère, le doigt
        // semblait avancer de toute cette marge, et la sélection partait à
        // l'opposé — relevé sur le film d'ONT TEST.
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($isTouching) { _, touching, _ in touching = true }
            .onChanged { value in
                guard !isMenuOpened else { return }
                follow(value)
                if !isLensShown && dragStart == nil { inflate() }
                if dragStart == nil {
                    // **Le doigt bouge : la capsule s'élargit.** Avant, rien
                    // d'autre : l'appui long garde son menu.
                    // Un doigt qui maintient tremble : on lui laisse les 10 pt
                    // que le système laisse à ses appuis longs.
                    guard abs(value.translation.width) > (isHoldConfirmed ? 10 : 4) else { return }
                    dragStart = rowCenter(at: pager.position)
                    withAnimation(spring) { glassLift = Self.lift }
                    canPullPastTheLast = !isSelecting && pager.heading == recents.tabs.groups.count - 1
                    open()
                }
                guard let dragStart else { return }
                // **La rangée suit le doigt**, comme chez Safari : doigt vers
                // la droite, elle part à droite et le groupe de gauche vient au
                // centre.
                // **Exactement sous le doigt** : la loupe grossit ×1,14, donc un
                // déplacement s'y voit ×1,14. On le divise d'autant — sinon elle allait plus vite que le doigt
                // (« trop rapide, il faut qu'il suive exactement le doigt »).
                let wanted = dragStart - readingDirection * value.translation.width / Self.lift
                let lastGroup = groupStops.last ?? 0
                if canPullPastTheLast, wanted > lastGroup {
                    let reached = min(wanted, stops.last ?? lastGroup)
                    overscroll = (reached - wanted) * 0.3
                    pager.move(to: position(ofRowPoint: reached))
                    return
                }
                let reached = min(max(wanted, groupStops.first ?? 0), lastGroup)
                // **L'élastique des bords** : au-delà, 30 % seulement.
                overscroll = (reached - wanted) * 0.3
                pager.move(to: position(ofRowPoint: reached))
            }
            .onEnded { value in
                // Le doigt qui a ouvert le menu se lève : ce n'est pas un
                // toucher.
                guard !isMenuOpened else { return }
                if dragStart != nil, pager.position > Double(recents.tabs.groups.count - 1) {
                    releasePastTheLast()
                } else if let dragStart {
                    // L'élan continue, puis se cale sur un nom — tenu au
                    // centre, sous la lentille.
                    let landing = nearestGroup(
                        to: dragStart - readingDirection * value.predictedEndTranslation.width / Self.lift)
                    pager.settle(
                        on: landing, velocity: pageVelocity(ofRow: -readingDirection * value.velocity.width / Self.lift))
                } else {
                    // Un toucher : le groupe touché, ou, si c'est déjà le
                    // courant, l'écran qui gère les groupes, comme Safari.
                    let touched = nearestGroup(to: readingDirection * (value.location.x - barMiddle) - rowMiddle)
                    // **En 0,32 s, sans dépassement** — mesuré chez Safari
                    // (1,20 → 1,52 s).
                    let isAlreadyThere = pager.landed == touched && pager.heading == touched
                    pager.settle(on: touched, duration: 0.32)
                    if isAlreadyThere { manageGroups() }
                }
                // **Le doigt se lève : la lentille se dégonfle.**
                if dragStart == nil {
                    deflateAfterTap()
                } else {
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.2, bounce: 0)) {
                        isLensShown = false
                    }
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0)) {
                        dragStart = nil
                        overscroll = 0
                    }
                    // **Le verre, lui, rebondit.** Lancé en dernier : sa
                    // largeur dépend aussi du nom sous la lentille, et c'est la
                    // dernière transaction qui anime un attribut — avant, le
                    // ressort sans rebond du défilement écrasait celui-ci.
                    withAnimation(glassRebound) { glassLift = 1 }
                }
                relax()
                close()
            }
    }

    /// Les milieux des noms, sans le « + » : l'élan ne s'y pose jamais.
    private var groupStops: [CGFloat] { layout.centers }

    /// L'inverse de `rowCenter` : 2,4, à 40 % du chemin entre le nom 2 et le
    /// nom 3.
    private func position(ofRowPoint point: CGFloat) -> Double {
        let stops = stops
        guard stops.count > 1 else { return 0 }
        let i = min(stops.lastIndex { $0 <= point } ?? 0, stops.count - 2)
        let span = stops[i + 1] - stops[i]
        return Double(i) + Double(span > 0 ? (point - stops[i]) / span : 0)
    }

    /// La vitesse du doigt sur les noms, comptée en pages.
    private func pageVelocity(ofRow velocity: CGFloat) -> Double {
        let stops = groupStops
        guard stops.count > 1 else { return 0 }
        let i = min(max(Int(pager.position), 0), stops.count - 2)
        let span = stops[i + 1] - stops[i]
        // Un nom court vaut une page entière : un lancer y ferait des bonds.
        return span > 0 ? min(max(Double(velocity / span), -6), 6) : 0
    }

    private func nearestGroup(to point: CGFloat) -> Int {
        groupStops.enumerated().min { abs($0.element - point) < abs($1.element - point) }?.offset ?? 0
    }

    private func step(_ delta: Int) {
        let groups = recents.tabs.groups
        guard let i = groups.firstIndex(where: { $0.id == recents.current.id }) else { return }
        let next = min(max(i + delta, 0), groups.count - 1)
        recents.select(group: groups[next].id)
    }
}

/// Un rond de verre — `+` et `✓` de la barre de Safari. Le `✓` est plein, à
/// l'accent.
struct RoundGlassButton: View {
    let systemImage: String
    let label: Text
    var isProminent = false
    let action: () -> Void

    @Environment(\.ontTheme) private var theme
    private let diameter: CGFloat = GroupSwitcherMetrics.buttonDiameter

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(ONTUI.title3.weight(.semibold))
                .foregroundStyle(isProminent ? theme.background : ONTColors.accent(theme.mode))
                .frame(width: diameter, height: diameter)
                .background {
                    if isProminent { Circle().fill(ONTColors.accent(theme.mode)) }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .modifier(GlassShape(shape: Circle(), isInteractive: true))
        .accessibilityLabel(label)
    }
}

/// Le verre du système là où il existe — iOS 26 —, sa matière avant.
struct GlassShape<S: Shape>: ViewModifier {
    let shape: S
    let isInteractive: Bool

    func body(content: Content) -> some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            content.glassEffect(isInteractive ? .regular.interactive() : .regular, in: shape)
        } else {
            content.background(.regularMaterial, in: shape)
        }
    }
}

/// **La rangée des groupes au repos** : où tombe chaque nom, et la largeur de
/// la capsule qui les montre. Que des nombres, pour s'éprouver sans écran.
struct GroupRowLayout {
    /// Ce qu'on voit d'un groupe voisin : deux ou trois lettres, comme Safari
    /// (« can · animes · eng », capture de Gloire du 30/12/26).
    static let peek: CGFloat = 26
    static let restingFade: CGFloat = 14
    /// Entre la pastille et le nom voisin, au plus serré.
    private static let tightestClearance: CGFloat = 6

    /// Les largeurs **montrées** : un nom trop long y est déjà coupé.
    let nameWidths: [CGFloat]
    let selected: Int
    let margin: CGFloat
    /// 32 pt chez Safari entre deux noms.
    let idealGap: CGFloat
    /// Ce dont la pastille dépasse le nom choisi, de chaque côté.
    let pillOverhang: CGFloat
    let maxWidth: CGFloat
    let minWidth: CGFloat
    /// **Au-delà, un nom se coupe par « … »** : sa pastille doit tenir dans la
    /// capsule, avec le bord de ses voisins de part et d'autre. Sans ce
    /// plafond, « Lectures du matin et du soir » recouvrait le `+` et le `✓`
    /// (#1095). Le nom entier est le titre de l'écran, juste au-dessus.
    let longestName: CGFloat

    init(
        nameWidths: [CGFloat], selected: Int, margin: CGFloat, idealGap: CGFloat,
        pillOverhang: CGFloat, maxWidth: CGFloat, minWidth: CGFloat
    ) {
        let beside = nameWidths.count > 1
            ? Self.peek + pillOverhang + Self.tightestClearance : max(margin, pillOverhang)
        // Avant la première mesure de la barre, rien ne se coupe.
        let longest = maxWidth > 0 ? max(0, maxWidth - 2 * beside) : .infinity
        self.longestName = longest
        self.nameWidths = nameWidths.map { min($0, longest) }
        self.selected = selected
        self.margin = margin
        self.idealGap = idealGap
        self.pillOverhang = pillOverhang
        self.maxWidth = maxWidth
        self.minWidth = minWidth
    }

    /// L'intervalle entre deux noms, resserré quand le plus long ne laisserait
    /// rien voir de ses voisins. Le même pour toute la rangée : il ne change
    /// pas avec le groupe choisi, donc rien ne bouge sous le doigt.
    var gap: CGFloat {
        guard maxWidth > 0, let longest = nameWidths.max() else { return idealGap }
        let room = (maxWidth - longest) / 2 - Self.peek
        return min(idealGap, max(room, pillOverhang + Self.tightestClearance))
    }

    var centers: [CGFloat] {
        var x = margin
        return nameWidths.map { width in
            defer { x += width + gap }
            return x + width / 2
        }
    }

    var rowWidth: CGFloat {
        margin * 2 + nameWidths.reduce(0, +) + gap * CGFloat(max(nameWidths.count - 1, 0))
    }

    /// **Ce que la capsule doit montrer** : la rangée depuis son début, au
    /// moins jusqu'au deuxième groupe, et jusqu'au groupe choisi s'il est plus
    /// loin — puis le début du suivant, s'il y en a un. Un groupe seul
    /// n'apparaît seul que s'il n'y en a pas d'autre (Gloire, 11/12/26).
    private var neededWidth: CGFloat {
        guard nameWidths.indices.contains(selected) else { return 0 }
        let last = max(selected, min(1, nameWidths.count - 1))
        let end = centers[last] + nameWidths[last] / 2
        return last == nameWidths.count - 1 ? end + margin : end + gap + Self.peek
    }

    var capsuleWidth: CGFloat { min(maxWidth, max(neededWidth, minWidth)) }

    /// **Au repos, la rangée se cale** : sur les premiers groupes elle part du
    /// bord gauche ; plus loin, le groupe est au centre, sans jamais laisser de
    /// vide au bout de la rangée (vidéo de Gloire, 18 h 07, à 60 i/s).
    func restingOffset(in width: CGFloat) -> CGFloat {
        guard neededWidth > maxWidth, nameWidths.indices.contains(selected) else { return 0 }
        return min(max(width / 2 - centers[selected], min(0, width - rowWidth)), 0)
    }
}

/// Les mesures de la barre des groupes, hors du type générique : un type
/// générique ne porte pas de constante statique stockée.
/// **Un décalage que le doigt n'interrompt pas.** Sous un simple `offset`, la
/// position des noms est une seule valeur : le doigt, qui la change sans
/// animation, coupait net le ressort qui les menait au centre.
private struct AnimatedShift: ViewModifier, @MainActor Animatable {
    var x: CGFloat

    var animatableData: CGFloat {
        get { x }
        set { x = newValue }
    }

    func body(content: Content) -> some View { content.offset(x: x) }
}

/// Où se tient la pastille : sa place dans la barre, et ce dont elle penche
/// vers le doigt. **Deux ressorts, donc deux décalages** : additionnés, le
/// dernier parti emportait l'autre, et le nom se rognait.
private struct LensPlace: ViewModifier {
    let rest: CGFloat
    let lean: CGFloat

    func body(content: Content) -> some View {
        content
            .geometryGroup()
            .modifier(AnimatedShift(x: lean))
            .geometryGroup()
            .modifier(AnimatedShift(x: rest))
    }
}

/// Le verre de la lentille, **redessiné à chaque largeur du ressort** : posé
/// sur un cadre que SwiftUI anime seul, il sautait à sa largeur finale pendant
/// que la découpe du texte, elle, s'animait.
private struct LensGlass: ViewModifier, @MainActor Animatable {
    var size: CGSize

    var animatableData: CGSize.AnimatableData {
        get { size.animatableData }
        set { size.animatableData = newValue }
    }

    func body(content: Content) -> some View {
        content
            .frame(width: max(0, size.width), height: max(0, size.height))
            .modifier(GlassShape(shape: Capsule(), isInteractive: true))
    }
}

/// **Une lueur sous le doigt**, où qu'il se pose : la barre répond même à
/// côté de la pastille. Elle reste quand on réduit les animations — elle
/// éclaire, elle ne bouge rien.
private struct TouchGlow: View {
    let x: CGFloat
    let isLit: Bool

    @Environment(\.ontTheme) private var theme
    private let radius: CGFloat = 92

    var body: some View {
        RadialGradient(
            colors: [ONTColors.accent(theme.mode).opacity(0.6), ONTColors.accent(theme.mode).opacity(0.22), .clear], center: .center, startRadius: 0, endRadius: radius
        )
        .frame(width: radius * 2, height: radius * 2)
        .scaleEffect(isLit ? 1 : 0.6)
        .opacity(isLit ? 1 : 0)
        .animation(isLit ? .easeOut(duration: 0.08) : .easeOut(duration: 0.5), value: isLit)
        // Elle naît sous le doigt : sans ce bloc, l'allumage animait aussi sa
        // place, et elle arrivait de l'endroit du toucher d'avant.
        .geometryGroup()
        .offset(x: x)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

enum GroupSwitcherMetrics {
    static let lift: CGFloat = 1.14
    /// Juste avant le menu, quand le doigt maintient.
    static let fullestLift: CGFloat = 1.28
    /// Au contact, avant de savoir ce que veut le doigt : plus que Safari,
    /// pour se voir autour de lui.
    static let contactLift: CGFloat = 1.22
    /// Le creux d'un toucher bref.
    static let shrunkLift: CGFloat = 0.9
    /// La vitesse du doigt, en points par seconde, qui l'étire tout à fait.
    static let fullStretchVelocity: CGFloat = 1400
    static let farthestLean: CGFloat = 7
    static let minimumLensWidth: CGFloat = 112
    static let barHeight: CGFloat = 48
    static let buttonDiameter: CGFloat = 49
    /// La place du « + » d'un groupe à venir.
    static let newGroupWidth: CGFloat = 20
    /// La lentille garde l'ampleur d'un nom court autour du « + ».
    static let newGroupLens: CGFloat = 52
    /// Du bout du dernier nom au milieu du « + » : la moitié de sa pastille,
    /// et un peu d'air.
    static let newGroupReach: CGFloat = 48
    /// Où le « + » attend, depuis le milieu de la barre.
    static let newGroupWait: CGFloat = 139
}

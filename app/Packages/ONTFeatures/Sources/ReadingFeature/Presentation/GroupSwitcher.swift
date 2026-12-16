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
struct GroupSwitcherBar: View {
    /// La page montrée, en indice fractionnaire : la barre la mène pendant le
    /// geste, et la pose sur le groupe choisi au lâcher.
    @Binding var pagePosition: Double
    @Binding var isSwitching: Bool
    let newTab: () -> Void
    let done: () -> Void
    /// Toucher le groupe déjà choisi ouvre « Gérer les groupes », comme Safari.
    let manageGroups: () -> Void
    /// **En sélection, la barre reste, élargie** : son `+` et son `✓` partent
    /// sur les côtés, le groupe courant au centre — exactement l'état du
    /// défilement, et aux mêmes temps (vidéo de Gloire, 20 h 45, 60 i/s : le
    /// `+` y revient de 49 à 187 px en 0,6 s, la courbe du lâcher).
    let isSelecting: Bool

    @Environment(RecentsModel.self) private var recents
    @Environment(\.ontTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var spacing = ONTSpacing()

    init(
        pagePosition: Binding<Double>, isSwitching: Binding<Bool>,
        newTab: @escaping () -> Void, done: @escaping () -> Void, manageGroups: @escaping () -> Void,
        isSelecting: Bool = false
    ) {
        _pagePosition = pagePosition
        _isSwitching = isSwitching
        self.newTab = newTab
        self.done = done
        self.manageGroups = manageGroups
        self.isSelecting = isSelecting
    }

    /// Entrer en sélection ouvre la barre comme un geste ; en sortir la
    /// referme comme un lâcher — la capsule d'abord, la translation ensuite.
    private func followSelection(_ selecting: Bool) {
        gestureNumber += 1
        if selecting {
            withAnimation(spring) {
                isExpanded = true
                holdsCenter = true
                heldOffset = nil
            }
        } else {
            let number = gestureNumber
            withAnimation(reduceMotion ? nil : .spring(duration: 0.53, bounce: 0)) { isExpanded = false }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 450))
                guard number == gestureNumber, scrollDX == nil else { return }
                withAnimation(reduceMotion ? nil : .spring(duration: 0.52, bounce: 0)) { holdsCenter = false }
            }
        }
    }

    /// **Le geste de Safari sur la capsule**, relevé à 60 i/s : dès que le
    /// doigt glisse, la pastille gonfle sur place en lentille de verre, **qui
    /// reste au centre** ; ce sont les noms qui défilent dessous, en suivant
    /// le doigt. Un simple toucher choisit le groupe touché ; l'appui long
    /// ouvre le menu.
    @State private var scrollDX: CGFloat?
    /// **Deux temps, dans l'ordre de Safari** (60 i/s) : la pastille gonfle
    /// d'abord en lentille, puis la capsule s'élargit ; au lâcher, la lentille
    /// se dégonfle, puis la capsule se rétracte.
    @State private var isLensShown = false
    @State private var isExpanded = false
    /// **La capsule reste large ~1 s après le lâcher**, mesuré sur les trois
    /// gestes de la vidéo de Safari (0,7 à 1,3 s) ; un nouveau geste pendant
    /// ce temps la garde ouverte. Chaque geste prend un numéro : la
    /// rétractation attendue n'a lieu que si aucun autre n'a commencé.
    @State private var gestureNumber = 0
    /// **La rangée reste où le doigt l'a laissée**, le temps d'une pause : après
    /// un toucher ou un lâcher, elle ne se recale qu'avec la rétractation de
    /// la capsule (Gloire, vidéo du 11/12/26 contre celle de Safari, à 60 i/s).
    @State private var heldOffset: CGFloat?
    /// **Le groupe tenu au centre**, après un lâcher — recalculé à chaque
    /// instant, et non figé en chiffre : quand la capsule rétrécit, son centre
    /// bouge dans son propre repère, et un décalage figé ferait dériver le nom.
    @State private var holdsCenter = false
    /// La largeur de toute la barre, boutons compris : de quoi borner la
    /// capsule au repos et élargie.
    @State private var barWidth: CGFloat = 0
    /// Le rythme du prochain changement de groupe : 0,32 s pour un toucher
    /// (mesuré chez Safari), celui des pages sinon.
    @State private var rowAnimation: Animation? = ONTMouvement.pageDeGroupe
    /// **La taille du verre**, distincte du grossissement des noms : au
    /// lâcher, chez Safari, le verre passe 6 % sous sa taille de repos et
    /// revient (369 → 211 → 225 px en 0,43 s, vidéo de 18 h 40), alors que les
    /// noms se rétractent d'un trait.
    @State private var glassLift: CGFloat = 1

    /// **×1,14** : la pastille et toute la rangée des noms grossissent
    /// ensemble au départ du geste — mesuré sur Safari, la pastille passe de
    /// 370 à 420 px et « Bokutachi » de 285 à 325 px, en 0,13 s.
    private static let lift: CGFloat = 1.14
    private static let minimumLensWidth: CGFloat = 112
    private var lift: CGFloat { isLensShown ? Self.lift : 1 }
    /// **La largeur de chaque libellé — et rien d'autre.** Mesurer leur
    /// position bouclait : la position réécrivait un état, qui redessinait la
    /// rangée, qui se remesurait ; l'app se figeait au lancement, et iOS la
    /// tuait (Gloire, 11 décembre 2026). Une largeur ne dépend que du texte ;
    /// les centres se calculent.
    @State private var widths: [UUID: CGFloat] = [:]
    @State private var trackWidth: CGFloat = 0
    /// Le groupe sur lequel la rangée reste centrée pendant le glissement :
    /// les libellés ne fuient pas sous le doigt quand le courant change, et
    /// restent centrés pendant que la capsule s'élargit.
    @State private var anchor: UUID?

    /// **46 pt, fixes — la barre de Safari**, mesurée sur la capture de
    /// Gloire : 137 px à l'échelle 3. Elle ne grandit pas avec la taille du
    /// texte ; ses libellés, si. À 48 pt suivant Dynamic Type, la nôtre
    /// montait à 55 (« ma barre est grande en hauteur », 11/12/26).
    private let height: CGFloat = Self.barHeight
    static let barHeight: CGFloat = 48

    /// Le doigt glisse : la capsule s'élargit et chasse `+` et `✓`.
    private var isScrubbing: Bool { isExpanded }

    private let buttonDiameter: CGFloat = Self.buttonDiameter
    /// 140 px à l'échelle 3 sur la capture de Safari : un peu plus que la
    /// capsule, qu'ils encadrent.
    static let buttonDiameter: CGFloat = 49  // 146 px chez Safari, au repos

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
                RoundGlassButton(systemImage: "plus", label: Text("Nouvel onglet"), action: newTab)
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
                .animation(rowAnimation, value: recents.current.id)
                .ontApparition(1)
                .zIndex(1)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { barWidth = $0 }
        // **36 pt du bord**, comme Safari (le `+` y est centré à 60 pt) :
        // à 16, la barre était plus large que la sienne.
        .padding(.horizontal, barInset)
        // Un peu au-dessus de la barre d'onglets : à 8 pt, elle la touchait
        // presque (« monte un peu cette ligne », Gloire, 11/12/26).
        .padding(.bottom, spacing.l)
        // Pas d'animation implicite ici : elle écrasait les deux temps
        // explicites, mesurés sur Safari — le retour durait 0,2 s au lieu de 0,6.
        .sensoryFeedback(.selection, trigger: recents.current.id)
    }

    // MARK: - La capsule

    private var capsule: some View {
        GeometryReader { box in
            let width = box.size.width
            // Le doigt se lit par rapport à la rangée du départ (`base`) : la
            // rangée qui défile ne change pas, sous lui, ce qu'il désigne.
            let base = centeredOffset(on: anchor ?? recents.current.id, in: width)
            // Pendant le geste, la rangée suit le défilement ; au repos, elle
            // se recentre en ressort sur le groupe courant.
            let offset = scrollDX.map { base + $0 }
                ?? (holdsCenter ? centeredOffset(on: recents.current.id, in: width) : nil)
                ?? heldOffset ?? restingOffset(in: width)
            // **La lentille prend la largeur du nom qui est dessous**, et en
            // change quand il change — d'un ressort qui rebondit, pas en
            // continu avec le doigt (vidéo de 18 h 58).
            let lensLabelWidth = widths[recents.current.id] ?? 80
            // La pastille sur le groupe courant, là où la rangée calée le met.
            let pillX = (centers[recents.current.id] ?? width / 2) + offset
            ZStack(alignment: .leading) {
                labels(measured: true)
                    .offset(x: offset)
                    .animation(rowAnimation, value: recents.current.id)
                    .frame(width: width, height: box.size.height, alignment: .leading)
                    // Autour du centre, où se tient la lentille : le nom choisi
                    // y reste, et ses voisins s'écartent.
                    .scaleEffect(lift, anchor: .center)
            }
            .frame(width: width, height: box.size.height, alignment: .leading)
            .clipped()
            // Les voisins coupés en fondu aux bords, comme Safari.
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: 0.12),
                        .init(color: .black, location: 0.88),
                        .init(color: .clear, location: 1),
                    ], startPoint: .leading, endPoint: .trailing)
            )
            // **La lentille, fixe au centre**, hors du masque : un peu plus
            // haute que la capsule, du verre, et dessus la rangée elle-même,
            // grossie et découpée à sa forme — elle grossit ce qui passe.
            .overlay {
                // **Toujours là, gonflée ou dégonflée** : une vue retirée se
                // fige dans son dernier état pendant sa sortie, et la copie des
                // noms restait en arrière de la rangée — les noms se doublaient.
                lens(width: width, offset: offset, selectedWidth: lensLabelWidth,
                     x: scrollDX == nil ? pillX : width / 2)
                    .allowsHitTesting(false)
            }
            .contentShape(Capsule())
            // **En sélection aussi, on change de groupe** : la sélection
            // couvre plusieurs groupes et survit au passage de l'un à
            // l'autre, comme chez Safari (Gloire, 15/12/26).
            .gesture(
                gestures(width: width, base: base, offset: offset, capsuleMinX: box.frame(in: .global).minX))
            // L'appui long de Safari : « Fermer les N onglets ».
            .contextMenu {
                Button(role: .destructive) {
                    withAnimation(spring) { recents.closeAll() }
                } label: {
                    // La croix au rouge du texte destructif : le menu, dessiné
                    // par UIKit, la repeindrait sinon à l'or de l'app.
                    Label {
                        Text("Fermer tous les onglets")
                    } icon: {
                        #if os(iOS)
                            Image(
                                uiImage: (UIImage(
                                    systemName: "xmark",
                                    withConfiguration: UIImage.SymbolConfiguration(textStyle: .body)) ?? UIImage())
                                    .withTintColor(.systemRed, renderingMode: .alwaysOriginal))
                        #else
                            Image(systemName: "xmark")
                        #endif
                    }
                }
                .disabled(recents.current.tabs.isEmpty)
            }
            .onAppear { trackWidth = box.size.width }
            .onAppear { if isSelecting { isExpanded = true; holdsCenter = true } }
            .onChange(of: isSelecting) { _, selecting in followSelection(selecting) }
            .onChange(of: box.size.width) { _, new in trackWidth = new }
        }
        .frame(height: height)
        .modifier(GlassShape(shape: Capsule(), isInteractive: false))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Groupes d'onglets"))
        .accessibilityIdentifier("group-switcher")
        .accessibilityValue(Text(RecentsTab.title(of: recents.current)))
        .accessibilityAdjustableAction { direction in
            step(direction == .increment ? 1 : -1)
        }
    }

    /// La rangée des noms. Seule la rangée de fond mesure ses largeurs ; la
    /// copie grossie de la lentille ne fait que la redessiner.
    /// **32 pt entre deux noms** — ~100 px au repos de part et d'autre de
    /// « Bokutachi » chez Safari, approche des lettres comprise ; à 24, la
    /// rangée était trop serrée et n'occupait pas l'espace comme la sienne.
    private var labelGap: CGFloat { spacing.xxl }

    /// **Ce qui passe sous la lentille devient blanc**, même un nom à moitié
    /// dessous : seule sa part sous le verre s'éclaire, pendant tout le
    /// défilement, le doigt encore posé (vidéo de 18 h 58). Hors de la
    /// lentille, du gris. Au repos comme pendant la pause, le nom choisi est
    /// à 80 % du blanc — chez Safari, 134 au repos contre 154 sous la lentille
    /// et 92 pour ses voisins.
    private func labelStyle(isCurrent: Bool, isInLens: Bool) -> AnyShapeStyle {
        if isLensShown { return isInLens ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary) }
        return isCurrent ? AnyShapeStyle(.primary.opacity(0.8)) : AnyShapeStyle(.secondary)
    }

    private func labels(measured: Bool) -> some View {
        HStack(spacing: labelGap) {
            ForEach(recents.tabs.groups) { group in
                let isCurrent = group.id == recents.current.id
                Text(RecentsTab.title(of: group))
                    .font(ONTUI.barreDeGroupes)
                    .foregroundStyle(labelStyle(isCurrent: isCurrent, isInLens: !measured))
                    .lineLimit(1)
                    .fixedSize()
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                        guard measured, widths[group.id] != width else { return }
                        widths[group.id] = width
                    }
            }
        }
        .padding(.horizontal, spacing.l)
    }

    /// **Un seul verre, de la pastille à la lentille.** Au repos, il est la
    /// pastille du groupe courant, transparente comme chez Safari ; sous le
    /// doigt, il gonfle et devient la lentille, fixe au centre ; au lâcher, il
    /// se dégonfle en rebondissant. Deux objets en fondu l'un dans l'autre —
    /// une pastille teintée, une lentille de verre — faisaient un cran.
    private func lens(width: CGFloat, offset: CGFloat, selectedWidth: CGFloat, x: CGFloat) -> some View {
        // **La lentille ne descend pas sous 112 pt** : chez Safari, elle fait
        // 335 px sur « 2 Tabs » et 418 px sur « Bokutachi » (×1,14 la
        // pastille) — vidéo de 18 h 58, le doigt immobile sur chacun. D'où,
        // sur un nom court, un grand dégonflement et un rebond bien visible.
        let restWidth = selectedWidth + spacing.xl
        let lensWidth = max(restWidth * Self.lift, Self.minimumLensWidth)
        let inflation = (glassLift - 1) / (Self.lift - 1)
        let glassWidth = restWidth + (lensWidth - restWidth) * inflation
        let glassHeight = (height - 7) * glassLift
        let shift = x - width / 2
        return ZStack {
            Capsule()
                .fill(.clear)
                .frame(width: glassWidth, height: glassHeight)
                .animation(lensResize, value: recents.current.id)
                .modifier(GlassShape(shape: Capsule(), isInteractive: true))
                .offset(x: shift)
            // La rangée, au même grossissement que celle de fond, nette par
            // dessus le verre et découpée à sa forme.
            labels(measured: false)
                .offset(x: offset)
                .animation(rowAnimation, value: recents.current.id)
                .frame(width: width, height: height, alignment: .leading)
                .scaleEffect(lift, anchor: .center)
                .mask(
                    Capsule().frame(width: glassWidth, height: glassHeight)
                        .animation(lensResize, value: recents.current.id)
                        .offset(x: shift))
        }
        .frame(width: width, height: height)
    }

    /// Le centre de chaque libellé dans la rangée : la marge, puis les
    /// largeurs et les intervalles de ceux qui le précèdent.
    private var centers: [UUID: CGFloat] {
        var x = spacing.l
        var result: [UUID: CGFloat] = [:]
        for group in recents.tabs.groups {
            let width = widths[group.id] ?? 0
            result[group.id] = x + width / 2
            x += width + labelGap
        }
        return result
    }

    /// La largeur de la rangée : ses marges, ses noms et leurs intervalles.
    private var rowWidth: CGFloat {
        let groups = recents.tabs.groups
        let names = groups.reduce(CGFloat(0)) { $0 + (widths[$1.id] ?? 0) }
        return spacing.l * 2 + names + labelGap * CGFloat(max(groups.count - 1, 0))
    }

    /// La place maximale de la capsule au repos : entre les deux boutons.
    private var maxCapsuleWidth: CGFloat { max(0, barWidth - 2 * (buttonDiameter + spacing.s)) }

    /// **Ce que la capsule doit montrer au repos** : la rangée depuis son
    /// début, au moins jusqu'au deuxième groupe, et jusqu'au groupe choisi
    /// s'il est plus loin — avec sa marge de fin. Mesuré chez Safari : avec
    /// « Private » comme avec « 3 Tabs » choisi, la capsule montre les deux et
    /// fait 305 → 878 px ; elle finit 16 pt après le dernier nom. Un groupe
    /// seul n'apparaît seul que s'il n'y en a pas d'autre (Gloire, 11/12/26).
    private var neededWidth: CGFloat {
        let groups = recents.tabs.groups
        guard let selected = groups.firstIndex(where: { $0.id == recents.current.id }) else { return 0 }
        let last = groups[max(selected, min(1, groups.count - 1))].id
        let center = centers[last] ?? 0
        let half = (widths[last] ?? 0) / 2
        return center + half + spacing.l
    }

    private var capsuleWidth: CGFloat {
        if isScrubbing { return max(0, barWidth - 2 * spacing.xs) }
        return min(maxCapsuleWidth, max(neededWidth, height * 2))
    }

    /// **Au repos, la rangée se cale** : sur les premiers groupes elle part du
    /// bord gauche et la capsule s'arrête après la pastille ; plus loin, le
    /// groupe est au centre, sans jamais laisser de vide au bout de la rangée
    /// (vidéo de Gloire, 18 h 07, à 60 i/s).
    private func restingOffset(in width: CGFloat) -> CGFloat {
        if neededWidth <= maxCapsuleWidth { return 0 }
        let centered = centeredOffset(on: recents.current.id, in: width)
        let lowest = min(0, width - rowWidth)
        return min(max(centered, lowest), 0)
    }

    /// **Le ressort du verre quand le nom dessous change** : chez Safari,
    /// 392 → 292 → 305 px puis 301 → 401 → 391 px — l'extrême à 0,2 s, posé à
    /// 0,4 s, ~12 % de dépassement (vidéo de 18 h 58, 60 i/s).
    private var lensResize: Animation? { reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.4) }

    /// Ce groupe au centre de la capsule.
    private func centeredOffset(on group: UUID, in width: CGFloat) -> CGFloat {
        guard let center = centers[group] else { return 0 }
        return width / 2 - center
    }

    // MARK: - Le glissement

    private func gestures(width: CGFloat, base: CGFloat, offset: CGFloat, capsuleMinX: CGFloat) -> some Gesture {
        // **Mesuré dans l'espace de l'écran.** La capsule s'élargit vers la
        // gauche pendant le geste : lu dans son propre repère, le doigt
        // semblait avancer de toute cette marge, et la sélection partait à
        // l'opposé — relevé sur le film d'ONT TEST.
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                // **Le doigt se pose : la lentille gonfle** — chez Safari, à
                // 3,43 s, avant tout défilement. Un simple toucher la fait
                // gonfler puis dégonfler : c'est le rebond de la pastille.
                if !isLensShown && scrollDX == nil {
                    gestureNumber += 1
                    // Ce qu'on voit au moment du contact devient la position
                    // tenue : rien ne saute sous le doigt.
                    heldOffset = offset
                    holdsCenter = false
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.2, bounce: 0)) {
                        isLensShown = true
                        glassLift = Self.lift
                    }
                }
                if scrollDX == nil {
                    // **Le doigt bouge : la capsule s'élargit.** Avant, rien
                    // d'autre : l'appui long garde son menu.
                    guard abs(value.translation.width) > 4 else { return }
                    anchor = recents.current.id
                    isSwitching = true
                    // Calée contre un bord au repos, la rangée se recentre en
                    // ressort sous la lentille.
                    withAnimation(spring) { scrollDX = 0 }
                    if !isExpanded {
                        withAnimation(spring) { isExpanded = true }
                    }
                }
                // **La rangée suit le doigt**, comme chez Safari : doigt vers
                // la droite, elle part à droite et le groupe de gauche vient au
                // centre. Une inversion demandée quand le bogue des
                // coordonnées faussait le sens s'était ajoutée à sa
                // correction (Gloire : « toujours inversé »).
                // **Exactement sous le doigt** : la rangée est grossie de ×1,14
                // autour du centre, donc un déplacement s'y voit ×1,14. On le
                // divise d'autant — sinon elle allait plus vite que le doigt
                // (« trop rapide, il faut qu'il suive exactement le doigt »).
                let dx = rubberBand(value.translation.width / Self.lift, width: width, base: base)
                scrollDX = dx
                follow(width / 2 - (base + dx))
            }
            .onEnded { value in
                if scrollDX == nil {
                    // Un toucher : le groupe touché — la pastille y va, la
                    // rangée ne bouge pas — ou, si c'est déjà le courant,
                    // l'écran qui gère les groupes, comme Safari.
                    let touched = nearest(to: value.location.x - capsuleMinX - offset)
                    if touched == recents.current.id {
                        manageGroups()
                    } else {
                        // **La rangée défile vers le groupe touché**, en 0,32 s
                        // sans dépassement — mesuré chez Safari (1,20 → 1,52 s).
                        let tap = Animation.spring(duration: 0.32, bounce: 0)
                        rowAnimation = tap
                        withAnimation(tap) {
                            heldOffset = nil
                            // En sélection, la capsule reste élargie, son
                            // groupe tenu au centre.
                            holdsCenter = isSelecting
                            select(nearestTo: value.location.x - capsuleMinX - offset)
                        }
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(400))
                            rowAnimation = ONTMouvement.pageDeGroupe
                        }
                    }
                } else {
                    // L'élan continue, puis se cale sur un nom — qu'on tient
                    // au centre, sous la lentille, là où le doigt l'a amené.
                    select(nearestTo: width / 2 - (base + value.predictedEndTranslation.width / Self.lift))
                    // Posé au centre en 0,3 s — chez Safari, le nom réapparaît
                    // à 4,88 s et s'arrête au centre à 5,13 s.
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0)) {
                        holdsCenter = true
                        heldOffset = nil
                    }
                }
                // **Le doigt se lève : la lentille se dégonfle.**
                withAnimation(reduceMotion ? nil : .spring(duration: 0.2, bounce: 0)) {
                    isLensShown = false
                }
                withAnimation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0)) {
                    scrollDX = nil
                    anchor = nil
                }
                // **Le verre, lui, rebondit** : 0,24 s jusqu'au creux, sous sa
                // taille de repos, posé à 0,43 s. Lancé en dernier : sa largeur
                // dépend aussi du nom sous la lentille, et c'est la dernière
                // transaction qui anime un attribut — avant, le ressort sans
                // rebond du défilement écrasait celui-ci.
                withAnimation(reduceMotion ? nil : .spring(duration: 0.5, bounce: 0.41)) {
                    glassLift = 1
                }
                // La page se pose sur le groupe choisi, sans dépassement.
                let index = Double(recents.tabs.groups.firstIndex { $0.id == recents.current.id } ?? 0)
                withAnimation(ONTMouvement.pageDeGroupe) { pagePosition = index }
                isSwitching = false
                // **Trois temps, pas un** — mesurés à 60 i/s sur la vidéo de
                // Gloire (18 h 23) : lâcher à 4,78 s ; la capsule se rétracte
                // de 5,70 à 6,30 s (`+` de 48 à 186 px), le groupe toujours au
                // centre ; puis la rangée glisse de 6,15 à 6,83 s (« Private »
                // de 598 à 460 px), sans dépassement. Un nouveau geste entre-
                // temps garde tout ouvert.
                // **Trois temps, pas un** — mesurés à 60 i/s sur la vidéo de
                // Gloire (18 h 23) : au lâcher (4,78 s) le groupe se pose au
                // centre ; la capsule se rétracte de 5,70 à 6,30 s, le groupe
                // toujours au centre ; puis la rangée glisse de 6,15 à 6,83 s
                // (mi-course en 0,13 s, 90 % en 0,32 s : ressort de 0,52 s).
                //
                // Des changements d'état **successifs**, à échéances absolues
                // comptées depuis le lâcher : `withAnimation(…delay:)` change
                // l'état tout de suite et ne retarde que le dessin, et la
                // translation se mêlait à la rétractation ; des `sleep` mis
                // bout à bout, eux, dérivaient.
                // En sélection, elle reste élargie : rien ne se rétracte.
                guard isExpanded, !isSelecting else { return }
                let number = gestureNumber
                let release = ContinuousClock.now
                Task { @MainActor in
                    try? await Task.sleep(until: release + .milliseconds(reduceMotion ? 0 : 720))
                    guard number == gestureNumber, scrollDX == nil else { return }
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.53, bounce: 0)) { isExpanded = false }
                    try? await Task.sleep(until: release + .milliseconds(reduceMotion ? 0 : 1370))
                    guard number == gestureNumber, scrollDX == nil else { return }
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.52, bounce: 0)) { holdsCenter = false }
                }
            }
    }

    /// **L'élastique des bords** : au-delà du premier ou du dernier groupe, le
    /// déplacement ne compte plus que pour 30 % — la rangée freine au lieu de
    /// fuir, et revient de peu.
    private func rubberBand(_ dx: CGFloat, width: CGFloat, base: CGFloat) -> CGFloat {
        let points = recents.tabs.groups.compactMap { centers[$0.id] }
        guard let first = points.first, let last = points.last else { return dx }
        // Le centre de la capsule tombe sur `width / 2 - (base + dx)` dans la
        // rangée : il doit rester entre le premier et le dernier nom.
        let lowest = width / 2 - base - last   // dx qui amène le dernier au centre
        let highest = width / 2 - base - first // dx qui amène le premier au centre
        if dx < lowest { return lowest + (dx - lowest) * 0.3 }
        if dx > highest { return highest + (dx - highest) * 0.3 }
        return dx
    }

    /// Le doigt mène tout : la page suit sa position **continue** entre deux
    /// noms, et le groupe le plus proche devient le courant.
    private func follow(_ inRow: CGFloat) {
        pagePosition = fractionalIndex(at: inRow)
        select(nearestTo: inRow)
    }

    /// 2,4 : à 40 % du chemin entre le nom 2 et le nom 3 de la rangée.
    private func fractionalIndex(at inRow: CGFloat) -> Double {
        let points = recents.tabs.groups.compactMap { centers[$0.id] }
        guard let first = points.first, let last = points.last, points.count > 1 else { return 0 }
        if inRow <= first { return 0 }
        if inRow >= last { return Double(points.count - 1) }
        let i = points.lastIndex { $0 <= inRow } ?? 0
        let span = points[i + 1] - points[i]
        return Double(i) + Double(span > 0 ? (inRow - points[i]) / span : 0)
    }

    /// Le groupe dont le nom est le plus proche de ce point de la rangée
    /// devient le courant — en direct, la grille suit.
    private func nearest(to inRow: CGFloat) -> UUID? {
        centers.min(by: { abs($0.value - inRow) < abs($1.value - inRow) })?.key
    }

    private func select(nearestTo inRow: CGFloat) {
        guard let nearest = nearest(to: inRow), nearest != recents.current.id else { return }
        withAnimation(.easeOut(duration: 0.2)) { recents.select(group: nearest) }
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
    private let diameter: CGFloat = GroupSwitcherBar.buttonDiameter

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

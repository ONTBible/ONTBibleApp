import ONTDesignSystem
import ONTKit
import SwiftUI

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
    let newTab: () -> Void
    let done: () -> Void

    @Environment(RecentsModel.self) private var recents
    @Environment(\.ontTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var spacing = ONTSpacing()

    init(newTab: @escaping () -> Void, done: @escaping () -> Void) {
        self.newTab = newTab
        self.done = done
    }

    /// Le doigt sur la capsule : elle s'élargit, la lentille le suit.
    @State private var lensX: CGFloat?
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

    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 48

    private var isScrubbing: Bool { lensX != nil }

    @ScaledMetric(relativeTo: .body) private var buttonDiameter: CGFloat = 48

    /// Le ressort de la barre — l'élargissement, la lentille, le retour.
    private var spring: Animation? { reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.18) }

    var body: some View {
        // **La capsule recouvre les boutons en s'élargissant**, et ils glissent
        // hors de l'écran par les bords — ni fondu, ni rétrécissement : c'est
        // ce que montrent les images de Safari. Au retour, ils rentrent par
        // les mêmes bords.
        ZStack {
            HStack {
                RoundGlassButton(systemImage: "plus", label: Text("Nouvel onglet"), action: newTab)
                    .offset(x: isScrubbing ? -(buttonDiameter + spacing.xl) : 0)
                Spacer(minLength: 0)
                RoundGlassButton(
                    systemImage: "checkmark", label: Text("Terminé"), isProminent: true, action: done
                )
                .offset(x: isScrubbing ? buttonDiameter + spacing.xl : 0)
            }
            capsule
                .padding(.horizontal, isScrubbing ? 0 : buttonDiameter + spacing.m)
                .zIndex(1)
        }
        .padding(.horizontal, spacing.l)
        .padding(.bottom, spacing.s)
        .animation(spring, value: isScrubbing)
        .sensoryFeedback(.selection, trigger: recents.current.id)
    }

    // MARK: - La capsule

    private var capsule: some View {
        GeometryReader { box in
            let offset = centeredOffset(on: anchor ?? recents.current.id, in: box.size.width)
            let selectedX = (centers[recents.current.id] ?? box.size.width / 2) + offset
            let selectedWidth = widths[recents.current.id] ?? 80
            ZStack(alignment: .leading) {
                if !isScrubbing {
                    // Au repos, le groupe courant porte une pastille teintée.
                    Capsule()
                        .fill(ONTColors.accent(theme.mode).opacity(0.28))
                        .frame(width: selectedWidth + spacing.xl, height: height - 10)
                        .position(x: selectedX, y: box.size.height / 2)
                        .allowsHitTesting(false)
                }
                labels
                    .offset(x: offset)
                    .frame(maxHeight: .infinity)
            }
            .frame(width: box.size.width, height: box.size.height, alignment: .leading)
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
            // **La lentille**, hors du masque : plus haute que la capsule,
            // elle déborde en haut et en bas, et grossit le libellé qu'elle
            // couvre. Elle saute d'un groupe à l'autre en ressort.
            .overlay(alignment: .topLeading) {
                if isScrubbing {
                    ZStack {
                        Capsule()
                            .fill(.clear)
                            .frame(width: selectedWidth + spacing.xxl, height: height + 14)
                            .modifier(GlassShape(shape: Capsule(), isInteractive: true))
                        Text(RecentsTab.title(of: recents.current))
                            .font(ONTUI.body.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .fixedSize()
                            .scaleEffect(1.15)
                    }
                    .position(x: selectedX, y: box.size.height / 2)
                    .animation(spring, value: recents.current.id)
                    .transition(.scale(scale: 0.7, anchor: .center).combined(with: .opacity))
                    .allowsHitTesting(false)
                }
            }
            .contentShape(Capsule())
            .gesture(scrub(width: box.size.width, offset: offset))
            .onAppear { trackWidth = box.size.width }
            .onChange(of: box.size.width) { _, new in trackWidth = new }
        }
        .frame(height: height)
        .modifier(GlassShape(shape: Capsule(), isInteractive: false))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Groupes d'onglets"))
        .accessibilityValue(Text(RecentsTab.title(of: recents.current)))
        .accessibilityAdjustableAction { direction in
            step(direction == .increment ? 1 : -1)
        }
    }

    private var labels: some View {
        HStack(spacing: spacing.xl) {
            ForEach(recents.tabs.groups) { group in
                let isCurrent = group.id == recents.current.id
                Text(RecentsTab.title(of: group))
                    .font(ONTUI.body.weight(isCurrent ? .semibold : .regular))
                    .foregroundStyle(isCurrent ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                    // Sous la lentille, c'est elle qui montre le libellé, grossi.
                    .opacity(isCurrent && isScrubbing ? 0 : 1)
                    .lineLimit(1)
                    .fixedSize()
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                        if widths[group.id] != width { widths[group.id] = width }
                    }
                    .animation(.spring(duration: 0.25), value: isCurrent)
            }
        }
        .padding(.horizontal, spacing.l)
    }

    /// Le centre de chaque libellé dans la rangée : la marge, puis les
    /// largeurs et les intervalles de ceux qui le précèdent.
    private var centers: [UUID: CGFloat] {
        var x = spacing.l
        var result: [UUID: CGFloat] = [:]
        for group in recents.tabs.groups {
            let width = widths[group.id] ?? 0
            result[group.id] = x + width / 2
            x += width + spacing.xl
        }
        return result
    }

    /// Ce groupe au centre de la capsule.
    private func centeredOffset(on group: UUID, in width: CGFloat) -> CGFloat {
        guard let center = centers[group] else { return 0 }
        return width / 2 - center
    }

    // MARK: - Le glissement

    private func scrub(width: CGFloat, offset: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if anchor == nil { anchor = recents.current.id }
                let x = min(max(value.location.x, 0), width)
                if lensX == nil {
                    withAnimation(spring) { lensX = x }
                } else {
                    lensX = x
                }
                // Le groupe dont le libellé est le plus proche du doigt devient
                // le courant — en direct, la grille suit.
                let inRow = x - offset
                if let nearest = centers.min(by: { abs($0.value - inRow) < abs($1.value - inRow) })?.key,
                    nearest != recents.current.id
                {
                    withAnimation(.easeOut(duration: 0.2)) { recents.select(group: nearest) }
                }
            }
            .onEnded { _ in
                withAnimation(spring) {
                    lensX = nil
                    anchor = nil
                }
            }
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
private struct RoundGlassButton: View {
    let systemImage: String
    let label: Text
    var isProminent = false
    let action: () -> Void

    @Environment(\.ontTheme) private var theme
    @ScaledMetric(relativeTo: .body) private var diameter: CGFloat = 48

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
private struct GlassShape<S: Shape>: ViewModifier {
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

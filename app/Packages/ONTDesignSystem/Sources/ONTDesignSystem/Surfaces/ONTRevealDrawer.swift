import SwiftUI

#if os(iOS)
    import UIKit
#endif

// **Un panneau découvert sous la vue principale, pas posé dessus.**
//
// La vue principale — la barre d'onglets et tout ce qu'elle porte — glisse
// comme une carte et découvre le panneau qui était *dessous*. C'est le geste de
// l'app Claude, adopté par Gloire le 11 décembre 2026 : Qahal quitte la barre
// d'onglets de l'iPhone et devient joignable depuis n'importe quel onglet.
//
// iPhone seulement. Sur iPad et Mac, Qahal est une entrée de la barre latérale
// native — un tiroir y irait contre l'usage d'Apple.

extension EnvironmentValues {
    /// Ouvre le panneau, quand il y en a un. `nil` partout ailleurs : le bouton
    /// ☰ ne se dessine alors pas.
    @Entry public var ontOpenDrawer: (@MainActor () -> Void)? = nil
}

extension View {
    /// Pose le bouton ☰ en tête de barre — à appliquer à la **racine** de la
    /// pile de chaque onglet, là où il n'y a pas de bouton de retour.
    ///
    /// `isHidden` le retire le temps d'une édition — le titre d'un groupe de
    /// Récents qu'on renomme, où la barre porte ✕ et ✓ comme Safari.
    public func ontDrawerButton(isHidden: Bool = false) -> some View {
        modifier(DrawerButton(isHidden: isHidden))
    }
}

private struct DrawerButton: ViewModifier {
    let isHidden: Bool
    @Environment(\.ontOpenDrawer) private var openDrawer

    func body(content: Content) -> some View {
        #if os(iOS)
            if let openDrawer {
                content.toolbar {
                    if !isHidden {
                    ToolbarItem(placement: .topBarLeading) {
                        // Le libellé dit la destination, pas le dessin : la
                        // voix lit « Qahal », et les épreuves d'interface qui
                        // touchaient l'onglet « Qahal » trouvent ce bouton-ci.
                        Button { openDrawer() } label: {
                            Label("Qahal", systemImage: "line.3.horizontal")
                        }
                    }
                    }
                }
            } else {
                content
            }
        #else
            content
        #endif
    }
}

#if os(iOS)
    public struct ONTRevealDrawer<Main: View, Panel: View>: View {
        @Binding private var isOpen: Bool
        /// Faux en largeur régulière : la vue reste la même — une `TabView` qui
        /// changerait de parent à la rotation perdrait ses piles —, seul le
        /// panneau s'éteint.
        private let isEnabled: Bool
        /// Appelé dès que le panneau commence à paraître — au premier point du
        /// glissement, pas au relâcher : c'est là que son contenu doit entrer.
        private let onReveal: (() -> Void)?
        private let main: Main
        private let panel: Panel

        /// Le déplacement du doigt, compté positivement vers l'ouverture.
        @State private var drag: CGFloat = 0
        /// **Fermé, le panneau n'existe pas.** Monté derrière la carte, il
        /// restait lisible par VoiceOver et par les épreuves d'interface :
        /// `accessibilityHidden` ne descend pas dans la `NavigationStack` qu'il
        /// porte, faite de contrôleurs UIKit. L'épreuve de l'estompage a touché
        /// le « Partager » du verset du jour en croyant toucher celui de la
        /// lecture (CI de #608, 11 décembre 2026). Il se monte au premier
        /// contact et se démonte une fois refermé.
        @State private var isPanelMounted = false
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.layoutDirection) private var layoutDirection

        public init(
            isOpen: Binding<Bool>,
            isEnabled: Bool = true,
            onReveal: (() -> Void)? = nil,
            @ViewBuilder main: () -> Main,
            @ViewBuilder panel: () -> Panel
        ) {
            _isOpen = isOpen
            self.isEnabled = isEnabled
            self.onReveal = onReveal
            self.main = main()
            self.panel = panel()
        }

        public var body: some View {
            GeometryReader { geometry in
                let width = Self.panelWidth(screen: geometry.size.width)
                let shift = min(max((isOpen ? width : 0) + drag, 0), width)
                let progress = width > 0 ? shift / width : 0
                let sign: CGFloat = layoutDirection == .rightToLeft ? -1 : 1

                ZStack(alignment: .leading) {
                    if isPanelMounted { panelLayer(width: width, progress: progress) }

                    main
                        .allowsHitTesting(!isOpen)
                        .accessibilityHidden(isOpen)
                        .overlay {
                            if progress > 0 {
                                closingSurface(width: width, sign: sign, progress: progress)
                            }
                        }
                        .clipShape(.rect(cornerRadius: ONTRadius.feuille * progress, style: .continuous))
                        // La tranche de la carte accroche la lumière, du haut
                        // vers le bas, comme une plaque de verre.
                        .overlay {
                            RoundedRectangle(cornerRadius: ONTRadius.feuille * progress, style: .continuous)
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [.white.opacity(0.38), .white.opacity(0.06)],
                                        startPoint: .top, endPoint: .bottom),
                                    lineWidth: 1)
                                .opacity(progress)
                                .allowsHitTesting(false)
                        }
                        .shadow(color: .black.opacity(0.3 * progress), radius: 24 * progress)
                        .offset(x: sign * shift)
                        .gesture(
                            RevealPan(
                                isRightToLeft: layoutDirection == .rightToLeft,
                                enabled: isEnabled && !isOpen,
                                onChange: { drag = max($0 * sign, 0) },
                                onEnd: { translation, velocity in
                                    settle(open: Self.shouldOpen(
                                        translation: translation * sign,
                                        velocity: velocity * sign, width: width))
                                },
                                onCancel: { settle(open: false) }))
                }
            }
            .ignoresSafeArea()
            // Le bouton ☰ écrit `isOpen` de l'extérieur : c'est ici que ce
            // changement s'anime, pour qu'aucun appelant n'ait à le savoir.
            .animation(curve, value: isOpen)
            // `isOpen` seul ne bascule qu'au relâcher du doigt : le contenu du
            // panneau n'entrait qu'une fois le geste fini — relevé par Gloire.
            .onChange(of: isOpen || drag > 0) { _, revealing in
                guard revealing else {
                    // Démonté une fois la fermeture jouée, et seulement si
                    // personne ne l'a rouvert entre-temps.
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(700))
                        if !isOpen && drag == 0 { isPanelMounted = false }
                    }
                    return
                }
                isPanelMounted = true
                onReveal?()
            }
            .onAppear { if isOpen { isPanelMounted = true } }
            .onChange(of: isEnabled) { _, enabled in
                if !enabled { isOpen = false }
            }
        }

        private func panelLayer(width: CGFloat, progress: CGFloat) -> some View {
            panel
                .frame(width: width)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                // **La profondeur, pas le coulissement.** Le panneau
                // ne glisse pas : il recule quand la carte le couvre et
                // revient quand elle s'écarte — et il passe dans son
                // ombre. C'est ce que fait l'app Claude, relevé image
                // par image sur l'enregistrement de Gloire : le texte
                // du panneau converge vers son centre en se fermant.
                .scaleEffect(Self.panelScale(progress: progress))
                .overlay {
                    Color.black
                        .opacity(Self.panelShade(progress: progress))
                        .allowsHitTesting(false)
                }
                .allowsHitTesting(isOpen)
                .accessibilityHidden(!isOpen)
        }

        /// Ce qui recouvre la carte quand elle est poussée : un voile qui la
        /// dit inactive, un toucher qui la ramène, un glissement qui la referme.
        private func closingSurface(width: CGFloat, sign: CGFloat, progress: CGFloat) -> some View {
            // 60 % : la carte rangée passe au second plan, et Qahal est seul
            // éclairé — 18 % puis 45 % ne la distinguaient pas assez, relevé
            // par Gloire sur deux essais.
            Color.black.opacity(0.60 * progress)
                .contentShape(.rect)
                .onTapGesture { settle(open: false) }
                .gesture(
                    // **Mesuré dans l'espace de l'écran, pas dans la carte.**
                    // La carte suit le doigt : mesuré chez elle, le déplacement
                    // restait proche de zéro, et le glissement inverse ne
                    // refermait jamais — relevé par Gloire au premier essai.
                    DragGesture(minimumDistance: 8, coordinateSpace: .global)
                        .onChanged { drag = min($0.translation.width * sign, 0) }
                        .onEnded { value in
                            let closing = -value.translation.width * sign
                            let velocity = -value.velocity.width * sign
                            settle(open: !Self.shouldOpen(
                                translation: closing, velocity: velocity, width: width))
                        })
                .accessibilityElement()
                .accessibilityLabel(Text("Fermer"))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { settle(open: false) }
        }

        /// Un rebond léger — le choix de Gloire pour les mouvements de l'app —,
        /// et rien qu'un fondu court quand le lecteur a réduit les animations.
        private var curve: Animation {
            reduceMotion ? .easeOut(duration: 0.2) : ONTMouvement.arrivee
        }

        private func settle(open: Bool) {
            withAnimation(curve) {
                isOpen = open
                drag = 0
            }
        }

        /// 86 % de l'écran, au plus 410 pt : la carte rangée reste visible sur
        /// sa tranche, et facile à toucher pour revenir. Réglé par Gloire,
        /// téléphone en main : 84 %, 88 %, 92 % — trop —, 90 %, puis ici le
        /// lendemain matin, « ramène encore un peu ».
        static func panelWidth(screen: CGFloat) -> CGFloat {
            min(screen * 0.86, 410)
        }

        /// 0,90 au loin, 1 à découvert — « plus marqué », demandé par Gloire après
        /// un premier essai à 0,94. Borné : le ressort dépasse 1 en
        /// rebondissant, et un panneau plus grand que lui-même déborderait.
        static func panelScale(progress: CGFloat) -> CGFloat {
            0.90 + 0.10 * min(max(progress, 0), 1)
        }

        /// L'ombre de la carte sur le panneau : 70 % couvert, rien à découvert.
        static func panelShade(progress: CGFloat) -> Double {
            0.70 * (1 - min(max(progress, 0), 1))
        }

        /// Ouvert si le doigt a parcouru plus de 40 % du chemin, ou s'il a été
        /// lancé : un geste vif et court doit suffire, comme pour un retour.
        static func shouldOpen(translation: CGFloat, velocity: CGFloat, width: CGFloat) -> Bool {
            if velocity > 500 { return true }
            if velocity < -500 { return false }
            return translation > width * 0.4
        }
    }

    /// **Un glissement vers la droite, n'importe où sur la carte — à la racine.**
    ///
    /// Sur tout l'écran, comme dans Claude : Gloire l'a demandé au premier essai,
    /// le geste de bord seul ne lui suffisait pas. Trois règles le gardent de
    /// prendre ce qui n'est pas à lui :
    ///
    /// - il ne démarre que pour un mouvement **nettement horizontal**, vers
    ///   l'ouverture ;
    /// - seulement si la pile que le doigt touche est **à sa racine** — on le
    ///   demande au `UINavigationController` lui-même ; ailleurs, le même geste
    ///   est un retour ;
    /// - un **carrousel horizontal** garde la priorité ; un **défilement
    ///   vertical** attend son verdict, qui tombe dès les premiers points.
    private struct RevealPan: UIGestureRecognizerRepresentable {
        let isRightToLeft: Bool
        let enabled: Bool
        let onChange: (CGFloat) -> Void
        let onEnd: (_ translation: CGFloat, _ velocity: CGFloat) -> Void
        let onCancel: () -> Void

        func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
            let recognizer = UIPanGestureRecognizer()
            recognizer.delegate = context.coordinator
            return recognizer
        }

        func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
            context.coordinator.isRightToLeft = isRightToLeft
            recognizer.isEnabled = enabled
        }

        func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
            // L'espace de la fenêtre : la carte bouge sous le doigt.
            let translation = recognizer.translation(in: nil).x
            switch recognizer.state {
            case .began, .changed:
                onChange(translation)
            case .ended:
                onEnd(translation, recognizer.velocity(in: nil).x)
            case .cancelled, .failed:
                onCancel()
            default:
                break
            }
        }

        func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
            Coordinator()
        }

        final class Coordinator: NSObject, UIGestureRecognizerDelegate {
            var isRightToLeft = false

            func gestureRecognizer(
                _ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch
            ) -> Bool {
                var responder: UIResponder? = touch.view
                while let current = responder {
                    if let stack = current as? UINavigationController {
                        return stack.viewControllers.count <= 1
                    }
                    responder = current.next
                }
                return true
            }

            func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
                guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
                let velocity = pan.velocity(in: nil)
                let towardOpening = isRightToLeft ? -velocity.x : velocity.x
                return towardOpening > 0 && abs(velocity.x) > abs(velocity.y) * 1.5
            }

            /// Le retour d'une pile, et un carrousel horizontal, passent d'abord.
            func gestureRecognizer(
                _ gestureRecognizer: UIGestureRecognizer,
                shouldRequireFailureOf other: UIGestureRecognizer
            ) -> Bool {
                if other.view?.next is UINavigationController { return true }
                if let scroll = Self.scrollView(panning: other) {
                    return Self.scrollsHorizontally(scroll)
                }
                return false
            }

            /// Un défilement vertical attend notre verdict.
            func gestureRecognizer(
                _ gestureRecognizer: UIGestureRecognizer,
                shouldBeRequiredToFailBy other: UIGestureRecognizer
            ) -> Bool {
                guard let scroll = Self.scrollView(panning: other) else { return false }
                return !Self.scrollsHorizontally(scroll)
            }

            private static func scrollView(panning recognizer: UIGestureRecognizer) -> UIScrollView? {
                guard let scroll = recognizer.view as? UIScrollView,
                    recognizer === scroll.panGestureRecognizer
                else { return nil }
                return scroll
            }

            private static func scrollsHorizontally(_ scroll: UIScrollView) -> Bool {
                scroll.contentSize.width > scroll.bounds.width + 1
            }
        }
    }
#endif

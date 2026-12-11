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
    public func ontDrawerButton() -> some View {
        modifier(DrawerButton())
    }
}

private struct DrawerButton: ViewModifier {
    @Environment(\.ontOpenDrawer) private var openDrawer

    func body(content: Content) -> some View {
        #if os(iOS)
            if let openDrawer {
                content.toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        // Le libellé dit la destination, pas le dessin : la
                        // voix lit « Qahal », et les épreuves d'interface qui
                        // touchaient l'onglet « Qahal » trouvent ce bouton-ci.
                        Button { openDrawer() } label: {
                            Label("Qahal", systemImage: "line.3.horizontal")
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
        private let main: Main
        private let panel: Panel

        /// Le déplacement du doigt, compté positivement vers l'ouverture.
        @State private var drag: CGFloat = 0
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.layoutDirection) private var layoutDirection

        public init(
            isOpen: Binding<Bool>,
            isEnabled: Bool = true,
            @ViewBuilder main: () -> Main,
            @ViewBuilder panel: () -> Panel
        ) {
            _isOpen = isOpen
            self.isEnabled = isEnabled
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
                    panel
                        .frame(width: width)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        // Le panneau suit à un cinquième de la vitesse : il
                        // semble venir de sous la carte, pas glisser avec elle.
                        .offset(x: sign * (progress - 1) * width * 0.2)
                        .allowsHitTesting(isOpen)
                        .accessibilityHidden(!isOpen)

                    main
                        .allowsHitTesting(!isOpen)
                        .accessibilityHidden(isOpen)
                        .overlay {
                            if progress > 0 {
                                closingSurface(width: width, sign: sign, progress: progress)
                            }
                        }
                        .clipShape(.rect(cornerRadius: 40 * progress, style: .continuous))
                        .shadow(color: .black.opacity(0.3 * progress), radius: 24 * progress)
                        .offset(x: sign * shift)
                        .gesture(
                            EdgeReveal(
                                edge: layoutDirection == .rightToLeft ? .right : .left,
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
            .onChange(of: isEnabled) { _, enabled in
                if !enabled { isOpen = false }
            }
        }

        /// Ce qui recouvre la carte quand elle est poussée : un voile qui la
        /// dit inactive, un toucher qui la ramène, un glissement qui la referme.
        private func closingSurface(width: CGFloat, sign: CGFloat, progress: CGFloat) -> some View {
            Color.black.opacity(0.18 * progress)
                .contentShape(.rect)
                .onTapGesture { settle(open: false) }
                .gesture(
                    DragGesture(minimumDistance: 8)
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
            reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.42, bounce: 0.16)
        }

        private func settle(open: Bool) {
            withAnimation(curve) {
                isOpen = open
                drag = 0
            }
        }

        /// Plus de 84 % de l'écran ne laisserait rien de la carte à toucher pour
        /// la refermer ; au-delà de 380 pt, sur un grand téléphone couché, le
        /// panneau deviendrait une page.
        static func panelWidth(screen: CGFloat) -> CGFloat {
            min(screen * 0.84, 380)
        }

        /// Ouvert si le doigt a parcouru plus de 40 % du chemin, ou s'il a été
        /// lancé : un geste vif et court doit suffire, comme pour un retour.
        static func shouldOpen(translation: CGFloat, velocity: CGFloat, width: CGFloat) -> Bool {
            if velocity > 500 { return true }
            if velocity < -500 { return false }
            return translation > width * 0.4
        }
    }

    /// **Le glissement depuis le bord, seulement là où il n'a pas d'autre sens.**
    ///
    /// Le même bord sert au retour d'une pile. Ce geste-ci attend donc l'échec de
    /// celui de la pile : UIKit le fait échouer à la racine — il n'y a rien vers
    /// quoi revenir — et le laisse gagner partout ailleurs. Aucun onglet n'a ainsi
    /// à dire s'il est à sa racine : c'est la pile elle-même qui le sait.
    private struct EdgeReveal: UIGestureRecognizerRepresentable {
        let edge: UIRectEdge
        let enabled: Bool
        let onChange: (CGFloat) -> Void
        let onEnd: (_ translation: CGFloat, _ velocity: CGFloat) -> Void
        let onCancel: () -> Void

        func makeUIGestureRecognizer(context: Context) -> UIScreenEdgePanGestureRecognizer {
            let recognizer = UIScreenEdgePanGestureRecognizer()
            recognizer.edges = edge
            recognizer.delegate = context.coordinator
            return recognizer
        }

        func updateUIGestureRecognizer(
            _ recognizer: UIScreenEdgePanGestureRecognizer, context: Context
        ) {
            recognizer.edges = edge
            recognizer.isEnabled = enabled
        }

        func handleUIGestureRecognizerAction(
            _ recognizer: UIScreenEdgePanGestureRecognizer, context: Context
        ) {
            let translation = recognizer.translation(in: recognizer.view).x
            switch recognizer.state {
            case .began, .changed:
                onChange(translation)
            case .ended:
                onEnd(translation, recognizer.velocity(in: recognizer.view).x)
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
            /// Le retour d'une pile — `interactivePopGestureRecognizer`, et sur
            /// iOS 26 le retour par tout le contenu — est posé sur la vue du
            /// `UINavigationController` ; c'est à lui qu'on cède.
            func gestureRecognizer(
                _ gestureRecognizer: UIGestureRecognizer,
                shouldRequireFailureOf other: UIGestureRecognizer
            ) -> Bool {
                other.view?.next is UINavigationController
            }
        }
    }
#endif

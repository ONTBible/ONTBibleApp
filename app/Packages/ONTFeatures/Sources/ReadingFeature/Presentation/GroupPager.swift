import ONTDesignSystem
import ONTKit
import SwiftUI

#if os(iOS)
    import UIKit
#endif

/// **Où en est la rangée des groupes**, et qui la mène : le doigt, sur la page
/// ou sur la barre, puis l'élan (#1305).
///
/// À part de l'écran, parce que la position change à chaque image : lue dans
/// le corps de Récents, elle redessinait toutes les cartes à chaque image.
/// Seules la rangée, la barre et la carte du groupe neuf la lisent.
@MainActor
@Observable
final class GroupPager {
    /// En rang fractionnaire : 2,4, c'est 40 % du chemin entre 2 et 3.
    private(set) var position: Double = 0
    /// Le rang le plus proche — n'avertit qu'au passage d'un groupe à l'autre.
    private(set) var nearest = 0
    /// Les pages dessinées. Les voisines le sont d'avance, au repos : les
    /// dessiner en plein geste le ferait bégayer.
    private(set) var mounted = 0...1
    /// Le doigt glisse sur la page : la barre s'ouvre et suit.
    private(set) var isSwipingPage = false
    /// Le rang où la page est posée, ou va se poser.
    private(set) var heading = 0
    /// Le rang où l'œil voit la page posée. **C'est là, et non au lâcher, que
    /// le groupe courant change** : le changer redessine les cartes sept fois
    /// de suite, et l'élan en payait le prix (mesuré, #1305).
    private(set) var landed = 0

    /// La page n'est pas posée : rien de lourd maintenant.
    var isMoving: Bool { position != Double(heading) }

    @ObservationIgnored private var spring: PageSpring?
    @ObservationIgnored private var startedAt: TimeInterval = 0
    @ObservationIgnored private var arrival: (() -> Void)?
    @ObservationIgnored private var isSeenLanded = true
    #if os(iOS)
        @ObservationIgnored private var clock: CADisplayLink?
    #endif

    /// La durée d'une page qui se pose, mesurée chez Safari.
    static let landing = 0.5

    /// Sans mouvement.
    func jump(to rank: Int) {
        stop()
        heading = rank
        place(at: Double(rank))
        if landed != rank { landed = rank }
        mounted = max(0, rank - 1)...(rank + 1)
    }

    /// Le doigt se pose : la page s'arrête où elle est.
    func hold() {
        stop()
        arrival = nil
    }

    func beginPageSwipe() {
        hold()
        isSwipingPage = true
    }

    func endPageSwipe() { isSwipingPage = false }

    func move(to position: Double) {
        stop()
        place(at: position)
    }

    /// La page va se poser sur ce groupe, en partant avec cette vitesse.
    func settle(
        on rank: Int, velocity: Double = 0, duration: Double = landing, reduceMotion: Bool,
        arrived: (() -> Void)? = nil
    ) {
        stop()
        heading = rank
        arrival = arrived
        isSeenLanded = false
        #if os(iOS)
            guard !reduceMotion, abs(position - Double(rank)) > 0.0008 || abs(velocity) > 0.01 else { return finish() }
            spring = PageSpring(from: position, velocity: velocity, to: Double(rank), duration: duration)
            startedAt = CACurrentMediaTime()
            let clock = CADisplayLink(target: Tick(self), selector: #selector(Tick.fire))
            clock.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
            clock.add(to: .main, forMode: .common)
            self.clock = clock
        #else
            withAnimation(reduceMotion ? nil : .spring(duration: duration, bounce: 0)) { finish() }
        #endif
    }

    #if os(iOS)
        fileprivate func advance(to instant: TimeInterval) {
            guard let spring else { return stop() }
            let elapsed = max(0, instant - startedAt)
            guard !spring.isAtRest(after: elapsed) else { return finish() }
            place(at: spring.position(after: elapsed))
            // Quatre points : le reste du chemin ne se voit plus.
            if !isSeenLanded, abs(position - spring.target) < 0.01, spring.velocity(after: elapsed) < 0.3 {
                announceLanding()
            }
        }

        /// Un `CADisplayLink` retient sa cible : celle-ci ne retient pas le
        /// meneur.
        private final class Tick {
            weak var pager: GroupPager?
            init(_ pager: GroupPager) { self.pager = pager }

            @MainActor @objc func fire(_ link: CADisplayLink) {
                guard let pager else { return link.invalidate() }
                pager.advance(to: link.targetTimestamp)
            }
        }
    #endif

    private func finish() {
        jump(to: heading)
        announceLanding()
    }

    private func announceLanding() {
        isSeenLanded = true
        if landed != heading { landed = heading }
        let arrived = arrival
        arrival = nil
        arrived?()
    }

    private func stop() {
        spring = nil
        #if os(iOS)
            clock?.invalidate()
            clock = nil
        #endif
    }

    private func place(at new: Double) {
        if position != new { position = new }
        let rank = max(0, Int(new.rounded()))
        if nearest != rank { nearest = rank }
        let shown = max(0, Int(new.rounded(.down)))...max(0, Int(new.rounded(.up)))
        if shown.lowerBound < mounted.lowerBound || shown.upperBound > mounted.upperBound {
            mounted = min(shown.lowerBound, mounted.lowerBound)...max(shown.upperBound, mounted.upperBound)
        }
    }
}

/// La rangée suit la position, sans que rien de ce qu'elle porte ne soit
/// redessiné.
struct FollowsGroupPager: ViewModifier {
    let pager: GroupPager
    let pageWidth: CGFloat
    @Environment(\.layoutDirection) private var layoutDirection

    func body(content: Content) -> some View {
        content.offset(x: (layoutDirection == .rightToLeft ? 1 : -1) * pager.position * pageWidth)
    }
}

/// Seule la page où l'on arrive se touche, dès le lâcher.
struct TouchableWhenHeaded: ViewModifier {
    let pager: GroupPager
    let rank: Int

    func body(content: Content) -> some View { content.allowsHitTesting(pager.heading == rank) }
}

/// **Derrière le dernier groupe, le prochain** (#1305) : tirer encore découvre
/// une carte « Nouveau groupe », petite et floue, qui se précise à mesure.
/// Lâchée assez loin, elle devient la page et son titre s'écrit.
struct NewGroupReveal: View {
    let pager: GroupPager
    let groupCount: Int
    let pageWidth: CGFloat
    /// Ce que l'écran réserve à ses barres : la carte a la forme de l'écran
    /// entier, et réduite, elle ne sait plus l'atteindre d'elle-même.
    let screenInsets: EdgeInsets
    let isNaming: Bool
    @Binding var name: String
    let isFocused: FocusState<Bool>.Binding
    let create: () -> Void

    @Environment(\.ontTheme) private var theme
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let defaultName = String(localized: "Nouveau groupe")

    /// 0 : le dernier groupe couvre tout ; 1 : il est parti.
    private var reveal: Double { min(max(pager.position - Double(groupCount - 1), 0), 1) }

    var body: some View {
        if reveal > 0 {
            ZStack {
                card
                    .scaleEffect(scale)
                    .blur(radius: reduceMotion ? 0 : 24 * (1 - ramp(from: 0.2, to: 0.55)))
                    .opacity(ramp(from: 0.12, to: 0.45))
                lastPage
            }
        }
    }

    /// Petite tant que le doigt tient, elle ne grandit qu'en fin de course.
    private var scale: CGFloat {
        reduceMotion ? 1 : 0.76 + 0.04 * ramp(from: 0, to: 0.7) + 0.2 * ramp(from: 0.7, to: 1)
    }

    private func ramp(from start: Double, to end: Double) -> Double {
        min(max((reveal - start) / (end - start), 0), 1)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if isNaming {
                    TextField(Self.defaultName, text: $name)
                        .focused(isFocused)
                        .submitLabel(.done)
                        .onSubmit(create)
                        .accessibilityIdentifier("new-group-name")
                } else {
                    Text(Self.defaultName)
                        .lineLimit(1)
                        .foregroundStyle(.secondary)
                }
            }
            .font(ONTUI.grandTitre)
            .padding(.horizontal, ONTLayout.largeTitleMargin)
            Spacer(minLength: 0)
            Image(systemName: "plus.square.fill.on.square.fill")
                .font(.system(size: 56))
                .foregroundStyle(ONTColors.accent(theme.mode).opacity(0.7))
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            // Devenue la page, la carte n'a plus de bord.
            RoundedRectangle(cornerRadius: Self.screenCorner, style: .continuous)
                .fill(theme.surface)
                .strokeBorder(theme.ink.opacity(0.14), lineWidth: 1)
                .padding(.top, -screenInsets.top)
                .padding(.bottom, -screenInsets.bottom)
                .opacity(1 - ramp(from: 0.8, to: 1))
        }
    }

    private static let screenCorner: CGFloat = 55

    /// Le dernier groupe a un bord, et son fond cache la carte tant qu'il la
    /// couvre.
    private var lastPage: some View {
        UnevenRoundedRectangle(
            bottomTrailingRadius: Self.screenCorner, topTrailingRadius: Self.screenCorner, style: .continuous
        )
        .fill(theme.background)
        .overlay {
            UnevenRoundedRectangle(
                bottomTrailingRadius: Self.screenCorner, topTrailingRadius: Self.screenCorner, style: .continuous
            )
            .fill(theme.screenVeil)
            .strokeBorder(theme.ink.opacity(0.14), lineWidth: 1)
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.4), radius: 16)
        .ignoresSafeArea()
        .offset(x: (layoutDirection == .rightToLeft ? 1 : -1) * reveal * pageWidth)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

#if os(iOS)
    /// **Glisser sur la page change de groupe**, comme dans Safari (#1305).
    ///
    /// Trois gestes gardent ce qui est à eux : une carte poussée vers la gauche
    /// se ferme (`LeftSwipe`), la rangée des épinglés défile, et Qahal s'ouvre
    /// d'un glissement vers la droite — depuis le premier groupe, qui n'a rien
    /// avant lui, ou depuis le bord de l'écran.
    struct GroupSwipe: UIGestureRecognizerRepresentable {
        /// Y a-t-il quelque chose de ce côté ? Vrai pour « vers la suite ».
        let canBegin: (_ isForward: Bool) -> Bool
        let isRightToLeft: Bool
        let onBegin: () -> Void
        /// En points, positif vers la suite.
        let onChange: (CGFloat) -> Void
        let onEnd: (_ translation: CGFloat, _ velocity: CGFloat) -> Void

        final class Recognizer: UIPanGestureRecognizer {}

        func makeUIGestureRecognizer(context: Context) -> Recognizer {
            let recognizer = Recognizer()
            recognizer.maximumNumberOfTouches = 1
            recognizer.delegate = context.coordinator
            return recognizer
        }

        func updateUIGestureRecognizer(_ recognizer: Recognizer, context: Context) {
            context.coordinator.canBegin = canBegin
            context.coordinator.isRightToLeft = isRightToLeft
        }

        func handleUIGestureRecognizerAction(_ recognizer: Recognizer, context: Context) {
            let towardNext: CGFloat = isRightToLeft ? 1 : -1
            let translation = recognizer.translation(in: nil).x * towardNext
            switch recognizer.state {
            case .began:
                onBegin()
                // Les premiers points ont servi à reconnaître le geste : la
                // page ne les rattrape pas d'un bond.
                recognizer.setTranslation(.zero, in: nil)
            case .changed: onChange(translation)
            case .ended: onEnd(translation, recognizer.velocity(in: nil).x * towardNext)
            case .cancelled, .failed: onEnd(translation, 0)
            default: break
            }
        }

        func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
            Coordinator(canBegin: canBegin, isRightToLeft: isRightToLeft)
        }

        final class Coordinator: NSObject, UIGestureRecognizerDelegate {
            var canBegin: (Bool) -> Bool
            var isRightToLeft: Bool
            /// Le bord de l'écran reste à Qahal, quel que soit le groupe.
            private static let edge: CGFloat = 24

            init(canBegin: @escaping (Bool) -> Bool, isRightToLeft: Bool) {
                self.canBegin = canBegin
                self.isRightToLeft = isRightToLeft
            }

            func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
                guard let pan = gestureRecognizer as? UIPanGestureRecognizer, let window = pan.view?.window
                else { return false }
                let velocity = pan.velocity(in: nil)
                guard abs(velocity.x) > abs(velocity.y) * 1.2 else { return false }
                let isForward = (velocity.x < 0) != isRightToLeft
                if !isForward {
                    let start = pan.location(in: nil).x - pan.translation(in: nil).x
                    let fromEdge = isRightToLeft ? window.bounds.width - start : start
                    if fromEdge < Self.edge { return false }
                }
                return canBegin(isForward)
            }

            /// La carte d'abord, puis la rangée des épinglés.
            func gestureRecognizer(
                _ gestureRecognizer: UIGestureRecognizer, shouldRequireFailureOf other: UIGestureRecognizer
            ) -> Bool {
                if other is QuickPan { return true }
                guard let scroll = other.view as? UIScrollView, other === scroll.panGestureRecognizer
                else { return false }
                return scroll.contentSize.width > scroll.bounds.width + 1
            }

            /// Le défilement de la grille et l'ouverture de Qahal attendent
            /// notre verdict, qui tombe dès les premiers points.
            func gestureRecognizer(
                _ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer
            ) -> Bool {
                guard other is UIPanGestureRecognizer, !(other is QuickPan) else { return false }
                if let scroll = other.view as? UIScrollView {
                    return scroll.contentSize.width <= scroll.bounds.width + 1
                }
                return true
            }
        }
    }
#endif

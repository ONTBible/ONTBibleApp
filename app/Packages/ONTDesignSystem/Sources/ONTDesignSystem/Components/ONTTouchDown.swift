#if os(iOS)
    import SwiftUI
    import UIKit

    /// **Le contact, à l'instant où il a lieu.**
    ///
    /// Un `DragGesture(minimumDistance: 0)` n'apprend le toucher qu'après une
    /// attente du système, qui cherche d'abord à savoir si l'on défile : un
    /// dixième de seconde, mesuré le 1/01/27 sur la barre des groupes. C'est
    /// assez pour que l'interface paraisse sourde.
    ///
    /// Ce reconnaisseur-ci ne reconnaît rien : il regarde passer le doigt, et
    /// laisse les autres gestes décider. À réserver à ce qui se **voit** — une
    /// action part toujours d'un vrai geste.
    public struct ONTTouchDown: UIGestureRecognizerRepresentable {
        public enum Space { case window, view }

        let space: Space
        let yieldsToScrolling: Bool
        let onChange: @MainActor (_ isDown: Bool, _ location: CGPoint) -> Void

        /// Dans une liste, demander `.view` : suivre la place de chaque ligne à
        /// l'écran la ferait recalculer à chaque image d'un défilement.
        ///
        /// `yieldsToScrolling` : ignorer le doigt qui arrête une liste lancée,
        /// et lâcher celui qui se met à glisser.
        public init(
            in space: Space = .window, yieldsToScrolling: Bool = false,
            _ onChange: @escaping @MainActor (_ isDown: Bool, _ location: CGPoint) -> Void
        ) {
            self.space = space
            self.yieldsToScrolling = yieldsToScrolling
            self.onChange = onChange
        }

        public func makeUIGestureRecognizer(context: Context) -> Observer {
            let observer = Observer()
            observer.cancelsTouchesInView = false
            observer.delaysTouchesBegan = false
            observer.delaysTouchesEnded = false
            observer.delegate = context.coordinator
            observer.yieldsToScrolling = yieldsToScrolling
            observer.onChange = reporting(through: context.converter)
            return observer
        }

        public func updateUIGestureRecognizer(_ observer: Observer, context: Context) {
            observer.onChange = reporting(through: context.converter)
        }

        private func reporting(through converter: CoordinateSpaceConverter) -> @MainActor (Bool, CGPoint) -> Void {
            switch space {
            case .window: onChange
            case .view: { isDown, location in onChange(isDown, converter.convert(globalPoint: location)) }
            }
        }

        public func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

        public final class Coordinator: NSObject, UIGestureRecognizerDelegate {
            public func gestureRecognizer(
                _ gestureRecognizer: UIGestureRecognizer,
                shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
            ) -> Bool { true }
        }

        public final class Observer: UIGestureRecognizer {
            fileprivate var onChange: @MainActor (Bool, CGPoint) -> Void = { _, _ in }
            fileprivate var yieldsToScrolling = false
            private weak var followed: UITouch?
            private var start = CGPoint.zero

            /// Ce qu'un doigt immobile tremble, sans plus.
            public static let slop: CGFloat = 8

            override public func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
                let others = event.allTouches?.subtracting(touches) ?? []
                // Un doigt de plus ne compte pas ; un doigt dont la fin s'est
                // perdue, si.
                if let followed, others.contains(followed) { return }
                guard let touch = touches.first, !(yieldsToScrolling && isOverMovingList(touch)) else {
                    // Le dire fini, et pas seulement l'ignorer : un
                    // reconnaisseur laissé en attente retient les autres
                    // gestes, et la liste ne défilait plus (1/01/27).
                    state = .failed
                    return
                }
                followed = touch
                start = touch.location(in: nil)
                onChange(true, start)
            }

            override public func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
                guard yieldsToScrolling, let followed, touches.contains(followed) else { return }
                let location = followed.location(in: nil)
                if hypot(location.x - start.x, location.y - start.y) > Self.slop { lift(touches) }
            }

            private func isOverMovingList(_ touch: UITouch) -> Bool {
                var view = touch.view
                while let current = view {
                    if let list = current as? UIScrollView, list.isDecelerating || list.isDragging { return true }
                    view = current.superview
                }
                return false
            }

            override public func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { lift(touches) }
            override public func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { lift(touches) }

            private func lift(_ touches: Set<UITouch>) {
                guard let followed else {
                    state = .failed
                    return
                }
                guard touches.contains(followed) else { return }
                let location = followed.location(in: nil)
                self.followed = nil
                onChange(false, location)
                state = .failed
            }

            /// Le système peut tout arrêter sans prévenir : le doigt ne doit
            /// jamais rester « posé ».
            override public func reset() {
                super.reset()
                guard followed != nil else { return }
                followed = nil
                onChange(false, .zero)
            }
        }
    }
#endif

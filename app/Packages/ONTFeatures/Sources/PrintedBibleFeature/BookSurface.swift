#if canImport(UIKit)
import QuartzCore
import UIKit
import simd

/// La couche où la Bible est dessinée, et les doigts qui la tournent.
final class BookSurface: UIView, UIGestureRecognizerDelegate, BookReelHost {
    let reel = BookReel()
    private var panAnchor = CGPoint.zero

    override class var layerClass: AnyClass { CAMetalLayer.self }
    var metalLayer: CAMetalLayer? { layer as? CAMetalLayer }
    var isInWindow: Bool { window != nil }

    func makeClock(target: Any, selector: Selector) -> CADisplayLink {
        CADisplayLink(target: target, selector: selector)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        reel.host = self
        isOpaque = false
        backgroundColor = .clear
        if let metalLayer { BookReel.prepare(metalLayer) }
        addGestures()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BookSurface se construit en code") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        reel.refresh()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        reel.resize(to: bounds.size, scale: window?.screen.scale ?? traitCollection.displayScale)
    }

    // MARK: Mains

    private func addGestures() {
        let pan = UIPanGestureRecognizer(target: self, action: #selector(panned))
        pan.maximumNumberOfTouches = 1
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched))
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(doubleTapped))
        doubleTap.numberOfTapsRequired = 2
        for gesture in [pan, pinch, doubleTap] {
            gesture.delegate = self
            addGestureRecognizer(gesture)
        }
    }

    @objc private func panned(_ gesture: UIPanGestureRecognizer) {
        let scale = reel.radiansPerPoint(in: bounds.size)
        switch gesture.state {
        case .began:
            panAnchor = .zero
            reel.move { $0.hold() }
        case .changed:
            let now = gesture.translation(in: self)
            let step = SIMD2(Float((now.x - panAnchor.x) * scale), Float((now.y - panAnchor.y) * scale))
            panAnchor = now
            reel.move { $0.drag(by: step) }
        case .ended:
            let speed = gesture.velocity(in: self)
            reel.move { $0.release(speed: SIMD2(Float(speed.x * scale), Float(speed.y * scale))) }
        case .cancelled, .failed:
            reel.move { $0.release(speed: .zero) }
        default:
            break
        }
    }

    @objc private func pinched(_ gesture: UIPinchGestureRecognizer) {
        guard gesture.state == .changed else { return }
        let factor = Float(gesture.scale)
        gesture.scale = 1
        reel.move { $0.scale(by: factor) }
    }

    @objc private func doubleTapped() { reel.move { $0.go(to: BookMotion.home) } }

    func gestureRecognizer(_ gesture: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        gesture.view === other.view
    }

    /// Faire tourner la Bible vers le bas ne doit pas fermer la feuille, ni la
    /// tourner vers la droite revenir en arrière. Le bord de l'écran, lui,
    /// revient toujours.
    func gestureRecognizer(_ gesture: UIGestureRecognizer,
                           shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        other.view !== self && other is UIPanGestureRecognizer
            && !(other is UIScreenEdgePanGestureRecognizer)
    }
}
#endif

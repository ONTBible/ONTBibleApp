#if canImport(AppKit) && !canImport(UIKit)
import AppKit
import QuartzCore
import simd

/// La même Bible sur le Mac : on la tire à la souris, on la rapproche au pavé
/// tactile ou à la molette, un double clic la repose.
final class BookSurface: NSView, BookReelHost {
    let reel = BookReel()
    private var panAnchor = CGPoint.zero

    var metalLayer: CAMetalLayer? { layer as? CAMetalLayer }
    var isInWindow: Bool { window != nil }

    /// Comme sur iOS, les ordonnées descendent : les gestes se lisent pareil.
    override var isFlipped: Bool { true }
    /// Tirer la Bible ne doit pas emporter la fenêtre.
    override var mouseDownCanMoveWindow: Bool { false }

    func makeClock(target: Any, selector: Selector) -> CADisplayLink {
        displayLink(target: target, selector: selector)
    }

    override func makeBackingLayer() -> CALayer {
        let layer = CAMetalLayer()
        BookReel.prepare(layer)
        return layer
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        reel.host = self
        wantsLayer = true
        addGestureRecognizer(NSPanGestureRecognizer(target: self, action: #selector(panned)))
        addGestureRecognizer(NSMagnificationGestureRecognizer(target: self, action: #selector(magnified)))
        let doubleClick = NSClickGestureRecognizer(target: self, action: #selector(doubleClicked))
        doubleClick.numberOfClicksRequired = 2
        addGestureRecognizer(doubleClick)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BookSurface se construit en code") }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        fit()
        reel.refresh()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        fit()
    }

    override func layout() {
        super.layout()
        fit()
    }

    private func fit() {
        reel.resize(to: bounds.size, scale: window?.backingScaleFactor ?? 2)
    }

    // MARK: Mains

    @objc private func panned(_ gesture: NSPanGestureRecognizer) {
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

    @objc private func magnified(_ gesture: NSMagnificationGestureRecognizer) {
        guard gesture.state == .changed else { return }
        let factor = Float(1 + gesture.magnification)
        gesture.magnification = 0
        reel.move { $0.scale(by: factor) }
    }

    override func scrollWheel(with event: NSEvent) {
        let factor = Float(exp(event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 0.004 : 0.08)))
        reel.move { $0.scale(by: factor) }
    }

    @objc private func doubleClicked() { reel.move { $0.go(to: BookMotion.home) } }
}
#endif

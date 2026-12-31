#if canImport(UIKit)
import Metal
import QuartzCore
import UIKit
import simd

/// La couche où la Bible est dessinée. Elle ne demande des images à l'écran que
/// tant que quelque chose bouge et que quelqu'un peut le voir : une Bible
/// immobile ne dessine rien, une Bible cachée non plus.
///
/// Reprise du pot en argile de Pinkha (`PotSurface`).
final class BookSurface: UIView, UIGestureRecognizerDelegate {
    private(set) var motion = BookMotion()

    var isShown = false { didSet { refresh() } }
    var reducesMotion = false {
        didSet {
            motion.turnsByItself = !reducesMotion
            refresh()
        }
    }

    private var studio: BookStudio?
    private var clock: CADisplayLink?
    private var imagesInFlight = 0
    /// Images encore dues alors que rien ne bouge : taille changée, textures
    /// qui finissent d'arriver…
    private var imagesDue = 0
    private var panAnchor = CGPoint.zero

    override class var layerClass: AnyClass { CAMetalLayer.self }
    private var metalLayer: CAMetalLayer? { layer as? CAMetalLayer }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        if let metalLayer {
            metalLayer.device = MTLCreateSystemDefaultDevice()
            metalLayer.pixelFormat = .bgra8Unorm_srgb
            metalLayer.framebufferOnly = false
            metalLayer.isOpaque = false
        }
        addGestures()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BookSurface se construit en code") }

    func present(_ studio: BookStudio) {
        self.studio = studio
        askForImage()
    }

    func move(_ change: (inout BookMotion) -> Void) {
        change(&motion)
        askForImage()
    }

    // MARK: Images

    override func didMoveToWindow() {
        super.didMoveToWindow()
        refresh()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = window?.screen.scale ?? traitCollection.displayScale
        let size = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        guard let metalLayer, metalLayer.drawableSize != size else { return }
        metalLayer.contentsScale = scale
        metalLayer.drawableSize = size
        askForImage()
    }

    private func askForImage() {
        // Les premières images sortent avant que toutes les textures soient prêtes.
        imagesDue = 8
        refresh()
    }

    private func refresh() {
        let needed = isShown && window != nil && studio != nil && (motion.isMoving || imagesDue > 0)
        guard needed != (clock != nil) else { return }
        if needed {
            let clock = CADisplayLink(target: Tick(self), selector: #selector(Tick.fire))
            clock.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 60)
            clock.add(to: .main, forMode: .common)
            self.clock = clock
        } else {
            clock?.invalidate()
            clock = nil
        }
    }

    /// Un `CADisplayLink` retient sa cible : celle-ci ne retient pas la vue.
    private final class Tick: NSObject {
        private weak var surface: BookSurface?
        init(_ surface: BookSurface) { self.surface = surface }
        @MainActor @objc func fire(_ link: CADisplayLink) {
            guard let surface else { return link.invalidate() }
            surface.advance(by: link.targetTimestamp - link.timestamp)
        }
    }

    private func advance(by seconds: CFTimeInterval) {
        motion.advance(by: Float(min(seconds, 0.1)))
        draw()
        refresh()
    }

    private func draw() {
        guard let studio, let metalLayer, imagesInFlight < 2,
              metalLayer.drawableSize.width > 1, metalLayer.drawableSize.height > 1,
              let drawable = metalLayer.nextDrawable() else { return }
        let pose = BookStudio.Pose(orientation: motion.orientation, zoom: motion.zoom,
                                   aspect: Float(metalLayer.drawableSize.width / metalLayer.drawableSize.height))
        imagesInFlight += 1
        let finished = DrawableBox(drawable: drawable)
        do {
            try studio.draw(pose, into: drawable.texture) { [weak self] in
                finished.drawable.present()
                Task { @MainActor in self?.imagesInFlight -= 1 }
            }
            imagesDue = max(imagesDue - 1, 0)
        } catch {
            imagesInFlight -= 1
        }
    }

    /// Un `CAMetalDrawable` peut être présenté depuis n'importe quel fil, mais
    /// ne le dit pas.
    private struct DrawableBox: @unchecked Sendable {
        let drawable: CAMetalDrawable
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

    /// La face suit le doigt : une demi-hauteur sous lui vaut un radian.
    private var radiansPerPoint: CGFloat {
        2 / max(min(bounds.width, bounds.height), 1) / CGFloat(motion.zoom).squareRoot() * 1.4
    }

    @objc private func panned(_ gesture: UIPanGestureRecognizer) {
        let scale = radiansPerPoint
        switch gesture.state {
        case .began:
            panAnchor = .zero
            move { $0.hold() }
        case .changed:
            let now = gesture.translation(in: self)
            let step = SIMD2(Float((now.x - panAnchor.x) * scale), Float((now.y - panAnchor.y) * scale))
            panAnchor = now
            move { $0.drag(by: step) }
        case .ended:
            let speed = gesture.velocity(in: self)
            move { $0.release(speed: SIMD2(Float(speed.x * scale), Float(speed.y * scale))) }
        case .cancelled, .failed:
            move { $0.release(speed: .zero) }
        default:
            break
        }
    }

    @objc private func pinched(_ gesture: UIPinchGestureRecognizer) {
        guard gesture.state == .changed else { return }
        let factor = Float(gesture.scale)
        gesture.scale = 1
        move { $0.scale(by: factor) }
    }

    @objc private func doubleTapped() { move { $0.go(to: BookMotion.home) } }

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

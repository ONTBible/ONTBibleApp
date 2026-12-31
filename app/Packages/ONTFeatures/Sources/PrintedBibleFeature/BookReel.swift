import Metal
import QuartzCore
import simd

/// Ce que la vue d'une plateforme prête à la boucle d'images.
@MainActor
protocol BookReelHost: AnyObject {
    var metalLayer: CAMetalLayer? { get }
    var isInWindow: Bool { get }
    func makeClock(target: Any, selector: Selector) -> CADisplayLink
}

/// La boucle d'images, commune à l'iPhone et au Mac. Elle ne demande des images
/// à l'écran que tant que quelque chose bouge et que quelqu'un peut le voir :
/// une Bible immobile ne dessine rien, une Bible cachée non plus.
///
/// Reprise du pot en argile de Pinkha (`PotSurface`).
@MainActor
final class BookReel {
    private(set) var motion = BookMotion()

    weak var host: BookReelHost?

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

    static func prepare(_ layer: CAMetalLayer) {
        layer.device = MTLCreateSystemDefaultDevice()
        layer.pixelFormat = .bgra8Unorm_srgb
        layer.framebufferOnly = false
        layer.isOpaque = false
    }

    func present(_ studio: BookStudio) {
        self.studio = studio
        askForImage()
    }

    func move(_ change: (inout BookMotion) -> Void) {
        change(&motion)
        askForImage()
    }

    func resize(to bounds: CGSize, scale: CGFloat) {
        let size = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        guard let metalLayer = host?.metalLayer, metalLayer.drawableSize != size else { return }
        metalLayer.contentsScale = scale
        metalLayer.drawableSize = size
        askForImage()
    }

    func askForImage() {
        // Les premières images sortent avant que toutes les textures soient prêtes.
        imagesDue = 8
        refresh()
    }

    func refresh() {
        let needed = isShown && host?.isInWindow == true && studio != nil && (motion.isMoving || imagesDue > 0)
        guard needed != (clock != nil) else { return }
        if needed, let host {
            let clock = host.makeClock(target: Tick(self), selector: #selector(Tick.fire))
            clock.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 60)
            clock.add(to: .main, forMode: .common)
            self.clock = clock
        } else {
            clock?.invalidate()
            clock = nil
        }
    }

    /// Un `CADisplayLink` retient sa cible : celle-ci ne retient pas la boucle.
    private final class Tick: NSObject {
        private weak var reel: BookReel?
        init(_ reel: BookReel) { self.reel = reel }
        @MainActor @objc func fire(_ link: CADisplayLink) {
            guard let reel else { return link.invalidate() }
            reel.advance(by: link.targetTimestamp - link.timestamp)
        }
    }

    private func advance(by seconds: CFTimeInterval) {
        motion.advance(by: Float(min(seconds, 0.1)))
        draw()
        refresh()
    }

    private func draw() {
        guard let studio, let metalLayer = host?.metalLayer, imagesInFlight < 2,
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

    /// La face suit la main : une demi-hauteur sous elle vaut un radian.
    func radiansPerPoint(in size: CGSize) -> CGFloat {
        2 / max(min(size.width, size.height), 1) / CGFloat(motion.zoom).squareRoot() * 1.4
    }
}

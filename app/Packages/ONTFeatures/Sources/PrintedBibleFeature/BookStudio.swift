import CoreGraphics
import Foundation
import Metal
import RealityKit
import simd

/// La Bible, sa lumière et l'appareil. La lumière reste du côté de qui regarde
/// pendant qu'elle tourne : c'est ce qui fait bouger le relief sous l'œil.
@MainActor
final class BookStudio {
    struct Pose: Equatable, Sendable {
        var orientation = BookMotion.home
        var zoom: Float = 1
        /// Largeur de l'image divisée par sa hauteur.
        var aspect: Float = 1
    }

    private let renderer: RealityRenderer
    private let book: Entity
    private let camera = PerspectiveCamera()

    static let fieldOfView: Float = 24
    static let distance: Float = 9.2

    /// `detail` est la hauteur en points de l'image des plats.
    init(shape: BookShape = BookShape(), detail: Int = 1536) async throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw BookError.noGPU }
        let (mesh, skins, surroundings) = try await Task.detached(priority: .userInitiated) {
            (BookMesh(shape: shape),
             try Skins(shape: shape, detail: detail, baker: BookSkin.Baker(device: device)),
             try BookLight.surroundings())
        }.value
        try Task.checkCancellation()

        // Le milieu de l'ensemble, signets compris, au centre de la rotation.
        let lift = SIMD3<Float>(0.06, 0.19, 0)
        let whole = Entity()
        func add(_ part: MeshPart, _ name: String, _ material: any Material) throws {
            let entity = ModelEntity(mesh: try part.resource(named: name), materials: [material])
            entity.position = lift
            whole.addChild(entity)
        }
        try add(mesh.frontBoard, "front-board", try await skins.front.material())
        try add(mesh.backBoard, "back-board", try await skins.back.material())
        try add(mesh.spine, "spine", try await skins.spine.material())
        try add(mesh.pages, "pages", try await skins.pages.material())
        for (index, colour) in [(0, SIMD3<Float>(0.30, 0.05, 0.08)), (1, SIMD3<Float>(0.80, 0.62, 0.30))] {
            var satin = PhysicallyBasedMaterial()
            satin.baseColor = .init(tint: .init(red: CGFloat(colour.x), green: CGFloat(colour.y),
                                               blue: CGFloat(colour.z), alpha: 1))
            satin.roughness = .init(floatLiteral: 0.36)
            satin.metallic = .init(floatLiteral: 0.15)
            try add(mesh.ribbons[index], "ribbon-\(index)", satin)
        }

        book = whole
        renderer = try RealityRenderer()
        renderer.entities.append(book)
        renderer.entities.append(Self.window())
        renderer.entities.append(camera)
        renderer.activeCamera = camera
        renderer.lighting.resource = try await EnvironmentResource(equirectangular: surroundings)
        renderer.lighting.intensityExponent = BookLight.exposure
        renderer.cameraSettings.colorBackground = .color(CGColor(red: 0, green: 0, blue: 0, alpha: 0))
        renderer.cameraSettings.antialiasing = .multisample4X
        renderer.cameraSettings.isToneMappingEnabled = true

        camera.camera.near = 0.1
        camera.camera.far = 40
    }

    func draw(_ pose: Pose, into texture: MTLTexture,
              whenDone: @escaping @Sendable () -> Void) throws {
        book.orientation = pose.orientation
        // Le champ est vertical : sur un écran haut, c'est la largeur qui décide.
        let half = tan(Self.fieldOfView / 2 * .pi / 180) / min(pose.aspect, 1) / pose.zoom
        camera.camera.fieldOfViewInDegrees = atan(half) * 2 * 180 / .pi
        camera.position = [0, 0, Self.distance]

        let output = try RealityRenderer.CameraOutput(.singleProjection(colorTexture: texture))
        try renderer.updateAndRender(deltaTime: 0, cameraOutput: output,
                                     onComplete: { _ in whenDone() })
    }

    /// Une lumière rasante venue du haut à gauche : elle seule porte ombre, et
    /// c'est elle qui fait lire le marquage en creux.
    private static func window() -> DirectionalLight {
        let light = DirectionalLight()
        light.light.color = .init(red: 1, green: 0.94, blue: 0.86, alpha: 1)
        light.light.intensity = BookLight.sun
        light.shadow = .init(shadowProjection: .automatic(maximumDistance: 16), depthBias: 2)
        light.look(at: .zero, from: [-3.8, 3.4, 3.0], relativeTo: nil)
        return light
    }

    private struct Skins: Sendable {
        let front: BookSkin
        let back: BookSkin
        let spine: BookSkin
        let pages: BookSkin

        init(shape: BookShape, detail: Int, baker: BookSkin.Baker) throws {
            let cover = SIMD2(shape.width, shape.height)
            let wide = Int(Float(detail) * shape.width / shape.height)
            front = try .leather(.front(width: wide, height: detail), world: cover, seed: 1, baker: baker)
            back = try .leather(.back(width: wide / 2, height: detail / 2), world: cover, seed: 2, baker: baker)
            // Longueur de l'arc du dos.
            let across = shape.thickness + 1.15 * shape.spineBulge
            let spineArt = try CoverArtwork.spine(width: detail / 2, height: detail,
                                                  across: CGFloat(across), tall: CGFloat(shape.height))
            spine = try .leather(spineArt, world: [across, shape.height], seed: 3, baker: baker)
            pages = try .gilt(width: detail / 2, height: detail / 2,
                              world: [shape.pageThickness, 7.6], baker: baker)
        }
    }
}

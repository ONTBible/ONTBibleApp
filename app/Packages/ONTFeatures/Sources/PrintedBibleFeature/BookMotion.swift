import Foundation
import simd

/// Comment la Bible bouge, sans écran : le doigt, ce qui reste de son élan, la
/// lente rotation, et le chemin vers un côté demandé.
struct BookMotion: Equatable, Sendable {
    /// De trois quarts : la face, et la gouttière dorée à droite.
    static let home = facing(yaw: -0.56)
    static let spine = facing(yaw: .pi / 2 - 0.12)
    static let back = facing(yaw: .pi + 0.45)
    static let foreEdge = facing(yaw: -.pi / 2 + 0.16)
    static let zoomRange: ClosedRange<Float> = 0.7...3.2

    private static func facing(yaw: Float) -> simd_quatf {
        simd_quatf(angle: 0.27, axis: [1, 0, 0]) * simd_quatf(angle: yaw, axis: [0, 1, 0])
    }

    private(set) var orientation = BookMotion.home
    private(set) var zoom: Float = 1
    /// Faux avec « Réduire les animations » : elle ne bouge alors que sous le doigt.
    var turnsByItself = true

    private var spin = SIMD2<Float>.zero
    private var held = false
    private var journey: Journey?

    private struct Journey: Equatable {
        var from: simd_quatf
        var to: simd_quatf
        var fromZoom: Float
        var elapsed: Float = 0
    }

    /// Un tour en quarante secondes environ.
    private static let idleSpeed: Float = 0.16
    private static let friction: Float = 2.1
    private static let journeyDuration: Float = 0.55

    /// Vrai si l'image suivante diffère de celle-ci.
    var isMoving: Bool {
        turnsByItself && !held || spin != .zero || journey != nil
    }

    mutating func hold() {
        held = true
        spin = .zero
        journey = nil
    }

    /// `angle` en radians : vers la droite, puis vers le bas.
    mutating func drag(by angle: SIMD2<Float>) {
        orientation = simd_normalize(Self.turn(angle) * orientation)
    }

    /// `speed` en radians par seconde.
    mutating func release(speed: SIMD2<Float>) {
        held = false
        guard turnsByItself else { return }
        let limit: Float = 14
        let size = simd_length(speed)
        spin = size > limit ? speed * (limit / size) : speed
    }

    mutating func scale(by factor: Float) {
        journey = nil
        zoom = min(max(zoom * factor, Self.zoomRange.lowerBound), Self.zoomRange.upperBound)
    }

    mutating func turnAroundItself(by angle: Float) {
        journey = nil
        orientation = simd_normalize(orientation * simd_quatf(angle: angle, axis: [0, 1, 0]))
    }

    /// Montre un côté, en entier. Sans trajet quand rien ne doit bouger seul.
    mutating func go(to target: simd_quatf) {
        spin = .zero
        guard turnsByItself else {
            orientation = target
            zoom = 1
            return
        }
        journey = Journey(from: orientation, to: target, fromZoom: zoom)
    }

    mutating func advance(by seconds: Float) {
        if var current = journey {
            current.elapsed = min(current.elapsed + seconds / Self.journeyDuration, 1)
            let done = current.elapsed == 1
            let eased = 1 - pow(1 - current.elapsed, 3)
            orientation = done ? current.to : simd_slerp(current.from, current.to, eased)
            zoom = done ? 1 : current.fromZoom + (1 - current.fromZoom) * eased
            journey = done ? nil : current
            return
        }
        guard !held else { return }
        if spin != .zero {
            orientation = simd_normalize(Self.turn(spin * seconds) * orientation)
            spin *= exp(-Self.friction * seconds)
            if simd_length(spin) < 0.02 { spin = .zero }
        }
        if turnsByItself {
            // La lente rotation revient à mesure que l'élan meurt.
            let share = 1 - min(simd_length(spin) / 1.5, 1)
            orientation = simd_normalize(
                orientation * simd_quatf(angle: Self.idleSpeed * share * seconds, axis: [0, 1, 0]))
        }
    }

    private static func turn(_ angle: SIMD2<Float>) -> simd_quatf {
        let size = simd_length(angle)
        guard size > 1e-6 else { return simd_quatf(ix: 0, iy: 0, iz: 0, r: 1) }
        return simd_quatf(angle: size, axis: [angle.y / size, angle.x / size, 0])
    }
}

import Foundation
import RealityKit
import simd

/// Une pièce de la Bible : des triangles et ce qu'il faut pour les habiller.
///
/// Convention commune à toutes les pièces : vue de l'extérieur, `u` croît vers
/// la droite et `v` vers le haut.
struct MeshPart: Sendable {
    var positions: [SIMD3<Float>] = []
    var normals: [SIMD3<Float>] = []
    var tangents: [SIMD3<Float>] = []
    var bitangents: [SIMD3<Float>] = []
    var textureCoordinates: [SIMD2<Float>] = []
    var triangles: [UInt32] = []

    @discardableResult
    mutating func vertex(_ position: SIMD3<Float>, _ normal: SIMD3<Float>,
                         _ tangent: SIMD3<Float>, _ uv: SIMD2<Float>) -> UInt32 {
        positions.append(position)
        normals.append(normal)
        var across = tangent - normal * simd_dot(tangent, normal)
        if simd_length(across) < 1e-4 {
            across = simd_cross([0, 1, 0], normal)
        }
        across = simd_normalize(across)
        tangents.append(across)
        bitangents.append(simd_cross(normal, across))
        textureCoordinates.append(uv)
        return UInt32(positions.count - 1)
    }

    /// Deux triangles, les quatre coins donnés dans le sens direct vu de dehors.
    mutating func quad(_ a: UInt32, _ b: UInt32, _ c: UInt32, _ d: UInt32) {
        triangles += [a, b, c, a, c, d]
    }

    /// Une surface paramétrée, normales prises sur la surface elle-même.
    mutating func grid(columns: Int, rows: Int, _ point: (Float, Float) -> SIMD3<Float>) {
        let first = UInt32(positions.count)
        let step: Float = 1e-3
        for row in 0...rows {
            let v = Float(row) / Float(rows)
            for column in 0...columns {
                let u = Float(column) / Float(columns)
                let along = point(min(u + step, 1), v) - point(max(u - step, 0), v)
                let up = point(u, min(v + step, 1)) - point(u, max(v - step, 0))
                vertex(point(u, v), simd_normalize(simd_cross(along, up)), along, [u, v])
            }
        }
        let stride = UInt32(columns + 1)
        for row in 0..<rows {
            for column in 0..<columns {
                let a = first + UInt32(row) * stride + UInt32(column)
                quad(a, a + 1, a + stride + 1, a + stride)
            }
        }
    }

    /// La même surface vue de l'autre côté.
    var reversed: MeshPart {
        var other = self
        other.normals = normals.map { -$0 }
        other.tangents = tangents.map { -$0 }
        other.triangles = stride(from: 0, to: triangles.count, by: 3).flatMap {
            [triangles[$0], triangles[$0 + 2], triangles[$0 + 1]]
        }
        return other
    }

    mutating func append(_ other: MeshPart) {
        let offset = UInt32(positions.count)
        positions += other.positions
        normals += other.normals
        tangents += other.tangents
        bitangents += other.bitangents
        textureCoordinates += other.textureCoordinates
        triangles += other.triangles.map { $0 + offset }
    }

    @MainActor
    func resource(named name: String) throws -> MeshResource {
        var descriptor = MeshDescriptor(name: name)
        descriptor.positions = MeshBuffer(positions)
        descriptor.normals = MeshBuffer(normals)
        descriptor.tangents = MeshBuffer(tangents)
        descriptor.bitangents = MeshBuffer(bitangents)
        descriptor.textureCoordinates = MeshBuffer(textureCoordinates)
        descriptor.primitives = .triangles(triangles)
        return try MeshResource.generate(from: [descriptor])
    }
}

/// Le contour d'un plat ou du bloc des pages, vu de face, dans le sens direct.
private struct Outline {
    struct Point {
        var place: SIMD2<Float>
        var outward: SIMD2<Float>
    }
    var points: [Point] = []

    /// `spineRadius` arrondit les coins côté dos, `foreRadius` ceux de devant.
    init(left: Float, right: Float, bottom: Float, top: Float,
         spineRadius: Float, foreRadius: Float) {
        let corners: [(SIMD2<Float>, Float, Float)] = [
            ([left + spineRadius, bottom + spineRadius], spineRadius, .pi),
            ([right - foreRadius, bottom + foreRadius], foreRadius, 1.5 * .pi),
            ([right - foreRadius, top - foreRadius], foreRadius, 0),
            ([left + spineRadius, top - spineRadius], spineRadius, 0.5 * .pi),
        ]
        var rounded: [Point] = []
        for (centre, radius, start) in corners {
            for step in 0...10 {
                let angle = start + Float(step) / 10 * .pi / 2
                let outward = SIMD2(cos(angle), sin(angle))
                rounded.append(Point(place: centre + outward * radius, outward: outward))
            }
        }
        // Des points le long des côtés droits, pour que la gouttière se courbe.
        for (index, point) in rounded.enumerated() {
            points.append(point)
            guard index % 11 == 10 else { continue }
            let next = rounded[(index + 1) % rounded.count]
            for step in 1..<24 {
                let share = Float(step) / 24
                points.append(Point(place: simd_mix(point.place, next.place, SIMD2(repeating: share)),
                                    outward: point.outward))
            }
        }
    }
}

/// La Bible fermée, pièce par pièce. La couture des plats est en `x = -largeur/2`,
/// le plat de dessus regarde `+z`.
struct BookMesh: Sendable {
    let frontBoard: MeshPart
    let backBoard: MeshPart
    let spine: MeshPart
    let pages: MeshPart
    let ribbons: [MeshPart]

    init(shape: BookShape) {
        frontBoard = Self.board(shape, front: true)
        backBoard = Self.board(shape, front: false)
        spine = Self.spine(shape)
        pages = Self.pages(shape)
        ribbons = [
            Self.ribbon(shape, from: -0.52, drift: -0.12, depth: 0.20, length: shape.ribbonLength),
            Self.ribbon(shape, from: -0.26, drift: 0.14, depth: -0.06, length: shape.ribbonLength * 0.86),
        ]
    }

    /// Un plat : une face, un chant arrondi, et la contre-face qu'on voit sous
    /// la chasse.
    private static func board(_ shape: BookShape, front: Bool) -> MeshPart {
        let halfWidth = shape.width / 2, halfHeight = shape.height / 2
        let edge = shape.board / 2
        let middle = shape.thickness / 2 - edge
        let side: Float = front ? 1 : -1
        let outline = Outline(left: -halfWidth, right: halfWidth, bottom: -halfHeight, top: halfHeight,
                              spineRadius: 0.012, foreRadius: shape.cornerRadius)
        func uv(_ p: SIMD2<Float>) -> SIMD2<Float> {
            let u = (p.x + halfWidth) / shape.width
            return [front ? u : 1 - u, (p.y + halfHeight) / shape.height]
        }
        let across = SIMD3<Float>(side, 0, 0)

        var part = MeshPart()
        // Les anneaux, de la face (angle 0) à la contre-face (angle π).
        let turns = 8
        var rings: [[UInt32]] = []
        for turn in 0...turns {
            let angle = Float(turn) / Float(turns) * .pi
            rings.append(outline.points.map { point in
                // Côté dos, le plat ne s'arrondit pas : il rejoint le dos sans fente.
                let rounded = min(max(1 + point.outward.x, 0), 1)
                let flat = point.place + point.outward * (edge * (sin(angle) - 1) * rounded)
                let normal = SIMD3(point.outward.x * sin(angle), point.outward.y * sin(angle), side * cos(angle))
                return part.vertex([flat.x, flat.y, side * (middle + edge * cos(angle))],
                                   simd_normalize(normal), across, uv(flat))
            })
        }
        let count = outline.points.count
        func join(_ a: UInt32, _ b: UInt32, _ c: UInt32, _ d: UInt32) {
            if front { part.quad(a, b, c, d) } else { part.quad(a, d, c, b) }
        }
        for turn in 0..<turns {
            for index in 0..<count {
                let next = (index + 1) % count
                join(rings[turn][index], rings[turn + 1][index], rings[turn + 1][next], rings[turn][next])
            }
        }
        for (ring, outside) in [(rings[0], true), (rings[turns], false)] {
            let normal = SIMD3<Float>(0, 0, outside ? side : -side)
            let z = side * (middle + (outside ? edge : -edge))
            let centre = part.vertex([0, 0, z], normal, across, uv(.zero))
            let fan = ring.map { index -> UInt32 in
                let place = part.positions[Int(index)]
                return part.vertex(place, normal, across, uv([place.x, place.y]))
            }
            for index in 0..<count {
                let next = (index + 1) % count
                let direct = outside == front
                part.triangles += [centre, fan[direct ? index : next], fan[direct ? next : index]]
            }
        }
        return part
    }

    /// Le dos arrondi, ses nerfs, et ses deux bouts.
    private static func spine(_ shape: BookShape) -> MeshPart {
        let joint = -shape.width / 2

        let angles = shape.spineArc.angles
        /// `u` mesure une longueur le long du dos, et non un angle.
        func section(_ u: Float, band: Float) -> SIMD2<Float> {
            let at = u * Float(angles.count - 1)
            let low = min(Int(at), angles.count - 2)
            let angle = angles[low] + (angles[low + 1] - angles[low]) * (at - Float(low))
            let place = shape.spineSection(angle)
            // Le nerf s'efface en rejoignant les plats.
            let raised = band * min(pow(max(sin(angle), 0), 0.62) * 1.6, 1)
            return [place.x - raised * sin(angle), place.y - raised * 0.4 * cos(angle)]
        }

        func band(_ v: Float) -> Float {
            BookShape.spineBands.reduce(0) { sum, height in
                let distance = abs(v - height) / 0.014
                return sum + (distance < 1 ? 0.022 * sqrt(1 - distance * distance * distance * distance) : 0)
            }
        }

        var part = MeshPart()
        part.grid(columns: 56, rows: 360) { u, v in
            let place = section(u, band: band(v))
            return [place.x, (v - 0.5) * shape.height, place.y]
        }
        // L'intérieur, qu'on voit par la tête et la queue sous la coiffe.
        part.append(part.reversed)
        for top in [true, false] {
            let y = (top ? 0.5 : -0.5) * shape.height
            let normal = SIMD3<Float>(0, top ? 1 : -1, 0)
            let centre = part.vertex([joint, y, 0], normal, [1, 0, 0], [0.5, 0.01])
            let rim = (0...56).map { step -> UInt32 in
                let place = section(Float(step) / 56, band: 0)
                return part.vertex([place.x, y, place.y], normal, [1, 0, 0], [Float(step) / 56, 0.01])
            }
            for step in 0..<56 {
                part.triangles += [centre, rim[top ? step : step + 1], rim[top ? step + 1 : step]]
            }
        }
        return part
    }

    /// Le bloc des pages : tête, gouttière et queue dorées. `u` traverse
    /// l'épaisseur, `v` court le long du contour.
    private static func pages(_ shape: BookShape) -> MeshPart {
        let halfWidth = shape.width / 2, halfHeight = shape.height / 2
        let right = halfWidth - shape.overhang
        let outline = Outline(left: -halfWidth, right: right,
                              bottom: -halfHeight + shape.overhang, top: halfHeight - shape.overhang,
                              spineRadius: 0.006, foreRadius: shape.cornerRadius - shape.overhang * 0.55)
        var lengths: [Float] = [0]
        for index in outline.points.indices {
            let next = outline.points[(index + 1) % outline.points.count]
            lengths.append(lengths[index] + simd_length(next.place - outline.points[index].place))
        }
        let total = lengths[lengths.count - 1]
        let depth = shape.pageThickness

        func place(_ index: Int, _ u: Float) -> SIMD3<Float> {
            let point = outline.points[index % outline.points.count].place
            let z = (0.5 - u) * depth
            let near = min(max((point.x - (right - 0.45)) / 0.45, 0), 1)
            let hollow = shape.foreEdgeHollow * (1 - pow(2 * u - 1, 2)) * near * near
            return [point.x - hollow, point.y, z]
        }

        var part = MeshPart()
        let columns = 32
        let count = outline.points.count
        for index in 0...count {
            for column in 0...columns {
                let u = Float(column) / Float(columns)
                let across = place(index, min(u + 0.01, 1)) - place(index, max(u - 0.01, 0))
                let along = place(index + 1, u) - place(index + count - 1, u)
                part.vertex(place(index, u), simd_normalize(simd_cross(across, along)), across,
                            [u, lengths[index] / total])
            }
        }
        let stride = UInt32(columns + 1)
        for index in 0..<count {
            for column in 0..<columns {
                let a = UInt32(index) * stride + UInt32(column)
                part.quad(a, a + 1, a + stride + 1, a + stride)
            }
        }
        return part
    }

    /// Un signet qui sort par la queue, fendu en biais.
    private static func ribbon(_ shape: BookShape, from x: Float, drift: Float,
                               depth: Float, length: Float) -> MeshPart {
        let top = -shape.height / 2 + shape.overhang + 0.03
        let drop = length + shape.overhang
        let width: Float = 0.10
        var part = MeshPart()
        part.grid(columns: 6, rows: 40) { u, v in
            // `v` monte : 0 est la pointe.
            let fallen = 1 - v
            let tip = v < 1e-4 ? (u - 0.5) * 0.07 : 0
            return [x + drift * fallen * fallen + (u - 0.5) * width,
                    top - drop * fallen + tip,
                    depth + 0.045 * sin(fallen * 4.2) * fallen + 0.008 * sin(u * .pi)]
        }
        part.append(part.reversed)
        return part
    }
}

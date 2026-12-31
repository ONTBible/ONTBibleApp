package com.labibleont.ont.features.printedbible

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

/** Un point ou une direction. */
internal data class Vec3(val x: Float, val y: Float, val z: Float) {
    operator fun plus(o: Vec3) = Vec3(x + o.x, y + o.y, z + o.z)
    operator fun minus(o: Vec3) = Vec3(x - o.x, y - o.y, z - o.z)
    operator fun times(k: Float) = Vec3(x * k, y * k, z * k)
    operator fun unaryMinus() = Vec3(-x, -y, -z)
    infix fun dot(o: Vec3) = x * o.x + y * o.y + z * o.z
    infix fun cross(o: Vec3) = Vec3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x)
    val length: Float get() = sqrt(this dot this)
    fun normalized(): Vec3 = length.let { if (it < 1e-9f) this else this * (1 / it) }
}

/**
 * Une pièce de la Bible : des triangles et ce qu'il faut pour les habiller.
 *
 * Convention commune à toutes les pièces : vue de l'extérieur, `u` croît vers la
 * droite et `v` vers le haut. La bitangente se déduit au rendu (normale ∧
 * tangente).
 */
internal class MeshPart {
    val positions = ArrayList<Vec3>()
    val normals = ArrayList<Vec3>()
    val tangents = ArrayList<Vec3>()
    val u = ArrayList<Float>()
    val v = ArrayList<Float>()
    val triangles = ArrayList<Int>()

    fun vertex(position: Vec3, normal: Vec3, tangent: Vec3, s: Float, t: Float): Int {
        positions += position
        normals += normal
        var across = tangent - normal * (tangent dot normal)
        if (across.length < 1e-4f) across = Vec3(0f, 1f, 0f) cross normal
        tangents += across.normalized()
        u += s
        v += t
        return positions.lastIndex
    }

    fun triangle(a: Int, b: Int, c: Int) {
        triangles += a
        triangles += b
        triangles += c
    }

    /** Deux triangles, les quatre coins donnés dans le sens direct vu de dehors. */
    fun quad(a: Int, b: Int, c: Int, d: Int) {
        triangle(a, b, c)
        triangle(a, c, d)
    }

    /** Une surface paramétrée, normales prises sur la surface elle-même. */
    fun grid(columns: Int, rows: Int, point: (Float, Float) -> Vec3) {
        val first = positions.size
        val step = 1e-3f
        for (row in 0..rows) {
            val t = row.toFloat() / rows
            for (column in 0..columns) {
                val s = column.toFloat() / columns
                val along = point(min(s + step, 1f), t) - point(max(s - step, 0f), t)
                val up = point(s, min(t + step, 1f)) - point(s, max(t - step, 0f))
                vertex(point(s, t), (along cross up).normalized(), along, s, t)
            }
        }
        val stride = columns + 1
        for (row in 0 until rows) {
            for (column in 0 until columns) {
                val a = first + row * stride + column
                quad(a, a + 1, a + stride + 1, a + stride)
            }
        }
    }

    /** La même surface vue de l'autre côté, ajoutée à celle-ci. */
    fun doubleSided() {
        val offset = positions.size
        for (i in 0 until offset) {
            positions += positions[i]
            normals += -normals[i]
            tangents += -tangents[i]
            u += u[i]
            v += v[i]
        }
        for (i in 0 until triangles.size step 3) {
            triangle(triangles[i] + offset, triangles[i + 2] + offset, triangles[i + 1] + offset)
        }
    }

    /** `position(3) normale(3) tangente(3) uv(2)` par sommet. */
    fun interleaved(shift: Vec3): FloatArray {
        val out = FloatArray(positions.size * FLOATS_PER_VERTEX)
        var at = 0
        for (i in positions.indices) {
            val p = positions[i] + shift
            for (value in floatArrayOf(p.x, p.y, p.z, normals[i].x, normals[i].y, normals[i].z, tangents[i].x, tangents[i].y, tangents[i].z, u[i], v[i])) {
                out[at++] = value
            }
        }
        return out
    }

    companion object {
        const val FLOATS_PER_VERTEX = 11
    }
}

/** La Bible fermée, pièce par pièce. La couture des plats est en `x = -largeur/2`, le plat de dessus regarde `+z`. */
internal class BookMesh(shape: BookShape = BookShape()) {
    val frontBoard: MeshPart = board(shape, front = true)
    val backBoard: MeshPart = board(shape, front = false)
    val spine: MeshPart = spine(shape)
    val pages: MeshPart = pages(shape)
    val ribbons: List<MeshPart> = listOf(
        ribbon(shape, from = -0.52f, drift = -0.12f, depth = 0.20f, length = shape.ribbonLength),
        ribbon(shape, from = -0.26f, drift = 0.14f, depth = -0.06f, length = shape.ribbonLength * 0.86f),
    )

    /** Le contour d'un plat ou du bloc des pages, vu de face, dans le sens direct. */
    private class Corner(val x: Float, val y: Float, val outX: Float, val outY: Float)

    /** [spineRadius] arrondit les coins côté dos, [foreRadius] ceux de devant. */
    private fun outline(left: Float, right: Float, bottom: Float, top: Float, spineRadius: Float, foreRadius: Float): List<Corner> {
        val corners = listOf(
            listOf(left + spineRadius, bottom + spineRadius, spineRadius, PI.toFloat()),
            listOf(right - foreRadius, bottom + foreRadius, foreRadius, 1.5f * PI.toFloat()),
            listOf(right - foreRadius, top - foreRadius, foreRadius, 0f),
            listOf(left + spineRadius, top - spineRadius, spineRadius, 0.5f * PI.toFloat()),
        )
        val rounded = corners.flatMap { (cx, cy, radius, start) ->
            (0..10).map { step ->
                val angle = start + step / 10f * PI.toFloat() / 2
                Corner(cx + cos(angle) * radius, cy + sin(angle) * radius, cos(angle), sin(angle))
            }
        }
        // Des points le long des côtés droits, pour que la gouttière se courbe.
        return buildList {
            rounded.forEachIndexed { index, point ->
                add(point)
                if (index % 11 != 10) return@forEachIndexed
                val next = rounded[(index + 1) % rounded.size]
                for (step in 1 until 24) {
                    val share = step / 24f
                    add(Corner(point.x + (next.x - point.x) * share, point.y + (next.y - point.y) * share, point.outX, point.outY))
                }
            }
        }
    }

    /** Un plat : une face, un chant arrondi, et la contre-face qu'on voit sous la chasse. */
    private fun board(shape: BookShape, front: Boolean): MeshPart {
        val halfWidth = shape.width / 2
        val halfHeight = shape.height / 2
        val edge = shape.board / 2
        val middle = shape.thickness / 2 - edge
        val side = if (front) 1f else -1f
        val outline = outline(-halfWidth, halfWidth, -halfHeight, halfHeight, spineRadius = 0.012f, foreRadius = shape.cornerRadius)
        fun s(x: Float) = ((x + halfWidth) / shape.width).let { if (front) it else 1 - it }
        fun t(y: Float) = (y + halfHeight) / shape.height
        val across = Vec3(side, 0f, 0f)

        val part = MeshPart()
        // Les anneaux, de la face (angle 0) à la contre-face (angle π).
        val turns = 8
        val rings = (0..turns).map { turn ->
            val angle = turn.toFloat() / turns * PI.toFloat()
            outline.map { point ->
                // Côté dos, le plat ne s'arrondit pas : il rejoint le dos sans fente.
                val rounded = (1 + point.outX).coerceIn(0f, 1f)
                val reach = edge * (sin(angle) - 1) * rounded
                val x = point.x + point.outX * reach
                val y = point.y + point.outY * reach
                val normal = Vec3(point.outX * sin(angle), point.outY * sin(angle), side * cos(angle))
                part.vertex(Vec3(x, y, side * (middle + edge * cos(angle))), normal.normalized(), across, s(x), t(y))
            }
        }
        val count = outline.size
        for (turn in 0 until turns) {
            for (index in 0 until count) {
                val next = (index + 1) % count
                val a = rings[turn][index]
                val b = rings[turn + 1][index]
                val c = rings[turn + 1][next]
                val d = rings[turn][next]
                if (front) part.quad(a, b, c, d) else part.quad(a, d, c, b)
            }
        }
        for ((ring, outside) in listOf(rings[0] to true, rings[turns] to false)) {
            val normal = Vec3(0f, 0f, if (outside) side else -side)
            val z = side * (middle + if (outside) edge else -edge)
            val centre = part.vertex(Vec3(0f, 0f, z), normal, across, s(0f), t(0f))
            val fan = ring.map { index ->
                val place = part.positions[index]
                part.vertex(place, normal, across, s(place.x), t(place.y))
            }
            for (index in 0 until count) {
                val next = (index + 1) % count
                val direct = outside == front
                part.triangle(centre, fan[if (direct) index else next], fan[if (direct) next else index])
            }
        }
        return part
    }

    /** Le dos arrondi, ses nerfs, et ses deux bouts. */
    private fun spine(shape: BookShape): MeshPart {
        val joint = -shape.width / 2
        val angles = shape.spineArc().angles
        /** `s` mesure une longueur le long du dos, et non un angle. */
        fun section(s: Float, band: Float): Pair<Float, Float> {
            val at = s * (angles.size - 1)
            val low = min(at.toInt(), angles.size - 2)
            val angle = angles[low] + (angles[low + 1] - angles[low]) * (at - low)
            val (x, z) = shape.spineSection(angle)
            // Le nerf s'efface en rejoignant les plats.
            val raised = band * min(max(sin(angle), 0f).pow(0.62f) * 1.6f, 1f)
            return (x - raised * sin(angle)) to (z - raised * 0.4f * cos(angle))
        }
        fun band(t: Float): Float = BookShape.SPINE_BANDS.fold(0f) { sum, height ->
            val distance = abs(t - height) / 0.014f
            sum + if (distance < 1) 0.022f * sqrt(1 - distance * distance * distance * distance) else 0f
        }

        val part = MeshPart()
        part.grid(columns = 56, rows = 360) { s, t ->
            val (x, z) = section(s, band(t))
            Vec3(x, (t - 0.5f) * shape.height, z)
        }
        // L'intérieur, qu'on voit par la tête et la queue sous la coiffe.
        part.doubleSided()
        for (top in listOf(true, false)) {
            val y = (if (top) 0.5f else -0.5f) * shape.height
            val normal = Vec3(0f, if (top) 1f else -1f, 0f)
            val centre = part.vertex(Vec3(joint, y, 0f), normal, Vec3(1f, 0f, 0f), 0.5f, 0.01f)
            val rim = (0..56).map { step ->
                val (x, z) = section(step / 56f, 0f)
                part.vertex(Vec3(x, y, z), normal, Vec3(1f, 0f, 0f), step / 56f, 0.01f)
            }
            for (step in 0 until 56) {
                part.triangle(centre, rim[if (top) step else step + 1], rim[if (top) step + 1 else step])
            }
        }
        return part
    }

    /** Le bloc des pages : tête, gouttière et queue dorées. `u` traverse l'épaisseur, `v` court le long du contour. */
    private fun pages(shape: BookShape): MeshPart {
        val halfWidth = shape.width / 2
        val halfHeight = shape.height / 2
        val right = halfWidth - shape.overhang
        val outline = outline(
            -halfWidth, right, -halfHeight + shape.overhang, halfHeight - shape.overhang,
            spineRadius = 0.006f, foreRadius = shape.cornerRadius - shape.overhang * 0.55f,
        )
        val lengths = FloatArray(outline.size + 1)
        outline.forEachIndexed { index, point ->
            val next = outline[(index + 1) % outline.size]
            lengths[index + 1] = lengths[index] + hypot(next.x - point.x, next.y - point.y)
        }
        val total = lengths.last()
        val depth = shape.pageThickness

        fun place(index: Int, s: Float): Vec3 {
            val point = outline[index % outline.size]
            val z = (0.5f - s) * depth
            val near = ((point.x - (right - 0.45f)) / 0.45f).coerceIn(0f, 1f)
            val hollow = shape.foreEdgeHollow * (1 - (2 * s - 1) * (2 * s - 1)) * near * near
            return Vec3(point.x - hollow, point.y, z)
        }

        val part = MeshPart()
        val columns = 32
        val count = outline.size
        for (index in 0..count) {
            for (column in 0..columns) {
                val s = column.toFloat() / columns
                val across = place(index, min(s + 0.01f, 1f)) - place(index, max(s - 0.01f, 0f))
                val along = place(index + 1, s) - place(index + count - 1, s)
                part.vertex(place(index, s), (across cross along).normalized(), across, s, lengths[index] / total)
            }
        }
        val stride = columns + 1
        for (index in 0 until count) {
            for (column in 0 until columns) {
                val a = index * stride + column
                part.quad(a, a + 1, a + stride + 1, a + stride)
            }
        }
        return part
    }

    /** Un signet qui sort par la queue, fendu en biais. */
    private fun ribbon(shape: BookShape, from: Float, drift: Float, depth: Float, length: Float): MeshPart {
        val top = -shape.height / 2 + shape.overhang + 0.03f
        val drop = length + shape.overhang
        val width = 0.10f
        val part = MeshPart()
        part.grid(columns = 6, rows = 40) { s, t ->
            // `t` monte : 0 est la pointe.
            val fallen = 1 - t
            val tip = if (t < 1e-4f) (s - 0.5f) * 0.07f else 0f
            Vec3(
                from + drift * fallen * fallen + (s - 0.5f) * width,
                top - drop * fallen + tip,
                depth + 0.045f * sin(fallen * 4.2f) * fallen + 0.008f * sin(s * PI.toFloat()),
            )
        }
        part.doubleSided()
        return part
    }
}

package com.labibleont.ont.features.printedbible

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs
import kotlin.math.hypot

/** La Bible imprimée, sans écran : ses cotes, son maillage, son mouvement (#1227). */
class PrintedBibleTest {
    private val mesh = BookMesh()
    private val parts = listOf(mesh.frontBoard, mesh.backBoard, mesh.spine, mesh.pages) + mesh.ribbons

    @Test
    fun `chaque piece se tient`() {
        for (part in parts) {
            assertTrue(part.triangles.isNotEmpty())
            assertTrue(part.triangles.all { it in part.positions.indices })
            assertTrue(part.normals.all { abs(it.length - 1) < 0.01f })
            assertTrue(part.tangents.all { abs(it.length - 1) < 0.01f })
        }
    }

    @Test
    fun `les plats regardent dehors`() {
        for ((board, side) in listOf(mesh.frontBoard to 1f, mesh.backBoard to -1f)) {
            val (a, b, c) = board.triangles.takeLast(3).map { board.positions[it] }
            // La contre-face, dernière posée, regarde vers l'intérieur du livre.
            assertTrue(((b - a) cross (c - a)).z * side < 0)
        }
    }

    @Test
    fun `le dos se mesure le long de sa courbe`() {
        val shape = BookShape()
        val arc = shape.spineArc()
        val steps = (1 until arc.angles.size).map { i ->
            val (x, z) = shape.spineSection(arc.angles[i])
            val (bx, bz) = shape.spineSection(arc.angles[i - 1])
            hypot(x - bx, z - bz)
        }
        // Les bouts sont exclus : la section y part à la verticale. La montagne et
        // les filets sont entre les deux.
        val middle = steps.subList(steps.size / 10, steps.size - steps.size / 10)
        assertTrue(middle.max() < middle.min() * 1.05f)
    }

    @Test
    fun `la montagne tient dans son dessin`() {
        val points = MountainMark.commands().flatMap { it.points.toList().chunked(2) }
        assertTrue(points.all { (x, y) -> x in -1f..MountainMark.WIDTH + 1 && y in -1f..MountainMark.HEIGHT + 1 })
        assertTrue(points.maxOf { it[0] } > MountainMark.WIDTH - 2)
    }

    @Test
    fun `animations retirees, elle ne bouge que sous le doigt`() {
        val motion = BookMotion().apply { turnsByItself = false }
        motion.advance(1f)
        assertEquals(BookMotion.HOME, motion.orientation)
        motion.release(8f, 0f)
        assertFalse(motion.isMoving)
        motion.goTo(BookMotion.SPINE)
        assertEquals(BookMotion.SPINE, motion.orientation)
        assertFalse(motion.isMoving)
    }

    @Test
    fun `sinon elle tourne, et rejoint le cote demande`() {
        val motion = BookMotion()
        motion.advance(0.1f)
        assertTrue(motion.orientation != BookMotion.HOME)
        motion.scale(2f)
        motion.goTo(BookMotion.BACK)
        repeat(10) { motion.advance(0.1f) }
        // Arrivée, la lente rotation a repris : on reste tout près.
        assertEquals(1f, motion.zoom, 0f)
        val near = BookMotion.BACK.run { x * motion.orientation.x + y * motion.orientation.y + z * motion.orientation.z + w * motion.orientation.w }
        assertTrue(abs(near) > 0.99f)
    }

    @Test
    fun `le grossissement est borne`() {
        val motion = BookMotion()
        motion.scale(100f)
        assertEquals(3.2f, motion.zoom, 0f)
        motion.scale(0.001f)
        assertEquals(0.7f, motion.zoom, 0f)
    }
}

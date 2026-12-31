package com.labibleont.ont.features.printedbible

import kotlin.math.PI
import kotlin.math.acos
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.hypot
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/** Une rotation. `a * b` applique d'abord [b]. */
internal data class Quat(val x: Float, val y: Float, val z: Float, val w: Float) {
    operator fun times(o: Quat) = Quat(
        w * o.x + x * o.w + y * o.z - z * o.y,
        w * o.y - x * o.z + y * o.w + z * o.x,
        w * o.z + x * o.y - y * o.x + z * o.w,
        w * o.w - x * o.x - y * o.y - z * o.z,
    )

    fun normalized(): Quat {
        val n = sqrt(x * x + y * y + z * z + w * w)
        return Quat(x / n, y / n, z / n, w / n)
    }

    /** Matrice 4×4 en colonnes, comme OpenGL la lit. */
    fun matrix(): FloatArray = floatArrayOf(
        1 - 2 * (y * y + z * z), 2 * (x * y + z * w), 2 * (x * z - y * w), 0f,
        2 * (x * y - z * w), 1 - 2 * (x * x + z * z), 2 * (y * z + x * w), 0f,
        2 * (x * z + y * w), 2 * (y * z - x * w), 1 - 2 * (x * x + y * y), 0f,
        0f, 0f, 0f, 1f,
    )

    /** Le plus court chemin de `this` à [to]. */
    fun slerp(to: Quat, share: Float): Quat {
        var dot = x * to.x + y * to.y + z * to.z + w * to.w
        val end = if (dot < 0) Quat(-to.x, -to.y, -to.z, -to.w) else to
        dot = min(if (dot < 0) -dot else dot, 1f)
        val angle = acos(dot)
        if (angle < 1e-4f) return end
        val a = sin((1 - share) * angle) / sin(angle)
        val b = sin(share * angle) / sin(angle)
        return Quat(a * x + b * end.x, a * y + b * end.y, a * z + b * end.z, a * w + b * end.w).normalized()
    }

    companion object {
        val IDENTITY = Quat(0f, 0f, 0f, 1f)

        fun around(angle: Float, axisX: Float, axisY: Float, axisZ: Float): Quat {
            val s = sin(angle / 2)
            return Quat(axisX * s, axisY * s, axisZ * s, cos(angle / 2))
        }
    }
}

/**
 * Comment la Bible bouge, sans écran : le doigt, ce qui reste de son élan, la
 * lente rotation, et le chemin vers un côté demandé (iOS `BookMotion`).
 */
internal class BookMotion {
    var orientation: Quat = HOME
        private set
    var zoom: Float = 1f
        private set

    /** Faux avec les animations retirées : elle ne bouge alors que sous le doigt. */
    var turnsByItself = true

    private var spinX = 0f
    private var spinY = 0f
    private var held = false
    private var journey: Journey? = null

    private class Journey(val from: Quat, val to: Quat, val fromZoom: Float, var elapsed: Float = 0f)

    private val spinning: Boolean get() = spinX != 0f || spinY != 0f

    /** Vrai si l'image suivante diffère de celle-ci. */
    val isMoving: Boolean get() = (turnsByItself && !held) || spinning || journey != null

    fun hold() {
        held = true
        stop()
        journey = null
    }

    /** Angles en radians : vers la droite, puis vers le bas. */
    fun drag(right: Float, down: Float) {
        orientation = (turn(right, down) * orientation).normalized()
    }

    /** Vitesses en radians par seconde. */
    fun release(right: Float, down: Float) {
        held = false
        if (!turnsByItself) return
        val size = hypot(right, down)
        val scale = if (size > SPIN_LIMIT) SPIN_LIMIT / size else 1f
        spinX = right * scale
        spinY = down * scale
    }

    fun scale(factor: Float) {
        journey = null
        zoom = (zoom * factor).coerceIn(ZOOM_RANGE)
    }

    fun turnAroundItself(angle: Float) {
        journey = null
        orientation = (orientation * Quat.around(angle, 0f, 1f, 0f)).normalized()
    }

    /** Montre un côté, en entier. Sans trajet quand rien ne doit bouger seul. */
    fun goTo(target: Quat) {
        stop()
        if (!turnsByItself) {
            orientation = target
            zoom = 1f
            return
        }
        journey = Journey(orientation, target, zoom)
    }

    fun advance(seconds: Float) {
        journey?.let { current ->
            current.elapsed = min(current.elapsed + seconds / JOURNEY_SECONDS, 1f)
            val done = current.elapsed == 1f
            val left = 1 - current.elapsed
            val eased = 1 - left * left * left
            orientation = if (done) current.to else current.from.slerp(current.to, eased)
            zoom = if (done) 1f else current.fromZoom + (1 - current.fromZoom) * eased
            if (done) journey = null
            return
        }
        if (held) return
        if (spinning) {
            orientation = (turn(spinX * seconds, spinY * seconds) * orientation).normalized()
            val decay = exp(-FRICTION * seconds)
            spinX *= decay
            spinY *= decay
            if (hypot(spinX, spinY) < 0.02f) stop()
        }
        if (turnsByItself) {
            // La lente rotation revient à mesure que l'élan meurt.
            val share = 1 - min(hypot(spinX, spinY) / 1.5f, 1f)
            orientation = (orientation * Quat.around(IDLE_SPEED * share * seconds, 0f, 1f, 0f)).normalized()
        }
    }

    private fun stop() {
        spinX = 0f
        spinY = 0f
    }

    private fun turn(right: Float, down: Float): Quat {
        val size = hypot(right, down)
        return if (size <= 1e-6f) Quat.IDENTITY else Quat.around(size, down / size, right / size, 0f)
    }

    companion object {
        /** De trois quarts : la face, et la gouttière dorée à droite. */
        val HOME = facing(-0.56f)
        val SPINE = facing(PI.toFloat() / 2 - 0.12f)
        val BACK = facing(PI.toFloat() + 0.45f)
        val FORE_EDGE = facing(-PI.toFloat() / 2 + 0.16f)
        val ZOOM_RANGE = 0.7f..3.2f

        /** Un tour en quarante secondes environ. */
        private const val IDLE_SPEED = 0.16f
        private const val FRICTION = 2.1f
        private const val SPIN_LIMIT = 14f
        private const val JOURNEY_SECONDS = 0.55f

        private fun facing(yaw: Float) = Quat.around(0.27f, 1f, 0f, 0f) * Quat.around(yaw, 0f, 1f, 0f)
    }
}

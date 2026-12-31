package com.labibleont.ont.features.printedbible

import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.pow
import kotlin.math.sin

/**
 * Les cotes de la Bible imprimée, en unités du modèle : 1 = 10 cm (iOS
 * `BookShape`). L'épaisseur, 11 cm, est le choix de Gloire : le texte de l'ONT
 * est bien plus long que celui de la bible de référence.
 */
internal data class BookShape(
    val width: Float = 1.99f,
    val height: Float = 2.16f,
    val thickness: Float = 1.10f,
    /** Épaisseur d'un plat. */
    val board: Float = 0.055f,
    /** Ce dont les plats dépassent du bloc des pages. */
    val overhang: Float = 0.055f,
    val cornerRadius: Float = 0.12f,
    /** Arrondi du dos, vers l'extérieur. */
    val spineBulge: Float = 0.17f,
    /** Gouttière : le creux de la tranche de devant. */
    val foreEdgeHollow: Float = 0.075f,
) {
    val pageThickness: Float get() = thickness - 2 * board
    val ribbonLength: Float get() = 0.56f

    /** La section du dos, `(x, z)`, à [angle] : 0 au plat de dessous, π à celui de dessus. */
    fun spineSection(angle: Float): Pair<Float, Float> {
        val swell = max(sin(angle), 0f).pow(0.62f)
        return (-width / 2 - spineBulge * swell) to (-(thickness / 2) * cos(angle))
    }

    /**
     * La longueur du dos d'un plat à l'autre, et l'angle de points espacés
     * **également le long de cette longueur**. Sans cela, ce qui est marqué au
     * milieu du dos s'élargit d'un tiers.
     */
    fun spineArc(): SpineArc {
        val steps = 512
        val lengths = FloatArray(steps + 1)
        for (step in 1..steps) {
            val (x, z) = spineSection(step.toFloat() / steps * PI.toFloat())
            val (bx, bz) = spineSection((step - 1).toFloat() / steps * PI.toFloat())
            lengths[step] = lengths[step - 1] + hypot(x - bx, z - bz)
        }
        val total = lengths[steps]
        var step = 1
        val angles = FloatArray(steps + 1) { share ->
            val target = total * share / steps
            while (step < steps && lengths[step] < target) step++
            val span = lengths[step] - lengths[step - 1]
            val within = if (span > 0) ((target - lengths[step - 1]) / span).coerceIn(0f, 1f) else 0f
            (step - 1 + within) / steps * PI.toFloat()
        }
        return SpineArc(total, angles)
    }

    class SpineArc(val length: Float, val angles: FloatArray)

    companion object {
        /** Hauteurs des nerfs du dos, en part de la hauteur depuis le bas. */
        val SPINE_BANDS = floatArrayOf(0.075f, 0.235f, 0.585f, 0.805f, 0.925f)
    }
}

package com.labibleont.ont.kit.reader

import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.roundToInt

/**
 * **Où se pose la page de groupe qu'on lâche** (iOS `GroupPaging`). Les
 * positions sont des rangs : 2,4, c'est 40 % du chemin entre 2 et 3.
 */
public object GroupPaging {
    /** Au-delà, en pages par seconde, le geste est un lancer : il emporte la page même courte. */
    public const val FLICK: Float = 0.7f

    /**
     * [heading] : le rang où la page était, ou allait, quand le doigt l'a prise
     * — deux lancers rapprochés avancent donc de deux groupes. [velocity] est en
     * pages par seconde, positive vers la suite.
     */
    public fun landing(heading: Int, position: Float, velocity: Float, count: Int): Int {
        val chosen = when {
            velocity > FLICK -> maxOf(heading + 1, ceil(position).toInt())
            velocity < -FLICK -> minOf(heading - 1, floor(position).toInt())
            else -> position.roundToInt()
        }
        return chosen.coerceIn(0, (count - 1).coerceAtLeast(0))
    }
}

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

    /** Ce que l'élan ajoute au geste avant de juger une création. */
    private const val CARRY = 0.2f

    /**
     * **Le cran du groupe neuf** : passé 80 % du chemin, il vient de lui-même ;
     * au retour, il ne lâche qu'un rien plus bas, pour ne pas trembler à la
     * limite (iOS #1311).
     */
    private const val CATCHING_PULL = 0.8f
    private const val LETTING_GO_PULL = 0.77f

    /** [pull] : 0, le dernier groupe couvre tout ; 1, il est parti. */
    public fun isAttracted(pull: Float, already: Boolean): Boolean =
        pull >= if (already) LETTING_GO_PULL else CATCHING_PULL

    /**
     * [heading] : le rang où la page était, ou allait, quand le doigt l'a prise
     * — deux lancers rapprochés avancent donc de deux groupes. [velocity] est en
     * pages par seconde, positive vers la suite. [canCreate] : tirer après le
     * dernier groupe en crée un, et le rang rendu est alors [count].
     */
    public fun landing(
        heading: Int,
        position: Float,
        velocity: Float,
        count: Int,
        isAttracted: Boolean = false,
        canCreate: Boolean = false,
    ): Int {
        val last = (count - 1).coerceAtLeast(0)
        // Ce qu'on voit décide : attiré, le groupe naît. Un lancer peut aussi
        // l'emporter jusqu'au cran, s'il l'a déjà bien découvert.
        if (canCreate && position > last) {
            if (velocity <= -FLICK) return last
            val pull = position - last
            val thrownThere = pull >= 0.3f && pull + velocity * CARRY >= CATCHING_PULL
            return if (isAttracted || thrownThere) last + 1 else last
        }
        val chosen = when {
            velocity > FLICK -> maxOf(heading + 1, ceil(position).toInt())
            velocity < -FLICK -> minOf(heading - 1, floor(position).toInt())
            else -> position.roundToInt()
        }
        return chosen.coerceIn(0, last)
    }
}

package com.labibleont.ont.designsystem.motion

import androidx.compose.foundation.background
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.dp

/**
 * Un geste de retour en cours, au doigt : jusqu'où il est allé, de quel bord il
 * part, et une fois lâché, où en est l'effacement de l'écran qu'on quitte.
 */
public data class BackGesture(
    val progress: Float,
    val fromRightEdge: Boolean,
    /** De 0 à 1 une fois le geste lâché, le temps que l'écran courant s'efface. */
    val exit: Float = 0f,
)

/** Le temps que met l'écran quitté à s'effacer, une fois le geste lâché. */
public const val BACK_EXIT_MILLIS: Int = 160

/**
 * **L'écran qu'on quitte**, selon le retour prédictif de Material 3 : il
 * rétrécit jusqu'à 90 %, glisse du côté du geste et s'arrondit, puis s'efface
 * au lâcher.
 *
 * Une seule écriture pour tous les écrans qui se quittent d'un geste — la
 * lecture, le sélecteur, la page d'une ḥuqqah —, pour qu'ils reculent tous de
 * la même façon.
 */
public fun Modifier.leavingOnBack(gesture: BackGesture?): Modifier =
    if (gesture == null) {
        this
    } else {
        graphicsLayer {
            val p = gesture.progress
            val scale = 1f - 0.1f * p
            scaleX = scale
            scaleY = scale
            val shift = (size.width / 20f - 8.dp.toPx()).coerceAtLeast(0f) * p
            translationX = if (gesture.fromRightEdge) -shift else shift
            shape = RoundedCornerShape((32f * p).dp)
            clip = true
            alpha = 1f - gesture.exit
        }
    }

/**
 * **L'écran où l'on revient**, dessiné sous celui qu'on quitte : un voile qui
 * s'éclaircit à mesure que le doigt avance. À poser sur un calque qui couvre
 * l'écran de destination.
 */
public fun Modifier.revealedOnBack(gesture: BackGesture): Modifier =
    background(Color.Black.copy(alpha = 0.32f * (1f - gesture.progress)))

package com.labibleont.ont.features.recents

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import kotlin.math.roundToInt
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withTimeoutOrNull

/** Passé ce délai, l'image part même si la page n'a rien dit. */
private const val COVER_LIMIT_MS = 1_500L

/**
 * **L'image d'une carte, restée par-dessus la page qui arrive** (iOS #1272) :
 * sans elle, on entrevoyait le haut du chapitre avant le saut au verset. Elle
 * part quand la page dit qu'elle est posée, au lieu de partir à heure fixe.
 */
@Stable
public class ArrivalCover internal constructor(
    internal val picture: PagePicture,
    /** Où la dessiner, en coordonnées de la racine. */
    internal val left: Float,
    internal val top: Float,
    internal val width: Float,
    public val chapterId: String?,
    public val chuqqahId: String?,
) {
    internal var settled by mutableStateOf(false)
        private set

    /** La page est à sa place, sous l'image. */
    public fun settle() {
        settled = true
    }
}

/** La couche qui porte [cover] au-dessus de la page ; [onGone] la retire. */
@Composable
public fun ArrivalCoverLayer(cover: ArrivalCover, onGone: () -> Unit, modifier: Modifier = Modifier) {
    val theme = LocalReadingTheme.current
    var origin by remember { mutableStateOf(Offset.Zero) }
    val opacity = remember(cover) { Animatable(1f) }
    LaunchedEffect(cover) {
        withTimeoutOrNull(COVER_LIMIT_MS) { snapshotFlow { cover.settled }.first { it } }
        // La position visée n'est peinte qu'à l'image d'après.
        withFrameNanos {}
        withFrameNanos {}
        opacity.animateTo(0f, tween(140))
        onGone()
    }
    Box(
        modifier
            .onGloballyPositioned { origin = it.positionInRoot() }
            .graphicsLayer { alpha = opacity.value }
            .clipToBounds()
            .pointerInput(Unit) {
                awaitPointerEventScope {
                    while (true) awaitPointerEvent(PointerEventPass.Initial).changes.forEach { it.consume() }
                }
            }
            .background(ONTColors.background(theme))
            .drawWithContent {
                val image = cover.picture.image
                val scale = cover.width / image.width
                drawImage(
                    image,
                    dstOffset = IntOffset((cover.left - origin.x).roundToInt(), (cover.top - origin.y).roundToInt()),
                    dstSize = IntSize(cover.width.roundToInt(), (image.height * scale).roundToInt()),
                )
            },
    )
}

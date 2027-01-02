package com.labibleont.ont.features.recents

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.unit.dp
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import kotlin.math.abs
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch

/** Tenue sans glisser : un premier signe, puis le menu. */
private const val HOLD_HINT_MS = 120L
private const val HOLD_MENU_MS = 500L

/**
 * **La pastille vivante** (iOS #1329) : elle répond dès le contact, avant
 * qu'aucun geste soit reconnu. Elle gonfle, une lueur dorée suit le doigt, elle
 * s'étire vers où il va ; tenue une demi-seconde, elle ouvre son menu. Un
 * toucher bref gonfle en entier, passe sous sa taille puis revient. Animations
 * réduites : la lueur seule.
 */
@Composable
internal fun LivingPill(
    reducedMotion: Boolean,
    enabled: Boolean,
    onHold: () -> Unit,
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit,
) {
    val gold = ONTColors.accent(LocalReadingTheme.current)
    val haptics = LocalHapticFeedback.current
    val scope = rememberCoroutineScope()
    val hold by rememberUpdatedState(onHold)
    var pressed by remember { mutableStateOf(false) }
    var contacts by remember { mutableIntStateOf(0) }
    var touch by remember { mutableStateOf(Offset.Zero) }
    val lift = remember { Animatable(1f) }
    val stretch = remember { Animatable(0f) }
    val glow = remember { Animatable(0f) }

    // Le gonflement va au bout même si le doigt est déjà reparti.
    LaunchedEffect(contacts) {
        if (contacts == 0) return@LaunchedEffect
        launch { glow.animateTo(1f, tween(60)) }
        if (!reducedMotion) lift.animateTo(1.14f, spring(dampingRatio = 0.55f, stiffness = 900f))
        snapshotFlow { pressed }.first { !it }
        launch { glow.animateTo(0f, tween(250)) }
        lift.animateTo(1f, spring(dampingRatio = 0.45f, stiffness = 500f))
    }

    Box(
        modifier
            .pointerInput(enabled, reducedMotion) {
                if (!enabled) return@pointerInput
                awaitEachGesture {
                    val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                    touch = down.position
                    pressed = true
                    contacts++
                    var opened = false
                    val holding = scope.launch {
                        delay(HOLD_HINT_MS)
                        haptics.performHapticFeedback(HapticFeedbackType.ContextClick)
                        delay(HOLD_MENU_MS - HOLD_HINT_MS)
                        haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                        opened = true
                        hold()
                    }
                    try {
                        while (true) {
                            val change = awaitPointerEvent(PointerEventPass.Initial).changes
                                .firstOrNull { it.id == down.id } ?: break
                            // Le menu est sorti : le relâcher ne touche plus le nom.
                            if (opened) change.consume()
                            if (!change.pressed) break
                            if (opened) continue
                            // La barre a pris le geste, ou le doigt est parti.
                            if (change.isConsumed || (change.position - down.position).getDistance() > viewConfiguration.touchSlop) {
                                holding.cancel()
                            }
                            touch = change.position
                            val elapsed = (change.uptimeMillis - change.previousUptimeMillis).coerceAtLeast(1)
                            val pace = (change.position.x - change.previousPosition.x) * 1000f / elapsed / 1200.dp.toPx()
                            if (!reducedMotion) scope.launch { stretch.animateTo(pace.coerceIn(-1f, 1f), spring(stiffness = 1500f)) }
                        }
                    } finally {
                        holding.cancel()
                        pressed = false
                        scope.launch { stretch.animateTo(0f, spring(dampingRatio = 0.5f, stiffness = 200f)) }
                    }
                }
            }
            .graphicsLayer {
                scaleX = lift.value * (1f + 0.12f * abs(stretch.value))
                scaleY = lift.value
                translationX = stretch.value * 6.dp.toPx()
            }
            .drawBehind {
                if (glow.value <= 0f) return@drawBehind
                val pill = CornerRadius(size.height / 2)
                drawRoundRect(gold.copy(alpha = 0.10f * glow.value), cornerRadius = pill)
                drawRoundRect(
                    Brush.radialGradient(listOf(gold.copy(alpha = 0.40f * glow.value), Color.Transparent), touch, 92.dp.toPx()),
                    cornerRadius = pill,
                )
            },
    ) { content() }
}

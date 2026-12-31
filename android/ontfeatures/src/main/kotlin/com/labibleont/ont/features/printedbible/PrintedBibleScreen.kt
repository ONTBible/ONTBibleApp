package com.labibleont.ont.features.printedbible

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import com.labibleont.ont.designsystem.metrics.ontSpacing
import com.labibleont.ont.designsystem.motion.rememberReducedMotion
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.features.R

/**
 * La Bible imprimée, à tourner au doigt (iOS `PrintedBibleView`, #1227). Le livre
 * n'existe pas encore : c'est sa maquette.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
public fun PrintedBibleScreen(modifier: Modifier = Modifier) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    val context = LocalContext.current
    val stillness = rememberReducedMotion()
    var ready by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    val description = stringResource(R.string.printed_bible_description)
    val surface = remember(context) {
        BookSurface(context, turnsByItself = !stillness) { isReady, hasFailed ->
            ready = isReady
            failed = hasFailed
        }
    }
    val shown by animateFloatAsState(if (ready) 1f else 0f, if (stillness) snap() else tween(500), label = "book")

    Column(modifier = modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
            AndroidView(
                factory = { surface },
                update = { it.contentDescription = description },
                modifier = Modifier.fillMaxSize().graphicsLayer { alpha = shown },
            )
            when {
                failed -> Text(
                    stringResource(R.string.printed_bible_failed),
                    color = ONTColors.ink(theme),
                    fontSize = 16.sp,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.padding(espace.xl),
                )
                !ready -> CircularProgressIndicator(color = ONTColors.accent(theme))
            }
        }
        Text(
            stringResource(R.string.printed_bible_footnote),
            color = ONTColors.ink(theme),
            fontSize = 14.sp,
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(horizontal = espace.xl, vertical = espace.s),
        )
        FlowRow(
            horizontalArrangement = Arrangement.spacedBy(espace.m, Alignment.CenterHorizontally),
            verticalArrangement = Arrangement.spacedBy(espace.s),
            modifier = Modifier.fillMaxWidth().padding(horizontal = espace.l).padding(bottom = espace.m),
        ) {
            listOf(
                R.string.printed_bible_front to BookMotion.HOME,
                R.string.printed_bible_spine to BookMotion.SPINE,
                R.string.printed_bible_fore_edge to BookMotion.FORE_EDGE,
            ).forEach { (label, side) ->
                OutlinedButton(
                    onClick = { surface.move { goTo(side) } },
                    enabled = ready,
                    colors = ButtonDefaults.outlinedButtonColors(contentColor = ONTColors.accent(theme)),
                    border = BorderStroke(1.dp, ONTColors.accent(theme)),
                ) { Text(stringResource(label)) }
            }
        }
    }
}

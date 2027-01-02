package com.labibleont.ont.features.recents

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.LibraryAdd
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.ONTFonts
import com.labibleont.ont.features.R

private fun ramp(value: Float, from: Float, to: Float): Float = ((value - from) / (to - from)).coerceIn(0f, 1f)

/**
 * **Derrière le dernier groupe, le prochain** (iOS #1305) : tirer découvre une
 * carte « Nouveau groupe », petite et floue, qui se précise à mesure. Passé le
 * cran, elle grandit ; lâchée, elle devient la page et son nom s'écrit.
 */
@Composable
internal fun NewGroupPage(
    pull: () -> Float,
    attraction: () -> Float,
    naming: Boolean,
    name: String,
    onName: (String) -> Unit,
    onCreate: () -> Unit,
    onCancel: () -> Unit,
    reducedMotion: Boolean,
) {
    val theme = LocalReadingTheme.current
    val shape = RoundedCornerShape(40.dp)
    val full by animateFloatAsState(
        if (naming) 1f else 0f,
        if (reducedMotion) snap() else spring(dampingRatio = 1f, stiffness = 247f),
        label = "newGroupFullScreen",
    )
    // Flou tant qu'elle est à peine découverte ; lu en dérivé, pour ne pas
    // recomposer à chaque image.
    val barely by remember { derivedStateOf { pull() < 0.55f } }
    val blurred = !naming && !reducedMotion && barely
    Column(
        Modifier
            .fillMaxSize()
            .graphicsLayer {
                val revealed = pull()
                // 79 % de l'écran sous le doigt, 95 % une fois attirée.
                val small = 0.74f + 0.05f * revealed
                val caught = 0.95f * (1f - 0.35f * (1f - revealed))
                val held = if (reducedMotion) 1f else small + (caught - small) * attraction()
                val scale = held + (1f - held) * full
                scaleX = scale
                scaleY = scale
                alpha = if (naming) 1f else ramp(revealed, 0.12f, 0.45f)
            }
            .then(if (blurred) Modifier.blur(12.dp) else Modifier)
            .then(
                if (naming) {
                    Modifier
                } else {
                    Modifier
                        .background(ONTColors.surface(theme), shape)
                        .border(1.dp, ONTColors.ink(theme).copy(alpha = 0.14f), shape)
                },
            )
            .imePadding()
            .padding(horizontal = 16.dp, vertical = 8.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        val title = TextStyle(
            fontFamily = ONTFonts.display,
            fontWeight = FontWeight.SemiBold,
            fontSize = 32.sp,
            color = ONTColors.inkStrong(theme),
        )
        if (naming) {
            val focus = remember { FocusRequester() }
            LaunchedEffect(Unit) { focus.requestFocus() }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                IconButton(onClick = onCancel) {
                    Icon(Icons.Filled.Close, stringResource(R.string.annuler), tint = ONTColors.ink(theme))
                }
                IconButton(onClick = onCreate) {
                    Icon(Icons.Filled.Check, stringResource(R.string.create), tint = ONTColors.accent(theme))
                }
            }
            BasicTextField(
                value = name,
                onValueChange = onName,
                singleLine = true,
                textStyle = title,
                cursorBrush = SolidColor(ONTColors.accent(theme)),
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences, imeAction = ImeAction.Done),
                keyboardActions = KeyboardActions(onDone = { onCreate() }),
                modifier = Modifier.fillMaxWidth().padding(horizontal = 4.dp).focusRequester(focus),
                decorationBox = { field ->
                    if (name.isEmpty()) Text(stringResource(R.string.new_group), style = title.copy(color = ONTColors.inkSoft(theme)))
                    field()
                },
            )
        } else {
            Text(
                stringResource(R.string.new_group),
                style = title.copy(color = ONTColors.inkSoft(theme)),
                maxLines = 1,
                modifier = Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 16.dp),
            )
        }
        Spacer(Modifier.weight(1f))
        Icon(Icons.Filled.LibraryAdd, null, tint = ONTColors.accent(theme).copy(alpha = 0.7f), modifier = Modifier.size(56.dp))
        Spacer(Modifier.weight(1f))
    }
}

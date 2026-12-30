package com.labibleont.ont

import androidx.compose.ui.Modifier
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Snackbar
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.runtime.Composable
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/**
 * **Un mot bref après une action** — « Surligné · Annuler » (#1102).
 *
 * Un seul à la fois : le nouveau remplace l'ancien. `SnackbarHostState` les
 * mettrait en file, et « Surligné » paraîtrait quand le lecteur est passé à
 * autre chose, avec un « Annuler » dont il ne saurait plus ce qu'il défait.
 *
 * `Long` et non le défaut : une `Snackbar` à bouton resterait sinon jusqu'à ce
 * qu'on y touche. TalkBack reçoit plus de temps du `SnackbarHost` lui-même.
 */
internal class BriefMessages(private val scope: CoroutineScope, private val host: SnackbarHostState) {
    private var showing: Job? = null

    fun show(text: String, undoLabel: String, undo: () -> Unit) {
        showing?.cancel()
        host.currentSnackbarData?.dismiss()
        showing = scope.launch {
            val result = host.showSnackbar(text, actionLabel = undoLabel, duration = SnackbarDuration.Long)
            if (result == SnackbarResult.ActionPerformed) undo()
        }
    }
}

/**
 * Les messages du bas, sur la surface du thème.
 *
 * Le défaut de Material inverse les couleurs : un pavé crème sur l'app sombre,
 * et son bouton en or sur crème, qu'on ne lit pas.
 */
@Composable
internal fun OntSnackbarHost(host: SnackbarHostState, modifier: Modifier = Modifier) {
    val theme = LocalReadingTheme.current
    SnackbarHost(host, modifier) { data ->
        Snackbar(
            data,
            containerColor = MaterialTheme.colorScheme.surfaceContainerHighest,
            contentColor = ONTColors.ink(theme),
            actionColor = ONTColors.brandInk(theme),
        )
    }
}

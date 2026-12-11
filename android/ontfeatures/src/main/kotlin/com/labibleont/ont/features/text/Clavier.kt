package com.labibleont.ont.features.text

import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.snapshots.SnapshotStateMap
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController

/*
 * Le clavier se range comme sur iOS (spécification #608, 11 décembre 2026) :
 * au glissement vers le bas sur une liste, et au toucher à côté d'un champ —
 * **sans voler le toucher** au bouton visé.
 */

private val LocalChampsDeSaisie = staticCompositionLocalOf<SnapshotStateMap<Any, Rect>?> { null }

/**
 * À poser une fois, à la racine de l'app.
 *
 * - Le défilement : une `NestedScrollConnection` voit passer tous les
 *   défilements de ce qu'elle enveloppe ; un doigt qui descend range.
 * - Le toucher : observé à la passe `Initial`, **jamais consommé** — le bouton
 *   touché le reçoit quand même. On range seulement si le doigt tombe hors de
 *   tout champ déclaré (`zoneDeSaisie`), sans quoi toucher le champ lui-même
 *   refermerait le clavier qu'il ouvre.
 */
@Composable
public fun ClavierQuiSeRange(contenu: @Composable () -> Unit) {
    val focus = LocalFocusManager.current
    val clavier = LocalSoftwareKeyboardController.current
    val champs = remember { mutableStateMapOf<Any, Rect>() }
    val ranger = remember(focus, clavier) {
        {
            clavier?.hide()
            focus.clearFocus()
        }
    }
    val defilement = remember(ranger) {
        object : NestedScrollConnection {
            override fun onPreScroll(available: Offset, source: NestedScrollSource): Offset {
                if (source == NestedScrollSource.UserInput && available.y > 0f) ranger()
                return Offset.Zero
            }
        }
    }
    CompositionLocalProvider(LocalChampsDeSaisie provides champs) {
        Box(
            Modifier
                .fillMaxSize()
                .nestedScroll(defilement)
                .pointerInput(ranger) {
                    awaitEachGesture {
                        val premier = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                        if (champs.values.none { it.contains(premier.position) }) ranger()
                    }
                },
        ) { contenu() }
    }
}

/** Déclare un champ de saisie : un toucher dedans ne range pas le clavier. */
public fun Modifier.zoneDeSaisie(): Modifier = composed {
    val champs = LocalChampsDeSaisie.current
    val cle = remember { Any() }
    DisposableEffect(champs) { onDispose { champs?.remove(cle) } }
    onGloballyPositioned { champs?.set(cle, it.boundsInRoot()) }
}

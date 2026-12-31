package com.labibleont.ont.features.reading

import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput

/**
 * **L'appui long qui répond partout dans le verset, liens compris** (iOS
 * `ontAppuiLong`, posé en `simultaneousGesture`).
 *
 * ## Pourquoi pas `combinedClickable`
 *
 * Le corps d'un verset porte des liens — intraduisibles, Shemot, renvois —, et
 * chacun a son propre détecteur de toucher, **enfant** du texte. Il consomme
 * l'appui dès qu'il le reçoit, et un `combinedClickable` posé sur le texte ne
 * voit alors jamais commencer le geste : le lecteur appuie longuement sur un mot
 * doré et rien n'arrive, ce qui se lit comme une panne. C'est exactement le
 * défaut qu'iOS a payé avant de passer en geste simultané.
 *
 * On écoute donc en passe **Initial** — celle qui descend du parent vers les
 * enfants, avant eux — et **sans rien consommer** tant que l'appui n'a pas
 * abouti : le lien garde son toucher. Quand l'appui aboutit, on consomme la fin
 * du geste, pour que ni le lien ni la désignation ne se déclenchent au relâché.
 *
 * Un doigt qui bouge au-delà du seuil du système défile, il n'appuie pas.
 */
internal fun Modifier.longPressAnywhere(key: Any?, onLongPress: (Offset) -> Unit): Modifier =
    pointerInput(key) {
        awaitEachGesture {
            val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
            val slop = viewConfiguration.touchSlop
            // `null` : le délai est écoulé sans relâché ni glissement — l'appui long.
            val interrupted = withTimeoutOrNull(viewConfiguration.longPressTimeoutMillis) {
                var stopped = false
                while (!stopped) {
                    val event = awaitPointerEvent(PointerEventPass.Initial)
                    val change = event.changes.firstOrNull { it.id == down.id }
                    stopped = change == null ||
                        !change.pressed ||
                        event.changes.size > 1 ||
                        (change.position - down.position).getDistance() > slop
                }
                true
            }
            if (interrupted != null) return@awaitEachGesture

            onLongPress(down.position)
            do {
                val event = awaitPointerEvent(PointerEventPass.Initial)
                event.changes.forEach { it.consume() }
            } while (event.changes.any { it.pressed })
        }
    }

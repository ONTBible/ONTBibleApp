package com.labibleont.ont.designsystem.motion

import android.provider.Settings
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext

/**
 * « Supprimer les animations » des réglages d'Android : l'échelle des
 * animations à zéro. L'équivalent du « Réduire les animations » d'iOS.
 *
 * **La seule lecture de ce réglage dans l'app.** Il était lu six fois, chaque
 * écran recopiant les mêmes quatre lignes ; `MouvementReduitTest` refuse
 * désormais toute autre lecture de `ANIMATOR_DURATION_SCALE`.
 *
 * Ce que Compose fait déjà sans nous : ses animations (`animate*AsState`, les
 * transitions, un `Animatable` animé depuis la composition) suivent cette
 * échelle d'elles-mêmes. Ce réglage sert donc à ce qui y échappe : un `delay`
 * qui rythme une séquence, un effet qu'on préfère couper plutôt qu'accélérer
 * (un flou, une pile qui se déforme), un jeu de mouvement Material.
 */
@Composable
public fun rememberReducedMotion(): Boolean {
    val contexte = LocalContext.current
    return remember {
        Settings.Global.getFloat(contexte.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
    }
}

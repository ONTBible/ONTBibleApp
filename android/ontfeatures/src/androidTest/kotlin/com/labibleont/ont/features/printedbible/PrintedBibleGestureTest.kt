package com.labibleont.ont.features.printedbible

import android.os.SystemClock
import android.view.MotionEvent
import android.view.MotionEvent.PointerCoords
import android.view.MotionEvent.PointerProperties
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.viewinterop.AndroidView
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * La Bible imprimée sous les doigts, sur un appareil : la vue, son fil de dessin
 * et ses gestes pour de vrai (#1227).
 *
 * La CI ne lance pas les épreuves instrumentées ; celle-ci tourne à la main :
 *
 *     ./gradlew :ontfeatures:connectedDebugAndroidTest \
 *       -Pandroid.testInstrumentationRunnerArguments.class=com.labibleont.ont.features.printedbible.PrintedBibleGestureTest
 */
@RunWith(AndroidJUnit4::class)
class PrintedBibleGestureTest {

    @get:Rule
    val rule = createComposeRule()

    private lateinit var surface: BookSurface

    private fun show(turnsByItself: Boolean) {
        var ready = false
        rule.setContent {
            AndroidView(
                factory = { context -> BookSurface(context, turnsByItself) { isReady, _ -> ready = isReady }.also { surface = it } },
                modifier = Modifier.fillMaxSize(),
            )
        }
        rule.waitUntil(60_000) { ready }
    }

    @Test
    fun le_pincement_approche_et_le_double_toucher_remet_de_face() {
        show(turnsByItself = false)

        pinch(from = 300f, to = 900f)
        rule.waitUntil(5_000) { surface.zoom > 1.5f }

        // Tourné d'abord, pour que « de face » veuille dire quelque chose.
        drag(distance = 300f)
        rule.waitUntil(5_000) { surface.orientation != BookMotion.HOME }

        doubleTap()
        rule.waitUntil(5_000) { surface.zoom == 1f && surface.orientation == BookMotion.HOME }
    }

    @Test
    fun animations_retirees_elle_reste_immobile_sauf_sous_le_doigt() {
        show(turnsByItself = false)
        Thread.sleep(1_500)
        assertEquals(BookMotion.HOME, surface.orientation)

        // Le témoin : la vue est bien vivante.
        drag(distance = 300f)
        rule.waitUntil(5_000) { surface.orientation != BookMotion.HOME }
    }

    @Test
    fun animations_presentes_elle_tourne_seule() {
        show(turnsByItself = true)
        val start = surface.orientation
        Thread.sleep(1_500)
        assertNotEquals(start, surface.orientation)
    }

    private fun send(down: Long, at: Long, action: Int, vararg points: Pair<Float, Float>) {
        rule.runOnUiThread { dispatch(down, at, action, *points) }
    }

    private fun dispatch(down: Long, at: Long, action: Int, vararg points: Pair<Float, Float>) {
        val properties = Array(points.size) { i -> PointerProperties().apply { id = i; toolType = MotionEvent.TOOL_TYPE_FINGER } }
        val coords = Array(points.size) { i -> PointerCoords().apply { x = points[i].first; y = points[i].second; pressure = 1f; size = 1f } }
        val event = MotionEvent.obtain(down, at, action, points.size, properties, coords, 0, 0, 1f, 1f, 0, 0, android.view.InputDevice.SOURCE_TOUCHSCREEN, 0)
        surface.dispatchTouchEvent(event)
        event.recycle()
    }

    private fun drag(distance: Float) {
        val down = SystemClock.uptimeMillis()
        val y = surface.height / 2f
        send(down, down, MotionEvent.ACTION_DOWN, 200f to y)
        for (step in 1..10) send(down, down + step * 16L, MotionEvent.ACTION_MOVE, (200f + distance * step / 10) to y)
        send(down, down + 176, MotionEvent.ACTION_UP, (200f + distance) to y)
    }

    private fun pinch(from: Float, to: Float) {
        val down = SystemClock.uptimeMillis()
        val x = surface.width / 2f
        val y = surface.height / 2f
        fun fingers(spread: Float) = arrayOf((x - spread / 2) to y, (x + spread / 2) to y)
        send(down, down, MotionEvent.ACTION_DOWN, fingers(from)[0])
        val second = 1 shl MotionEvent.ACTION_POINTER_INDEX_SHIFT
        send(down, down + 10, MotionEvent.ACTION_POINTER_DOWN or second, *fingers(from))
        for (step in 1..20) send(down, down + 10 + step * 16L, MotionEvent.ACTION_MOVE, *fingers(from + (to - from) * step / 20))
        send(down, down + 400, MotionEvent.ACTION_POINTER_UP or second, *fingers(to))
        send(down, down + 410, MotionEvent.ACTION_UP, fingers(to)[0])
    }

    /**
     * Les quatre temps d'un seul bloc, leurs dates fixées : espacés à l'horloge,
     * le second toucher arrivait trop tard sur une machine chargée.
     */
    private fun doubleTap() {
        // Après un délai, pour ne pas faire un « double toucher » avec le geste d'avant.
        Thread.sleep(600)
        val at = surface.width / 2f to surface.height / 2f
        val first = SystemClock.uptimeMillis()
        rule.runOnUiThread {
            for (down in longArrayOf(first, first + 100)) {
                dispatch(down, down, MotionEvent.ACTION_DOWN, at)
                dispatch(down, down + 20, MotionEvent.ACTION_UP, at)
            }
        }
    }
}

package com.labibleont.ont.features.printedbible

import android.content.Context
import android.graphics.SurfaceTexture
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLExt
import android.opengl.EGLSurface
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.util.Log
import android.view.Choreographer
import android.view.GestureDetector
import android.view.MotionEvent
import android.view.ScaleGestureDetector
import android.view.TextureView
import android.view.VelocityTracker
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.ImageView
import kotlin.math.PI
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/**
 * La vue où la Bible est dessinée (iOS `BookSurface`). Elle ne demande des images
 * que tant que quelque chose bouge et que quelqu'un peut la voir : une Bible
 * immobile ne dessine rien, une Bible cachée non plus.
 *
 * Une `TextureView`, et non une `SurfaceView` : elle suit les transitions de
 * l'écran et laisse voir le fond derrière le livre. Le dessin, la cuisson des
 * textures et le mouvement vivent sur un fil à elle.
 */
internal class BookSurface(
    context: Context,
    turnsByItself: Boolean,
    private val onState: (ready: Boolean, failed: Boolean) -> Unit,
) : TextureView(context), TextureView.SurfaceTextureListener {

    private var thread: HandlerThread? = null
    private var handler: Handler? = null

    // Tout ce qui suit n'est touché que par le fil de dessin.
    private val motion = BookMotion().also { it.turnsByItself = turnsByItself }
    private var egl: Egl? = null
    private var renderer: BookRenderer? = null
    private var imagesDue = 0
    private var scheduled = false
    private var lastFrame = 0L
    private var pixelWidth = 0
    private var pixelHeight = 0

    /** Écrits par un fil, lus par l'autre. */
    @Volatile
    private var shown = false

    @Volatile
    var zoom = 1f
        private set

    @Volatile
    var orientation = BookMotion.HOME
        private set

    private var velocity: VelocityTracker? = null
    private var lastX = 0f
    private var lastY = 0f
    private var pinched = false

    private val pinch = ScaleGestureDetector(context, object : ScaleGestureDetector.SimpleOnScaleGestureListener() {
        override fun onScale(detector: ScaleGestureDetector): Boolean {
            val factor = detector.scaleFactor
            move { scale(factor) }
            return true
        }
    }).apply { isQuickScaleEnabled = false }

    private val doubleTap = GestureDetector(context, object : GestureDetector.SimpleOnGestureListener() {
        override fun onDoubleTap(event: MotionEvent): Boolean {
            move { goTo(BookMotion.HOME) }
            return true
        }
    })

    private val frame = Choreographer.FrameCallback { time -> advance(time) }

    init {
        isOpaque = false
        surfaceTextureListener = this
    }

    /** Change le mouvement, puis redessine. Sans surface, le geste n'a pas d'objet. */
    fun move(change: BookMotion.() -> Unit) {
        handler?.post {
            motion.change()
            publish()
            askForImage()
        }
    }

    override fun onVisibilityAggregated(isVisible: Boolean) {
        super.onVisibilityAggregated(isVisible)
        shown = isVisible
        handler?.post { askForImage() }
    }

    /** Un doigt tourne le livre, deux l'approchent, un double toucher le remet de face. */
    override fun onTouchEvent(event: MotionEvent): Boolean {
        pinch.onTouchEvent(event)
        doubleTap.onTouchEvent(event)
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                parent?.requestDisallowInterceptTouchEvent(true)
                velocity = VelocityTracker.obtain().also { it.addMovement(event) }
                lastX = event.x
                lastY = event.y
                pinched = false
                move { hold() }
            }
            MotionEvent.ACTION_POINTER_DOWN -> pinched = true
            MotionEvent.ACTION_MOVE -> {
                velocity?.addMovement(event)
                if (!pinched) {
                    val step = radiansPerPixel()
                    val right = (event.x - lastX) * step
                    val down = (event.y - lastY) * step
                    lastX = event.x
                    lastY = event.y
                    move { drag(right, down) }
                }
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                var right = 0f
                var down = 0f
                velocity?.let { tracker ->
                    if (!pinched && event.actionMasked == MotionEvent.ACTION_UP) {
                        tracker.computeCurrentVelocity(1000)
                        right = tracker.xVelocity * radiansPerPixel()
                        down = tracker.yVelocity * radiansPerPixel()
                    }
                    tracker.recycle()
                }
                velocity = null
                move { release(right, down) }
            }
        }
        return true
    }

    /** Un demi-écran fait un peu moins d'un demi-tour ; de près, le geste se fait plus fin. */
    private fun radiansPerPixel(): Float = 2f / max(min(width, height), 1) / sqrt(zoom) * 1.4f

    /** Au lecteur d'écran, les gestes de défilement font tourner le livre d'un huitième de tour. */
    override fun onInitializeAccessibilityNodeInfo(info: AccessibilityNodeInfo) {
        super.onInitializeAccessibilityNodeInfo(info)
        info.className = ImageView::class.java.name
        info.isScrollable = true
        info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_FORWARD)
        info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_BACKWARD)
    }

    override fun performAccessibilityAction(action: Int, arguments: Bundle?): Boolean = when (action) {
        AccessibilityNodeInfo.ACTION_SCROLL_FORWARD -> true.also { move { turnAroundItself(PI.toFloat() / 4) } }
        AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD -> true.also { move { turnAroundItself(-PI.toFloat() / 4) } }
        else -> super.performAccessibilityAction(action, arguments)
    }

    override fun onSurfaceTextureAvailable(surface: SurfaceTexture, width: Int, height: Int) {
        val drawing = HandlerThread("printed-bible").also { it.start() }
        thread = drawing
        handler = Handler(drawing.looper).also { handler ->
            handler.post {
                pixelWidth = width
                pixelHeight = height
                runCatching {
                    egl = Egl(surface)
                    renderer = BookRenderer()
                }.onSuccess {
                    post { onState(true, false) }
                    askForImage()
                }.onFailure { error ->
                    Log.e(TAG, "Le livre n'a pas pu être préparé", error)
                    post { onState(false, true) }
                }
            }
        }
    }

    override fun onSurfaceTextureSizeChanged(surface: SurfaceTexture, width: Int, height: Int) {
        handler?.post {
            pixelWidth = width
            pixelHeight = height
            askForImage()
        }
    }

    override fun onSurfaceTextureDestroyed(surface: SurfaceTexture): Boolean {
        val drawing = thread
        handler?.post {
            Choreographer.getInstance().removeFrameCallback(frame)
            scheduled = false
            renderer = null
            egl?.release()
            egl = null
            surface.release()
            drawing?.quitSafely()
        }
        handler = null
        thread = null
        // La surface est rendue par le fil de dessin, quand il a fini avec elle.
        return false
    }

    override fun onSurfaceTextureUpdated(surface: SurfaceTexture) = Unit

    private fun publish() {
        zoom = motion.zoom
        orientation = motion.orientation
    }

    private fun askForImage() {
        imagesDue = 2
        schedule()
    }

    private fun schedule() {
        val needed = shown && renderer != null && (motion.isMoving || imagesDue > 0)
        if (needed && !scheduled) {
            scheduled = true
            Choreographer.getInstance().postFrameCallback(frame)
        }
        if (!needed) lastFrame = 0L
    }

    private fun advance(time: Long) {
        scheduled = false
        val book = renderer ?: return
        val target = egl ?: return
        val seconds = if (lastFrame == 0L) 0f else (time - lastFrame) / 1_000_000_000f
        lastFrame = time
        motion.advance(min(seconds, 0.1f))
        publish()
        if (shown && pixelWidth > 1 && pixelHeight > 1) {
            book.draw(motion.orientation, motion.zoom, pixelWidth, pixelHeight)
            target.swap()
            imagesDue = (imagesDue - 1).coerceAtLeast(0)
        }
        schedule()
    }

    /** Le contexte OpenGL ES 3 et la surface où il écrit, à quatre échantillons quand le GPU les offre. */
    private class Egl(surface: SurfaceTexture) {
        private val display: EGLDisplay = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
        private val context: EGLContext
        private val window: EGLSurface

        init {
            check(EGL14.eglInitialize(display, IntArray(1), 0, IntArray(1), 0)) { "EGL ne démarre pas" }
            val config = checkNotNull(config(samples = 4) ?: config(samples = 0)) { "aucune configuration EGL" }
            context = EGL14.eglCreateContext(
                display, config, EGL14.EGL_NO_CONTEXT, intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 3, EGL14.EGL_NONE), 0,
            )
            check(context != EGL14.EGL_NO_CONTEXT) { "pas de contexte OpenGL ES 3" }
            window = EGL14.eglCreateWindowSurface(display, config, surface, intArrayOf(EGL14.EGL_NONE), 0)
            check(window != EGL14.EGL_NO_SURFACE) { "pas de surface EGL" }
            check(EGL14.eglMakeCurrent(display, window, window, context)) { "contexte refusé" }
        }

        private fun config(samples: Int): EGLConfig? {
            val wanted = intArrayOf(
                EGL14.EGL_RENDERABLE_TYPE, EGLExt.EGL_OPENGL_ES3_BIT_KHR,
                EGL14.EGL_SURFACE_TYPE, EGL14.EGL_WINDOW_BIT,
                EGL14.EGL_RED_SIZE, 8, EGL14.EGL_GREEN_SIZE, 8, EGL14.EGL_BLUE_SIZE, 8, EGL14.EGL_ALPHA_SIZE, 8,
                EGL14.EGL_DEPTH_SIZE, 24,
                EGL14.EGL_SAMPLE_BUFFERS, if (samples > 0) 1 else 0,
                EGL14.EGL_SAMPLES, samples,
                EGL14.EGL_NONE,
            )
            val found = arrayOfNulls<EGLConfig>(1)
            val count = IntArray(1)
            EGL14.eglChooseConfig(display, wanted, 0, found, 0, 1, count, 0)
            return if (count[0] > 0) found[0] else null
        }

        fun swap() {
            EGL14.eglSwapBuffers(display, window)
        }

        fun release() {
            EGL14.eglMakeCurrent(display, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
            EGL14.eglDestroySurface(display, window)
            EGL14.eglDestroyContext(display, context)
            EGL14.eglReleaseThread()
        }
    }

    private companion object {
        const val TAG = "PrintedBible"
    }
}

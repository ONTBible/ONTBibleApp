package com.labibleont.ont.features.printedbible

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF

/**
 * Ce que le fer marque en creux dans le cuir, sans couleur ni or, dessiné à plat
 * (iOS `CoverArtwork`). Seul l'alpha compte : 255 au fond de la frappe.
 *
 * Le repère est celui d'iOS, `y` vers le haut : la première ligne de l'image est
 * le bas du plat, comme la texture OpenGL la lit.
 */
internal object CoverArtwork {
    /** La face : la montagne frappée à froid, ton sur ton, et la rainure de la charnière. */
    fun front(width: Int, height: Int): Bitmap = draw(width, height) { canvas, paint ->
        // Même surface que le rameau de la bible de référence, à 38 % du haut.
        val mark = width * 0.22f
        val tall = mark * MountainMark.HEIGHT / MountainMark.WIDTH
        // Le trait fin de la marque, épaissi pour que le fer le prenne.
        paint.style = Paint.Style.FILL_AND_STROKE
        paint.strokeWidth = width * 0.0032f
        paint.strokeJoin = Paint.Join.ROUND
        canvas.drawPath(mountain(width * 0.52f - mark / 2, height * 0.615f - tall / 2, mark), paint)
        hinge(0.050f, canvas, width, height)
    }

    /** La contre-marque du plat arrière : la charnière seule. */
    fun back(width: Int, height: Int): Bitmap = draw(width, height) { canvas, _ ->
        hinge(0.932f, canvas, width, height)
    }

    /**
     * Le dos : la montagne et des filets le long des nerfs, sans titre. [across]
     * et [tall] sont les dimensions réelles du dos, pour que la montagne n'y soit
     * pas étirée.
     */
    fun spine(width: Int, height: Int, across: Float, tall: Float): Bitmap = draw(width, height) { canvas, paint ->
        // On dessine dans les proportions du dos, puis on l'étale sur l'image.
        val unit = height / tall
        canvas.scale(width / (across * unit), 1f)
        val wide = across * unit
        for (band in BookShape.SPINE_BANDS) {
            for (side in floatArrayOf(-1f, 1f)) {
                val y = (band + side * 0.022f) * height
                canvas.drawRect(wide * 0.08f, y, wide * 0.92f, y + height * 0.0028f, paint)
            }
        }
        val mark = wide * 0.34f
        canvas.drawPath(mountain(wide / 2 - mark / 2, height * 0.106f, mark), paint)
    }

    private fun mountain(left: Float, bottom: Float, width: Float): Path {
        val scale = width / MountainMark.WIDTH
        fun x(value: Float) = left + value * scale
        fun y(value: Float) = bottom + value * scale
        return Path().apply {
            for (command in MountainMark.commands()) {
                val p = command.points
                when (command.name) {
                    'M' -> moveTo(x(p[0]), y(p[1]))
                    'L' -> for (i in p.indices step 2) lineTo(x(p[i]), y(p[i + 1]))
                    'C' -> for (i in p.indices step 6) {
                        cubicTo(x(p[i]), y(p[i + 1]), x(p[i + 2]), y(p[i + 3]), x(p[i + 4]), y(p[i + 5]))
                    }
                    'Z' -> close()
                }
            }
        }
    }

    /** La rainure où le plat s'ouvre : deux fois moins profonde que la frappe. */
    private fun hinge(place: Float, canvas: Canvas, width: Int, height: Int) {
        val paint = Paint().apply { color = Color.argb(115, 0, 0, 0) }
        canvas.drawRect(RectF(width * place, 0f, width * (place + 0.018f), height.toFloat()), paint)
    }

    private fun draw(width: Int, height: Int, paint: (Canvas, Paint) -> Unit): Bitmap {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ALPHA_8)
        paint(Canvas(bitmap), Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.BLACK })
        return bitmap
    }
}

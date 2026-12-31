package com.labibleont.ont.features.printedbible

import android.graphics.Bitmap
import android.opengl.GLES30
import android.opengl.Matrix
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.atan
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.tan

/**
 * La Bible, sa lumière et l'appareil (iOS `BookStudio`), en OpenGL ES 3.0 et sans
 * bibliothèque. La lumière reste du côté de qui regarde pendant qu'elle tourne :
 * c'est ce qui fait bouger le relief sous l'œil.
 *
 * Se construit et se sert **sur le fil qui porte le contexte EGL**. Tout ce qu'il
 * crée part avec ce contexte : il n'y a rien à libérer un par un.
 */
internal class BookRenderer(shape: BookShape = BookShape(), detail: Int = 1536) {
    private class Skin(val colour: Int, val normal: Int, val surface: Int)

    private class Piece(val array: Int, val count: Int, val skin: Skin)

    private val book = program(BookShaders.BOOK_VERTEX, BookShaders.BOOK_FRAGMENT)
    private val shadow = program(BookShaders.SHADOW_VERTEX, BookShaders.SHADOW_FRAGMENT)
    private val shadowTexture: Int
    private val shadowFrame: Int
    private val pieces: List<Piece>

    init {
        val mesh = BookMesh(shape)
        val baker = Baker()
        val coverWidth = (detail * shape.width / shape.height).toInt()
        val cover = floatArrayOf(shape.width, shape.height)
        val front = baker.leather(CoverArtwork.front(coverWidth, detail), cover, seed = 1f, cover = 1f)
        val back = baker.leather(CoverArtwork.back(coverWidth, detail), cover, seed = 2f, cover = 2f)
        val across = shape.spineArc().length
        val spine = baker.leather(
            CoverArtwork.spine(detail / 2, detail, across, shape.height),
            floatArrayOf(across, shape.height), seed = 3f, cover = 0f,
        )
        val pages = baker.gilt(detail / 2, detail / 3, floatArrayOf(shape.pageThickness, 7.6f))
        baker.close()

        // Le milieu de l'ensemble, signets compris, au centre de la rotation.
        val lift = Vec3(0.06f, 0.19f, 0f)
        pieces = buildList {
            add(piece(mesh.frontBoard, lift, front))
            add(piece(mesh.backBoard, lift, back))
            add(piece(mesh.spine, lift, spine))
            add(piece(mesh.pages, lift, pages))
            val satins = listOf(floatArrayOf(0.36f, 0.14f, 0.21f), floatArrayOf(0.80f, 0.745f, 0.514f))
            mesh.ribbons.forEachIndexed { index, ribbon -> add(piece(ribbon, lift, satin(satins[index]))) }
        }

        shadowTexture = texture(GLES30.GL_DEPTH_COMPONENT24, SHADOW_SIZE, SHADOW_SIZE, GLES30.GL_LINEAR)
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_COMPARE_MODE, GLES30.GL_COMPARE_REF_TO_TEXTURE)
        shadowFrame = frame(shadowTexture, attachment = GLES30.GL_DEPTH_ATTACHMENT)
        GLES30.glBindFramebuffer(GLES30.GL_FRAMEBUFFER, 0)
        check("préparer le livre")
    }

    fun draw(orientation: Quat, zoom: Float, width: Int, height: Int) {
        val model = orientation.matrix()
        val sun = Vec3(-3.8f, 3.4f, 3.0f).normalized()
        val light = lightMatrix(sun)

        GLES30.glEnable(GLES30.GL_DEPTH_TEST)
        GLES30.glEnable(GLES30.GL_CULL_FACE)

        // L'ombre d'abord : ce que la lumière rasante voit.
        GLES30.glBindFramebuffer(GLES30.GL_FRAMEBUFFER, shadowFrame)
        GLES30.glViewport(0, 0, SHADOW_SIZE, SHADOW_SIZE)
        GLES30.glClear(GLES30.GL_DEPTH_BUFFER_BIT)
        GLES30.glUseProgram(shadow)
        matrix(shadow, "model", model)
        matrix(shadow, "light", light)
        for (piece in pieces) draw(piece)

        GLES30.glBindFramebuffer(GLES30.GL_FRAMEBUFFER, 0)
        GLES30.glViewport(0, 0, width, height)
        GLES30.glClearColor(0f, 0f, 0f, 0f)
        GLES30.glClear(GLES30.GL_COLOR_BUFFER_BIT or GLES30.GL_DEPTH_BUFFER_BIT)
        GLES30.glUseProgram(book)

        // Le champ est vertical : sur un écran haut, c'est la largeur qui décide.
        val aspect = width.toFloat() / height
        val half = tan(Math.toRadians((FIELD_OF_VIEW / 2).toDouble())).toFloat() / min(aspect, 1f) / zoom
        val projection = FloatArray(16)
        Matrix.perspectiveM(projection, 0, Math.toDegrees(atan(half.toDouble()) * 2).toFloat(), aspect, 0.1f, 40f)
        val view = FloatArray(16)
        Matrix.setLookAtM(view, 0, 0f, 0f, DISTANCE, 0f, 0f, 0f, 0f, 1f, 0f)
        val viewProjection = FloatArray(16)
        Matrix.multiplyMM(viewProjection, 0, projection, 0, view, 0)

        matrix(book, "model", model)
        matrix(book, "light", light)
        matrix(book, "viewProjection", viewProjection)
        GLES30.glUniform3f(uniform(book, "eye"), 0f, 0f, DISTANCE)
        GLES30.glUniform3f(uniform(book, "sunDirection"), sun.x, sun.y, sun.z)
        GLES30.glUniform3f(uniform(book, "sunColour"), SUN * 1f, SUN * linear(0.94f), SUN * linear(0.86f))
        GLES30.glUniform1f(uniform(book, "diffuseExposure"), DIFFUSE_EXPOSURE)
        GLES30.glUniform1f(uniform(book, "specularExposure"), SPECULAR_EXPOSURE)
        listOf("colours", "normals", "surfaces", "shadows").forEachIndexed { unit, name ->
            GLES30.glUniform1i(uniform(book, name), unit)
        }
        bind(3, shadowTexture)
        for (piece in pieces) {
            bind(0, piece.skin.colour)
            bind(1, piece.skin.normal)
            bind(2, piece.skin.surface)
            draw(piece)
        }
    }

    private fun draw(piece: Piece) {
        GLES30.glBindVertexArray(piece.array)
        GLES30.glDrawElements(GLES30.GL_TRIANGLES, piece.count, GLES30.GL_UNSIGNED_INT, 0)
    }

    private fun lightMatrix(sun: Vec3): FloatArray {
        val projection = FloatArray(16)
        Matrix.orthoM(projection, 0, -2.2f, 2.2f, -2.2f, 2.2f, 1f, 12f)
        val view = FloatArray(16)
        Matrix.setLookAtM(view, 0, sun.x * 6, sun.y * 6, sun.z * 6, 0f, 0f, 0f, 0f, 1f, 0f)
        return FloatArray(16).also { Matrix.multiplyMM(it, 0, projection, 0, view, 0) }
    }

    private fun piece(part: MeshPart, shift: Vec3, skin: Skin): Piece {
        val names = IntArray(3)
        GLES30.glGenVertexArrays(1, names, 0)
        GLES30.glGenBuffers(2, names, 1)
        val (array, vertices, indices) = Triple(names[0], names[1], names[2])
        GLES30.glBindVertexArray(array)

        val data = part.interleaved(shift)
        val floats = ByteBuffer.allocateDirect(data.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer().put(data)
        floats.position(0)
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, vertices)
        GLES30.glBufferData(GLES30.GL_ARRAY_BUFFER, data.size * 4, floats, GLES30.GL_STATIC_DRAW)
        val stride = MeshPart.FLOATS_PER_VERTEX * 4
        var offset = 0
        intArrayOf(3, 3, 3, 2).forEachIndexed { location, size ->
            GLES30.glEnableVertexAttribArray(location)
            GLES30.glVertexAttribPointer(location, size, GLES30.GL_FLOAT, false, stride, offset)
            offset += size * 4
        }

        val elements = ByteBuffer.allocateDirect(part.triangles.size * 4).order(ByteOrder.nativeOrder()).asIntBuffer()
        for (index in part.triangles) elements.put(index)
        elements.position(0)
        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, indices)
        GLES30.glBufferData(GLES30.GL_ELEMENT_ARRAY_BUFFER, part.triangles.size * 4, elements, GLES30.GL_STATIC_DRAW)
        GLES30.glBindVertexArray(0)
        return Piece(array, part.triangles.size, skin)
    }

    /** Un satin uni : trois images d'un seul point. */
    private fun satin(colour: FloatArray): Skin {
        fun dot(format: Int, r: Float, g: Float, b: Float): Int {
            val name = texture(format, 1, 1, GLES30.GL_NEAREST)
            val pixel = ByteBuffer.allocateDirect(4)
            for (value in floatArrayOf(r, g, b, 1f)) pixel.put((value * 255 + 0.5f).toInt().toByte())
            pixel.position(0)
            GLES30.glTexSubImage2D(GLES30.GL_TEXTURE_2D, 0, 0, 0, 1, 1, GLES30.GL_RGBA, GLES30.GL_UNSIGNED_BYTE, pixel)
            return name
        }
        return Skin(
            dot(GLES30.GL_SRGB8_ALPHA8, colour[0], colour[1], colour[2]),
            dot(GLES30.GL_RGBA8, 0.5f, 0.5f, 1f),
            dot(GLES30.GL_RGBA8, 0.36f, 0.15f, 0f),
        )
    }

    /** Les images qui habillent une pièce, cuites une fois par `BookShaders`. */
    private class Baker {
        private val height = program(BookShaders.COVER_VERTEX, BookShaders.HEIGHT_FRAGMENT)
        private val leather = program(BookShaders.COVER_VERTEX, BookShaders.LEATHER_FRAGMENT)
        private val gilt = program(BookShaders.COVER_VERTEX, BookShaders.GILT_FRAGMENT)
        private val anisotropic =
            GLES30.glGetString(GLES30.GL_EXTENSIONS).orEmpty().contains("GL_EXT_texture_filter_anisotropic")

        fun leather(artwork: Bitmap, world: FloatArray, seed: Float, cover: Float): Skin {
            val width = artwork.width
            val tall = artwork.height
            val blind = texture(GLES30.GL_R8, width, tall, GLES30.GL_NEAREST)
            val pixels = ByteBuffer.allocateDirect(artwork.rowBytes * tall)
            artwork.copyPixelsToBuffer(pixels)
            pixels.position(0)
            GLES30.glPixelStorei(GLES30.GL_UNPACK_ALIGNMENT, 1)
            GLES30.glPixelStorei(GLES30.GL_UNPACK_ROW_LENGTH, artwork.rowBytes)
            GLES30.glTexSubImage2D(GLES30.GL_TEXTURE_2D, 0, 0, 0, width, tall, GLES30.GL_RED, GLES30.GL_UNSIGNED_BYTE, pixels)
            GLES30.glPixelStorei(GLES30.GL_UNPACK_ROW_LENGTH, 0)
            artwork.recycle()

            val heights = texture(GLES30.GL_RGBA8, width, tall, GLES30.GL_NEAREST)
            pass(height, intArrayOf(heights), "blind", blind, width, tall, world, seed, cover)
            val skin = surfaces(width, tall)
            pass(leather, intArrayOf(skin.colour, skin.normal, skin.surface), "heights", heights, width, tall, world, seed, cover)
            GLES30.glDeleteTextures(2, intArrayOf(blind, heights), 0)
            return mipmapped(skin)
        }

        fun gilt(width: Int, tall: Int, world: FloatArray): Skin {
            val skin = surfaces(width, tall)
            pass(gilt, intArrayOf(skin.colour, skin.normal, skin.surface), null, 0, width, tall, world, 5f, 0f)
            return mipmapped(skin)
        }

        fun close() {
            for (program in intArrayOf(height, leather, gilt)) GLES30.glDeleteProgram(program)
        }

        private fun surfaces(width: Int, tall: Int): Skin {
            val levels = Int.SIZE_BITS - maxOf(width, tall).countLeadingZeroBits()
            fun one(format: Int) = texture(format, width, tall, GLES30.GL_LINEAR, levels)
            return Skin(one(GLES30.GL_SRGB8_ALPHA8), one(GLES30.GL_RGBA8), one(GLES30.GL_RGBA8))
        }

        /**
         * Une image calculée, **par carreaux** : d'un seul tenant, le cuir
         * tiendrait le GPU assez longtemps pour que le système le coupe.
         */
        private fun pass(
            program: Int, targets: IntArray, inputName: String?, input: Int,
            width: Int, tall: Int, world: FloatArray, seed: Float, cover: Float,
        ) {
            val frame = frame(*targets)
            GLES30.glViewport(0, 0, width, tall)
            GLES30.glDisable(GLES30.GL_DEPTH_TEST)
            GLES30.glDisable(GLES30.GL_CULL_FACE)
            GLES30.glUseProgram(program)
            GLES30.glUniform2f(uniform(program, "size"), width.toFloat(), tall.toFloat())
            GLES30.glUniform2f(uniform(program, "world"), world[0], world[1])
            GLES30.glUniform1f(uniform(program, "seed"), seed)
            GLES30.glUniform1f(uniform(program, "cover"), cover)
            if (inputName != null) {
                bind(0, input)
                GLES30.glUniform1i(uniform(program, inputName), 0)
            }
            GLES30.glEnable(GLES30.GL_SCISSOR_TEST)
            for (y in 0 until tall step TILE) for (x in 0 until width step TILE) {
                GLES30.glScissor(x, y, TILE, TILE)
                GLES30.glDrawArrays(GLES30.GL_TRIANGLES, 0, 3)
                GLES30.glFinish()
            }
            GLES30.glDisable(GLES30.GL_SCISSOR_TEST)
            GLES30.glBindFramebuffer(GLES30.GL_FRAMEBUFFER, 0)
            GLES30.glDeleteFramebuffers(1, intArrayOf(frame), 0)
        }

        private fun mipmapped(skin: Skin): Skin {
            for (name in intArrayOf(skin.colour, skin.normal, skin.surface)) {
                GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, name)
                GLES30.glGenerateMipmap(GLES30.GL_TEXTURE_2D)
                GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_MIN_FILTER, GLES30.GL_LINEAR_MIPMAP_LINEAR)
                // Sans lui, ce qu'on voit en biais — la tranche — se brouille et se dentelle.
                if (anisotropic) GLES30.glTexParameterf(GLES30.GL_TEXTURE_2D, TEXTURE_MAX_ANISOTROPY, 8f)
            }
            return skin
        }
    }

    private companion object {
        const val FIELD_OF_VIEW = 24f
        const val DISTANCE = 9.2f
        const val SHADOW_SIZE = 1024
        const val TILE = 384

        /** `GL_TEXTURE_MAX_ANISOTROPY_EXT`, que la plateforme ne nomme pas. */
        const val TEXTURE_MAX_ANISOTROPY = 0x84FE

        /**
         * La force de la lumière rasante, et ce que le décor donne à la matière
         * et à ses reflets : réglés pour rendre les couleurs de l'iPhone, mesurées
         * aux mêmes points du livre.
         */
        const val SUN = 1.7f
        const val DIFFUSE_EXPOSURE = 0.46f
        const val SPECULAR_EXPOSURE = 0.63f

        fun linear(c: Float): Float = ((c + 0.055f) / 1.055f).pow(2.4f)

        fun texture(format: Int, width: Int, height: Int, filter: Int, levels: Int = 1): Int {
            val names = IntArray(1)
            GLES30.glGenTextures(1, names, 0)
            GLES30.glActiveTexture(GLES30.GL_TEXTURE0)
            GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, names[0])
            GLES30.glTexStorage2D(GLES30.GL_TEXTURE_2D, levels, format, width, height)
            GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_MIN_FILTER, filter)
            GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_MAG_FILTER, filter)
            GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_WRAP_S, GLES30.GL_CLAMP_TO_EDGE)
            GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_WRAP_T, GLES30.GL_CLAMP_TO_EDGE)
            return names[0]
        }

        fun frame(vararg textures: Int, attachment: Int = GLES30.GL_COLOR_ATTACHMENT0): Int {
            val names = IntArray(1)
            GLES30.glGenFramebuffers(1, names, 0)
            GLES30.glBindFramebuffer(GLES30.GL_FRAMEBUFFER, names[0])
            textures.forEachIndexed { i, texture ->
                GLES30.glFramebufferTexture2D(GLES30.GL_FRAMEBUFFER, attachment + i, GLES30.GL_TEXTURE_2D, texture, 0)
            }
            if (attachment == GLES30.GL_DEPTH_ATTACHMENT) {
                GLES30.glDrawBuffers(1, intArrayOf(GLES30.GL_NONE), 0)
            } else {
                GLES30.glDrawBuffers(textures.size, IntArray(textures.size) { attachment + it }, 0)
            }
            val status = GLES30.glCheckFramebufferStatus(GLES30.GL_FRAMEBUFFER)
            check(status == GLES30.GL_FRAMEBUFFER_COMPLETE) { "framebuffer 0x${status.toString(16)}" }
            return names[0]
        }

        fun bind(unit: Int, texture: Int) {
            GLES30.glActiveTexture(GLES30.GL_TEXTURE0 + unit)
            GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, texture)
        }

        fun uniform(program: Int, name: String): Int = GLES30.glGetUniformLocation(program, name)

        fun matrix(program: Int, name: String, value: FloatArray) {
            GLES30.glUniformMatrix4fv(uniform(program, name), 1, false, value, 0)
        }

        fun program(vertex: String, fragment: String): Int {
            fun shader(type: Int, source: String): Int {
                val name = GLES30.glCreateShader(type)
                // Sans les commentaires : des pilotes refusent leurs accents.
                GLES30.glShaderSource(name, source.replace(Regex("//.*"), ""))
                GLES30.glCompileShader(name)
                val ok = IntArray(1)
                GLES30.glGetShaderiv(name, GLES30.GL_COMPILE_STATUS, ok, 0)
                check(ok[0] != 0) { "shader : ${GLES30.glGetShaderInfoLog(name)}" }
                return name
            }
            val program = GLES30.glCreateProgram()
            GLES30.glAttachShader(program, shader(GLES30.GL_VERTEX_SHADER, vertex))
            GLES30.glAttachShader(program, shader(GLES30.GL_FRAGMENT_SHADER, fragment))
            GLES30.glLinkProgram(program)
            val ok = IntArray(1)
            GLES30.glGetProgramiv(program, GLES30.GL_LINK_STATUS, ok, 0)
            check(ok[0] != 0) { "programme : ${GLES30.glGetProgramInfoLog(program)}" }
            return program
        }

        fun check(doing: String) {
            val error = GLES30.glGetError()
            check(error == GLES30.GL_NO_ERROR) { "OpenGL 0x${error.toString(16)} en voulant $doing" }
        }
    }
}

package com.labibleont.ont.data

import com.labibleont.ont.data.bundle.versDomaine
import com.labibleont.ont.data.schema.ChuqqotFile
import com.labibleont.ont.data.schema.ontJson
import com.labibleont.ont.kit.corpus.Block
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Les ḥuqqot telles que le pipeline les écrit (#273) : des blocs polymorphes,
 * discriminés par `t`, et un rang qui décide de l'ordre de lecture.
 */
class ChuqqotTest {
    private val fichier = """
        {"schema": 1, "entries": [
          {"id": "b", "title": "La seconde", "rank": 2, "blocks": [
            {"t": "para", "nodes": [{"t": "text", "v": "Deux."}]}
          ]},
          {"id": "a", "title": "La première", "rank": 1, "blocks": [
            {"t": "heading", "level": 2, "nodes": [{"t": "text", "v": "Ce qui est posé"}]},
            {"t": "para", "nodes": [{"t": "text", "v": "Un."}]}
          ]}
        ]}
    """.trimIndent()

    @Test
    fun `les blocs se lisent avec le discriminant du schéma`() {
        val chuqqot = ontJson.decodeFromString<ChuqqotFile>(fichier).versDomaine()
        assertEquals(2, chuqqot.first().blocks.size)
        assertTrue(chuqqot.first().blocks.first() is Block.Heading)
    }

    @Test
    fun `l'ordre de lecture est celui du rang, pas celui du fichier`() {
        val chuqqot = ontJson.decodeFromString<ChuqqotFile>(fichier).versDomaine()
        assertEquals(listOf("a", "b"), chuqqot.map { it.id })
    }
}

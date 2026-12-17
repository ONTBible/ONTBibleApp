package com.labibleont.ont.data

import com.labibleont.ont.kit.reader.Highlight
import java.io.File
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * **Un numéro de verset désigne un seul verset dans son unité.**
 *
 * ## Ce que ce test constatait, et pourquoi il garde maintenant
 *
 * Le §2.2 du vault découpe en unités fonctionnelles. `bereshit-7` couvrait deux
 * chapitres bibliques, et la numérotation y recommençait au second : 46
 * versets, 22 numéros en double. Or la clé d'un surlignage est
 * `"$chapterId#$verse"` — surligner le premier « 1 » peignait aussi le second.
 *
 * Ce test **figeait** ce défaut (7 septembre 2026), pour rougir le jour où
 * quelqu'un le corrigerait. C'est arrivé le 17 décembre 2026 : le vault (#259)
 * numérote Bereshit 7 d'un seul tenant, le rang 24 porte désormais 25
 * (iOS #775). Il garde donc à présent l'inverse : aucune unité ne porte deux
 * fois le même numéro.
 *
 * Les marques déjà posées ne sont pas migrées, décidé par iOS et le Vault :
 * une marque `bereshit-7#1` ne dit pas de quelle moitié elle venait, et lui
 * ajouter 24 serait faux une fois sur deux.
 */
class CollisionDesVersetsTest {

    private val corpus = File("../../app/Resources/data/books")

    @Test
    fun `aucune unite ne porte deux fois le meme numero de verset`() {
        assertTrue("le corpus est introuvable — ce test ne mesurerait rien", corpus.listFiles().orEmpty().isNotEmpty())
        assertEquals(
            "des unités portent deux fois le même numéro : leurs surlignages se confondraient",
            emptyList<Pair<String, List<Int>>>(),
            unitesAvecDoublons(),
        )
    }

    /** L'unité qui avait le défaut : autant de clés que de versets. */
    @Test
    fun `bereshit-7 donne une cle distincte a chacun de ses versets`() {
        val versets = versetsDe("bereshit-7")
        assertEquals(46, versets.size)
        assertEquals(versets.size, versets.map { Highlight.key("bereshit-7", it) }.toSet().size)
    }

    private fun unitesAvecDoublons(): List<Pair<String, List<Int>>> =
        corpus.listFiles().orEmpty().flatMap { fichier ->
            val livre = Json.parseToJsonElement(fichier.readText()).jsonObject
            livre["chapters"]?.jsonArray.orEmpty().mapNotNull { unite ->
                val o = unite.jsonObject
                val id = o["id"]?.jsonPrimitive?.content ?: return@mapNotNull null
                val ns = numerosDe(o)
                val doublons = ns.groupingBy { it }.eachCount()
                    .filterValues { it > 1 }.keys.sorted()
                if (doublons.isEmpty()) null else id to doublons
            }
        }

    private fun versetsDe(uniteId: String): List<Int> =
        corpus.listFiles().orEmpty().firstNotNullOf { fichier ->
            Json.parseToJsonElement(fichier.readText()).jsonObject["chapters"]
                ?.jsonArray.orEmpty()
                .map { it.jsonObject }
                .firstOrNull { it["id"]?.jsonPrimitive?.content == uniteId }
                ?.let(::numerosDe)
        }

    private fun numerosDe(unite: kotlinx.serialization.json.JsonObject): List<Int> =
        unite["blocks"]?.jsonArray.orEmpty().flatMap { bloc ->
            bloc.jsonObject["verses"]?.jsonArray.orEmpty().mapNotNull {
                it.jsonObject["n"]?.jsonPrimitive?.content?.toIntOrNull()
            }
        }
}

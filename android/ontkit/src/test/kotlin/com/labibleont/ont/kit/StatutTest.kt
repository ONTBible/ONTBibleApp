package com.labibleont.ont.kit

import com.labibleont.ont.kit.corpus.Status
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Ce qu'un statut implique.
 *
 * ## Le défaut que ces épreuves gardent
 *
 * `Status` a gagné `ATELIER` — les unités de `in-writing/`, que `dist/` ne porte
 * pas. Le `when` de `SchemaMapping` a rougi, comme voulu. Mais une comparaison
 * n'a rien dit :
 *
 *     if (unite.status == Status.BROUILLON) { … }   // ReferencePicker
 *
 * Elle rend `false` pour `ATELIER` : l'unité non relue perdait son point, et le
 * compilateur restait muet — comparer deux statuts est légitime en soi. Un
 * `enum class` Kotlin est `equals` par identité et ne peut pas le refuser.
 */
class StatutTest {
    /**
     * **L'invariant qui garde le lecteur.** Tout statut qui ne fait pas
     * référence porte un avertissement, et cet avertissement a un texte.
     *
     * Écrite sur `entries` plutôt que sur une liste recopiée : une liste
     * recopiée ne grandit pas avec l'enum, et c'est précisément le trou qu'on
     * vient de fermer un étage plus bas.
     */
    @Test
    fun `tout statut qui ne fait pas reference porte un avertissement nomme`() {
        for (statut in Status.entries.filter { !it.faitReference }) {
            assertTrue(
                "${statut.cle} ne fait pas référence et n'avertit pas",
                statut.porteUnAvertissement,
            )
            assertNotNull("${statut.cle} avertit sans rien dire", statut.avertissement)
            assertTrue(statut.avertissement!!.isNotEmpty())
        }
    }

    /** Et la réciproque, sans quoi la précédente passerait sur un `faitReference` toujours vrai. */
    @Test
    fun `un statut qui fait reference n'avertit pas`() {
        for (statut in Status.entries.filter { it.faitReference }) {
            assertTrue(!statut.porteUnAvertissement)
            assertNull(statut.avertissement)
        }
    }

    /**
     * `LOCKED` est le **seul** à faire référence — la définition du §12.
     *
     * Formulée comme une liste complète et non cas par cas : un statut neuf qui
     * se déclarerait « fait référence » par mégarde la fait rougir.
     */
    @Test
    fun `un seul statut fait reference`() {
        assertEquals(listOf(Status.LOCKED), Status.entries.filter { it.faitReference })
    }

    /** L'atelier n'est pas publiable, et il est le seul. */
    @Test
    fun `l'atelier est le seul statut non publiable`() {
        assertEquals(listOf(Status.ATELIER), Status.entries.filter { !it.publiable })
    }

    /**
     * **Le repli d'une clé inconnue ne fait jamais référence.**
     *
     * Il valait `LOCKED`. Un corpus plus récent que cette liseuse, un champ
     * absent, une donnée abîmée : chacun devenait une unité **faisant
     * référence**, affichée sans point ni avertissement. Et rien ne distingue à
     * l'écran un `LOCKED` reçu d'un `LOCKED` inventé par le repli.
     *
     * L'épreuve porte sur l'implication, non sur la variante : si le repli
     * change un jour pour un autre statut prudent, elle reste juste.
     */
    @Test
    fun `une cle inconnue ne fait jamais reference`() {
        for (cle in listOf(null, "", "atelier-bis", "LOCKED", "en-cours")) {
            val statut = Status.depuis(cle)
            assertTrue(
                "la clé $cle est repliée sur ${statut.cle}, qui fait référence",
                !statut.faitReference,
            )
            assertTrue(statut.porteUnAvertissement)
        }
    }

    /** Une clé connue se relit en elle-même. */
    @Test
    fun `chaque cle connue se relit`() {
        for (statut in Status.entries) {
            assertEquals(statut, Status.depuis(statut.cle))
        }
    }

    /**
     * Les clés sont celles du pipeline, et c'est un contrat.
     *
     * Elles voyagent dans le JSON jusqu'aux trois liseuses, et
     * `scripts/corpus.sh` cherche littéralement `"status":"atelier"` pour
     * refuser de publier.
     */
    @Test
    fun `les cles sont celles du pipeline`() {
        assertEquals("locked", Status.LOCKED.cle)
        assertEquals("brouillon", Status.BROUILLON.cle)
        assertEquals("atelier", Status.ATELIER.cle)
        assertEquals(3, Status.entries.size)
    }

    /** Deux avertissements distincts — un chantier n'est pas un texte relu. */
    @Test
    fun `chaque avertissement est distinct`() {
        val textes = Status.entries.mapNotNull { it.avertissement }
        assertEquals(textes.size, textes.toSet().size)
    }
}

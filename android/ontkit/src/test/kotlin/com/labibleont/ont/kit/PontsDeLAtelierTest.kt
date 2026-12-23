package com.labibleont.ont.kit

import com.labibleont.ont.kit.corpus.Registre
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * Les ponts du paquet de l'atelier passent **avant** la table publique, pour
 * les noms comme pour les gloses (iOS #710). Noms fictifs : rien de l'atelier
 * dans le dépôt public.
 */
public class PontsDeLAtelierTest {

    @After
    public fun retirer() {
        Registre.workshopBridges = emptyMap()
        Registre.bridgeNames = emptyMap()
        Registre.glossNames = emptyMap()
        Registre.bridgeLanguage = null
    }

    @Test
    public fun `l atelier passe avant la table publique`() {
        Registre.bridgeLanguage = "en"
        Registre.bridgeNames = mapOf("un pont fictif" to mapOf("en" to "public"))
        Registre.workshopBridges = mapOf("un pont fictif" to mapOf("en" to "atelier"))
        assertEquals("atelier", Registre.bridge("un pont fictif"))
    }

    @Test
    public fun `l atelier traduit aussi les gloses`() {
        Registre.bridgeLanguage = "en"
        Registre.workshopBridges = mapOf("une glose fictive" to mapOf("en" to "a fictional gloss"))
        assertEquals("a fictional gloss", Registre.gloss("une glose fictive"))
    }

    @Test
    public fun `en francais le pont reste celui du corpus`() {
        Registre.bridgeLanguage = "fr"
        Registre.workshopBridges = mapOf("un pont fictif" to mapOf("fr" to "autre chose"))
        assertEquals("un pont fictif", Registre.bridge("un pont fictif"))
    }

    @Test
    public fun `sans l atelier la table publique repond`() {
        Registre.bridgeLanguage = "en"
        Registre.bridgeNames = mapOf("un pont fictif" to mapOf("en" to "public"))
        assertEquals("public", Registre.bridge("un pont fictif"))
    }
}

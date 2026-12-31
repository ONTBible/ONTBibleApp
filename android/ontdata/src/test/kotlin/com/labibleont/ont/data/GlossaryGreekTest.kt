package com.labibleont.ont.data

import com.labibleont.ont.data.bundle.versDomaine
import com.labibleont.ont.data.schema.GlossaryEntry
import com.labibleont.ont.kit.glossary.GreekForm
import com.labibleont.ont.kit.glossary.SourceLanguage
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Test

/** Le grec d'un mot du glossaire arrive du fil jusqu'au domaine (#1147). */
class GlossaryGreekTest {

    private fun entry(extra: String) = Json { ignoreUnknownKeys = true }.decodeFromString<GlossaryEntry>(
        """{"lemma":"agora","title":"agora","tagged":false,"forms":[],"hebrew":null,"rendering":null,""" +
            """"definition":null,"taggingNote":null,"firstUse":null,"sourceSection":null,""" +
            """"count":0,"bodyCount":0,"glossCount":0$extra}""",
    ).versDomaine()

    @Test
    fun `the greek is read, and says the language`() {
        val agora = entry(""","language":"grc","greek":[{"strong":"G58","form":"ἀγορά"}]""")
        assertEquals(listOf(GreekForm("G58", "ἀγορά")), agora.greek)
        assertEquals(listOf(SourceLanguage.GREEK), agora.languages)
    }

    @Test
    fun `an older corpus without the key is read as before`() {
        assertEquals(emptyList<GreekForm>(), entry("").greek)
    }
}

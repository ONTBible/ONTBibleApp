package com.labibleont.ont

import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File
import java.util.Locale

/** Les langues proposées par le système sont celles dont l'app a les textes (#1099). */
class LocalesConfigTest {

    @Test
    fun `the system offers exactly the languages that have texts`() {
        val declared = Regex("""android:name="([^"]+)"""")
            .findAll(File("src/main/res/xml/locales_config.xml").readText())
            .map { Locale.forLanguageTag(it.groupValues[1]) }.toSet()
        val translated = File("../ontfeatures/src/main/res").listFiles().orEmpty()
            .filter { File(it, "strings.xml").exists() }
            // `values/` porte l'anglais, le repli du système.
            .map { it.name.removePrefix("values").removePrefix("-").removePrefix("b+").replace('+', '-').ifEmpty { "en" } }
            .map(Locale::forLanguageTag).toSet()
        assertEquals(7, translated.size)
        assertEquals(translated, declared)
    }
}

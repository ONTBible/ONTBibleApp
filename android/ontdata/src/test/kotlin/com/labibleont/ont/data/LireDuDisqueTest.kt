package com.labibleont.ont.data

import com.labibleont.ont.data.remote.lireDuDisque
import com.labibleont.ont.data.schema.Book
import com.labibleont.ont.data.schema.GlossaryFile
import com.labibleont.ont.data.schema.SearchFile
import com.labibleont.ont.data.schema.ShemotFile
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test
import java.io.File

/**
 * **Le corpus téléchargé se lit** (#696).
 *
 * Les dépôts disque décodaient avec un `Json` par défaut, qui cherche le
 * discriminant `type` quand le schéma écrit `t`. Tout fichier à blocs ou à
 * inlines échouait, et l'app retombait en silence sur le bundle. L'épreuve
 * donne au décodeur du disque les **vrais** fichiers du pipeline, ceux que
 * l'app embarque : un fichier de papier sans polymorphisme n'aurait rien vu.
 */
class LireDuDisqueTest {
    private val donnees: File =
        generateSequence(File("").absoluteFile) { it.parentFile }
            .map { File(it, "app/Resources/data") }
            .first { it.isDirectory }

    @Test
    fun `un livre téléchargé se lit`() {
        val livre = donnees.resolve("books").listFiles { f -> f.extension == "json" }!!.first()
        assertNotNull(livre.name, lireDuDisque<Book>(donnees, "books/${livre.name}"))
    }

    @Test
    fun `le glossaire, les Shemot et la recherche téléchargés se lisent`() {
        assertNotNull(lireDuDisque<GlossaryFile>(donnees, "glossary.json"))
        assertNotNull(lireDuDisque<ShemotFile>(donnees, "shemot.json"))
        assertNotNull(lireDuDisque<SearchFile>(donnees, "search.json"))
    }

    @Test
    fun `un fichier absent rend null, et le dépôt retombe sur le bundle`() {
        assertNull(lireDuDisque<GlossaryFile>(donnees, "n-existe-pas.json"))
    }
}

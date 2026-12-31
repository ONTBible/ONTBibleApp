package com.labibleont.ont.data

import com.labibleont.ont.data.remote.DiskSourcesRepository
import com.labibleont.ont.kit.ports.SourcesRepository
import com.labibleont.ont.kit.sources.BookSources
import com.labibleont.ont.kit.sources.SourceUnit
import com.labibleont.ont.kit.sources.Witness
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class SourceCreditsTest {

    @get:Rule val folder = TemporaryFolder()

    @Test
    fun `on crédite les témoins qu'un livre porte, et eux seuls`() {
        File(folder.root, "sources").mkdirs()
        File(folder.root, "sources/manifeste.json").writeText(
            """
            {"schema":1,"genere":"2026-12-24T00:00:00Z",
             "temoins":{"grc-example":{"nom":"Example","langue":"grc","attribution":"Example edition, 1866."},
                        "lat-unused":{"nom":"Unused","langue":"lat","attribution":"Never shipped."}},
             "livres":{"example-book":{"temoins":{"grc-example":{"chemin":"sources/grc-example/example-book.json","octets":1,"sha256":"00"}}}}}
            """,
        )

        val credited = DiskSourcesRepository(folder.root, EmptyPackage).witnessesInUse()

        assertEquals(listOf("Example edition, 1866."), credited.map { it.attribution })
    }

    private object EmptyPackage : SourcesRepository {
        override fun sources(book: String): BookSources = BookSources.None(null)
        override fun witnessesInUse(): List<Witness> = emptyList()
        override fun unit(book: String, witness: String, unit: String): SourceUnit? = null
    }
}

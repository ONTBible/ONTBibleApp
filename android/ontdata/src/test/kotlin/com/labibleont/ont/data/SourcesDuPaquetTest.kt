package com.labibleont.ont.data

import com.labibleont.ont.data.bundle.versDomaine
import com.labibleont.ont.data.remote.DiskSourcesRepository
import com.labibleont.ont.data.schema.Book as DtoBook
import com.labibleont.ont.data.schema.ontJson
import com.labibleont.ont.kit.corpus.CibleDuNiveauTrois
import com.labibleont.ont.kit.ports.SourcesRepository
import com.labibleont.ont.kit.sources.AbsenceCause
import com.labibleont.ont.kit.sources.BookSources
import com.labibleont.ont.kit.sources.SourceUnit
import com.labibleont.ont.kit.sources.positionOf
import java.io.File
import java.nio.file.Files
import java.text.Normalizer
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.jsonObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import com.labibleont.ont.kit.search.SearchEngine
import org.junit.Test

/**
 * Les langues sources, décodées depuis **les vrais fichiers émis** — le pendant
 * de `SourcesDuBundleTests` d'iOS, valeur pour valeur.
 *
 * ## Pourquoi c'est le seul garde-fou de la couche
 *
 * Les DTO de `SourcesFile.kt` sont écrits à la main : le codegen ne couvre pas
 * `sources.rs`. Un champ renommé là-bas ne casse aucune compilation — il fait
 * décoder `null`, et la feuille s'ouvre sans ses mots touchables. Ce test lit
 * donc le fichier que le pipeline a réellement écrit, et exige des valeurs
 * connues.
 *
 * Contrairement aux autres épreuves du corpus réel, **il ne s'abstient pas**
 * quand les fichiers manquent : ils sont commités sous `app/Resources/data`, et
 * la CI les recopie depuis `dist/`. Leur absence est une panne, pas un état.
 */
class SourcesDuPaquetTest {

    private val donnees = File("../../app/Resources/data")

    /** Un paquet muet, pour que le disque réponde seul. */
    private object PaquetMuet : SourcesRepository {
        override fun sources(book: String): BookSources = BookSources.None(null)
        override fun unit(book: String, witness: String, unit: String): SourceUnit? = null
    }

    /** Les ressources lues **comme un disque** : le même code que la liseuse. */
    private fun depot(): SourcesRepository = DiskSourcesRepository(donnees, PaquetMuet)

    private fun unite(id: String): SourceUnit =
        checkNotNull(depot().unit("bereshit", "he-wlc", id)) { "l'unité $id manque au témoin hébreu" }

    @Test
    fun `le corpus embarque porte bien les langues sources`() {
        assertTrue(
            "sources/manifeste.json est absent de app/Resources/data — relancer scripts/corpus.sh",
            File(donnees, "sources/manifeste.json").isFile,
        )
        assertTrue(File(donnees, "sources/he-wlc/bereshit.json").isFile)
    }

    // ── Le manifeste ──────────────────────────────────────────────────────

    @Test
    fun `le manifeste nomme le temoin hebreu et son credit litteral`() {
        val sources = depot().sources("bereshit")
        assertTrue("bereshit devrait porter au moins un témoin", sources is BookSources.Witnesses)
        val wlc = sources.availableWitnesses.first { it.key == "he-wlc" }
        assertEquals("Westminster Leningrad Codex + Open Scriptures Hebrew Bible", wlc.name)
        assertEquals("he", wlc.language.code)
        assertTrue(wlc.language.rightToLeft)
        // Littérale : les licences exigent un crédit exact, jamais recomposé.
        assertTrue(wlc.attribution.contains("Open Scriptures Hebrew Bible, CC BY 4.0"))
        assertNull("le WLC est de première main", wlc.degree)
    }

    @Test
    fun `un livre sans temoin porte l'explication du vault et sa cause`() {
        val sources = depot().sources("yovelim")
        assertTrue("yovelim ne devrait porter aucun témoin", sources is BookSources.None)
        val t = checkNotNull((sources as BookSources.None).transmission) { "le vault doit expliquer l'absence" }
        assertTrue(t.explanation.contains("fragments à Qumrân"))
        assertEquals(AbsenceCause.NoReusableEdition, t.cause)
    }

    @Test
    fun `la cause accentuee du manifeste tombe sur le bon cas`() {
        // Le livre se cherche dans le manifeste, il ne se nomme pas : l'épreuve
        // figeait `chazon-barukh`, qui a reçu son témoin syriaque le
        // 24 décembre 2026 (vault 613eae4b), et elle a rougi sur les deux
        // plateformes sans que rien ne soit cassé. Ce qu'elle garde, c'est le
        // décodage de « témoin », accent compris.
        val manifeste = ontJson.parseToJsonElement(File(donnees, "sources/manifeste.json").readText()).jsonObject
        val livre = manifeste.getValue("livres").jsonObject.entries
            .firstOrNull { (_, v) -> v.jsonObject["cause"]?.jsonPrimitive?.content == "témoin" }
            ?.key
        checkNotNull(livre) { "plus aucun livre du manifeste ne porte la cause « témoin » : l'épreuve n'a plus rien à lire" }
        val sources = depot().sources(livre) as BookSources.None
        assertEquals(AbsenceCause.TextLost, sources.transmission?.cause)
    }

    // ── Le texte, mot à mot ───────────────────────────────────────────────

    @Test
    fun `Bereshit 1-1 se rend mot a mot avec les fiches qu'il ouvre`() {
        val u = unite("bereshit-1")
        assertEquals("he-wlc", u.witness.key)

        val v = checkNotNull(u.verse(0))
        assertEquals("le garde : la position 0 doit porter le numéro 1", 1, v.number)
        assertEquals(7, v.words.size)
        assertTrue(v.text.nfc().startsWith("בְּרֵאשִׁ֖ית בָּרָ֣א".nfc()))

        val bara = v.word(1)!!
        assertEquals("בָּרָ֣א".nfc(), bara.text.nfc())
        assertEquals("1254 a", bara.lemma)
        assertEquals("HVqp3ms", bara.morphology)
        assertEquals(CibleDuNiveauTrois.Term("baraʾ"), bara.target)

        // `אֵ֥ת` est étiqueté mais n'ouvre rien : un mot sans fiche se lit comme
        // un mot sans fiche, jamais comme celle d'un autre.
        val et = v.word(3)!!
        assertEquals("אֵ֥ת".nfc(), et.text.nfc())
        assertEquals("853", et.lemma)
        assertNull(et.target)
    }

    @Test
    fun `la translitteration du vault arrive jusqu'au domaine`() {
        val v = unite("bereshit-1").verse(0)!!
        val elohim = v.word(2)!!
        assertEquals("אֱלֹהִ֑ים".nfc(), elohim.text.nfc())
        val translit = checkNotNull(elohim.transliteration) { "le mot le mieux glosé du corpus doit porter sa translittération" }
        // La forme repliée, pas la graphie : le vault réforme ses signes, et
        // depuis le 21/12/26 la majuscule et les traits (« ʾĔlohīm »). Le pli de
        // la recherche, comme iOS (`SearchEngine.fold`).
        val repliee = SearchEngine.fold(translit)
        assertTrue("« $translit » devrait se replier en …elohim", repliee.endsWith("elohim"))
        assertTrue("une translittération présente n'est jamais vide", v.words.all { it.transliteration?.isNotEmpty() ?: true })
    }

    @Test
    fun `le rang adresse un verset, pas son numero`() {
        val u = unite("bereshit-7")
        assertEquals(46, u.verses.size)
        val premier = u.verse(0)!!
        val second = u.verse(24)!!
        // Jusqu'au 17/12/26, la numérotation repartait de 1 au second chapitre
        // reçu : deux « 1 » aux rangs 0 et 24. Le vault l'a fait numéroter d'un
        // seul tenant (vault #259) — le rang 24 porte 25. Le piège ne se montre
        // plus, mais le rang reste l'adresse : c'est ce qu'on éprouve (iOS
        // `leRangAdresseUnVerset`).
        assertEquals(1, premier.number)
        assertEquals(25, second.number)
        assertNotEquals("deux rangs, deux versets distincts", premier.text, second.text)
        assertTrue(premier.text.nfc().startsWith("וַיֹּ֤אמֶר".nfc()))
        assertTrue(second.text.nfc().startsWith("וַיִּזְכֹּ֤ר".nfc()))
    }

    @Test
    fun `deux mots identiques dans un verset gardent deux identites`() {
        val v = unite("bereshit-1").verse(0)!!
        assertEquals(v.words.size, v.words.map { it.rank }.toSet().size)
        assertEquals((0 until v.words.size).toList(), v.words.map { it.rank })
    }

    // ── Le port, de bout en bout ──────────────────────────────────────────

    @Test
    fun `un verset se demande a tous ses temoins d'un coup`() {
        val lignes = depot().verse("bereshit", "bereshit-1", 0)
        // Le grec, le guèze, le latin sont annoncés sans être présents : omis,
        // jamais rendus vides.
        assertEquals(1, lignes.size)
        val ligne = lignes.single()
        assertEquals("he-wlc", ligne.witness.key)
        assertEquals(7, ligne.verse.words.size)
        assertEquals("he-wlc#0", ligne.id)
    }

    @Test
    fun `un livre inconnu ne rend rien, et ne leve pas`() {
        assertEquals(BookSources.None(null), depot().sources("nexiste-pas"))
        assertNull(depot().unit("nexiste-pas", "he-wlc", "x-1"))
        assertNull(depot().unit("bereshit", "grc-sblgnt", "bereshit-1"))
        assertNull(depot().unit("bereshit", "he-wlc", "bereshit-99"))
    }

    // ── La lecture rejoint la source par la position ──────────────────────

    /**
     * Le contrat que la feuille tient : le verset ONT à la position *i* de son
     * unité est le verset source au rang *i*. Le numéro sert de **garde** — il
     * doit concorder à chaque position, sur tout le livre.
     *
     * Et *Bereshit* 7 est le cas qui le distingue d'un accès par numéro : son
     * second « 1 », pris par la position, rejoint `וַיִּזְכֹּ֤ר` ; pris par le
     * numéro, il rejoindrait le premier verset de l'unité.
     */
    @Test
    fun `chaque verset ONT rejoint sa source par sa position`() {
        val livre = ontJson.decodeFromString<DtoBook>(File(donnees, "books/bereshit.json").readText()).versDomaine()
        var unitesVerifiees = 0
        for (chapitre in livre.chapters) {
            val source = depot().unit("bereshit", "he-wlc", chapitre.id) ?: continue
            assertEquals("${chapitre.id} : autant de versets des deux côtés", chapitre.verses.size, source.verses.size)
            for (verset in chapitre.verses) {
                val position = checkNotNull(chapitre.positionOf(verset))
                assertEquals(chapitre.id, position.unit)
                assertEquals("bereshit", position.book)
                assertEquals(
                    "${chapitre.id} position ${position.position} : le numéro garde la jointure",
                    verset.n,
                    source.verse(position.position)?.number,
                )
            }
            unitesVerifiees++
        }
        assertTrue("au moins une unité devait être jointe", unitesVerifiees > 10)

        // Le premier verset du second chapitre reçu (vault #259 : il porte 25,
        // et portait un second « 1 » avant le 17/12/26).
        val septieme = livre.chapters.first { it.id == "bereshit-7" }
        val secondUn = septieme.verses.single { it.n == 25 }
        val position = septieme.positionOf(secondUn)!!
        assertEquals(24, position.position)
        assertTrue(
            depot().verse("bereshit", "bereshit-7", position.position).single().verse.text.nfc().startsWith("וַיִּזְכֹּ֤ר".nfc()),
        )
    }

    // ── Le disque recouvre le paquet, d'un bloc ───────────────────────────

    @Test
    fun `sans manifeste sur le disque, le paquet repond`() {
        val vide = Files.createTempDirectory("sources-vide").toFile()
        try {
            val depot = DiskSourcesRepository(vide, depot())
            assertTrue(depot.sources("bereshit") is BookSources.Witnesses)
            assertEquals(7, depot.unit("bereshit", "he-wlc", "bereshit-1")?.verse(0)?.words?.size)
        } finally {
            vide.deleteRecursively()
        }
    }

    /**
     * La bascule est **d'un bloc** : un manifeste sur le disque fait foi pour
     * tout, même pour un témoin dont le fichier n'est que dans le paquet. Mêler
     * les deux ferait chercher un chemin que l'un des deux ne connaît pas.
     */
    @Test
    fun `un manifeste sur le disque fait foi pour tout, sans repli par fichier`() {
        val disque = Files.createTempDirectory("sources-disque").toFile()
        try {
            File(disque, "sources").mkdirs()
            File(disque, "sources/manifeste.json").writeText(
                """
                {"schema":1,
                 "temoins":{"he-wlc":{"nom":"WLC du disque","langue":"he","attribution":"crédit"}},
                 "livres":{"bereshit":{"temoins":{"he-wlc":{"chemin":"sources/he-wlc/bereshit.json","octets":1,"sha256":"x"}}}}}
                """.trimIndent(),
            )
            val depot = DiskSourcesRepository(disque, depot())
            assertEquals("WLC du disque", depot.sources("bereshit").availableWitnesses.single().name)
            // Le fichier du témoin n'est pas sur le disque : pas de repli sur le paquet.
            assertNull(depot.unit("bereshit", "he-wlc", "bereshit-1"))
            // Un livre que le manifeste du disque ne nomme pas n'a pas de source,
            // même si le paquet lui en connaît une explication.
            assertEquals(BookSources.None(null), depot.sources("yovelim"))

            // Le fichier arrive : le disque répond, avec le nom du disque.
            File(disque, "sources/he-wlc").mkdirs()
            File(disque, "sources/he-wlc/bereshit.json").writeText(
                """{"temoin":"he-wlc","unites":{"bereshit-1":[{"n":1,"t":"א ב"},{"n":2,"t":"ג","mots":[{"t":"ג"}]}]}}""",
            )
            val relu = DiskSourcesRepository(disque, PaquetMuet)
            val u = relu.unit("bereshit", "he-wlc", "bereshit-1")!!
            assertEquals("WLC du disque", u.witness.name)
            assertEquals(2, u.verses.size)
            assertTrue("sans `mots`, un verset n'a rien à toucher", u.verse(0)!!.words.isEmpty())
            assertEquals(listOf(0), u.verse(1)!!.words.map { it.rank })
        } finally {
            disque.deleteRecursively()
        }
    }

    @Test
    fun `un manifeste illisible sur le disque laisse repondre le paquet`() {
        val disque = Files.createTempDirectory("sources-illisible").toFile()
        try {
            File(disque, "sources").mkdirs()
            File(disque, "sources/manifeste.json").writeText("{pas du json")
            val depot = DiskSourcesRepository(disque, depot())
            assertFalse(depot.sources("bereshit").availableWitnesses.isEmpty())
            assertNotNull(depot.unit("bereshit", "he-wlc", "bereshit-1"))
        } finally {
            disque.deleteRecursively()
        }
    }
}

/**
 * Le texte du témoin garde l'ordre des signes du WLC — le *dagesh* avant le
 * *sheva*, par exemple —, que l'éditeur de ce fichier réordonne en forme
 * canonique. On compare donc **sous NFC des deux côtés** : c'est la lettre et
 * ses signes qu'on éprouve, pas l'ordre de saisie.
 */
private fun String.nfc(): String = Normalizer.normalize(this, Normalizer.Form.NFC)

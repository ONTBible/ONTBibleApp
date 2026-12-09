package com.labibleont.ont

import com.labibleont.ont.kit.reader.LienProfond
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Les adresses d'`ontbible.com` que l'app réclame, et celles qu'elle laisse.
 *
 * ## Ce que cette épreuve garde, et pourquoi elle lit du XML
 *
 * Signalé par la session du site le 9 décembre 2026, PRO-238. Le filtre
 * d'App Link ne portait aucun chemin — et un filtre sans chemin matche *tous*
 * les chemins de l'hôte. L'app réclamait donc le site entier, dont
 * `/fr/compte/retour`, qui porte le code d'autorisation du fournisseur.
 *
 * Le défaut ne vivait pas dans du Kotlin : `LienProfond.lire` rendait déjà
 * `null` sur ces adresses, correctement. Il vivait dans le **manifeste**, qui
 * décidait d'ouvrir l'app avant que la moindre ligne de notre code tourne.
 *
 * > ==Une épreuve qui n'interroge que le code ne peut pas voir un défaut qui
 * > est dans la déclaration.== C'est pourquoi celle-ci lit le XML.
 *
 * ## Les deux moitiés, et pourquoi aucune ne suffit
 *
 * |  | ce que ça mesure |
 * |---|---|
 * | le manifeste | si Android **ouvre l'app** pour cette adresse |
 * | `LienProfond` | si l'app **sait quoi en faire** une fois ouverte |
 *
 * Une adresse réclamée que `LienProfond` ne sait pas lire ouvre l'app sur
 * rien — c'est exactement le défaut qu'on répare. Les deux se mesurent donc
 * ensemble, et le témoin positif les apparie.
 *
 * ## Le piège que l'épreuve se tend à elle-même
 *
 * Si [motifsDuManifeste] se trompe et rend un ensemble **vide**, tout est
 * refusé et les refus ci-dessous passent au vert sans rien mesurer. C'est la
 * forme la plus discrète du faux zéro : une absence ne se relit pas.
 *
 * D'où [l_instrument_lit_bien_le_manifeste], qui éprouve l'instrument sur un
 * cas dont on connaît la réponse, avant de s'en servir.
 */
class LiensQueLAppReclameTest {

    // ─────────────────────────────────────────────────────────────────────
    // L'instrument
    // ─────────────────────────────────────────────────────────────────────

    /** Un matcher de chemin tel qu'Android le lit dans `<data>`. */
    private sealed interface Motif {
        fun matche(chemin: String): Boolean

        /**
         * Un `<data>` qui ne porte **aucun** attribut de chemin.
         *
         * C'est la règle d'Android, et elle est contre-intuitive : un filtre
         * sans chemin ne matche pas *rien*, il matche **tout** l'hôte. C'est
         * exactement le défaut que cette épreuve garde, et il faut donc que
         * l'instrument le modélise — sans quoi il rendrait l'ancien manifeste
         * vert en le lisant comme « aucun chemin accordé ».
         *
         * > ==Un instrument qui se trompe dans le même sens que le défaut ne
         * > peut pas le voir.==
         */
        data object Tout : Motif {
            override fun matche(chemin: String): Boolean = true
        }

        /** `android:path` — l'égalité, qui ne préfixe rien. */
        data class Exact(val valeur: String) : Motif {
            override fun matche(chemin: String): Boolean = chemin == valeur
        }

        /** `android:pathPrefix` — le préfixe, et tout ce qui finira dessous. */
        data class Prefixe(val valeur: String) : Motif {
            override fun matche(chemin: String): Boolean = chemin.startsWith(valeur)
        }
    }

    /**
     * Les motifs déclarés pour `https://ontbible.com`, un par `<data>`.
     *
     * Lu comme du texte plutôt que par un analyseur XML : ce qu'on veut
     * éprouver est ce qui est **écrit**, pas ce qu'un analyseur en
     * reconstituerait. Un attribut déplacé dans un autre filtre doit faire
     * rougir, pas se faire rattraper.
     */
    private fun motifsDuManifeste(): List<Motif> {
        val texte = manifeste().readText()

        val bloc = texte
            .substringAfter("<intent-filter android:autoVerify=\"true\">", "")
            .substringBefore("</intent-filter>", "")
        assertTrue(
            "le filtre vérifié d'App Link est introuvable dans le manifeste",
            bloc.isNotBlank(),
        )

        // Sans les commentaires : ils citent des chemins, et un exemple cité
        // n'est pas une déclaration.
        val declare = bloc.replace(Regex("<!--.*?-->", RegexOption.DOT_MATCHES_ALL), "")

        return Regex("<data\\b[^>]*>").findAll(declare)
            .map { it.value }
            .filter { it.contains("android:host=\"ontbible.com\"") }
            .map { element ->
                val exact = Regex("android:path=\"([^\"]+)\"").find(element)
                val prefixe = Regex("android:pathPrefix=\"([^\"]+)\"").find(element)
                when {
                    exact != null -> Motif.Exact(exact.groupValues[1])
                    prefixe != null -> Motif.Prefixe(prefixe.groupValues[1])
                    // Ni l'un ni l'autre : tout l'hôte est accordé.
                    else -> Motif.Tout
                }
            }
            .toList()
    }

    private fun manifeste(): File {
        val candidats = listOf(
            File("src/main/AndroidManifest.xml"),
            File("app/src/main/AndroidManifest.xml"),
            File("android/app/src/main/AndroidManifest.xml"),
        )
        return candidats.firstOrNull { it.isFile }
            ?: throw AssertionError(
                "AndroidManifest.xml introuvable depuis ${File(".").absolutePath}",
            )
    }

    /** Ce qu'Android ferait de cette adresse : ouvrir l'app, ou la laisser. */
    private fun reclamee(adresse: String): Boolean {
        val sansSchema = adresse.removePrefix("https://")
        if (sansSchema == adresse) return false
        val hote = sansSchema.substringBefore('/')
        if (!hote.equals("ontbible.com", ignoreCase = true)) return false

        val chemin = "/" + sansSchema.substringAfter('/', "").substringBefore('?')
        return motifsDuManifeste().any { it.matche(chemin) }
    }

    // ─────────────────────────────────────────────────────────────────────
    // Le témoin de l'instrument, avant tout le reste
    // ─────────────────────────────────────────────────────────────────────

    /**
     * **Sans celle-ci, les six refus ci-dessous ne mesureraient rien.**
     *
     * Un ensemble de motifs vide refuse tout. L'épreuve serait verte et le
     * manifeste pourrait réclamer le site entier sans que personne le voie —
     * c'est-à-dire exactement l'état qu'on vient de quitter.
     */
    @Test
    fun `l instrument lit bien le manifeste`() {
        val motifs = motifsDuManifeste()
        assertTrue(
            "aucun motif de chemin lu — l'instrument est en cause, pas le manifeste",
            motifs.isNotEmpty(),
        )
        assertTrue(
            "le préfixe de lecture français n'est pas déclaré : $motifs",
            motifs.contains(Motif.Prefixe("/fr/lire/")),
        )
    }

    // ─────────────────────────────────────────────────────────────────────
    // Ce que l'app ne réclame pas
    // ─────────────────────────────────────────────────────────────────────

    /**
     * **Les routes de compte, celles que la redirection traverse.**
     *
     * `/fr/compte/retour` est la seule des vingt où l'interruption est
     * *nuisible* et non seulement décevante : elle porte le code
     * d'autorisation, et le navigateur qui l'attend n'a plus rien.
     *
     * Elle ne nous sert jamais — le retour d'Android arrive par le schéma
     * privé, `ont://auth/callback`.
     */
    @Test
    fun `les routes de compte ne sont pas reclamees`() {
        val refusees = listOf(
            "https://ontbible.com/fr/compte",
            "https://ontbible.com/fr/compte/retour?code=abc123",
            "https://ontbible.com/fr/compte/aller/apple",
            "https://ontbible.com/fr/compte/partir",
            "https://ontbible.com/fr/liseuse/compte",
            "https://ontbible.com/fr/webapp/compte",
        )
        for (adresse in refusees) {
            assertFalse(
                "l'app réclame $adresse — elle s'ouvrira sur rien, et la connexion web restera en plan",
                reclamee(adresse),
            )
        }
    }

    /**
     * **Et les pages du site qui n'ont pas d'écran dans l'app.**
     *
     * Celles-là ne cassent rien ; elles déçoivent. L'app s'ouvrait sur
     * l'écran d'avant à la place de la page touchée.
     */
    @Test
    fun `les pages du site ne sont pas reclamees`() {
        val refusees = listOf(
            "https://ontbible.com/",
            "https://ontbible.com/fr/accessibilite",
            "https://ontbible.com/fr/le-pourquoi",
            "https://ontbible.com/fr/l-auteur",
            "https://ontbible.com/fr/conditions",
            "https://ontbible.com/fr/confidentialite",
            "https://ontbible.com/fr/assistance",
            "https://ontbible.com/fr/lexique/bara",
            "https://ontbible.com/fr/liseuse/rechercher",
            "https://ontbible.com/fr/liseuse/chuqqot",
            "https://ontbible.com/fr/liseuse/lexique/bara",
            // Les tables nues : le parseur les refuse, donc on ne les réclame
            // pas. Réclamer ce qu'on ne sait pas lire est le défaut même.
            "https://ontbible.com/fr/lire",
            "https://ontbible.com/fr/liseuse/bible",
        )
        for (adresse in refusees) {
            assertFalse("l'app réclame $adresse, qu'elle ne sait pas ouvrir", reclamee(adresse))
        }
    }

    /**
     * **La barre oblique finale, et ce qu'elle borne.**
     *
     * `pathPrefix="/fr/lire"` — sans elle — laisserait passer
     * `/fr/lirelesnotes/…`. C'est le défaut du site retourné : ==un préfixe
     * est donné à tout ce qui finira dessous==, y compris à ce qui n'existe
     * pas encore le jour où on l'écrit.
     *
     * Le même piège que le préfixe `/fr/liseuse` a tendu au fichier d'Apple,
     * raison pour laquelle cette épreuve existe.
     */
    @Test
    fun `un chemin qui ressemble a lire ne suffit pas`() {
        assertFalse(reclamee("https://ontbible.com/fr/lirelesnotes/bereshit/bereshit-1"))
        assertFalse(reclamee("https://ontbible.com/fr/li/bereshit/bereshit-1"))
        assertFalse(reclamee("https://ontbible.com/fr/relire/bereshit/bereshit-1"))
    }

    /** Un autre domaine n'entre jamais, quelle que soit la forme du chemin. */
    @Test
    fun `un autre domaine n est pas reclame`() {
        assertFalse(reclamee("https://exemple.test/fr/lire/bereshit/bereshit-1"))
        assertFalse(reclamee("https://ontbible.com.exemple.test/fr/lire/bereshit/bereshit-1"))
        assertFalse(reclamee("http://ontbible.com/fr/lire/bereshit/bereshit-1"))
    }

    // ─────────────────────────────────────────────────────────────────────
    // Le témoin positif — sans lui, un refus total serait vert
    // ─────────────────────────────────────────────────────────────────────

    /**
     * **Les liens de lecture passent, et l'app sait les lire.**
     *
     * Les deux moitiés dans la même mesure : réclamer une adresse que
     * [LienProfond] ne comprend pas rouvrirait le défaut sous un autre visage.
     *
     * > Un contrôle qui ne peut pas distinguer ne mesure pas, il interdit.
     */
    @Test
    fun `les liens de lecture sont reclames et lisibles`() {
        val acceptees = listOf(
            "https://ontbible.com/fr/lire/bereshit",
            "https://ontbible.com/fr/lire/bereshit/bereshit-1",
            "https://ontbible.com/fr/lire/bereshit/bereshit-1?v=1-3",
            "https://ontbible.com/fr/liseuse/bible/bereshit",
            "https://ontbible.com/fr/liseuse/bible/bereshit/bereshit-1",
            "https://ontbible.com/fr/liseuse/bible/bereshit/bereshit-1?v=1-3",
        )
        for (adresse in acceptees) {
            assertTrue("l'app refuse $adresse — le resserrement est trop large", reclamee(adresse))
            assertNotNull(
                "l'app réclame $adresse mais ne sait pas la lire — elle s'ouvrirait sur rien",
                LienProfond.lire(adresse),
            )
        }
    }

    /**
     * **L'anglais est déclaré d'avance.**
     *
     * `LienProfond` ignore le segment de langue, « pour épargner une migration
     * le jour d'une édition anglaise ». Le manifeste, lui, ne peut pas
     * l'ignorer : il n'a que des motifs littéraux. Déclarer `/en/lire/`
     * aujourd'hui ne coûte rien — le site mesure 444 adresses, toutes sous
     * `/fr` — et évite une version sur le Play Store le jour où il servira.
     *
     * ==Un lien qui n'ouvre pas l'app se répare par une mise à jour que le
     * lecteur doit installer.== C'est ce délai-là qu'on pré-paie.
     */
    @Test
    fun `une edition anglaise ouvrirait deja l app`() {
        assertTrue(reclamee("https://ontbible.com/en/lire/bereshit/bereshit-1"))
        assertEquals(
            LienProfond.Unite("bereshit", "bereshit-1"),
            LienProfond.lire("https://ontbible.com/en/lire/bereshit/bereshit-1"),
        )
    }

    /**
     * **Les deux formes désignent le même passage.**
     *
     * C'est l'invariant que le portage doit tenir : *iOS et Android doivent
     * lire le même lien de la même façon, sinon un passage partagé depuis un
     * téléphone n'ouvre pas le même endroit sur l'autre.*
     *
     * Deux parseurs qui accepteraient les deux formes en les décomposant
     * différemment seraient **pires** que celui qui en refusait une : le lien
     * s'ouvrirait, au mauvais endroit, sans que rien ne le signale.
     *
     * La décomposition est celle que `Router.lectureVisee` d'iOS a posée en
     * `78015f7` :
     *
     * | forme | livre | unité |
     * |---|---|---|
     * | `/<l>/lire/<livre>/<unité>` | `segments[2]` | `segments[3]` |
     * | `/<l>/liseuse/bible/<livre>/<unité>` | `segments[3]` | `segments[4]` |
     */
    @Test
    fun `les deux formes ouvrent le meme passage`() {
        val attendu = LienProfond.Unite("bereshit", "bereshit-1", setOf(1, 2, 3))
        assertEquals(
            attendu,
            LienProfond.lire("https://ontbible.com/fr/lire/bereshit/bereshit-1?v=1-3"),
        )
        assertEquals(
            attendu,
            LienProfond.lire("https://ontbible.com/fr/liseuse/bible/bereshit/bereshit-1?v=1-3"),
        )

        // Et le livre seul, des deux côtés.
        assertEquals(
            LienProfond.Livre("bereshit"),
            LienProfond.lire("https://ontbible.com/fr/lire/bereshit"),
        )
        assertEquals(
            LienProfond.Livre("bereshit"),
            LienProfond.lire("https://ontbible.com/fr/liseuse/bible/bereshit"),
        )
    }

    /**
     * **`liseuse` seul ne désigne pas le corpus.**
     *
     * Le témoin négatif de la seconde garde : sans l'égalité sur `bible`,
     * `/fr/liseuse/compte` se lirait comme un livre nommé « compte ».
     */
    @Test
    fun `liseuse sans bible n ouvre rien`() {
        assertNull(LienProfond.lire("https://ontbible.com/fr/liseuse/compte"))
        assertNull(LienProfond.lire("https://ontbible.com/fr/liseuse/compte/profil"))
        assertNull(LienProfond.lire("https://ontbible.com/fr/liseuse/lexique/bara"))
    }
}

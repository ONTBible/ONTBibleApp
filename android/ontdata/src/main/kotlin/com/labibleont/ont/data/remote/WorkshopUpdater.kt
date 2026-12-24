package com.labibleont.ont.data.remote

import android.content.Context
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.util.UUID
import java.util.zip.GZIPInputStream
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject

/**
 * **L'atelier** : le corpus en cours d'écriture, descendu du backend et gardé
 * sur l'appareil. C'est le pendant d'`WorkshopUpdater` d'iOS.
 *
 * Il arrive par `GET /atelier`, que le backend ne sert qu'à un compte portant
 * le droit `atelier` (canal publié) ou `atelier-essai` (canal d'essai). C'est
 * le serveur qui choisit le canal. Le client ne connaît que deux routes : le
 * manifeste, puis le corpus.
 *
 * ## Son dossier est **à côté** du corpus public, jamais dedans
 *
 * `files/atelier`, et non `files/corpus`. Écrire l'atelier par-dessus le
 * corpus public serait irréversible sans retéléchargement.
 *
 * ## Des générations et un pointeur, là où iOS remplace un dossier
 *
 * iOS bascule par `replaceItemAt`, atomique sur APFS. Linux ne sait pas
 * remplacer un dossier non vide d'un seul geste. On écrit donc chaque
 * génération dans son propre dossier, `gen-<uuid>`, et le fichier `actif` la
 * désigne. Ce fichier se remplace par un `rename`, qui est atomique.
 *
 * Il y a un bénéfice de plus. L'app en cours garde la génération qu'elle a
 * choisie au lancement, et une bascule pendant la lecture n'y change pas un
 * octet. Deux versions d'un même verset à l'écran deviennent impossibles par
 * construction.
 *
 * ## Pourquoi l'empreinte décide, et non la date
 *
 * La question est « est-ce le même corpus ? ». Deux corpus bâtis depuis le
 * même commit du vault portent la même date tout en différant. L'empreinte
 * répond à la question posée ; la date sert à la notification.
 */
public class WorkshopUpdater(
    private val origine: String,
    private val dossier: File,
    /** Ce qui donne le jeton du compte. Il vit dans l'app, pas ici. */
    private val jeton: () -> String?,
) {
    public constructor(context: Context, origine: String, jeton: () -> String?) :
        this(origine, dossierParDefaut(context), jeton)

    /** Ce que le serveur dit de l'atelier sans l'envoyer. */
    @Serializable
    public data class Manifeste(
        /** La date du dernier commit du vault, vide quand elle est inconnue. */
        val genere: String,
        /** Combien d'unités l'atelier porte. */
        val unites: Int,
        /** L'empreinte des octets servis. C'est elle qui décide. */
        val empreinte: String,
        val octets: Long,
    )

    /** Ce qu'un passage a produit. */
    public sealed interface Resultat {
        /** Pas de jeton, pas d'atelier sur ce déploiement, ou une session expirée. Pas une erreur. */
        public data object PasConcerne : Resultat

        /** Le serveur a le même corpus que nous. */
        public data object DejaAJour : Resultat

        /** Un atelier neuf est posé ; il sera lu au prochain lancement. */
        public data class Posee(val manifeste: Manifeste) : Resultat

        /**
         * Le droit a été retiré : `403` avec une session valide. L'atelier posé
         * est **oublié**, sans quoi il resterait lisible hors ligne par qui n'y
         * a plus droit.
         */
        public data object Retire : Resultat
    }

    /** Un passage raté. Il ne remplace jamais ce qui est posé. */
    public class Echec(message: String) : IOException(message)

    @Serializable
    private data class Enveloppe(
        val genere: String,
        val unites: Int,
        /**
         * Chaque fichier sous son chemin relatif, comme **valeur JSON**.
         *
         * `JsonElement` transporte sans comprendre : un nombre garde son
         * texte d'origine, et un entier au-delà de 2⁵³ ne perd rien. Décoder
         * dans les vrais types rendrait ce fichier solidaire du schéma entier.
         */
        val fichiers: Map<String, JsonElement>,
    )

    /**
     * Un passage complet : le manifeste, la comparaison, le corpus s'il faut,
     * puis la bascule.
     *
     * Le manifeste d'abord, deux cents octets, et les octets seulement s'ils
     * diffèrent.
     *
     * ## Ce qui n'est pas une erreur
     *
     * - `401` : la session a expiré. On garde l'atelier : une session expirée
     *   ne doit pas faire perdre son texte à l'auteur.
     * - `503` : pas d'atelier sur ce déploiement.
     * - `403` : le droit n'y est pas, ou n'y est plus. L'atelier est marqué
     *   à oublier (iOS #717).
     */
    public fun synchroniser(): Resultat {
        val jeton = jeton() ?: return Resultat.PasConcerne

        val manifeste = when (val reponse = demanderLeManifeste(jeton)) {
            is Reponse.Statut -> return when (reponse.code) {
                403 -> {
                    oublier()
                    Resultat.Retire
                }
                else -> Resultat.PasConcerne
            }
            is Reponse.Lu -> reponse.manifeste
        }

        if (manifestePose(dossier)?.empreinte == manifeste.empreinte) return Resultat.DejaAJour

        // Un atelier sans date ne peut pas être dit plus récent, et la
        // notification n'aurait rien à en dire : il n'est pas adopté.
        if (manifeste.genere.isEmpty()) throw Echec("L'atelier reçu n'est pas daté — il n'a pas été adopté.")

        val enveloppe = descendreLeCorpus(jeton, manifeste)
        poser(enveloppe, manifeste)
        return Resultat.Posee(manifeste)
    }

    private sealed interface Reponse {
        data class Statut(val code: Int) : Reponse
        data class Lu(val manifeste: Manifeste) : Reponse
    }

    private fun demanderLeManifeste(jeton: String): Reponse {
        val connexion = ouvrir("$origine/atelier/manifeste", jeton)
        try {
            val code = connexion.responseCode
            if (code in setOf(401, 403, 503)) return Reponse.Statut(code)
            if (code != 200) throw Echec("statut $code sur le manifeste")
            val texte = lireLeCorps(connexion).decodeToString()
            return Reponse.Lu(
                runCatching { json.decodeFromString<Manifeste>(texte) }
                    .getOrElse { throw Echec("manifeste illisible : ${it.message}") },
            )
        } catch (e: Echec) {
            throw e
        } catch (e: IOException) {
            throw Echec("L'atelier n'a pas pu être demandé : ${e.message}")
        } finally {
            connexion.disconnect()
        }
    }

    private fun descendreLeCorpus(jeton: String, manifeste: Manifeste): Enveloppe {
        val connexion = ouvrir("$origine/atelier", jeton)
        manifestePose(dossier)?.let { connexion.setRequestProperty("If-None-Match", "\"${it.empreinte}\"") }
        // ## Au-delà de 6 Mo, le pointeur — 23 décembre 2026
        //
        // Une réponse Lambda plafonne à 6 Mo, base64 compris : le paquet de
        // 5,87 Mo gzippés en faisait ~7,5. On demande l'adresse plutôt que les
        // octets ; `application/json` suit, pour un serveur d'avant le
        // pointeur ou un paquet servi depuis le zip de la Lambda.
        // Les deux noms du pointeur, le nouveau d'abord : le backend d'avant le
        // renommage cherche le sien parmi les valeurs, celui d'après préfère
        // le nouveau quand les deux y sont.
        connexion.setRequestProperty("Accept", "$TYPE_DU_POINTEUR, $ANCIEN_TYPE_DU_POINTEUR, application/json;q=0.5")
        val enveloppe = try {
            val code = connexion.responseCode
            if (code != 200) throw Echec("statut $code sur le corpus")
            val corps = lireLeCorps(connexion)
            val pointeur = estUnPointeur(connexion.contentType)
            val texte = (if (pointeur) suivreLePointeur(corps) else corps).decodeToString()
            runCatching { json.decodeFromString<Enveloppe>(texte) }
                .getOrElse { throw Echec("L'atelier reçu est illisible : ${it.message}") }
        } catch (e: Echec) {
            throw e
        } catch (e: IOException) {
            throw Echec("L'atelier n'a pas pu être demandé : ${e.message}")
        } finally {
            connexion.disconnect()
        }
        // **Le compte reçu doit être celui annoncé.** Une enveloppe tronquée se
        // décode parfaitement ; sans ce témoin, elle serait adoptée.
        if (enveloppe.unites != manifeste.unites) {
            throw Echec("${enveloppe.unites} unités reçues, ${manifeste.unites} annoncées")
        }
        if (enveloppe.fichiers.isEmpty()) throw Echec("enveloppe sans fichier")
        return enveloppe
    }

    /**
     * Écrit une génération entière, puis la désigne d'un seul geste.
     *
     * Une génération à moitié écrite n'est jamais désignée : le pointeur ne
     * bouge qu'une fois le dernier fichier écrit, et le manifeste — la preuve
     * que le dossier est complet — s'écrit en dernier.
     */
    private fun poser(enveloppe: Enveloppe, manifeste: Manifeste) {
        val generation = "gen-${UUID.randomUUID()}"
        val cible = File(dossier, generation)
        try {
            if (!cible.mkdirs()) throw Echec("L'atelier n'a pas pu être écrit : $generation")
            for ((chemin, contenu) in enveloppe.fichiers) {
                // Un chemin ne doit pas pouvoir sortir de la génération. Le
                // paquet vient de notre backend, mais une garde qui dépend de
                // la bonne foi de sa source n'est pas une garde.
                if (chemin.contains("..") || chemin.startsWith("/")) throw Echec("chemin refusé : $chemin")
                val fichier = File(cible, chemin)
                fichier.parentFile?.mkdirs()
                fichier.writeText(json.encodeToString(JsonElement.serializer(), contenu))
            }
            File(cible, MANIFESTE).writeText(json.encodeToString(Manifeste.serializer(), manifeste))
            designer(generation)
        } catch (e: Exception) {
            // Une génération ratée part aussitôt : chaque passage raté
            // laisserait sinon un dossier de plusieurs mégaoctets.
            cible.deleteRecursively()
            throw e as? Echec ?: Echec("L'atelier n'a pas pu être écrit : ${e.message}")
        }
    }

    /** Le pointeur se remplace par un `rename` : à aucun instant il ne désigne une génération à moitié. */
    private fun designer(generation: String) {
        val provisoire = File(dossier, "$POINTEUR.${UUID.randomUUID()}")
        provisoire.writeText(generation)
        Files.move(
            provisoire.toPath(),
            File(dossier, POINTEUR).toPath(),
            StandardCopyOption.ATOMIC_MOVE,
            StandardCopyOption.REPLACE_EXISTING,
        )
    }

    /**
     * **Marque l'atelier à oublier** : sur une déconnexion voulue, ou un droit
     * retiré (`403`). Décision de Gloire, portée depuis iOS #717 (issue #716).
     *
     * Rien n'est effacé en pleine session, où les lecteurs lisent encore la
     * génération : c'est le lancement suivant qui efface, **avant** de choisir
     * son dossier ([appliquerLOubli]), et qui lit donc le public.
     *
     * Ni un `401` ni une session expirée ne marquent : l'auteur perdrait son
     * texte hors ligne pour un jeton à renouveler.
     */
    public fun oublier() {
        dossier.parentFile?.mkdirs()
        marque(dossier).createNewFile()
    }

    /**
     * Télécharge l'objet désigné par le pointeur, **sans `Authorization`**.
     *
     * L'URL porte sa signature dans ses paramètres ; S3 refuse une requête qui
     * présente deux mécanismes d'authentification à la fois — `400` dès qu'un
     * `Bearer` accompagne l'URL (mesuré le 24 décembre 2026). D'où une
     * connexion neuve, et non [ouvrir], qui pose le jeton.
     */
    private fun suivreLePointeur(corps: ByteArray): ByteArray {
        val pointeur = runCatching { json.decodeFromString<Pointeur>(corps.decodeToString()) }
            .getOrElse { throw Echec("pointeur illisible : ${it.message}") }
        val connexion = (URL(pointeur.url).openConnection() as HttpURLConnection).apply {
            connectTimeout = 15_000
            readTimeout = 60_000
        }
        try {
            val code = connexion.responseCode
            if (code != 200) throw Echec("statut $code sur l'objet de l'atelier")
            return lireLeCorps(connexion)
        } finally {
            connexion.disconnect()
        }
    }

    /** La réponse pointeur : une URL S3 signée cinq minutes, et l'empreinte du paquet. */
    @Serializable
    private data class Pointeur(val url: String, val etag: String = "")

    private fun ouvrir(adresse: String, jeton: String): HttpURLConnection =
        (URL(adresse).openConnection() as HttpURLConnection).apply {
            connectTimeout = 15_000
            readTimeout = 60_000
            setRequestProperty("Authorization", "Bearer $jeton")
            // Pas d'`Accept-Encoding` posé à la main : le moteur HTTP d'Android
            // le pose lui-même et décompresse alors seul. Posé ici, il rendrait
            // les octets compressés (le piège relevé par iOS).
        }

    /**
     * Le corps, décompressé s'il arrive encore compressé.
     *
     * Le backend sert l'atelier en gzip (`Content-Encoding: gzip`). Le moteur
     * d'Android le défait seul et retire l'en-tête ; celui de la JVM, qui fait
     * tourner les épreuves, ne le fait pas. Lire l'en-tête couvre les deux.
     */
    private fun lireLeCorps(connexion: HttpURLConnection): ByteArray {
        val brut: InputStream = connexion.inputStream
        val flux = if (connexion.getHeaderField("Content-Encoding")?.equals("gzip", ignoreCase = true) == true) {
            GZIPInputStream(brut)
        } else {
            brut
        }
        return flux.use { it.readBytes() }
    }

    public companion object {
        private const val POINTEUR = "actif"

        /** Ce que l'app met dans `Accept` pour recevoir l'adresse de l'atelier plutôt que ses octets. */
        public const val TYPE_DU_POINTEUR: String = "application/vnd.ont.workshop-pointer+json"

        /**
         * Le nom d'avant le renommage (24 décembre 2026). Encore demandé et
         * reconnu : un backend non redéployé ne connaît que lui.
         */
        public const val ANCIEN_TYPE_DU_POINTEUR: String = "application/vnd.ont.atelier-pointer+json"

        /** Une réponse qui porte l'adresse de l'atelier, sous l'un ou l'autre nom. */
        internal fun estUnPointeur(typeDeContenu: String?): Boolean {
            val type = typeDeContenu?.lowercase() ?: return false
            return type.startsWith(TYPE_DU_POINTEUR) || type.startsWith(ANCIEN_TYPE_DU_POINTEUR)
        }
        private const val MANIFESTE = "workshop-manifest.json"
        private val json = Json { ignoreUnknownKeys = true }

        /** La marque d'oubli, posée **à côté** du dossier : `workshop-a-oublier`. */
        private fun marque(dossier: File): File = File(dossier.parentFile, "${dossier.name}-a-oublier")

        /**
         * Au lancement, avant le choix du dossier : si l'atelier est marqué à
         * oublier, l'effacer, puis retirer la marque.
         */
        public fun appliquerLOubli(dossier: File) {
            val marque = marque(dossier)
            if (!marque.exists()) return
            if (dossier.deleteRecursively()) marque.delete()
        }

        /** `files/workshop` — **à côté** de `files/corpus`, jamais dedans. */
        public fun dossierParDefaut(context: Context): File = File(context.filesDir, DOSSIER)

        private const val DOSSIER = "workshop"

        // Les noms d'avant le renommage (24 décembre 2026), que seule la
        // migration lit encore.
        private const val ANCIEN_DOSSIER = "atelier"
        private const val ANCIEN_MANIFESTE = "atelier-manifeste.json"

        /**
         * Au lancement, **avant** l'oubli et le choix du dossier : déplace
         * l'atelier d'avant le renommage sous son nouveau nom.
         *
         * `files/atelier` devient `files/workshop`, sa marque d'oubli suit, et
         * le manifeste de chaque génération prend son nouveau nom. Sans elle,
         * une mise à jour de l'app perdrait l'atelier posé : le lancement ne le
         * trouverait plus et lirait le corpus public jusqu'à la synchronisation
         * suivante — une relecture qui changerait de texte sous les yeux.
         *
         * Des renommages sur le même volume, donc atomiques un par un ; et
         * rejouable : un lancement interrompu reprend où il s'est arrêté, et un
         * appareil déjà migré n'y fait rien.
         */
        public fun migrerLAncienDossier(racine: File) {
            val ancien = File(racine, ANCIEN_DOSSIER)
            val nouveau = File(racine, DOSSIER)
            if (ancien.isDirectory) {
                // Les deux à la fois ne devrait pas arriver ; si c'est le cas,
                // le nouveau est celui qu'une app d'après a écrit, il l'emporte.
                if (nouveau.exists()) ancien.deleteRecursively() else ancien.renameTo(nouveau)
            }
            val ancienneMarque = marque(ancien)
            if (ancienneMarque.exists()) {
                val nouvelleMarque = marque(nouveau)
                if (nouvelleMarque.exists()) ancienneMarque.delete() else ancienneMarque.renameTo(nouvelleMarque)
            }
            nouveau.listFiles().orEmpty().filter { it.isDirectory && it.name.startsWith("gen-") }.forEach { generation ->
                val vieux = File(generation, ANCIEN_MANIFESTE)
                if (vieux.isFile && !File(generation, MANIFESTE).exists()) vieux.renameTo(File(generation, MANIFESTE))
            }
        }

        /**
         * La génération désignée, ou `null` s'il n'y en a pas de complète.
         * Lue sans réseau : le lancement sait, avant toute requête, s'il a un
         * atelier à lire.
         */
        public fun generationActive(dossier: File): File? {
            val nom = runCatching { File(dossier, POINTEUR).readText().trim() }.getOrNull() ?: return null
            if (nom.isEmpty() || nom.contains('/') || nom.contains("..")) return null
            return File(dossier, nom).takeIf { File(it, MANIFESTE).isFile }
        }

        /** Le manifeste de la génération désignée. */
        public fun manifestePose(dossier: File): Manifeste? = runCatching {
            val generation = generationActive(dossier) ?: return null
            json.decodeFromString<Manifeste>(File(generation, MANIFESTE).readText())
        }.getOrNull()

        /**
         * Retire les générations que plus personne ne lit, en gardant la
         * désignée et celle que l'app lit depuis son lancement.
         */
        public fun purger(dossier: File, lue: File?) {
            // **La désignée ne se touche jamais**, même incomplète : on la lit
            // dans le pointeur, pas dans `generationActive`, qui l'écarterait
            // faute de manifeste. Et un pointeur présent mais illisible ne
            // désigne rien de sûr : alors on ne purge **rien** (contrat vérifié
            // avec iOS, 16 décembre 2026). Sans pointeur, rien n'est désigné.
            val pointeur = File(dossier, POINTEUR)
            val designee: String? = if (pointeur.exists()) {
                val nom = runCatching { pointeur.readText().trim() }.getOrNull()
                if (nom.isNullOrEmpty() || nom.contains('/') || nom.contains("..")) return
                nom
            } else {
                null
            }
            val garder = setOfNotNull(designee, lue?.name)
            dossier.listFiles().orEmpty()
                .filter { it.isDirectory && it.name.startsWith("gen-") && it.name !in garder }
                .forEach { it.deleteRecursively() }
            dossier.listFiles().orEmpty()
                .filter { it.isFile && it.name.startsWith("$POINTEUR.") }
                .forEach { it.delete() }
        }

        /**
         * Les ponts traduits que seul l'atelier porte, lus dans son `ponts.json`
         * (pont français → langue → nom). Absent ou illisible : aucun.
         */
        public fun workshopBridges(generation: File): Map<String, Map<String, String>> = runCatching {
            val racine = json.parseToJsonElement(File(generation, "ponts.json").readText()) as JsonObject
            racine.mapValues { (_, langues) ->
                (langues as JsonObject).mapValues { (_, nom) -> json.decodeFromJsonElement(String.serializer(), nom) }
            }
        }.getOrDefault(emptyMap())
    }
}

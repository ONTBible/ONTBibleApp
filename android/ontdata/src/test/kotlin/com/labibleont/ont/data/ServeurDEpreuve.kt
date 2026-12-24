package com.labibleont.ont.data

import com.sun.net.httpserver.HttpExchange
import com.sun.net.httpserver.HttpServer
import java.net.InetSocketAddress
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

/**
 * Un serveur HTTP réel, sur `127.0.0.1`, le temps d'une épreuve.
 *
 * ## Pourquoi un vrai serveur et non un faux transport
 *
 * Les services du compte parlent par `HttpURLConnection`. Remplacer ce transport
 * par une imitation éprouverait l'imitation : ni les en-têtes, ni les codes de
 * statut, ni la lecture du corps ne passeraient par le code livré. Ici, chaque
 * octet traverse la même pile que sur l'appareil — seule l'adresse change.
 *
 * Le serveur du JDK (`com.sun.net.httpserver`) suffit : aucune dépendance de
 * plus, et il tourne dans la JVM des épreuves.
 *
 * ## Il compte ce qu'il reçoit
 *
 * Plusieurs épreuves ne gardent pas une réponse mais une **absence** : aucun
 * appel sans session, un seul rafraîchissement pour deux demandeurs. Une absence
 * ne se lit que dans un compteur.
 */
internal class ServeurDEpreuve(concurrent: Boolean = true) : AutoCloseable {

    /** Ce qu'un chemin a reçu — combien de fois, et avec quel en-tête. */
    class Recu {
        val appels = AtomicInteger(0)
        @Volatile var autorisation: String? = null
        @Volatile var accepte: String? = null
        @Volatile var corps: String? = null
    }

    private val serveur: HttpServer = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
    private val recus = ConcurrentHashMap<String, Recu>()

    init {
        // Concurrent par défaut : un backend réel traite deux requêtes en même
        // temps. Séquentiel quand l'épreuve a besoin d'un ordre déterminé.
        serveur.executor = if (concurrent) Executors.newCachedThreadPool() else null
        serveur.start()
    }

    /** L'origine à donner au service — sans barre finale, comme `api_base`. */
    val racine: String get() = "http://127.0.0.1:${serveur.address.port}"

    fun recu(chemin: String): Recu = recus.getOrPut(chemin) { Recu() }

    /**
     * Répond sur [chemin] par ce que [reponse] décide, après avoir compté
     * l'appel et relevé son en-tête `Authorization` et son corps.
     */
    /** `gzip` : le corps part compressé, avec `Content-Encoding: gzip`, comme l'atelier du backend. */
    fun route(
        chemin: String,
        gzip: Boolean = false,
        typeDeContenu: String = "application/json",
        reponse: (corps: String) -> Pair<Int, String>,
    ) {
        serveur.createContext(chemin) { echange: HttpExchange ->
            val corps = echange.requestBody.use { it.readBytes().decodeToString() }
            recu(chemin).apply {
                appels.incrementAndGet()
                autorisation = echange.requestHeaders.getFirst("Authorization")
                accepte = echange.requestHeaders.getFirst("Accept")
                this.corps = corps
            }
            val (statut, texte) = reponse(corps)
            val octets = if (gzip) {
                java.io.ByteArrayOutputStream().also { sortie ->
                    java.util.zip.GZIPOutputStream(sortie).use { it.write(texte.toByteArray()) }
                }.toByteArray()
            } else {
                texte.toByteArray()
            }
            echange.responseHeaders.add("Content-Type", typeDeContenu)
            if (gzip) echange.responseHeaders.add("Content-Encoding", "gzip")
            echange.sendResponseHeaders(statut, if (octets.isEmpty()) -1 else octets.size.toLong())
            if (octets.isNotEmpty()) echange.responseBody.use { it.write(octets) }
            echange.close()
        }
    }

    /**
     * Répond sur [chemin] par des **octets** exacts — pour les épreuves
     * d'empreinte, où un aller-retour par une chaîne pourrait normaliser ce
     * qu'on veut justement comparer.
     */
    fun routeBytes(chemin: String, reponse: () -> Pair<Int, ByteArray>) {
        serveur.createContext(chemin) { echange: HttpExchange ->
            echange.requestBody.use { it.readBytes() }
            recu(chemin).appels.incrementAndGet()
            val (statut, octets) = reponse()
            echange.responseHeaders.add("Content-Type", "application/json")
            echange.sendResponseHeaders(statut, if (octets.isEmpty()) -1 else octets.size.toLong())
            if (octets.isNotEmpty()) echange.responseBody.use { it.write(octets) }
            echange.close()
        }
    }

    override fun close() {
        serveur.stop(0)
    }
}

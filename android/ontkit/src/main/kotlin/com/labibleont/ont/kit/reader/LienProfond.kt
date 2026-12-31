package com.labibleont.ont.kit.reader

/**
 * Ce qu'une adresse `ont://` demande d'ouvrir.
 *
 * ## Dans le domaine, et pas dans l'activité
 *
 * Une URL arrive de l'extérieur — d'une notification, d'un widget, d'une
 * conversation, ou de quelqu'un qui l'a retapée à la main. La comprendre est
 * une règle du projet, pas une affaire de plateforme : iOS et Android doivent
 * lire le même lien de la même façon, sinon un passage partagé depuis un
 * téléphone n'ouvre pas le même endroit sur l'autre.
 *
 * Et c'est ici que ça s'éprouve sans appareil.
 */
public sealed interface LienProfond {

    /** `ont://read` — la liseuse, là où elle en était. */
    public data object Lecture : LienProfond

    /** `ont://read/{livre}` — le livre, sa table des unités. */
    public data class Livre(val livreId: String) : LienProfond

    /**
     * `ont://read/{livre}/{unité}` — une unité, éventuellement à un verset près.
     *
     * @param versets les versets désignés. Vide veut dire « l'unité entière »,
     *   ce qui est le cas de tous les liens partagés avant que le paramètre
     *   n'existe.
     */
    public data class Unite(
        val livreId: String,
        val uniteId: String,
        val versets: Set<Int> = emptySet(),
        /**
         * `ont://share/…` — ouvrir **et** lever la feuille de partage.
         *
         * C'est le retour du partage : on revient sur le passage désigné avec
         * la feuille déjà levée, plutôt que d'obliger à refaire le geste.
         */
        val partager: Boolean = false,
    ) : LienProfond

    public companion object {
        /** Le schéma interne — widget, notification, fiche de lexique. */
        public const val SCHEMA: String = "ont"

        /**
         * L'hôte des liens **publics**, ceux qui circulent réellement.
         *
         * Un `ont://` collé dans une conversation n'est pas cliquable et ne
         * mène nulle part pour qui n'a pas l'app. Le lien qu'on partage est
         * donc une adresse web, que le site sait servir de son côté :
         *
         *     https://ontbible.com/fr/lire/bereshit/bereshit-1?v=1-3
         *
         * Le segment de langue est **ignoré**. Il existe pour épargner une
         * migration le jour d'une édition anglaise, et un lien d'une autre
         * langue doit ouvrir le même passage plutôt que de ne rien faire.
         */
        public const val HOTE: String = "ontbible.com"

        /**
         * Lit une adresse, ou rend `null`.
         *
         * ## Tolérante, comme [VerseRange.parse]
         *
         * Une adresse vient toujours du dehors. Elle peut avoir été tronquée
         * par une messagerie, recopiée à la main, ou fabriquée. On ne lève donc
         * jamais : ce qui se comprend est rendu, le reste est ignoré.
         *
         * `null` ne signifie pas « adresse malformée » mais « rien à ouvrir » —
         * l'appelant lance alors l'app normalement, ce qui est toujours mieux
         * qu'un écran vide.
         *
         * Le paramètre `v` réemploie [VerseRange.parse] plutôt que d'analyser
         * les intervalles ici : c'est la même grammaire que celle affichée dans
         * un renvoi — « Bereshit 1:1-3, 7 » —, et deux implémentations d'un
         * même format finiraient par diverger.
         */
        public fun lire(adresse: String): LienProfond? {
            val nette = adresse.trim()
            val corps = when {
                nette.startsWith("$SCHEMA://") -> nette.removePrefix("$SCHEMA://")
                else -> web(nette) ?: return null
            }

            val chemin = corps.substringBefore('?')
            val requete = corps.substringAfter('?', "")

            val segments = chemin.split('/')
                .map { decoder(it) }
                .filter { it.isNotBlank() }

            val verbe = segments.firstOrNull()
            if (verbe != "read" && verbe != "share") return null

            val livre = segments.getOrNull(1) ?: return Lecture
            val unite = segments.getOrNull(2) ?: return Livre(livre)
            return Unite(livre, unite, versetsDe(requete), partager = verbe == "share")
        }

        /**
         * Ramène une adresse web à la forme interne, ou rend `null`.
         *
         * `https://ontbible.com/fr/lire/bereshit/bereshit-1` devient
         * `read/bereshit/bereshit-1` — le segment de langue tombe, quel qu'il
         * soit, et `lire` reprend la main sans savoir d'où venait l'adresse.
         */
        private fun web(adresse: String): String? {
            val sansSchema = adresse
                .removePrefix("https://")
                .removePrefix("http://")
                .takeIf { it != adresse }
                ?: return null

            val hote = sansSchema.substringBefore('/').removePrefix("www.").lowercase()
            if (hote !in hotesDuSite(HOTE)) return null

            val reste = sansSchema.substringAfter('/', "")
            val chemin = reste.substringBefore('?')
            val requete = reste.substringAfter('?', "")

            val segments = chemin.split('/').map { decoder(it) }.filter { it.isNotBlank() }
            val (livre, unite) = lectureVisee(segments) ?: return null

            val base = if (unite == null) "read/$livre" else "read/$livre/$unite"
            return if (requete.isEmpty()) base else "$base?$requete"
        }

        /**
         * Le livre et l'unité qu'une adresse du site désigne, s'il y en a.
         *
         * ## Deux formes, et pourquoi il en faut deux
         *
         * ```text
         * /<langue>/lire/<livre>/<unité>            308 → canonique
         * /<langue>/liseuse/bible/<livre>/<unité>   200   le canonique
         * ```
         *
         * La seconde est l'**adresse réelle** de la page depuis le
         * déménagement du 29 septembre 2026. C'est elle que porte un lien
         * copié d'une barre d'adresse, un résultat de moteur, un aperçu de
         * messagerie.
         *
         * Mesuré par la session du site le 9 décembre 2026 : chaque passage
         * partagé depuis le site produisait un lien qui, chez un lecteur ayant
         * l'app, **ouvrait l'app sur rien**. Les deux moitiés se protégeaient
         * l'une l'autre — les liens partagés *depuis* l'app emploient
         * l'ancienne forme, et l'interception précède la redirection, donc
         * rien ne manquait de ce côté-là.
         *
         * ## Le pendant exact de `Router.lectureVisee` d'iOS
         *
         * Posé par iOS en `78015f7` sur décision de l'auteur, et repris ici
         * segment pour segment — ==iOS et Android doivent lire le même lien de
         * la même façon==, sinon un passage partagé depuis un téléphone n'ouvre
         * pas le même endroit sur l'autre.
         *
         * | forme | livre | unité |
         * |---|---|---|
         * | `/<l>/lire/<livre>/<unité>` | `segments[2]` | `segments[3]` |
         * | `/<l>/liseuse/bible/<livre>/<unité>` | `segments[3]` | `segments[4]` |
         *
         * ## Deux gardes, et elles ne sont pas décoratives
         *
         * **Une égalité de segment, jamais un préfixe.** `segments[1] ==
         * "lire"` refuse `/fr/lirelesnotes/…` gratuitement ; un `startsWith`
         * le laisserait passer. C'est aussi pourquoi le segment est désigné
         * **par sa position** et non cherché n'importe où : une adresse
         * `/a/b/lire/x` n'est pas une adresse du site.
         *
         * **Et jamais `/<langue>/liseuse/` tout court.** C'est exactement le
         * préfixe qui a avalé `/fr/liseuse/compte` dans le fichier
         * d'association d'Apple, et qui a fait s'ouvrir l'app au milieu d'une
         * connexion web. `liseuse` seul ne dit pas qu'on lit — il dit qu'on
         * est dans l'app web ; c'est `bible` qui désigne le corpus. L'arbre de
         * lecture laisse donc dehors `compte`, `lexique`, `rechercher`,
         * `qahal` et `chuqqot`.
         *
         * > ==Une autorisation donnée à un préfixe est donnée à tout ce qui
         * > finira dessous.==
         *
         * Le segment de langue n'est pas vérifié : une seule existe, et un
         * lien d'une autre langue doit quand même ouvrir le passage.
         */
        /**
         * Les arbres du site dont `bible/` est un passage. Une liste **fermée** :
         * un arbre qu'on n'a pas nommé ici n'ouvre rien.
         *
         * Ce n'est **pas** ce que l'app réclame au système : le manifeste
         * borne les App Links à `lire` et `liseuse/bible` (#420). Lire une
         * adresse et la réclamer sont deux choses — ce qui arrive par la
         * bannière du site, un lien collé ou un intent se lit ici, quel que soit
         * le filtre.
         */
        private val ARBRES_DE_LECTURE: Set<String> = setOf("liseuse", "reader", "webapp")

        /**
         * Les hôtes dont l'app lit les liens : le site, et la webapp sous `app.`
         * — le pendant de `Router.hotesDuSite` d'iOS (#813).
         *
         * Le 23 décembre 2026, Gloire a décidé que la webapp partirait sur
         * `app.ontbible.com`, et que `ontbible.com` deviendrait la vitrine.
         * L'app reconnaît les deux **avant** la bascule : une mise à jour met
         * des jours à atteindre les lecteurs, et un lien de l'hôte neuf reçu par
         * une app qui ne le connaît pas ouvrirait l'accueil sans rien dire. Les
         * deux sens sont couverts, pour que le jour où [HOTE] vaudra
         * `app.ontbible.com`, les liens de `ontbible.com` restent lus.
         *
         * Deux hôtes **nommés**, jamais un suffixe : `evil.ontbible.com` n'est
         * pas le site.
         */
        internal fun hotesDuSite(base: String): Set<String> {
            val racine = base.lowercase().removePrefix("app.")
            return setOf(racine, "app.$racine")
        }

        private fun lectureVisee(segments: List<String>): Pair<String, String?>? {
            // `/<langue>/lire/<livre>[/<unité>]` — et `read`, que le site sert
            // aussi.
            if (segments.size >= 3 && (segments[1] == "lire" || segments[1] == "read")) {
                return segments[2] to segments.getOrNull(3)
            }

            // `/<langue>/<arbre>/bible/<livre>[/<unité>]` — les arbres de lecture.
            //
            // Deux égalités, et non une : l'arbre seul ne dit pas qu'on lit, il
            // dit qu'on est dans l'app web. C'est `bible` qui désigne le corpus.
            //
            // **Trois noms d'arbre, tous nommés — jamais un préfixe** (`readerx`
            // n'est pas `reader`). Le pendant exact de `Router.arbresDeLecture`
            // côté iOS, PR #445 :
            //
            //     liseuse   le canonique jusqu'au 10 décembre 2026, gardé pour
            //               toujours : un lien partagé hier doit encore s'ouvrir
            //     reader    le canonique depuis la PR #204 du site, dont la
            //               bannière transmet l'adresse canonique à l'app
            //     webapp    l'autre habillage du même lecteur, que ni l'une ni
            //               l'autre app ne lisait
            //
            // La langue n'est pas vérifiée : `/en/` et `/zh/` ouvrent le même
            // passage que `/fr/`.
            if (segments.size >= 4 && segments[1] in ARBRES_DE_LECTURE && segments[2] == "bible") {
                return segments[3] to segments.getOrNull(4)
            }

            // `/<langue>/bible/<livre>[/<unité>]` — la webapp sur
            // `app.ontbible.com`, sans arbre : l'hôte dit déjà qu'on est dans
            // l'app web (23 décembre 2026, #813). `bible` reste une égalité,
            // jamais un préfixe : `/fr/bibliotheque/…` n'ouvre rien.
            if (segments.size >= 3 && segments[1] == "bible") {
                return segments[2] to segments.getOrNull(3)
            }

            return null
        }

        /** Écrit l'adresse d'un passage — l'inverse exact de [lire]. */
        public fun ecrire(
            livreId: String,
            uniteId: String,
            versets: Set<Int> = emptySet(),
        ): String {
            val base = "$SCHEMA://read/$livreId/$uniteId"
            val renvoi = VerseRange.label(versets)
            // L'espace de « 1-3, 7 » n'a rien à faire dans une adresse : il
            // s'encoderait en `%20` et rendrait le lien illisible dans une
            // conversation, où on le voit avant de le toucher.
            return if (renvoi.isEmpty()) base else "$base?v=${renvoi.replace(" ", "")}"
        }

        private fun versetsDe(requete: String): Set<Int> =
            requete.split('&')
                .firstOrNull { it.startsWith("v=") }
                ?.removePrefix("v=")
                ?.let { VerseRange.parse(decoder(it)) }
                .orEmpty()

        /**
         * Le décodage minimal des séquences `%XX`.
         *
         * Écrit ici plutôt que pris à la plateforme : `ontkit` est un module
         * JVM pur, sans Android ni Foundation. Une virgule encodée en `%2C` par
         * une messagerie doit redevenir une virgule, sans quoi « 1-3,7 » se
         * perd en route.
         */
        private fun decoder(brut: String): String {
            if ('%' !in brut) return brut
            val sortie = StringBuilder(brut.length)
            var i = 0
            while (i < brut.length) {
                val c = brut[i]
                if (c == '%' && i + 2 < brut.length) {
                    val octet = brut.substring(i + 1, i + 3).toIntOrNull(16)
                    if (octet != null) {
                        sortie.append(octet.toChar())
                        i += 3
                        continue
                    }
                }
                sortie.append(c)
                i++
            }
            return sortie.toString()
        }
    }
}

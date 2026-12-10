package com.labibleont.ont.kit.corpus

/**
 * Le second nom d'une chose, selon le registre que le lecteur a choisi.
 *
 * ## Pourquoi cette règle vit dans le domaine
 *
 * Elle tient en trois lignes, et c'est précisément ce qui la rend dangereuse :
 * une règle courte se recopie. Sur iOS elle l'était — en privé dans un écran,
 * et **absente** d'un autre, si bien que le sélecteur de référence n'appliquait
 * le registre nulle part. Android portait la même duplication.
 *
 * Une règle de trois lignes recopiée dans les vues est une règle qu'un écran
 * finit par ne pas appliquer.
 */
public object Registre {

    /**
     * Ce qui s'écrit **sous** le nom principal, ou rien.
     *
     * Français reçu allumé, on montre le français ; éteint, on montre la glose
     * de l'ONT et, à défaut, le français — un livre sans glose n'a pas à
     * disparaître parce qu'on a changé de registre.
     *
     * Rend `null` quand la ligne se redoublerait. *Ketouvim* est « Écrits » des
     * deux côtés : répéter le même mot sous lui-même n'apprend rien et occupe
     * une ligne. **Ce n'est pas un défaut** — le site fait pareil.
     */
    public fun second(french: String?, glose: String?, francaisRecu: Boolean): String? {
        val choisi = if (francaisRecu) french else (glose ?: french)
        return choisi?.takeIf { it.isNotEmpty() }
    }

    /**
     * **Le titre d'un livre ou d'une section**, selon le registre du lecteur.
     *
     * « Le français reçu » allumé met le pont français **en titre**, et le nom
     * ONT passe dessous. Décision de Gloire du 10 décembre 2026, portée depuis
     * iOS (#488) : une exception assumée à la §2.6 de la charte — « le nom
     * hébreu translittéré est le vrai titre du livre » — pour qui allume le
     * réglage. Éteint, rien ne change. Les sections suivent la même règle.
     */
    public fun title(ont: String, french: String?, receivedFrench: Boolean): String {
        val bridge = french?.trim()?.takeIf { receivedFrench && it.isNotEmpty() } ?: return ont
        return withCapitalInitial(bridge)
    }

    /**
     * Le nom sous le titre : le nom ONT quand le pont est en titre, sinon le
     * second nom du registre choisi ([second]).
     *
     * Un pont qui redit le nom ONT — « Torah reste Torah », a dit Gloire — est
     * tenu pour absent : jamais « Torah » sous « Torah ».
     */
    public fun subtitle(ont: String, french: String?, gloss: String?, receivedFrench: Boolean): String? {
        val bridge = french?.takeUnless { it.isBlank() || repeats(it, ont) }
        if (frenchIsTitle(bridge, receivedFrench)) return ont
        return second(bridge, gloss?.takeUnless { it.isBlank() }, receivedFrench)
    }

    /** Vrai quand le titre affiché est le pont — qui ne prend donc pas l'italique de la translittération. */
    public fun frenchIsTitle(french: String?, receivedFrench: Boolean): Boolean =
        receivedFrench && !french.isNullOrBlank()

    /**
     * Les ponts des sections portent l'article en minuscule — « la Nouvelle
     * Alliance » —, faits pour se lire *sous* l'hébreu. En titre, l'initiale
     * prend la majuscule, et elle seule.
     */
    private fun withCapitalInitial(text: String): String =
        text.replaceFirstChar { if (it.isLowerCase()) it.titlecase() else it.toString() }

    /** Égalité insensible à la casse et aux accents, comme le `compare` d'iOS. */
    private fun repeats(a: String, b: String): Boolean = fold(a) == fold(b)

    private fun fold(text: String): String =
        java.text.Normalizer.normalize(text.trim(), java.text.Normalizer.Form.NFD)
            .replace(Regex("\\p{M}+"), "")
            .lowercase()

    /**
     * Ce sur quoi une recherche de livre doit porter — les deux registres.
     *
     * Un lecteur en glose doit retrouver le livre en tapant « actes », et un
     * lecteur en français reçu en tapant « gevurot ». Chercher dans le seul
     * registre affiché rendrait introuvable ce que l'autre nomme.
     */
    public fun cherchable(book: BookOutline): String =
        listOfNotNull(book.title, book.french, book.glose).joinToString(" ")
}

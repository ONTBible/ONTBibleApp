package com.labibleont.ont.data.bundle

import android.content.res.Resources

/**
 * La langue dans laquelle les fiches de Shem s'affichent : celle de
 * l'interface, ramenée aux codes de dossier du vault (iOS #911).
 *
 * Le vault range ses traductions sous `traductions/<code>/lexique/`, et le
 * pipeline les émet sous `shemot/<code>/`. Le français n'a pas de code :
 * `lexique/` le porte.
 *
 * ## Pourquoi la langue de l'interface, et non celle de l'appareil
 *
 * On part de `Registre.interfaceLanguage` — la langue dans laquelle l'app
 * s'affiche **réellement**. Sur Android, une locale que l'app ne porte pas
 * affiche l'interface en anglais (`values/`) ; ses fiches suivent donc en
 * anglais, là où iOS, dont la langue de repli est le français, les garde en
 * français. La règle est la même — les fiches parlent la langue de l'écran —,
 * c'est la langue de repli de l'interface qui diffère.
 *
 * ## Une variante régionale, par-dessus sa langue (iOS #950)
 *
 * `traductions/en-GB/lexique/` ne porte que les fiches dont l'orthographe
 * britannique diffère de l'anglais. Un lecteur britannique lit donc **deux**
 * dossiers, dans l'ordre : `en-GB`, puis `en`, puis le français — fiche par
 * fiche. D'où [chain], une liste, là où [codeDuVault] ne rend qu'un code.
 */
public object ShemotLanguage {
    /** Les codes de dossier que le pipeline peut émettre. */
    public val codesDuVault: Set<String> = setOf("en", "de", "es", "he", "ja", "zh-Hans")

    /** Les variantes régionales que le vault porte : langue → région → dossier. */
    internal val regionalVariants: Map<String, Map<String, String>> = mapOf("en" to mapOf("GB" to "en-GB"))

    /**
     * Le code du vault pour une langue d'interface — `en-GB` → `en`,
     * `zh-Hans-CN` → `zh-Hans`, `iw` → `he` —, ou `null` pour le français et
     * toute langue que le vault ne porte pas.
     *
     * `Registre.interfaceLanguageOf` rend déjà un code de la liste ; la lecture
     * des sous-codes est celle d'iOS (`vaultCode(for:)`), reprise telle quelle
     * pour qu'une locale complète donne la même réponse des deux côtés.
     */
    public fun codeDuVault(langueDInterface: String?): String? {
        val subtags = langueDInterface?.replace('_', '-')?.lowercase()?.split('-')?.filter { it.isNotEmpty() }
        val language = subtags?.firstOrNull() ?: return null
        return when (language) {
            // Le chinois traduit est le simplifié. Le traditionnel n'a pas de
            // fiches : il lit le français plutôt qu'une autre écriture.
            "zh" -> if (subtags.any { it in setOf("hant", "tw", "hk", "mo") }) null else "zh-Hans"
            // L'ancien code de l'hébreu, qu'Android rend encore.
            "iw" -> "he"
            else -> language.takeIf { it in codesDuVault }
        }
    }

    /**
     * Les dossiers du vault à lire, du plus particulier au plus général —
     * `["en-GB", "en"]`, `["de"]`, ou `[]` pour le français.
     *
     * Pure, et sans `Context` : l'appelant fournit la région ([deviceRegion]
     * sur l'appareil), l'épreuve la sienne. La région seule ne fait pas la
     * variante : il faut aussi la langue qu'elle décline.
     */
    public fun chain(interfaceLanguage: String?, region: String?): List<String> {
        val language = codeDuVault(interfaceLanguage) ?: return emptyList()
        val variant = region?.let { regionalVariants[language]?.get(it.uppercase()) } ?: return listOf(language)
        return listOf(variant, language)
    }

    /**
     * La région de l'**appareil** — `GB`, `US` —, ou `null` si sa locale n'en
     * porte pas.
     *
     * ## Pourquoi l'appareil, et non la configuration de l'app
     *
     * iOS lit `Locale.current.region` : le réglage « Région » de l'appareil,
     * qui ne bouge pas quand on choisit une langue pour l'app seule. Le pendant
     * Android est la première locale **du système**,
     * `Resources.getSystem().configuration`. Celle de l'activité
     * (`resources.configuration`, d'où vient `Registre.interfaceLanguage`)
     * porte la langue choisie *pour l'app* depuis Android 13, région comprise :
     * un lecteur français qui règlerait l'app seule sur « English (United
     * Kingdom) » deviendrait britannique, ce qu'iOS ne fait pas.
     *
     * Android n'a pas de réglage de région distinct de la langue (les
     * « préférences régionales » d'Android 14 règlent unités et calendrier,
     * pas le pays) : le pays de la première locale du système est ce qui s'en
     * approche le plus.
     */
    public fun deviceRegion(): String? =
        runCatching { Resources.getSystem().configuration.locales[0].country }.getOrNull()?.takeIf { it.isNotEmpty() }
}

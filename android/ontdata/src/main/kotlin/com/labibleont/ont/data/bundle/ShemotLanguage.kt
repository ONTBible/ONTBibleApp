package com.labibleont.ont.data.bundle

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
 */
public object ShemotLanguage {
    /** Les codes de dossier que le pipeline peut émettre. */
    public val codesDuVault: Set<String> = setOf("en", "de", "es", "he", "ja", "zh-Hans")

    /** Le code du vault pour une langue d'interface, ou `null` pour le français. */
    public fun codeDuVault(langueDInterface: String): String? = langueDInterface.takeIf { it in codesDuVault }
}

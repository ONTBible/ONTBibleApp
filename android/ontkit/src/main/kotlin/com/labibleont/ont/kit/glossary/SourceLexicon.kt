package com.labibleont.ont.kit.glossary

/**
 * Une fiche du lexique d'une langue source — le grec d'abord (#1063).
 *
 * **À part de [GlossaryEntry], délibérément**, comme le fichier l'est : le
 * glossaire dit le vocabulaire que la traduction fixe ; ce lexique dit les
 * mots d'un texte source, rendus pour le lecteur.
 *
 * @property key l'adresse publique, `grc-genos` — unique, contrairement au titre.
 * @property title le titre de la fiche, translittéré ; `pou`, `tis` et `ara`
 *   en partagent un.
 * @property greek la forme du lemme dans son écriture, accentuée — `γένος`.
 * @property language le code ISO 639 de la langue — `grc`.
 * @property nature `verbe`, ou `null` : le lecteur dit alors « Mot ».
 * @property strong le numéro de Strong, `G1085` — pas unique, parfois absent.
 * @property forms les formes fléchies, translittérées.
 * @property greekForms les formes du texte, dans leur écriture.
 */
public data class SourceLexiconEntry(
    val key: String,
    val title: String,
    val greek: String,
    val language: String,
    val nature: String? = null,
    val strong: String? = null,
    val theme: String? = null,
    val forms: List<String> = emptyList(),
    val greekForms: List<String> = emptyList(),
)

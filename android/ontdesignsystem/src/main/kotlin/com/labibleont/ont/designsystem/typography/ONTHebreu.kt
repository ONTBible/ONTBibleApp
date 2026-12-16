package com.labibleont.ont.designsystem.typography

import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp

/**
 * **Le rôle d'un texte hébreu dans l'interface** — sa taille, rien d'autre : la
 * fonte est toujours [ONTFonts.hebreu]. Les tailles sont celles d'`ONTUI` sur
 * iOS (#705), en `sp`, donc elles suivent la taille de texte du système.
 */
public sealed class RoleDHebreu(internal val taille: Float) {
    public data object Ligne : RoleDHebreu(17f)
    public data object Etiquette : RoleDHebreu(15f * ONTFonts.NAMES_SCALE_FROM_DISPLAY)
    public data object Titre : RoleDHebreu(17f)
    public data object Legende : RoleDHebreu(12f)
    public data object LegendeFine : RoleDHebreu(11f)
    public data object Rappel : RoleDHebreu(16f)

    /** Un grand titre d'écran ou de fiche, à la taille donnée. */
    public class Ecran(taille: Float) : RoleDHebreu(taille * ONTFonts.NAMES_SCALE_FROM_DISPLAY)
}

/** L'hébreu translittéré dans l'interface : Literata Italic, à la taille du rôle. */
public fun hebreu(role: RoleDHebreu): TextStyle = TextStyle(
    fontFamily = ONTFonts.hebreu,
    fontStyle = FontStyle.Italic,
    fontWeight = FontWeight.Normal,
    fontSize = role.taille.sp,
)

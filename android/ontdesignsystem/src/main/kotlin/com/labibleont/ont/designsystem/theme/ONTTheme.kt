package com.labibleont.ont.designsystem.theme

import android.provider.Settings
import androidx.compose.animation.core.FiniteAnimationSpec
import androidx.compose.animation.core.snap
import androidx.compose.material3.MaterialExpressiveTheme
import androidx.compose.material3.MotionScheme
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.luminance
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.ProvidableCompositionLocal
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.platform.LocalView
import androidx.core.view.WindowCompat
import android.app.Activity
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.kit.reader.ReadingTheme

/**
 * Le thème de lecture en cours, disponible partout sans le passer de main en
 * main.
 *
 * Un `CompositionLocal` plutôt qu'un paramètre sur chaque composable : le thème
 * traverse tous les écrans et n'est jamais une décision locale. Le passer
 * explicitement obligerait chaque fonction intermédiaire à le déclarer, y
 * compris celles qui ne s'en servent pas — et la première qui l'oublierait
 * ferait retomber sa branche sur le parchemin sans rien dire.
 */
public val LocalReadingTheme: ProvidableCompositionLocal<ReadingTheme> =
    compositionLocalOf { ReadingTheme.PARCHMENT }

/**
 * La peau de l'app.
 *
 * ## Ce que Material reçoit, et ce qu'il ne reçoit pas
 *
 * Material 3 sert ici de **mécanique** — feuilles du bas, ondulations,
 * dimensions de touche, retour prédictif. Sa palette, en revanche, est
 * entièrement remplacée par la nôtre : `colorScheme` est construit à partir
 * d'[ONTColors], jamais de `dynamicColorScheme`.
 *
 * C'est le refus assumé de **Material You**. La couleur dynamique repeindrait
 * l'app aux teintes du fond d'écran du lecteur ; ces couleurs-ci viennent du
 * logo et de `main.css` du site, et les trois dépôts les partagent. Un lecteur
 * qui ouvre l'ONT doit y trouver l'ONT.
 *
 * ## Ce refus est daté, et la porte reste ouverte
 *
 * Gloire l'a tranché le 25 août 2026 : on garde le refus **pour l'instant**,
 * et le lecteur pourra choisir plus tard. C'est le seul des chemins possibles
 * qui soit réversible — rester au refus ne ferme rien, tandis qu'ouvrir puis
 * refermer oblige à retrouver des ratios de contraste qu'on aura cessé de
 * mesurer.
 *
 * Si ce choix est un jour offert, il ne portera **pas** sur la surface de
 * lecture. Le parchemin et la nuit ne sont pas de la décoration : ce sont des
 * conditions de lecture, dont les contrastes sont mesurés plus bas dans ce
 * fichier. Une palette dérivée d'un fond d'écran est imprévisible par
 * construction — elle annulerait ces mesures sans que rien ne le signale, et
 * c'est un texte qu'on lit des heures.
 *
 * L'écriture ci-dessous s'y prête déjà : le schéma part de `darkColorScheme()`
 * ou `lightColorScheme()` puis surcharge. Un jour, la base pourra venir de
 * `dynamicColorScheme` sans que la liste des surcharges bouge — c'est
 * exactement ce qu'il faudrait pour n'ouvrir que le mobilier.
 *
 * ## Ce que Material reçoit désormais en plus
 *
 * `typography` et `shapes`, qui manquaient. Sans elles, tout composant Material
 * posé dans l'app repartait des valeurs de la bibliothèque — Roboto et les
 * arrondis par défaut — pendant qu'un design system complet dormait à côté.
 */
@Composable
public fun ONTTheme(
    theme: ReadingTheme = ReadingTheme.PARCHMENT,
    content: @Composable () -> Unit,
) {
    val fond = ONTColors.background(theme)
    val encre = ONTColors.ink(theme)
    val marque = ONTColors.brandInk(theme)
    val surface = ONTColors.surface(theme)

    // On part du schéma de la bonne clarté pour que ce qu'on ne surcharge pas —
    // ondulations, états désactivés — tombe du bon côté, puis on impose **tous**
    // les rôles que Material peint.
    //
    // ## Pourquoi la liste est aussi longue
    //
    // Surcharger `primary` et `surface` ne suffit pas, et le défaut ne se voit
    // que sur un écran de réglages : les curseurs, les puces de choix et les
    // pastilles de sélection tirent leur fond des rôles `…Container`, restés au
    // **lavande** par défaut de Material. Du lavande dans une app dont la
    // palette vient d'un logo bordeaux et or.
    //
    // On ne peut pas les laisser tomber « à peu près juste » : un rôle non
    // défini n'est pas neutre, il porte une couleur inventée par la
    // bibliothèque. La règle est donc la même que pour `ONTColors` — une teinte
    // qui n'est pas la nôtre est une teinte qu'on n'a pas choisie.
    val base = if (theme.isDark) darkColorScheme() else lightColorScheme()
    val rampe = rampeDesSurfaces(fond, encre)
    val doux = ONTColors.inkSoft(theme)
    val schema = base.copy(
        primary = marque,
        onPrimary = ONTColors.onBrand(theme),
        primaryContainer = marque,
        onPrimaryContainer = ONTColors.onBrand(theme),
        inversePrimary = ONTColors.accent(theme),

        secondary = ONTColors.accent(theme),
        onSecondary = ONTColors.onBrand(theme),
        // Le fond d'une puce choisie : l'or très dilué, qui reste dans la
        // famille du parchemin au lieu d'y poser une autre matière.
        secondaryContainer = ONTColors.accent(theme).copy(alpha = 0.22f),
        onSecondaryContainer = encre,

        tertiary = ONTColors.accentuation(theme),
        onTertiary = ONTColors.onBrand(theme),
        tertiaryContainer = ONTColors.accentuation(theme).copy(alpha = 0.20f),
        onTertiaryContainer = encre,

        background = fond,
        onBackground = encre,
        surface = surface,
        onSurface = encre,
        surfaceVariant = surface,
        onSurfaceVariant = doux,
        surfaceTint = marque,
        inverseSurface = encre,
        inverseOnSurface = fond,

        surfaceContainerLowest = rampe.lowest,
        surfaceContainerLow = rampe.low,
        surfaceContainer = rampe.container,
        surfaceContainerHigh = rampe.high,
        surfaceContainerHighest = rampe.highest,
        surfaceDim = rampe.dim,
        surfaceBright = rampe.bright,

        // Les deux rôles de Material 3, qui ne se confondent pas : `outline`
        // trace une limite qu'il faut voir (3:1 contre la surface, comme le
        // contour d'une pastille de couleur) ; `outlineVariant` sépare sans
        // insister. Les deux valaient le séparateur, et le contour des
        // pastilles tombait à 1,9:1 sur la carte des actions (refonte #788).
        outline = lerp(fond, encre, PART_D_ENCRE_DU_CONTOUR),
        outlineVariant = ONTColors.separator(theme),
        scrim = ONTColors.nuit.copy(alpha = 0.6f),

        error = ONTColors.accentuation(theme),
        onError = ONTColors.onBrand(theme),
        errorContainer = ONTColors.accentuation(theme).copy(alpha = 0.20f),
        onErrorContainer = encre,
    )

    // ## Les icônes de la barre d'état suivent le thème de lecture
    //
    // `enableEdgeToEdge()` sans argument règle leur polarité sur le mode
    // clair/sombre **du système**, pas sur celui de l'app. Les deux
    // coïncidaient tant qu'on ne les faisait pas diverger — mais un lecteur
    // dont le téléphone est en sombre et qui lit sur parchemin recevait des
    // icônes blanches sur fond crème. L'heure et la batterie disparaissaient.
    //
    // C'est ici que ça se règle et pas dans l'activité : le seul endroit qui
    // sache si l'on est sur parchemin ou sur la nuit, c'est le thème.
    //
    // `SideEffect` plutôt qu'un appel direct : on écrit dans la fenêtre, qui
    // est hors de la composition. Le faire pendant la composition la rendrait
    // dépendante d'un effet de bord, et le résultat varierait selon le nombre
    // de recompositions.
    val vue = LocalView.current
    if (!vue.isInEditMode) {
        val fenetre = (vue.context as? Activity)?.window
        if (fenetre != null) {
            SideEffect {
                val controleur = WindowCompat.getInsetsController(fenetre, vue)
                controleur.isAppearanceLightStatusBars = !theme.isDark
                controleur.isAppearanceLightNavigationBars = !theme.isDark
            }
        }
    }

    CompositionLocalProvider(LocalReadingTheme provides theme) {
        // **Le thème Expressive des Pixel** (refonte, #788) : mêmes couleurs,
        // mêmes formes, mais le mouvement à ressorts qui fait la sensation
        // d'un Pixel. « Réduire les animations » le remplace par un jeu sans
        // mouvement : les composants passent d'un état à l'autre sans glisser.
        MaterialExpressiveTheme(
            colorScheme = schema,
            motionScheme = if (mouvementReduit()) SansMouvement else MotionScheme.expressive(),
            typography = ONTChromeTypography,
            shapes = ONTShapes,
            content = content,
        )
    }
}


/**
 * Les cinq niveaux de surface de Material 3, tirés de la palette ONT.
 *
 * Ils valaient tous `fond` ou `surface` : deux tons pour cinq rangs. Or c'est
 * par eux qu'un écran Pixel se hiérarchise — le fond, puis la carte, la
 * feuille, la barre, chacune un cran plus proche de l'encre. Sans eux, une
 * barre d'outils flottante ou une feuille du bas se confondent avec ce
 * qu'elles recouvrent (refonte aux idiomes Pixel, Gloire, 16/12/26).
 *
 * Chaque niveau est le fond mêlé à l'encre : en sombre il s'éclaircit, en
 * clair il fonce, sans jamais quitter la teinte de la page.
 */
internal data class RampeDesSurfaces(
    val lowest: Color,
    val low: Color,
    val container: Color,
    val high: Color,
    val highest: Color,
    val dim: Color,
    val bright: Color,
)

internal fun rampeDesSurfaces(fond: Color, encre: Color): RampeDesSurfaces {
    fun vers(part: Float) = lerp(fond, encre, part)
    return RampeDesSurfaces(
        lowest = lerp(fond, Color.Black, 0.25f).takeIf { fond.luminance() < 0.5f } ?: Color.White,
        low = vers(0.03f),
        container = vers(0.06f),
        high = vers(0.09f),
        highest = vers(0.13f),
        dim = if (fond.luminance() < 0.5f) fond else vers(0.08f),
        bright = if (fond.luminance() < 0.5f) vers(0.16f) else fond,
    )
}


/** « Supprimer les animations » des réglages d'Android : l'échelle des animations à zéro. */
@Composable
private fun mouvementReduit(): Boolean {
    val contexte = LocalContext.current
    return remember {
        Settings.Global.getFloat(contexte.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
    }
}

/** Le jeu de mouvement de « Réduire les animations » : tout passe sans glisser. */
private object SansMouvement : MotionScheme {
    override fun <T> defaultSpatialSpec(): FiniteAnimationSpec<T> = snap()
    override fun <T> fastSpatialSpec(): FiniteAnimationSpec<T> = snap()
    override fun <T> slowSpatialSpec(): FiniteAnimationSpec<T> = snap()
    override fun <T> defaultEffectsSpec(): FiniteAnimationSpec<T> = snap()
    override fun <T> fastEffectsSpec(): FiniteAnimationSpec<T> = snap()
    override fun <T> slowEffectsSpec(): FiniteAnimationSpec<T> = snap()
}

/** L'encre mêlée au fond pour `outline` : 3:1 au moins sur la surface la plus haute, dans les deux thèmes. */
private const val PART_D_ENCRE_DU_CONTOUR = 0.60f

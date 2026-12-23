package com.labibleont.ont.features.you

import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.mikepenz.aboutlibraries.ui.compose.LibraryDefaults
import com.mikepenz.aboutlibraries.ui.compose.m3.LibrariesContainer
import com.mikepenz.aboutlibraries.ui.compose.m3.libraryColors

/**
 * Les licences des bibliothèques que l'app embarque.
 *
 * Apache-2.0 — Compose, AndroidX, Haze, kotlinx — demande que la mention
 * accompagne la distribution, comme l'OFL des fontes plus haut dans les
 * crédits. La liste n'est pas écrite à la main : le greffon AboutLibraries
 * l'engendre à la compilation depuis les dépendances résolues de Gradle
 * (`res/raw/aboutlibraries.json`), donc une bibliothèque ajoutée y paraît
 * sans que personne y pense.
 *
 * L'écran est en Compose et prend notre thème, sombre compris — c'est la
 * raison de ce choix plutôt que l'écran de Google, une activité AppCompat
 * qu'on ne peut pas mettre au thème (iOS, revue de #787).
 */
@Composable
public fun OpenSourceLicenses(modifier: Modifier = Modifier) {
    val theme = LocalReadingTheme.current
    LibrariesContainer(
        modifier = modifier.fillMaxSize(),
        // Le bas de la liste passe sous la barre de navigation du système,
        // sans s'y cacher : la dernière licence reste atteignable.
        contentPadding = WindowInsets.navigationBars.asPaddingValues(),
        // Le nom d'une bibliothèque se lit en entier : sur une seule ligne,
        // « AboutLibraries Compose Material 3 » devenait « … Mate… ». Et en
        // titre de liste, pas en titre d'écran — le défaut était énorme.
        textStyles = LibraryDefaults.libraryTextStyles(
            nameTextStyle = MaterialTheme.typography.titleMedium,
            nameMaxLines = 3,
            versionMaxLines = 1,
            authorMaxLines = 2,
        ),
        colors = LibraryDefaults.libraryColors(
            libraryBackgroundColor = ONTColors.background(theme),
            libraryContentColor = ONTColors.ink(theme),
            // Le texte d'une licence s'ouvre sur la surface haute, pour se
            // détacher de la liste au lieu de s'y confondre.
            dialogBackgroundColor = MaterialTheme.colorScheme.surfaceContainerHigh,
            dialogContentColor = ONTColors.ink(theme),
        ),
    )
}

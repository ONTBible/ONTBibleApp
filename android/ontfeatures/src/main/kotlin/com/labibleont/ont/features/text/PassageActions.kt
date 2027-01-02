package com.labibleont.ont.features.text

import androidx.compose.runtime.State
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.staticCompositionLocalOf
import com.labibleont.ont.kit.corpus.BookOutline
import com.labibleont.ont.kit.glossary.Occurrence

/**
 * Ce qu'une fiche demande à la racine : ouvrir un passage, et nommer son livre.
 */
public class PassageActions(
    public val open: (Occurrence) -> Unit,
    public val bookOf: (String) -> BookOutline?,
    public val receivedFrench: Boolean,
)

public val LocalPassages: androidx.compose.runtime.ProvidableCompositionLocal<State<PassageActions?>> =
    staticCompositionLocalOf { mutableStateOf(null) }

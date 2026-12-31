package com.labibleont.ont.features.text

import androidx.compose.runtime.staticCompositionLocalOf
import com.labibleont.ont.kit.corpus.BookNaming

/**
 * **Le nom des livres choisi par le lecteur** — court ou complet, Alef ou 1
 * (iOS #674). Posé à la racine depuis les préférences, lu par chaque endroit
 * qui affiche le nom ONT d'un livre : un réglage qu'on ferait descendre à la
 * main oublierait toujours un écran.
 */
public val LocalBookNaming = staticCompositionLocalOf { BookNaming.STANDARD }

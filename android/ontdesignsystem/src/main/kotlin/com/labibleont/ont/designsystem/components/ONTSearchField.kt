package com.labibleont.ont.designsystem.components

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors

/**
 * **La barre de recherche, à l'idiome Pixel** (refonte, #788).
 *
 * Une pilule sans bordure, sur le niveau de surface « haut » de la palette ONT
 * : c'est la barre de recherche des apps Google, et non le rectangle bordé
 * qu'on retapait dans six écrans. La loupe à gauche ; la croix à droite dès
 * qu'il y a quelque chose à effacer.
 *
 * Sa hauteur est un **minimum**, pas une valeur figée : avec la taille de texte
 * montée au maximum, la pilule grandit au lieu de rogner sa saisie.
 *
 * @param effacer le libellé de la croix pour TalkBack (« Effacer »).
 */
@Composable
public fun ONTSearchField(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    effacer: String,
    modifier: Modifier = Modifier,
    onSearch: (() -> Unit)? = null,
) {
    val theme = LocalReadingTheme.current
    val fond = MaterialTheme.colorScheme.surfaceContainerHigh
    TextField(
        value = value,
        onValueChange = onValueChange,
        placeholder = { Text(placeholder) },
        leadingIcon = { Icon(Icons.Filled.Search, contentDescription = null) },
        trailingIcon = if (value.isNotEmpty()) {
            {
                IconButton(onClick = { onValueChange("") }) {
                    Icon(Icons.Filled.Close, contentDescription = effacer)
                }
            }
        } else {
            null
        },
        singleLine = true,
        shape = CircleShape,
        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
        keyboardActions = KeyboardActions(onSearch = { onSearch?.invoke() }),
        colors = TextFieldDefaults.colors(
            focusedContainerColor = fond,
            unfocusedContainerColor = fond,
            focusedIndicatorColor = Color.Transparent,
            unfocusedIndicatorColor = Color.Transparent,
            cursorColor = ONTColors.accent(theme),
            focusedLeadingIconColor = ONTColors.inkSoft(theme),
            unfocusedLeadingIconColor = ONTColors.inkSoft(theme),
            focusedTrailingIconColor = ONTColors.inkSoft(theme),
            unfocusedTrailingIconColor = ONTColors.inkSoft(theme),
            focusedPlaceholderColor = ONTColors.inkSoft(theme),
            unfocusedPlaceholderColor = ONTColors.inkSoft(theme),
            focusedTextColor = ONTColors.ink(theme),
            unfocusedTextColor = ONTColors.ink(theme),
        ),
        modifier = modifier.fillMaxWidth().heightIn(min = 56.dp),
    )
}

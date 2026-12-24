package com.labibleont.ont.features.lexicon

import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.foundation.clickable
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.Role
import com.labibleont.ont.kit.corpus.ShemEntry
import com.labibleont.ont.kit.text.UnbrokenTranscription
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.components.ONTSearchField
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.ONTFonts
import com.labibleont.ont.designsystem.typography.LocalHebreuDInterface
import com.labibleont.ont.designsystem.typography.tailleHebraique
import com.labibleont.ont.designsystem.typography.RoleDHebreu
import com.labibleont.ont.designsystem.typography.hebreu
import com.labibleont.ont.features.R
import com.labibleont.ont.features.text.zoneDeSaisie
import com.labibleont.ont.kit.glossary.GlossaryEntry

/**
 * L'onglet Lexique — les intraduisibles, toutes formes confondues.
 *
 * ## Ce qui est montré à côté du terme
 *
 * Le compte des occurrences, **séparé en deux** : corps et gloses. C'est la
 * distinction du §2.1, et elle est la première chose qu'on veut savoir d'un
 * terme — *YHWH* paraît 150 fois dans le texte et 313 fois dans son appareil.
 * Un total unique de 463 ne dirait rien de cet écart.
 */
@Composable
public fun LexiconTab(
    model: LexiconModel,
    onOuvrir: (String) -> Unit,
    onOuvrirUnNom: (String) -> Unit,
    onOuvrirLaPrononciation: () -> Unit,
    modifier: Modifier = Modifier,
    /**
     * L'entrée que le volet de détail montre, sur tablette — `"terme:<lemme>"`
     * ou `"shem:<lemme>"` (voir [cleDeTerme], [cleDeNom]). Sa rangée est
     * marquée, pour que la liste dise ce qu'on lit à côté. Nul ailleurs.
     */
    selection: String? = null,
) {
    val theme = LocalReadingTheme.current

    Column(modifier = modifier.fillMaxWidth()) {
        // Le titre est dans la grande barre repliable de la racine (refonte #788).
        ONTSearchField(
                value = model.requete,
                onValueChange = { model.requete = it },
                placeholder = stringResource(R.string.lexicon_prompt),
                effacer = stringResource(R.string.clear),
                modifier = Modifier
                .zoneDeSaisie()
                .fillMaxWidth()
                .padding(horizontal = 20.dp, vertical = 8.dp),
            )

        // Le pavé de prononciation, **au-dessus** de la liste et non dedans.
        //
        // C'est ce qu'il faut lire avant la première fiche, et une ligne perdue
        // au milieu des entrées ne serait jamais touchée. Il disparaît quand le
        // vault ne porte pas la feuille — l'absence est un état, pas une panne.
        model.prononciation?.let {
            HeroDePrononciation(
                onOuvrir = onOuvrirLaPrononciation,
                modifier = Modifier.padding(horizontal = 20.dp, vertical = 8.dp),
            )
        }

        RangeeDeSegments(
            choisi = model.portee,
            onChoix = { model.portee = it },
            modifier = Modifier.padding(horizontal = 20.dp, vertical = 8.dp),
        )

        val visibles = model.visibles
        val noms = model.nomsVisibles
        val mele = model.toutMele
        val vide = when {
            model.portee.showsNames -> noms.isEmpty()
            model.portee.mixesNames -> mele.isEmpty()
            else -> visibles.isEmpty()
        }
        // Un autre segment ou une autre recherche repart du haut : la liste
        // gardait sa position, et s'ouvrait au milieu des résultats.
        val etatDeLaListe = rememberLazyListState()
        LaunchedEffect(model.portee, model.requete) { etatDeLaListe.scrollToItem(0) }
        LazyColumn(state = etatDeLaListe, modifier = Modifier.fillMaxWidth()) {
            if (model.portee.showsNames) {
                // Un Shem n'est pas une entrée de glossaire : pas de forme
                // rendue ni de compte. Sa rangée ne porte que son nom.
                items(noms, key = { cleDeNom(it.lemma) }) { nom ->
                    LigneDeNom(nom = nom, onOuvrir = onOuvrirUnNom, choisie = selection == cleDeNom(nom.lemma))
                }
            } else if (model.portee.mixesNames) {
                // Chaque rangée garde sa forme et ouvre sa propre fiche.
                items(mele, key = { e ->
                    when (e) {
                        is EntreeDuLexique.Terme -> cleDeTerme(e.entree.lemma)
                        is EntreeDuLexique.Nom -> cleDeNom(e.nom.lemma)
                    }
                }) { e ->
                    when (e) {
                        is EntreeDuLexique.Terme -> LigneDeTerme(entree = e.entree, onOuvrir = onOuvrir, choisie = selection == cleDeTerme(e.entree.lemma))
                        is EntreeDuLexique.Nom -> LigneDeNom(nom = e.nom, onOuvrir = onOuvrirUnNom, choisie = selection == cleDeNom(e.nom.lemma))
                    }
                }
            } else {
                items(visibles, key = { it.lemma }) { entree ->
                    LigneDeTerme(entree = entree, onOuvrir = onOuvrir, choisie = selection == cleDeTerme(entree.lemma))
                }
            }
            if (vide) {
                item {
                    Text(
                        stringResource(R.string.no_term_matches),
                        color = ONTColors.inkSoft(theme),
                        modifier = Modifier.padding(20.dp),
                    )
                }
            }
        }
    }
}

/** La clé d'un terme dans la liste, et dans [LexiconTab]'s `selection`. */
public fun cleDeTerme(lemme: String): String = "terme:$lemme"

/** La clé d'un Shem dans la liste, et dans [LexiconTab]'s `selection`. */
public fun cleDeNom(lemme: String): String = "shem:$lemme"

/** Le fond et la sémantique d'une rangée choisie : la liste dit ce que montre le volet. */
@Composable
private fun Modifier.rangeeChoisie(choisie: Boolean): Modifier {
    val theme = LocalReadingTheme.current
    return this
        .then(if (choisie) Modifier.background(ONTColors.accent(theme).copy(alpha = 0.16f)) else Modifier)
        .semantics { selected = choisie }
}

@Composable
private fun LigneDeTerme(entree: GlossaryEntry, onOuvrir: (String) -> Unit, choisie: Boolean = false) {
    val theme = LocalReadingTheme.current

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .rangeeChoisie(choisie)
            .clickable { onOuvrir(entree.lemma) }
            .padding(horizontal = 20.dp, vertical = 12.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                UnbrokenTranscription.display(entree.title),
                // L'or, comme dans le texte : un intraduisible se reconnaît à
                // sa couleur, ici comme à la lecture ; et à sa fonte (#705).
                style = hebreu(RoleDHebreu.Ligne),
                color = ONTColors.accent(theme),
                // TalkBack lit le titre tel qu'écrit, jamais les joints. Et
                // le poids, comme la rangée d'un nom : sans lui, un titre long
                // (une transcription japonaise) prenait toute la largeur et
                // l'hébreu s'écrasait en colonne, une lettre par ligne.
                modifier = Modifier
                    .weight(1f)
                    .semantics { contentDescription = entree.title },
            )
            entree.hebrew?.let {
                Text(
                    it,
                    fontFamily = ONTFonts.hebrewFamily(LocalHebreuDInterface.current),
                    fontSize = tailleHebraique(LocalHebreuDInterface.current, 18f).sp,
                    color = ONTColors.ink(theme).copy(alpha = 0.85f),
                )
            }
        }
        entree.rendering?.let {
            Text(it, fontSize = 14.sp, color = ONTColors.ink(theme))
        }
        Text(
            // Corps et gloses séparés — voir la doc de l'écran.
            stringResource(R.string.occurrences_text_glosses, entree.bodyCount, entree.glossCount),
            fontSize = 12.sp,
            color = ONTColors.inkSoft(theme),
        )
        if (!entree.tagged) {
            Text(
                // Le §3 : traduit dans le corps, donc invisible au toucher,
                // mais consultable ici. Le dire évite qu'on le cherche en vain
                // dans le texte.
                stringResource(R.string.translated_not_tagged),
                fontSize = 11.sp,
                fontStyle = FontStyle.Italic,
                color = ONTColors.inkSoft(theme),
            )
        }
    }
    HorizontalDivider(color = ONTColors.separator(theme))
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun RangeeDeSegments(
    choisi: LexiconScope,
    onChoix: (LexiconScope) -> Unit,
    modifier: Modifier = Modifier,
) {
    val theme = LocalReadingTheme.current
    // Va à la ligne plutôt que de défiler : un segment caché hors de l'écran
    // ne se découvre pas, et la taille de texte agrandie en cacherait plus.
    FlowRow(
        modifier = modifier
            .fillMaxWidth()
            .selectableGroup(),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        LexiconScope.entries.forEach { portee ->
            val actif = portee == choisi
            Text(
                stringResource(portee.libelle()),
                fontFamily = ONTFonts.display,
                fontSize = 15.sp,
                maxLines = 1,
                color = if (actif) ONTColors.screenBackground(theme) else ONTColors.ink(theme),
                modifier = Modifier
                    .clip(RoundedCornerShape(50))
                    .background(if (actif) ONTColors.accent(theme) else ONTColors.surface(theme))
                    .selectable(selected = actif, role = Role.Tab, onClick = { onChoix(portee) })
                    .heightIn(min = 40.dp)
                    .padding(horizontal = 16.dp, vertical = 10.dp),
            )
        }
    }
}

private fun LexiconScope.libelle(): Int = when (this) {
    LexiconScope.TAGGED -> R.string.lexique_intraduisibles
    LexiconScope.FIXED -> R.string.lexique_vocabulaire_fixe
    LexiconScope.SHEMOT -> R.string.lexique_shemot
    LexiconScope.ALL -> R.string.lexique_tout
}

@Composable
private fun LigneDeNom(nom: ShemEntry, onOuvrir: (String) -> Unit, choisie: Boolean = false) {
    val theme = LocalReadingTheme.current
    // ## L'hébreu à droite, comme pour un terme (iOS #923, Gloire, 24/12/26)
    //
    // Le nom propre est d'abord un mot hébreu ; la rangée qui n'avait que son
    // titre le faisait passer pour une étiquette française. Même tenue que
    // `LigneDeTerme` — l'hébreu à droite, même fonte, taille et encre, et la
    // ligne des passages dessous — pour que les deux s'alignent dans « Tout ».
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .rangeeChoisie(choisie)
            .clickable { onOuvrir(nom.lemma) }
            .padding(horizontal = 20.dp, vertical = 12.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                UnbrokenTranscription.display(nom.title),
                style = hebreu(RoleDHebreu.Ligne),
                color = ONTColors.shem(theme),
                modifier = Modifier
                    .weight(1f)
                    .semantics { contentDescription = nom.title },
            )
            nom.hebrew?.let {
                Text(
                    it,
                    fontFamily = ONTFonts.hebrewFamily(LocalHebreuDInterface.current),
                    fontSize = tailleHebraique(LocalHebreuDInterface.current, 18f).sp,
                    color = ONTColors.ink(theme).copy(alpha = 0.85f),
                )
            }
        }
        // `null` : un corpus publié avant la mesure, ce qui n'est pas zéro ;
        // zéro : un nom sans passage dans le corps. Ni l'un ni l'autre ne
        // s'affiche, comme sur iOS.
        nom.bodyCount?.takeIf { it > 0 }?.let { passages ->
            Text(
                stringResource(R.string.occurrences_text_glosses, passages, nom.glossCount ?: 0),
                fontSize = 12.sp,
                color = ONTColors.inkSoft(theme),
            )
        }
    }
    HorizontalDivider(color = ONTColors.separator(theme))
}

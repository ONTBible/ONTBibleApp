package com.labibleont.ont.features.lexicon

import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.foundation.clickable
import androidx.compose.foundation.background
import com.labibleont.ont.kit.corpus.ShemEntry
import com.labibleont.ont.kit.text.UnbrokenTranscription
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.components.ONTSearchField
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.RoleDHebreu
import com.labibleont.ont.designsystem.typography.hebreu
import com.labibleont.ont.features.R
import com.labibleont.ont.features.text.zoneDeSaisie
import com.labibleont.ont.kit.glossary.GlossaryEntry
import com.labibleont.ont.kit.glossary.SourceLanguage
import com.labibleont.ont.kit.glossary.SourceLexiconEntry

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
    onOpenSourceWord: (String) -> Unit,
    onOuvrirLaPrononciation: () -> Unit,
    modifier: Modifier = Modifier,
    /**
     * L'entrée que le volet de détail montre, sur tablette — `"terme:<lemme>"`
     * `"shem:<lemme>"` ou `"source:<clé>"` (voir [LexiconRow.id]). Sa rangée est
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

        LexiconFilter(
            model = model,
            modifier = Modifier.padding(horizontal = 20.dp, vertical = 8.dp),
        )

        val rows = model.rows
        // Un autre filtre ou une autre recherche repart du haut : la liste
        // gardait sa position, et s'ouvrait au milieu des résultats.
        val etatDeLaListe = rememberLazyListState()
        LaunchedEffect(model.portee, model.languageChoice, model.wordTheme, model.onlyNew, model.requete) { etatDeLaListe.scrollToItem(0) }
        LazyColumn(state = etatDeLaListe, modifier = Modifier.fillMaxWidth()) {
            items(rows, key = { it.id }, contentType = { it::class }) { row ->
                val chosen = selection == row.id
                when (row) {
                    is LexiconRow.Term -> LigneDeTerme(entree = row.entry, onOuvrir = onOuvrir, choisie = chosen)
                    is LexiconRow.Name -> LigneDeNom(nom = row.entry, onOuvrir = onOuvrirUnNom, choisie = chosen)
                    is LexiconRow.SourceWord -> SourceWordRow(entry = row.entry, onOpen = onOpenSourceWord, chosen = chosen)
                }
            }
            if (rows.isEmpty()) {
                item {
                    if (model.requete.isBlank() && model.isFiltered) {
                        NothingMatchesFilters(onShowAll = model::showAll)
                    } else {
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
}

/** La clé d'un terme dans la liste, et dans [LexiconTab]'s `selection`. */
public fun cleDeTerme(lemme: String): String = "terme:$lemme"

/** La clé d'un Shem dans la liste, et dans [LexiconTab]'s `selection`. */
public fun cleDeNom(lemme: String): String = "shem:$lemme"

/** La clé d'un mot grec dans la liste, et dans [LexiconTab]'s `selection`. */
public fun sourceWordRowId(key: String): String = "source:$key"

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
        TitleBesideHebrew(
            modifier = Modifier.fillMaxWidth(),
            title = {
                Text(
                    UnbrokenTranscription.display(entree.title),
                    // L'or, comme dans le texte : un intraduisible se reconnaît à
                    // sa couleur, ici comme à la lecture ; et à sa fonte (#705).
                    style = hebreu(RoleDHebreu.Ligne),
                    color = if (entree.isGold) ONTColors.accent(theme) else ONTColors.ink(theme),
                    // TalkBack lit le titre tel qu'écrit, jamais les joints.
                    modifier = Modifier.semantics { contentDescription = entree.title },
                )
            },
            hebrew = entree.hebrew?.let { { RowScript(it, entree.language) } }
                ?: entree.greek.firstOrNull()?.let { { RowScript(it.form, SourceLanguage.GREEK) } },
        )
        entree.rendering?.let {
            Text(it, fontSize = 14.sp, color = ONTColors.ink(theme))
        }
        Text(
            // Corps et gloses séparés — voir la doc de l'écran.
            stringResource(R.string.occurrences_text_glosses, entree.bodyCount, entree.glossCount),
            fontSize = 12.sp,
            color = ONTColors.inkSoft(theme),
        )
        if (entree.isFixedVocabulary) {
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

/**
 * Une rangée du lexique grec : la translittération, puis le grec accentué là où
 * une rangée hébraïque pose son hébreu. Aucun mot de langue ici : le grec se
 * reconnaît à son écriture, et la fiche le dit.
 */
@Composable
private fun SourceWordRow(entry: SourceLexiconEntry, onOpen: (String) -> Unit, chosen: Boolean) {
    val theme = LocalReadingTheme.current
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .rangeeChoisie(chosen)
            .clickable { onOpen(entry.key) }
            .padding(horizontal = 20.dp, vertical = 12.dp),
    ) {
        TitleBesideHebrew(
            modifier = Modifier.fillMaxWidth(),
            stackWhenCrowded = true,
            title = {
                Text(
                    UnbrokenTranscription.display(entry.title),
                    style = hebreu(RoleDHebreu.Ligne),
                    color = ONTColors.ink(theme),
                    modifier = Modifier.semantics { contentDescription = entry.title },
                )
            },
            hebrew = { RowScript(entry.greek, entry.language) },
        )
    }
    HorizontalDivider(color = ONTColors.separator(theme))
}

@Composable
private fun RowScript(text: String, language: SourceLanguage) {
    OriginalScriptText(text, language, size = 18f, color = ONTColors.ink(LocalReadingTheme.current).copy(alpha = 0.85f))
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
        TitleBesideHebrew(
            modifier = Modifier.fillMaxWidth(),
            title = {
                Text(
                    UnbrokenTranscription.display(nom.title),
                    style = hebreu(RoleDHebreu.Ligne),
                    color = nameColor(nom.natures, theme),
                    modifier = Modifier.semantics { contentDescription = nom.title },
                )
            },
            // Un nom que seul le grec écrit (*Klopas*) : son grec à la même place (#1063).
            hebrew = nom.hebrew?.let { { RowScript(it, SourceLanguage.HEBREW) } }
                ?: nom.greek.firstOrNull()?.let { { RowScript(it.form, SourceLanguage.GREEK) } }
                ?: nom.slavonic.firstOrNull()?.let { { RowScript(it, SourceLanguage.SLAVONIC) } },
        )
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

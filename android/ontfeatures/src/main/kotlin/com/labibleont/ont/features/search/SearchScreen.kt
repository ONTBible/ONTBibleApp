package com.labibleont.ont.features.search

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.components.ONTBookName
import com.labibleont.ont.designsystem.components.ONTBookNameStyle
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.ONTFonts
import com.labibleont.ont.features.R
import com.labibleont.ont.features.text.LocalBookNaming
import com.labibleont.ont.features.text.labelRes
import com.labibleont.ont.features.text.zoneDeSaisie
import com.labibleont.ont.kit.corpus.BookOutline
import com.labibleont.ont.kit.corpus.ontName
import com.labibleont.ont.kit.glossary.OccurrenceLevel
import com.labibleont.ont.kit.reader.ReadingTheme
import com.labibleont.ont.kit.reader.ReferenceStyle
import com.labibleont.ont.kit.search.SearchEngine
import com.labibleont.ont.kit.search.SearchHit
import com.labibleont.ont.kit.search.SearchScope

/**
 * La recherche.
 *
 * ## Trois portées, parce que ce sont trois questions
 *
 * « Où le texte dit-il *chesed* » et « où l'explique-t-on » ne se confondent
 * pas (§2.1). Les mêler noierait la première dans la seconde — l'appareil est
 * bien plus bavard que le corps.
 *
 * ## La saisie hébraïque marche sans voyelles
 *
 * Taper `חסד` au clavier hébreu ordinaire trouve `חֶסֶד` vocalisé : le moteur
 * dénude l'hébreu des deux côtés. C'est la seule façon d'écrire de l'hébreu au
 * quotidien, et un index qui l'ignorerait ne servirait qu'aux copier-coller.
 */
@Composable
public fun SearchScreen(
    model: SearchModel,
    /** Le verset du résultat, ou celui qu'ouvre un titre — voir `SearchModel.verseOf`. */
    onOuvrir: (bookId: String, chapterId: String, verse: Int?) -> Unit,
    /** Le registre du lecteur, pour les noms du livre. */
    francaisRecu: Boolean,
    /** Les livres rédigés et le total, pour dire ce que le corpus couvre quand rien ne répond. */
    livresRediges: Int,
    livresTotal: Int,
    modifier: Modifier = Modifier,
) {
    val theme = LocalReadingTheme.current
    val focus = remember { FocusRequester() }
    LaunchedEffect(Unit) { focus.requestFocus() }

    Column(modifier = modifier.fillMaxWidth()) {
        OutlinedTextField(
            value = model.requete,
            onValueChange = model::saisir,
            placeholder = { Text(stringResource(R.string.search_prompt)) },
            singleLine = true,
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
            colors = TextFieldDefaults.colors(
                focusedContainerColor = ONTColors.surface(theme),
                unfocusedContainerColor = ONTColors.surface(theme),
                focusedIndicatorColor = ONTColors.accent(theme),
                unfocusedIndicatorColor = ONTColors.separator(theme),
                cursorColor = ONTColors.accent(theme),
            ),
            modifier = Modifier
                .zoneDeSaisie()
                .fillMaxWidth()
                .padding(horizontal = 20.dp, vertical = 8.dp)
                .focusRequester(focus),
        )

        Row(modifier = Modifier.padding(horizontal = 20.dp)) {
            for (p in SearchScope.entries) {
                FilterChip(
                    selected = model.portee == p,
                    onClick = { model.changerPortee(p) },
                    label = { Text(stringResource(p.labelRes()), fontSize = 13.sp) },
                    modifier = Modifier.padding(end = 6.dp),
                )
            }
        }

        if (model.cherche) {
            LinearProgressIndicator(
                color = ONTColors.accent(theme),
                modifier = Modifier.fillMaxWidth().padding(top = 8.dp),
            )
        }

        Spacer(Modifier.height(8.dp))

        LazyColumn(modifier = Modifier.fillMaxWidth()) {
            // Le nombre de passages, comme sur iOS. Une liste sans son compte
            // oblige à faire défiler pour savoir si la recherche a porté.
            if (model.resultats.isNotEmpty()) {
                item {
                    Text(
                        pluralStringResource(R.plurals.passages_count, model.resultats.size, model.resultats.size),
                        fontSize = 13.sp,
                        color = ONTColors.inkSoft(theme),
                        modifier = Modifier.padding(horizontal = 20.dp, vertical = 6.dp),
                    )
                }
            }
            // ## La clé porte le rang, pas seulement l'identifiant
            //
            // `SearchHit.id` vaut `unité-verset-niveau`, et **ce n'est pas
            // unique** : deux correspondances dans le même verset au même
            // niveau le partagent. Chercher « alliance » suffisait à en
            // produire deux, et l'app tombait —
            // `IllegalArgumentException: Key "bereshit-15-0-body" was already used`.
            //
            // Le défaut vient du portage initial et dormait depuis. Il ne se
            // voit pas sur iOS : SwiftUI tolère les identifiants doublés, il
            // avertit. Compose lève. Le même domaine, la même donnée, et une
            // plateforme qui plante là où l'autre murmure.
            //
            // On ne corrige pas `id` dans `ontkit` : c'est un objet partagé,
            // et le changer relèverait d'un arbitrage qui appartient à iOS. La
            // clé de liste, elle, est une affaire de Compose.
            itemsIndexed(
                model.resultats,
                key = { rang, hit -> "$rang-${hit.id}" },
            ) { _, hit ->
                LigneDeResultat(
                    hit = hit,
                    requete = model.requete,
                    francaisRecu = francaisRecu,
                    livreDe = model::book,
                    versetDe = model::verseOf,
                    onOuvrir = onOuvrir,
                )
            }
            // Ce qu'on peut chercher, tant qu'on n'a pas assez tapé pour
            // chercher quoi que ce soit. Quatre exemples plutôt qu'une phrase :
            // un moteur qui accepte l'hébreu non vocalisé ne se devine pas.
            if (model.requete.trim().length < 2) {
                item { Exemples() }
            }
            if (model.resultats.isEmpty() && model.requete.trim().length >= 2 && !model.cherche) {
                item {
                    Text(
                        // Le compte réel, et non « quatre sur soixante-dix »
                        // écrit en dur, faux dès la parution suivante.
                        pluralStringResource(R.plurals.search_nothing_found, livresRediges, livresRediges, livresTotal),
                        color = ONTColors.inkSoft(theme),
                        modifier = Modifier.padding(20.dp),
                    )
                }
            }
        }
    }
}

@Composable
private fun LigneDeResultat(
    hit: SearchHit,
    requete: String,
    francaisRecu: Boolean,
    livreDe: (String) -> BookOutline?,
    versetDe: (SearchHit) -> Int?,
    onOuvrir: (String, String, Int?) -> Unit,
) {
    val theme = LocalReadingTheme.current

    val livre = livreDe(hit.record.bookId)
    val verset = versetDe(hit)
    // L'adresse dans le livre — « 9 : 7 », ou l'unité seule.
    val unite = hit.record.chapterId.removePrefix("${hit.record.bookId}-")
    val adresse = verset?.let { ReferenceStyle.chapterVerse(unite, it.toString()) } ?: unite

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onOuvrir(hit.record.b, hit.record.c, verset) }
            .padding(horizontal = 20.dp, vertical = 12.dp),
    ) {
        // **Le livre comme dans la Bible** (iOS #608) : ses deux noms, en
        // étiquette ; puis l'adresse dorée, et la pastille « glose ». Le nom
        // ONT seul ne disait pas de quel livre on parlait.
        val apres: @Composable RowScope.() -> Unit = {
            // Dans la typo et la graisse du nom : « Bereshit 4:25 » se lit d'un
            // seul trait (iOS #690).
            Text(
                adresse,
                fontFamily = ONTFonts.names,
                fontWeight = FontWeight.SemiBold,
                fontSize = (15 * ONTFonts.NAMES_SCALE_FROM_DISPLAY).sp,
                color = ONTColors.accent(theme),
                maxLines = 1,
                softWrap = false,
            )
            // Comme iOS : seule une glose porte une étiquette.
            if (hit.level != OccurrenceLevel.BODY) {
                Text(
                    stringResource(R.string.gloss_badge),
                    fontSize = 11.sp,
                    color = ONTColors.inkSoft(theme),
                    maxLines = 1,
                    softWrap = false,
                )
            }
        }
        if (livre != null) {
            ONTBookName(
                ont = livre.ontName(LocalBookNaming.current),
                french = livre.french,
                gloss = livre.glose,
                receivedFrench = francaisRecu,
                style = ONTBookNameStyle.LABEL,
                accessory = apres,
            )
        } else {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(hit.record.bookId, color = ONTColors.ink(theme))
                apres()
            }
        }
        Spacer(Modifier.height(4.dp))
        Text(
            surligne(hit.snippet, requete, theme),
            fontSize = 15.sp,
            color = ONTColors.ink(theme),
            maxLines = 3,
        )
    }
    HorizontalDivider(color = ONTColors.separator(theme))
}

/**
 * Le terme trouvé, marqué dans l'extrait.
 *
 * ## L'or voilé sur fond clair, l'encre dorée sur la nuit
 *
 * À 45 % sur un fond clair, l'or surligne. Sur la nuit il devient un aplat
 * lumineux sous une encre claire — c'est-à-dire un trou blanc. Sur fond sombre
 * on marque donc **par l'encre**, l'accent doré sur le texte lui-même, plutôt
 * que par un fond.
 *
 * La recherche ignore casse et diacritiques ; le marquage doit faire de même,
 * sans quoi « chesed » trouvé ne serait pas « Chesed » marqué.
 */
private fun surligne(extrait: String, requete: String, theme: ReadingTheme): AnnotatedString {
    val aiguille = requete.trim()
    if (aiguille.length < 2) return AnnotatedString(extrait)

    // La plage se lit dans le texte d'origine, repli compris (iOS #677) :
    // « malakhi » surligne *Malʾakhi*, ʾ et accents retirés seulement pour
    // comparer.
    val plage = SearchEngine.rangeOfMatch(aiguille, extrait) ?: return AnnotatedString(extrait)

    return buildAnnotatedString {
        append(extrait.substring(0, plage.first))
        withStyle(
            if (theme.isDark) {
                SpanStyle(color = ONTColors.accent(theme), fontWeight = FontWeight.Bold)
            } else {
                SpanStyle(
                    background = ONTColors.gold.copy(alpha = 0.45f),
                    fontWeight = FontWeight.Bold,
                )
            },
        ) { append(extrait.substring(plage.first, plage.last + 1)) }
        append(extrait.substring(plage.last + 1))
    }
}

/**
 * Ce qu'on peut chercher.
 *
 * Quatre exemples et non une phrase d'aide : qu'un moteur accepte l'hébreu non
 * vocalisé et rende le texte vocalisé ne se devine pas, et personne ne lit une
 * notice avant de taper.
 */
@Composable
private fun Exemples() {
    val theme = LocalReadingTheme.current
    Column(
        modifier = Modifier.padding(32.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        for ((exemple, explication) in EXEMPLES) {
            Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(
                    exemple,
                    fontSize = 15.sp,
                    fontWeight = FontWeight.Medium,
                    color = ONTColors.brandInk(theme),
                )
                Text(stringResource(explication), fontSize = 13.sp, color = ONTColors.inkSoft(theme))
            }
        }
    }
}

// Les exemples restent en français : le corpus l'est, et c'est lui qu'on
// cherche. Seule leur explication suit l'interface.
private val EXEMPLES = listOf(
    "chesed" to R.string.hint_untranslatable,
    "חסד" to R.string.hint_unvoweled,
    "alliance" to R.string.hint_french_word,
    "temple cosmique" to R.string.hint_expression,
)

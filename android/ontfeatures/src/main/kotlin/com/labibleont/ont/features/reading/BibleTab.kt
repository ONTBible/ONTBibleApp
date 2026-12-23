package com.labibleont.ont.features.reading

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.filled.ExpandLess
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.components.ONTBookName
import com.labibleont.ont.designsystem.metrics.ONTRadius
import com.labibleont.ont.designsystem.metrics.ontSpacing
import com.labibleont.ont.designsystem.surfaces.ONTGroup
import com.labibleont.ont.designsystem.surfaces.ONTGroupDivider
import com.labibleont.ont.designsystem.surfaces.ONTLargeTitle
import com.labibleont.ont.designsystem.surfaces.ONTPage
import com.labibleont.ont.designsystem.surfaces.SectionCaption
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.ONTFonts
import com.labibleont.ont.designsystem.typography.RoleDHebreu
import com.labibleont.ont.designsystem.typography.hebreu
import com.labibleont.ont.features.R
import com.labibleont.ont.features.text.LocalBookNaming
import com.labibleont.ont.features.text.zoneDeSaisie
import com.labibleont.ont.kit.corpus.BookOutline
import com.labibleont.ont.kit.corpus.Conteneur
import com.labibleont.ont.kit.corpus.Mode
import com.labibleont.ont.kit.corpus.Registre
import com.labibleont.ont.kit.corpus.ontName
import com.labibleont.ont.kit.reader.ReadingFont
import com.labibleont.ont.kit.reader.ReadingPosition
import com.labibleont.ont.kit.reader.ReferenceStyle
import com.labibleont.ont.kit.search.SearchEngine

/**
 * L'onglet Bible — l'arborescence du corpus.
 *
 * ## Les slots vides sont montrés, pas cachés
 *
 * Soixante-dix livres, quatre rédigés. Une liste qui n'afficherait que les
 * quatre laisserait croire que l'ONT *est* ces quatre-là. Elle les montre tous,
 * les à-venir en encre douce : le lecteur voit l'architecture entière et où
 * elle en est.
 *
 * ## Des groupes encartés, et non une liste plate
 *
 * La première version d'Android empilait les modes et les livres avec des
 * filets pleine largeur. C'était lisible, et ça ne ressemblait pas à l'app :
 * iOS pose des surfaces arrondies qui portent leurs lignes. La différence n'est
 * pas décorative — un groupe dit « ces lignes vont ensemble » sans qu'on ait à
 * lire les intitulés.
 */
@Composable
public fun BibleTab(
    model: ReadingModel,
    position: ReadingPosition?,
    onOuvrir: (bookId: String, chapterId: String?) -> Unit,
    /**
     * Le filtre du champ en tête — **la même requête** que l'onglet
     * Recherche (iOS, #608) : taper ici, c'est la retrouver là-bas.
     */
    filtre: String = "",
    onFiltre: (String) -> Unit = {},
    /** « Reprendre » : une arrivée **visée**, qui reçoit le focus (iOS #608). */
    onReprendre: (ReadingPosition) -> Unit = { onOuvrir(it.bookId, it.chapterId) },
    modifier: Modifier = Modifier,
) {
    val espace = ontSpacing
    val theme = LocalReadingTheme.current
    val deplies = remember { mutableStateMapOf<String, Boolean>() }

    Column(
        modifier = modifier.fillMaxWidth().verticalScroll(rememberScrollState()),
    ) {
        ONTPage {
            // Le nom de l'app, dans la langue de l'appareil — voir values/nom.xml.
            ONTLargeTitle(stringResource(R.string.app_name))

            OutlinedTextField(
                value = filtre,
                onValueChange = onFiltre,
                placeholder = { Text(stringResource(R.string.search)) },
                leadingIcon = { Icon(Icons.Filled.Search, contentDescription = null) },
                singleLine = true,
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                colors = TextFieldDefaults.colors(
                    focusedContainerColor = ONTColors.surface(theme),
                    unfocusedContainerColor = ONTColors.surface(theme),
                    focusedIndicatorColor = ONTColors.accent(theme),
                    unfocusedIndicatorColor = ONTColors.separator(theme),
                    cursorColor = ONTColors.accent(theme),
                    focusedLeadingIconColor = ONTColors.inkSoft(theme),
                    unfocusedLeadingIconColor = ONTColors.inkSoft(theme),
                ),
                modifier = Modifier
                    .zoneDeSaisie().fillMaxWidth().padding(bottom = espace.m),
            )

            // ## Le filtre : à plat, sans l'arbre des modes
            //
            // Par nom ONT, par nom français, ou par le nom reçu dans la langue
            // du pont — accents et casse ignorés (`SearchEngine.fold`).
            val requete = SearchEngine.foldQuery(filtre.trim())
            val nommage = LocalBookNaming.current
            if (requete.isNotEmpty()) {
                val livres = model.tousLesLivres().filter { livre ->
                    listOfNotNull(livre.title, livre.ontName(nommage), livre.french, Registre.bridge(livre.french))
                        .any { SearchEngine.fold(it).contains(requete) }
                }
                if (livres.isEmpty()) {
                    AucunResultat(filtre.trim())
                } else {
                    ONTGroup {
                        livres.forEachIndexed { i, livre ->
                            if (i > 0) ONTGroupDivider()
                            LigneDeLivre(livre, model.preferences.french, onOuvrir)
                        }
                    }
                }
                Spacer(Modifier.height(espace.xxl))
                return@ONTPage
            }

            position?.let {
                CarteReprendre(it, model.unitTitle(it.bookId, it.chapterId, it.chapterTitle), onReprendre)
            }

            for (corpus in model.corpora.sortedBy { it.order }) {
                Spacer(Modifier.height(espace.xl))
                val francaisEnTitre = Registre.frenchIsTitle(corpus.french, model.preferences.french)
                SectionCaption(
                    Registre.title(corpus.title, corpus.french, model.preferences.french),
                    teinte = ONTColors.brandInk(LocalReadingTheme.current),
                    nomHebreu = !francaisEnTitre,
                )
                // Le second nom, dans le registre choisi. Rien ne s'affiche
                // quand il n'y a rien à dire — une section dont la glose
                // redirait le pont n'en porte pas.
                Registre.subtitle(corpus.title, corpus.french, corpus.glose, model.preferences.french)?.let {
                    Text(
                        it,
                        style = if (francaisEnTitre) hebreu(RoleDHebreu.Legende) else TextStyle(fontSize = 12.sp),
                        color = ONTColors.inkSoft(LocalReadingTheme.current),
                        modifier = Modifier.padding(
                            start = espace.l,
                            end = espace.l,
                            bottom = espace.xs,
                        ),
                    )
                }
                ONTGroup {
                    corpus.modes.sortedBy { it.order }.forEachIndexed { i, mode ->
                        if (i > 0) ONTGroupDivider(retrait = false)
                        val cle = "${corpus.id}/${mode.id}"
                        SectionDeMode(
                            mode = mode,
                            francaisRecu = model.preferences.french,
                            deplie = deplies[cle] == true,
                            onBasculer = { deplies[cle] = deplies[cle] != true },
                            onOuvrir = onOuvrir,
                        )
                    }
                }
            }
            Spacer(Modifier.height(espace.xxl))
        }
    }
}

/**
 * Reprendre où l'on en était.
 *
 * En tête, avant l'arborescence : c'est ce que le lecteur veut neuf fois sur
 * dix en ouvrant l'app, et le lui faire chercher dans une liste de soixante-dix
 * entrées serait lui demander de refaire chaque jour le chemin qu'il connaît.
 */
@Composable
private fun CarteReprendre(position: ReadingPosition, unitTitle: String, onReprendre: (ReadingPosition) -> Unit) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(ONTRadius.block))
            .background(ONTColors.surface(theme))
            .clickable { onReprendre(position) }
            .padding(espace.l),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Text(stringResource(R.string.resume), color = ONTColors.ink(theme), fontSize = 16.sp)
            Text(
                ReferenceStyle.chapterVerse(unitTitle, position.verse.toString()),
                color = ONTColors.inkSoft(theme),
                fontSize = 13.sp,
            )
        }
        Icon(
            Icons.AutoMirrored.Filled.ArrowForward,
            contentDescription = null,
            tint = ONTColors.accent(theme),
        )
    }
}

/**
 * Un mode, replié par défaut.
 *
 * Le compteur « 1/6 » dit d'un coup d'œil ce qui est lisible — c'est
 * l'information qu'on cherche en ouvrant cet écran, et la seule qui justifie de
 * montrer des livres qu'on ne peut pas encore lire.
 */
@Composable
private fun SectionDeMode(
    mode: Mode,
    francaisRecu: Boolean,
    deplie: Boolean,
    onBasculer: () -> Unit,
    onOuvrir: (String, String?) -> Unit,
) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    val rediges = mode.books.count { !it.empty }

    Column {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clickable(onClick = onBasculer)
                .heightIn(min = 48.dp)
                .padding(horizontal = espace.l, vertical = espace.m),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(modifier = Modifier.weight(1f)) {
                val francaisEnTitre = Registre.frenchIsTitle(mode.french, francaisRecu)
                Text(
                    Registre.title(mode.title, mode.french, francaisRecu),
                    style = if (francaisEnTitre) {
                        TextStyle(
                            fontFamily = ONTFonts.names,
                            fontWeight = FontWeight.SemiBold,
                            fontSize = (18 * ONTFonts.NAMES_SCALE_FROM_DISPLAY).sp,
                        )
                    } else {
                        hebreu(RoleDHebreu.Titre)
                    },
                    color = ONTColors.ink(theme),
                )
                Registre.subtitle(mode.title, mode.french, mode.glose, francaisRecu)?.let {
                    Text(
                        it,
                        style = if (francaisEnTitre) hebreu(RoleDHebreu.Legende) else TextStyle(fontSize = 12.sp),
                        color = ONTColors.inkSoft(theme),
                    )
                }
            }
            Text(
                "$rediges/${mode.books.size}",
                fontSize = 14.sp,
                color = ONTColors.inkSoft(theme),
                modifier = Modifier.padding(end = espace.s),
            )
            Icon(
                if (deplie) Icons.Filled.ExpandLess else Icons.Filled.ExpandMore,
                contentDescription = stringResource(if (deplie) R.string.collapse else R.string.expand),
                tint = ONTColors.inkSoft(theme),
            )
        }

        AnimatedVisibility(visible = deplie) {
            Column {
                for (element in disposer(mode)) {
                    ONTGroupDivider()
                    when (element) {
                        is Element.Entete ->
                            EnteteDeConteneur(element.conteneur, francaisRecu)
                        is Element.Livre ->
                            LigneDeLivre(
                        livre = element.livre,
                        francaisRecu = francaisRecu,
                        onOuvrir = onOuvrir,
                    )
                    }
                }
            }
        }
    }
}

/**
 * Un livre.
 *
 * Le titre est le nom **hébreu translittéré** — c'est le vrai titre du livre
 * (§2.6), et c'est pourquoi il est en italique de la fonte de lecture. Le
 * français est dessous, plus petit : c'est un pont de navigation pour le
 * lecteur occidental, pas le nom de l'ouvrage.
 */
@Composable
private fun LigneDeLivre(
    livre: BookOutline,
    francaisRecu: Boolean,
    onOuvrir: (String, String?) -> Unit,
) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    val lisible = !livre.empty

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .then(if (lisible) Modifier.clickable { onOuvrir(livre.id, null) } else Modifier)
            .heightIn(min = 48.dp)
            .padding(start = espace.xl, end = espace.l, top = espace.s, bottom = espace.s),
    ) {
        // ## Le compte reste sur la ligne, à droite ; c'est le nom qui se replie
        //
        // Gloire, 16 décembre 2026 (iOS #710, issue #709) : sur iOS, un nom long
        // renvoyait le compte sous le titre. Ici le nom prend le reste de la
        // largeur (`weight`) et passe sur plusieurs lignes, le compte ne se
        // coupe jamais, et les trois s'alignent sur la première ligne du nom.
        Text(
            "%02d".format(livre.slot),
            fontSize = 11.sp,
            color = ONTColors.inkSoft(theme),
            textAlign = TextAlign.End,
            modifier = Modifier.alignByBaseline().padding(end = espace.m),
        )
        // Le nom sur deux lignes, selon le registre — un seul composant pour le
        // sommaire, la recherche et Récents (`ONTBookName`, iOS #608). Un
        // livre à venir s'efface, mais reste lisible : il dit l'architecture.
        ONTBookName(
            ont = livre.ontName(LocalBookNaming.current),
            french = livre.french,
            gloss = livre.glose,
            receivedFrench = francaisRecu,
            dimmed = !lisible,
            modifier = Modifier.weight(1f).alignByBaseline(),
        )
        Text(
            if (lisible) stringResource(R.string.verse_count, livre.verseCount) else stringResource(R.string.coming),
            fontSize = 12.sp,
            color = ONTColors.inkSoft(theme),
            maxLines = 1,
            softWrap = false,
            modifier = Modifier.alignByBaseline().padding(start = espace.m),
        )
    }
}

// --- Les conteneurs, et la fracture du Ḥurban ---


/** Ce que la liste d'un mode pose l'un après l'autre. */
private sealed interface Element {
    data class Entete(val conteneur: Conteneur) : Element
    data class Livre(val livre: BookOutline) : Element
}

/**
 * Intercale les en-têtes de conteneur dans la suite des livres.
 *
 * L'ordre vient des **livres**, jamais de la liste des conteneurs : c'est le
 * corpus qui décide où tombe une coupure. Un identifiant porté par un livre
 * sans déclaration est ignoré — une table des matières qui refuserait de se
 * rendre pour un ornement coûterait plus au lecteur qu'elle ne lui apporte.
 */
private fun disposer(mode: Mode): kotlin.collections.List<Element> {
    val sortie = mutableListOf<Element>()
    var courant: String? = null
    var premier = true
    for (livre in mode.books.sortedBy { it.slot }) {
        if (premier || livre.groupId != courant) {
            courant = livre.groupId
            premier = false
            val declare = courant?.let { id -> mode.groups.firstOrNull { it.id == id } }
            if (declare != null) sortie.add(Element.Entete(declare))
        }
        sortie.add(Element.Livre(livre))
    }
    return sortie
}

/**
 * L'en-tête d'un conteneur, et sa césure quand il en a une.
 *
 * **Deux poids, deux traitements.** Un conteneur qui regroupe reçoit un
 * intertitre discret ; celui qui fracture reçoit d'abord un filet appuyé et la
 * ligne qui dit ce que la fracture change pour lire.
 *
 * C'est le *Ḥurban*, et lui seul. `corpus-order.md` le nomme **pivot
 * herméneutique** : les lettres d'avant parlent du Temple au présent —
 * *Igeret HaIvrim* est « le dernier mot du Bayit vivant » ; trois numéros plus
 * loin, il n'existe plus.
 */
@Composable
private fun EnteteDeConteneur(conteneur: Conteneur, francaisRecu: Boolean) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(start = espace.xl, end = espace.l, top = espace.s, bottom = espace.s),
    ) {
        conteneur.rupture?.let { rupture ->
            // Le filet est en accentuation et non en or : l'or dit
            // l'intraduisible partout ailleurs, et une règle horizontale n'en
            // est pas un.
            Spacer(
                Modifier
                    .fillMaxWidth()
                    .height(2.dp)
                    .background(ONTColors.accentuation(theme).copy(alpha = 0.5f)),
            )
            Text(
                rupture,
                fontStyle = FontStyle.Italic,
                fontSize = 13.sp,
                color = ONTColors.inkSoft(theme),
                modifier = Modifier.padding(top = espace.xs, bottom = espace.s),
            )
        }
        val francaisEnTitre = Registre.frenchIsTitle(conteneur.french, francaisRecu)
        SectionCaption(
            Registre.title(conteneur.title, conteneur.french, francaisRecu),
            nomHebreu = !francaisEnTitre,
        )
        Registre.subtitle(conteneur.title, conteneur.french, conteneur.glose, francaisRecu)?.let {
            Text(
                it,
                style = if (francaisEnTitre) hebreu(RoleDHebreu.LegendeFine) else TextStyle(fontSize = 11.sp),
                color = ONTColors.inkSoft(theme),
            )
        }
    }
}

/**
 * « Aucun résultat » : le pendant de `ContentUnavailableView.search` d'iOS,
 * avec les mots d'Apple (voir `interface-strings.json`).
 */
@Composable
private fun AucunResultat(requete: String) {
    val theme = LocalReadingTheme.current
    Column(
        modifier = Modifier.fillMaxWidth().padding(vertical = 48.dp, horizontal = 24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Icon(
            Icons.Filled.Search,
            contentDescription = null,
            tint = ONTColors.inkSoft(theme),
            modifier = Modifier.size(44.dp),
        )
        Spacer(Modifier.height(12.dp))
        Text(
            stringResource(R.string.no_results_for, requete),
            color = ONTColors.ink(theme),
            fontSize = 20.sp,
            fontWeight = FontWeight.SemiBold,
            textAlign = TextAlign.Center,
        )
        Spacer(Modifier.height(6.dp))
        Text(
            stringResource(R.string.no_results_hint),
            color = ONTColors.inkSoft(theme),
            fontSize = 15.sp,
            textAlign = TextAlign.Center,
        )
    }
}

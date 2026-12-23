package com.labibleont.ont.features.reading

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.MenuBook
import androidx.compose.material.icons.automirrored.filled.Notes
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.metrics.ONTRadius
import com.labibleont.ont.designsystem.metrics.ontSpacing
import com.labibleont.ont.designsystem.surfaces.ONTGroup
import com.labibleont.ont.designsystem.surfaces.ONTGroupDivider
import com.labibleont.ont.designsystem.surfaces.ONTPage
import com.labibleont.ont.designsystem.surfaces.SectionCaption
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.ONTFonts
import com.labibleont.ont.designsystem.typography.RoleDHebreu
import com.labibleont.ont.designsystem.typography.hebreu
import com.labibleont.ont.features.R
import com.labibleont.ont.features.text.LocalBookNaming
import com.labibleont.ont.features.text.rememberUnitWords
import com.labibleont.ont.features.text.zoneDeSaisie
import com.labibleont.ont.kit.corpus.BookNaming
import com.labibleont.ont.kit.corpus.BookOutline
import com.labibleont.ont.kit.corpus.ChapterStub
import com.labibleont.ont.kit.corpus.LibelleDUnite
import com.labibleont.ont.kit.corpus.Registre
import com.labibleont.ont.kit.corpus.Status
import com.labibleont.ont.kit.corpus.ontName
import com.labibleont.ont.kit.reader.ReadingFont
import com.labibleont.ont.kit.search.SearchEngine

/**
 * Le sélecteur de renvoi — livre, unité, verset.
 *
 * ## Ce qu'il remplace
 *
 * Le geste de YouVersion et de Bible Strong : une pastille qui dit où l'on est,
 * et qu'on touche pour aller ailleurs. Sans lui, aller de *Bereshit* 1 à
 * *Bereshit* 18 demandait quatre gestes — revenir au sommaire, replier le
 * livre, le déplier, viser. C'est exactement le manque signalé : toucher un
 * livre ouvrait la première unité et il n'y avait pas d'autre chemin.
 *
 * ## Trois étapes, dont on sort à la deuxième
 *
 * Livres, unités, versets. Neuf fois sur dix on s'arrête à l'unité, alors
 * chaque étape porte sa sortie courte en tête — « Introduction », « Toute
 * l'unité » — plutôt que de forcer à traverser la troisième.
 *
 * ## Il lit l'esquisse, pas le livre
 *
 * `books/bereshit.json` fait 750 Ko d'arbre d'inline. L'esquisse porte déjà le
 * numéro, le titre, le statut et le nombre de versets de chaque unité : tout ce
 * qu'une grille de numéros demande. Ouvrir le livre pour la dessiner serait
 * payer très cher un renseignement qu'on a.
 */
@Composable
public fun ReferencePicker(
    model: ReadingModel,
    /** L'unité ouverte — le sélecteur s'ouvre là, pas en haut de la liste. */
    livreCourant: String?,
    uniteCourante: String?,
    /**
     * Un livre imposé à l'ouverture, distinct de celui qu'on lit.
     *
     * C'est par là que passe l'onglet Bible : y toucher un livre doit montrer
     * **ses** unités, pas celles du chapitre ouvert ailleurs — et surtout pas
     * sauter directement à la première, ce qu'il faisait.
     */
    livreImpose: String? = null,
    onAller: (bookId: String, chapterId: String, verse: Int?) -> Unit,
    modifier: Modifier = Modifier,
) {
    // Un chemin, pas des onglets : on avance et on revient. La pile est tenue
    // ici plutôt que par la navigation de l'app, parce qu'elle ne sort pas de
    // ce sélecteur — l'app n'a pas à connaître ses étapes.
    var etape: Etape by remember(livreCourant, livreImpose) {
        mutableStateOf(
            when {
                // Un livre imposé l'emporte : il vient d'un geste explicite.
                livreImpose != null -> Etape.Unites(livreImpose)
                // Sinon on ouvre sur le livre courant : le lecteur cherche
                // presque toujours à côté de là où il est.
                livreCourant != null -> Etape.Unites(livreCourant)
                else -> Etape.Livres
            },
        )
    }

    when (val e = etape) {
        Etape.Livres -> EtapeDesLivres(
            model = model,
            livreCourant = livreCourant,
            onChoisir = { etape = Etape.Unites(it) },
            modifier = modifier,
        )

        is Etape.Unites -> EtapeDesUnites(
            livre = model.esquisse(e.livre),
            francaisRecu = model.preferences.french,
            uniteCourante = uniteCourante,
            onRetour = { etape = Etape.Livres },
            onUnite = { unite -> etape = Etape.Versets(e.livre, unite) },
            onIntroduction = { intro -> onAller(e.livre, intro, null) },
            modifier = modifier,
        )

        is Etape.Versets -> EtapeDesVersets(
            unite = model.esquisse(e.livre)?.chapters?.firstOrNull { it.id == e.unite },
            francaisRecu = model.preferences.french,
            onRetour = { etape = Etape.Unites(e.livre) },
            onToutLUnite = { onAller(e.livre, e.unite, null) },
            onVerset = { n -> onAller(e.livre, e.unite, n) },
            modifier = modifier,
        )
    }
}

private sealed interface Etape {
    data object Livres : Etape
    data class Unites(val livre: String) : Etape
    data class Versets(val livre: String, val unite: String) : Etape
}

// ── 1. Les livres ───────────────────────────────────────────────────────

@Composable
private fun EtapeDesLivres(
    model: ReadingModel,
    livreCourant: String?,
    onChoisir: (String) -> Unit,
    modifier: Modifier,
) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    // Le filtre survit à la rotation : le lecteur qui a tapé « berei » pour
    // trouver son livre ne doit pas le retaper parce qu'il a tourné l'écran.
    var recherche by rememberSaveable { mutableStateOf("") }

    Column(modifier = modifier.fillMaxWidth().verticalScroll(rememberScrollState())) {
        ONTPage {
            OutlinedTextField(
                value = recherche,
                onValueChange = { recherche = it },
                placeholder = { Text(stringResource(R.string.find_book)) },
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
                    .zoneDeSaisie().fillMaxWidth().padding(vertical = espace.s),
            )

            val nommage = LocalBookNaming.current
            for (corpus in model.corpora.sortedBy { it.order }) {
                val livres = corpus.modes.sortedBy { it.order }
                    .flatMap { it.books }
                    .filter { correspond(it, recherche, nommage) }
                if (livres.isEmpty()) continue

                Spacer(Modifier.height(espace.m))
                SectionCaption(
                    Registre.title(corpus.title, corpus.french, model.preferences.french),
                    teinte = ONTColors.brandInk(theme),
                    nomHebreu = !Registre.frenchIsTitle(corpus.french, model.preferences.french),
                )
                ONTGroup {
                    livres.forEachIndexed { i, livre ->
                        if (i > 0) ONTGroupDivider()
                        LigneDuSelecteur(
                            livre = livre,
                            courant = livre.id == livreCourant,
                            francaisRecu = model.preferences.french,
                            onChoisir = { onChoisir(livre.id) },
                        )
                    }
                }
            }
            Spacer(Modifier.height(espace.xxl))
        }
    }
}

/**
 * Replie une chaîne pour la comparaison : sans accents, sans casse.
 *
 * On emploie le `fold` du moteur de recherche plutôt qu'un `lowercase` : c'est
 * le même pliage que celui du pipeline, donc chercher « berechit » trouve
 * *Bereshit* et « genese » trouve *Genèse* — ce qu'un lecteur tape vraiment.
 */
private fun correspond(livre: BookOutline, recherche: String, nommage: BookNaming): Boolean {
    val cherche = SearchEngine.foldQuery(recherche.trim())
    if (cherche.isEmpty()) return true
    return SearchEngine.fold(livre.title).contains(cherche) ||
        // Le nom affiché aussi : « 2 Qorintiyim » se retrouve en tapant « 2 qor » (iOS #674).
        SearchEngine.fold(livre.ontName(nommage)).contains(cherche) ||
        // **Les deux registres**, pas seulement celui qu'on affiche.
        //
        // Un lecteur en glose doit retrouver le livre en tapant « actes », et
        // un lecteur en français reçu en tapant « gevurot ». Chercher dans le
        // seul registre affiché rendrait introuvable ce que l'autre nomme.
        SearchEngine.fold(Registre.cherchable(livre)).contains(cherche)
}

@Composable
private fun LigneDuSelecteur(
    livre: BookOutline,
    courant: Boolean,
    francaisRecu: Boolean,
    onChoisir: () -> Unit,
) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    // Un slot vide reste **visible mais éteint** : le corpus est un chantier, et
    // masquer les vides donnerait une fausse idée de sa forme.
    val lisible = !livre.empty

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .then(if (lisible) Modifier.clickable(onClick = onChoisir) else Modifier)
            .heightIn(min = 48.dp)
            .padding(horizontal = espace.l, vertical = espace.s),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            "%02d".format(livre.slot),
            fontSize = 11.sp,
            color = ONTColors.inkSoft(theme),
            modifier = Modifier.padding(end = espace.m),
        )
        Column(modifier = Modifier.weight(1f)) {
            val francaisEnTitre = Registre.frenchIsTitle(livre.french, francaisRecu)
            Text(
                Registre.title(livre.ontName(LocalBookNaming.current), livre.french, francaisRecu),
                // L'hébreu n'a qu'une coupe : le livre courant s'y dit par la couleur seule.
                style = if (francaisEnTitre) {
                    TextStyle(
                        fontFamily = ONTFonts.family(ReadingFont.LITERATA),
                        fontSize = 17.sp,
                        fontWeight = if (courant) FontWeight.SemiBold else FontWeight.Normal,
                    )
                } else {
                    hebreu(RoleDHebreu.Ligne)
                },
                color = when {
                    courant -> ONTColors.accent(theme)
                    lisible -> ONTColors.ink(theme)
                    else -> ONTColors.inkSoft(theme)
                },
            )
            // Le sélecteur n'appliquait le registre **nulle part** : il rendait
            // le français en dur, quel que soit le réglage. Le même défaut
            // qu'iOS a trouvé chez lui — une règle de trois lignes recopiée
            // dans les vues est une règle qu'un écran finit par ne pas
            // appliquer.
            Registre.subtitle(livre.ontName(LocalBookNaming.current), livre.french, livre.glose, francaisRecu)?.let {
                Text(
                    it,
                    style = if (francaisEnTitre) hebreu(RoleDHebreu.Legende).copy(fontSize = 13.sp) else TextStyle(fontSize = 13.sp),
                    color = ONTColors.inkSoft(theme),
                )
            }
        }
        if (!lisible) {
            Text(stringResource(R.string.coming), fontSize = 12.sp, color = ONTColors.inkSoft(theme))
        }
    }
}

// ── 2. Les unités ───────────────────────────────────────────────────────

@Composable
private fun EtapeDesUnites(
    livre: BookOutline?,
    francaisRecu: Boolean,
    uniteCourante: String?,
    onRetour: () -> Unit,
    onUnite: (String) -> Unit,
    onIntroduction: (String) -> Unit,
    modifier: Modifier,
) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing

    Column(modifier = modifier.fillMaxWidth()) {
        FilDAriane(
            livre?.let { Registre.title(it.ontName(LocalBookNaming.current), it.french, francaisRecu) } ?: "",
            enHebreu = livre != null && !Registre.frenchIsTitle(livre.french, francaisRecu),
            onRetour = onRetour,
        )

        if (livre == null || livre.empty) {
            Indisponible(stringResource(R.string.book_not_written))
            return@Column
        }

        livre.intro?.let { intro ->
            // **Le nom du livre, en petites capitales**, et non « Introduction »
            // ni le titre brut du fichier (« CHANOKH », en capitales et dans
            // l'ancienne graphie) : « Ḥanokh », l'initiale capitale.
            // Gloire, 16 décembre 2026 (iOS #725).
            val enHebreu = !Registre.frenchIsTitle(livre.french, francaisRecu)
            val nom = Registre.title(livre.ontName(LocalBookNaming.current), livre.french, francaisRecu)
            SortieCourte(
                intitule = nom,
                icone = Icons.AutoMirrored.Filled.MenuBook,
                onClick = { onIntroduction(intro.id) },
                style = (if (enHebreu) hebreu(RoleDHebreu.Ligne) else TextStyle(fontFamily = ONTFonts.display, fontSize = 17.sp))
                    .copy(fontFeatureSettings = "smcp"),
                // TalkBack dit encore ce que la ligne ouvre.
                description = "${stringResource(R.string.introduction)}, $nom",
                modifier = Modifier.padding(horizontal = espace.l),
            )
            Spacer(Modifier.height(espace.m))
        }

        LazyVerticalGrid(
            columns = GridCells.Adaptive(minSize = 64.dp),
            horizontalArrangement = Arrangement.spacedBy(espace.s),
            verticalArrangement = Arrangement.spacedBy(espace.s),
            contentPadding = androidx.compose.foundation.layout.PaddingValues(espace.l),
        ) {
            items(livre.chapters, key = { it.id }) { unite ->
                Case(
                    unite = unite,
                    courant = unite.id == uniteCourante,
                    onClick = { onUnite(unite.id) },
                )
            }
        }
    }
}

/**
 * Une case de la grille.
 *
 * Le numéro, et rien d'autre — le titre d'une unité ONT est une phrase, elle ne
 * tient pas dans une case. Un brouillon porte un point : c'est l'état du §12,
 * et le lecteur doit savoir avant d'ouvrir que ce texte n'est pas encore
 * verrouillé.
 */
@Composable
private fun Case(unite: ChapterStub, courant: Boolean, onClick: () -> Unit) {
    val theme = LocalReadingTheme.current

    Box(
        modifier = Modifier
            .size(64.dp)
            .clip(RoundedCornerShape(ONTRadius.highlight * 2))
            .background(
                if (courant) ONTColors.accent(theme).copy(alpha = 0.25f)
                else ONTColors.surface(theme),
            )
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            "${unite.n}",
            fontFamily = ONTFonts.display,
            fontSize = 19.sp,
            color = if (courant) ONTColors.accent(theme) else ONTColors.ink(theme),
            textAlign = TextAlign.Center,
        )
        // La question plutôt que `== Status.BROUILLON` : la comparaison rendait
        // `false` pour tout statut neuf, et l'unité perdait son point.
        if (unite.status.porteUnAvertissement) {
            Box(
                modifier = Modifier
                    .align(Alignment.TopEnd)
                    .padding(6.dp)
                    .size(6.dp)
                    .clip(RoundedCornerShape(ONTRadius.pill))
                    .background(ONTColors.accentuation(theme)),
            )
        }
    }
}

// ── 3. Les versets ──────────────────────────────────────────────────────

@Composable
private fun EtapeDesVersets(
    unite: ChapterStub?,
    francaisRecu: Boolean,
    onRetour: () -> Unit,
    onToutLUnite: () -> Unit,
    onVerset: (Int) -> Unit,
    modifier: Modifier,
) {
    val espace = ontSpacing

    Column(modifier = modifier.fillMaxWidth()) {
        // Le libellé, pas le titre : « Chapitre 2 » ou « Parashah 2 » selon le
        // registre. Le titre du corpus ne dit qu'un seul des deux — il porte le
        // nom ONT, « Bereshit 2 », qui restait affiché même français reçu
        // allumé.
        // « Parashah 2 » est de l'hébreu ; « Chapitre 2 » non.
        FilDAriane(
            unite?.label(francaisRecu, rememberUnitWords()) ?: "",
            enHebreu = unite != null && unite.n > 0 && !francaisRecu,
            onRetour = onRetour,
        )

        // La sortie courte, en premier : neuf fois sur dix on veut l'unité, pas
        // un verset précis.
        SortieCourte(
            // « Tout le chapitre » / « Toute la parashah ». « Toute l'unité »
            // était un troisième mot, qui n'appartenait à aucun des deux
            // registres et ne renvoyait donc le lecteur à rien de ce qu'il
            // avait choisi.
            intitule = LibelleDUnite.toutLe(francaisRecu, rememberUnitWords()),
            icone = Icons.AutoMirrored.Filled.Notes,
            onClick = onToutLUnite,
            modifier = Modifier.padding(horizontal = espace.l),
        )

        if (unite == null || unite.verseCount == 0) {
            Indisponible(stringResource(R.string.unit_without_verses))
            return@Column
        }

        Spacer(Modifier.height(espace.m))
        LazyVerticalGrid(
            columns = GridCells.Adaptive(minSize = 56.dp),
            horizontalArrangement = Arrangement.spacedBy(espace.s),
            verticalArrangement = Arrangement.spacedBy(espace.s),
            contentPadding = androidx.compose.foundation.layout.PaddingValues(espace.l),
        ) {
            items((1..unite.verseCount).toList()) { n ->
                CaseDeVerset(n = n, onClick = { onVerset(n) })
            }
        }
    }
}

@Composable
private fun CaseDeVerset(n: Int, onClick: () -> Unit) {
    val theme = LocalReadingTheme.current
    Box(
        modifier = Modifier
            .size(56.dp)
            .clip(RoundedCornerShape(ONTRadius.highlight * 2))
            .background(ONTColors.surface(theme))
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Text("$n", fontSize = 16.sp, color = ONTColors.ink(theme))
    }
}

// ── Le commun ───────────────────────────────────────────────────────────

/**
 * Le fil d'Ariane d'une étape.
 *
 * Il porte le retour **dans** le sélecteur, distinct du retour système qui,
 * lui, ferme le sélecteur entier. Les deux existent parce qu'ils ne font pas la
 * même chose : revenir d'une étape n'est pas renoncer à changer de passage.
 */
@Composable
private fun FilDAriane(titre: String, enHebreu: Boolean, onRetour: () -> Unit) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onRetour)
            .padding(horizontal = espace.l, vertical = espace.m),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(
            Icons.AutoMirrored.Filled.ArrowBack,
            contentDescription = stringResource(R.string.previous_step),
            tint = ONTColors.brandInk(theme),
            modifier = Modifier.padding(end = espace.s),
        )
        Text(
            titre,
            style = if (enHebreu) hebreu(RoleDHebreu.Rappel) else TextStyle(fontFamily = ONTFonts.display, fontSize = 18.sp),
            color = ONTColors.inkStrong(theme),
        )
    }
}

@Composable
private fun SortieCourte(
    intitule: String,
    icone: androidx.compose.ui.graphics.vector.ImageVector,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    style: TextStyle = TextStyle(fontSize = 15.sp),
    description: String? = null,
) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(ONTRadius.card))
            .background(ONTColors.accent(theme).copy(alpha = 0.10f))
            .clickable(onClick = onClick)
            .then(if (description != null) Modifier.clearAndSetSemantics { contentDescription = description; role = Role.Button } else Modifier)
            .padding(espace.m),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(
            icone,
            contentDescription = null,
            tint = ONTColors.accent(theme),
            modifier = Modifier.padding(end = espace.s),
        )
        Text(intitule, color = ONTColors.accent(theme), style = style)
    }
}

@Composable
private fun Indisponible(message: String) {
    val theme = LocalReadingTheme.current
    Text(
        message,
        color = ONTColors.inkSoft(theme),
        modifier = Modifier.fillMaxWidth().padding(ontSpacing.xl),
        textAlign = TextAlign.Center,
    )
}

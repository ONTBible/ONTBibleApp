package com.labibleont.ont.features.reading

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.OpenInFull
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.components.ONTConnectedChoice
import com.labibleont.ont.designsystem.metrics.ONTRadius
import com.labibleont.ont.designsystem.metrics.ontSpacing
import com.labibleont.ont.designsystem.text.BlocDeFiche
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.ONTFonts
import com.labibleont.ont.designsystem.typography.ONTTypography
import com.labibleont.ont.designsystem.typography.RoleDHebreu
import com.labibleont.ont.designsystem.typography.hebreu
import com.labibleont.ont.designsystem.typography.tailleHebraique
import com.labibleont.ont.features.R
import com.labibleont.ont.features.lexicon.inAppLanguage
import com.labibleont.ont.kit.corpus.Block
import com.labibleont.ont.kit.corpus.CibleDuNiveauTrois
import com.labibleont.ont.kit.ports.SourcesRepository
import com.labibleont.ont.kit.reader.ReadingPreferences
import com.labibleont.ont.kit.reader.horsCorpus
import com.labibleont.ont.kit.sources.SourceLanguage
import com.labibleont.ont.kit.sources.SourceVerse
import com.labibleont.ont.kit.sources.SourceWord
import com.labibleont.ont.kit.sources.VersePosition
import com.labibleont.ont.kit.sources.Witness
import kotlin.math.abs
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * Ce qu'une fiche ONT donne à lire sans quitter le verset (iOS `FicheAffichee`).
 *
 * La feuille ne sait pas d'où viennent les fiches : le lexique et les Shemot ont
 * leurs dépôts, et c'est la composition qui pose la fonction qui les interroge
 * (iOS `ontFicheDunMot`).
 */
public data class WordEntry(
    /** La translittération — « baraʾ », « ʾelohim ». */
    val title: String,
    val hebrew: String?,
    val definition: List<Block>,
)

/**
 * **Le verset d'origine, mot à mot** — la feuille que l'appui long sur un verset
 * ouvre (iOS `FeuilleDuVersetSource`).
 *
 * ## Ce que l'auteur a demandé
 *
 * « Au long press tu ouvres une sheet : en haut le texte, en bas sa
 * signification, et chaque mot cliquable. Possible de switcher de verset en
 * swipant le verset à droite comme à gauche, et aussi de switcher de mot en
 * swipant les définitions. »
 *
 * Deux axes de glissement, donc : le haut change **de verset**, le bas change
 * **de mot**.
 *
 * ## Ce qui est tranché, et repris d'iOS
 *
 * - **En haut, l'hébreu — pas le français.** Aucun alignement mot à mot entre la
 *   traduction et sa source n'existe ; l'inventer serait deviner.
 * - **Tout mot se choisit, même sans fiche** : 92 % n'en ont pas encore, et un
 *   mot qui dit « je n'ai pas encore de fiche » enseigne l'état du lexique là où
 *   un mot inerte se lirait comme une panne.
 * - **La position, jamais le numéro** : la feuille s'ouvre au rang du verset
 *   dans son unité ([VersePosition]).
 *
 * ## Ce qui diffère d'iOS, et pourquoi
 *
 * iOS agrandit la carte du mot sur place. Ici, la carte porte déjà la
 * définition, et l'agrandir **ouvre la fiche complète** — la même feuille que le
 * toucher d'un intraduisible ou d'un Shem en lecture, avec ses repères et ses
 * passages. Une seule fiche par lemme sur Android, plutôt qu'une seconde forme
 * à tenir d'accord.
 *
 * Le texte n'est jamais réduit pour tenir : il suit la taille du système, et la
 * zone défile.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
public fun SourceVerseSheet(
    /** Le titre ONT de l'unité. */
    unitTitle: String,
    position: VersePosition,
    sources: SourcesRepository,
    reglages: ReadingPreferences,
    /** La fiche d'une cible, ou `null` si le lexique ne la porte pas. Appelée hors du fil principal. */
    entryOf: (CibleDuNiveauTrois) -> WordEntry?,
    /** Ouvre la fiche complète — la feuille d'un intraduisible ou d'un Shem. */
    onOpenEntry: (CibleDuNiveauTrois) -> Unit,
    modifier: Modifier = Modifier,
) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    // Une fiche est hors corpus : gloses et hébreu toujours visibles (iOS #751).
    val preferences = reglages.horsCorpus()

    // Le texte d'un témoin pèse 476 Ko : il se lit hors du fil principal, à la
    // première ouverture, puis le dépôt le garde.
    val chargement by produceState<SheetContent>(SheetContent.Loading, position.book, position.unit) {
        value = withContext(Dispatchers.IO) { SheetContent.load(sources, position) }
    }
    val titreDuPanneau = stringResource(R.string.source_verse)

    Column(
        modifier = modifier
            .fillMaxWidth()
            .fillMaxHeight()
            .semantics { paneTitle = titreDuPanneau },
    ) {
        when (val c = chargement) {
            SheetContent.Loading -> {
                Header(unitTitle, witnesses = emptyList(), chosen = null, onChoose = {})
                CircularProgressIndicator(
                    color = ONTColors.inkSoft(theme),
                    modifier = Modifier.align(Alignment.CenterHorizontally).padding(espace.l),
                )
            }

            is SheetContent.Loaded -> {
                var temoin by rememberSaveable(position) { mutableIntStateOf(c.initial) }
                val choisi = c.witnesses.getOrNull(temoin)
                Header(unitTitle, c.witnesses, choisi, onChoose = { temoin = c.witnesses.indexOf(it) })
                HorizontalDivider(color = ONTColors.separator(theme))
                Verses(
                    verses = c.verses.getOrNull(temoin).orEmpty(),
                    witnessKey = choisi?.key,
                    script = SourceScript.of(choisi?.language),
                    transmission = c.transmission,
                    witnessName = choisi?.name?.let(::shortWitnessName)?.takeIf { it.isNotBlank() },
                    initialRank = position.position,
                    preferences = preferences,
                    entryOf = entryOf,
                    onOpenEntry = onOpenEntry,
                )
            }
        }
    }
}

/** Ce que la feuille a lu du dépôt. */
private sealed interface SheetContent {
    data object Loading : SheetContent

    data class Loaded(
        val witnesses: List<Witness>,
        /** Les versets de l'unité chez chaque témoin, dans le même ordre. */
        val verses: List<List<SourceVerse>>,
        /** Le témoin qui répond au verset ouvert. */
        val initial: Int,
        /** Ce que le vault dit de la transmission du livre, mot pour mot, avec ou sans témoin. */
        val transmission: String? = null,
    ) : SheetContent

    companion object {
        fun load(sources: SourcesRepository, position: VersePosition): Loaded {
            val duLivre = sources.sources(position.book)
            val offered = offeredWitnesses(
                duLivre.availableWitnesses.map { it to sources.unit(position.book, it.key, position.unit)?.verses.orEmpty() },
            )
            return Loaded(
                witnesses = offered.map { it.first },
                verses = offered.map { it.second },
                initial = initialWitness(offered.map { it.second }, position.position),
                transmission = duLivre.transmissionNote?.explanation,
            )
        }
    }
}

@Composable
private fun Header(unitTitle: String, witnesses: List<Witness>, chosen: Witness?, onChoose: (Witness) -> Unit) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    Column(
        verticalArrangement = Arrangement.spacedBy(espace.xs),
        modifier = Modifier.fillMaxWidth().padding(horizontal = espace.page, vertical = espace.m),
    ) {
        // Le titre de l'unité est son nom ONT : Literata italique.
        Text(
            unitTitle,
            style = hebreu(RoleDHebreu.Ecran(22f)),
            color = ONTColors.ink(theme),
            modifier = Modifier.semantics { heading() },
        )
        // **Le sélecteur ne paraît qu'à partir de deux témoins.** Un choix unique
        // occupe la hauteur d'une décision pour n'en présenter aucune.
        // Des boutons connectés, et non une rangée de pastilles : une rangée ne
        // passe pas à la ligne. Vu sur l'émulateur à 2,0 : dès deux témoins, le
        // second sortait de l'écran et la feuille restait vide sous le premier.
        // Le groupe passe en colonne quand ils ne tiennent plus.
        if (witnesses.size > 1) {
            ONTConnectedChoice(
                options = witnesses,
                selected = chosen ?: witnesses.first(),
                onSelect = onChoose,
                label = { shortWitnessName(it.name) },
            )
        } else if (chosen != null) {
            Text(shortWitnessName(chosen.name), fontSize = 13.sp, color = ONTColors.inkSoft(theme))
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun androidx.compose.foundation.layout.ColumnScope.Verses(
    verses: List<SourceVerse>,
    witnessKey: String?,
    script: SourceScript,
    transmission: String?,
    witnessName: String?,
    initialRank: Int,
    preferences: ReadingPreferences,
    entryOf: (CibleDuNiveauTrois) -> WordEntry?,
    onOpenEntry: (CibleDuNiveauTrois) -> Unit,
) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    var rang by rememberSaveable { mutableIntStateOf(initialRank) }
    // Le mot sous les yeux est celui de l'autre témoin : on repart du premier.
    var mot by rememberSaveable(witnessKey) { mutableIntStateOf(0) }
    val verset = verses.getOrNull(rang)

    if (verset == null) {
        Unavailable()
        return
    }

    val changerDeVerset = { pas: Int ->
        val vise = stepVerse(rang, pas, verses.size)
        if (vise != rang) {
            rang = vise
            mot = 0
        }
    }
    val seuil = with(LocalDensity.current) { 24.dp.toPx() }

    Column(
        verticalArrangement = Arrangement.spacedBy(espace.s),
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = espace.page)
            .padding(top = espace.m, bottom = espace.s)
            // **Le glissement horizontal change de verset**, sur toute la zone
            // et non sur les lettres : viser un mot pour feuilleter serait un
            // jeu d'adresse. Vers la droite, le verset précédent — comme iOS.
            .pointerInput(verses.size) {
                var cumul = 0f
                detectHorizontalDragGestures(
                    onDragStart = { cumul = 0f },
                    onDragEnd = { if (abs(cumul) > seuil) changerDeVerset(if (cumul > 0) -1 else +1) },
                    onHorizontalDrag = { change, delta ->
                        cumul += delta
                        change.consume()
                    },
                )
            },
    ) {
        // **La phrase du vault reste au-dessus du texte qu'elle nuance**, sur
        // chaque verset (iOS #1008) : un témoin tardif montré seul passerait
        // pour la source.
        if (transmission != null) {
            Text(transmission, fontSize = 13.sp, color = ONTColors.inkSoft(theme))
        }
        Text(
            stringResource(R.string.source_verse_number, verset.number),
            fontSize = 12.sp,
            color = ONTColors.inkSoft(theme),
        )
        // Un chapitre entier en face d'un verset se dit : sans cette ligne, il
        // passerait pour le grec exact du verset.
        verset.block?.let { bloc ->
            val label = verset.blockLabel
            Text(
                when {
                    label != null -> namedBlock(label, witnessName)
                    witnessName == null -> stringResource(R.string.source_block_chapter, bloc)
                    else -> stringResource(R.string.source_block_chapter_of_witness, bloc, witnessName)
                },
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
                color = ONTColors.ink(theme),
            )
        }
        // **Le verset prend ce qu'il lui faut, et la fiche prend le reste** —
        // jusqu'à 240 dp, au-delà il défile (iOS, même plafond).
        Box(Modifier.fillMaxWidth().heightIn(max = 240.dp).verticalScroll(rememberScrollState())) {
            // La direction est celle de la langue du témoin : l'hébreu et le
            // syriaque courent vers la gauche, le grec, le latin et le guèze
            // vers la droite. Le premier mot est du côté où la langue commence.
            CompositionLocalProvider(LocalLayoutDirection provides script.direction) {
                if (verset.hasNoCounterpart) {
                    // Le rang est tenu, le texte est vide : on le dit, plutôt
                    // que de laisser un blanc qui se lirait comme une panne.
                    Text(
                        stringResource(R.string.source_verse_without_counterpart),
                        fontSize = 13.sp,
                        color = ONTColors.inkSoft(theme),
                        modifier = Modifier.fillMaxWidth().padding(vertical = espace.l),
                    )
                } else if (verset.words.isEmpty()) {
                    // Un témoin qui n'étiquette pas : le verset entier, sans rien à toucher.
                    Text(
                        verset.text,
                        fontFamily = script.family(preferences),
                        fontSize = script.size(preferences, 26f).sp,
                        color = ONTColors.ink(theme),
                        modifier = Modifier.fillMaxWidth().padding(vertical = espace.l),
                    )
                } else {
                    FlowRow(
                        horizontalArrangement = Arrangement.spacedBy(espace.xs),
                        verticalArrangement = Arrangement.spacedBy(espace.s),
                        modifier = Modifier.fillMaxWidth().padding(vertical = espace.l),
                    ) {
                        for (w in verset.words) {
                            WordChip(w, chosen = w.rank == mot, script = script, preferences = preferences, onClick = { mot = w.rank })
                        }
                    }
                }
            }
        }
        Pagination(
            canGoBack = rang > 0,
            canGoForward = rang + 1 < verses.size,
            onBack = { changerDeVerset(-1) },
            onForward = { changerDeVerset(+1) },
        )
    }
    HorizontalDivider(color = ONTColors.separator(theme))

    if (verset.words.isNotEmpty()) {
        // Un pager par verset : changer de verset repart du premier mot.
        key(verset.rank) {
            val pages = rememberPagerState(initialPage = mot.coerceIn(0, verset.words.size - 1)) { verset.words.size }
            // Le mot choisi en haut amène sa carte ; la carte glissée en bas
            // choisit son mot. Les deux sens, et un seul état : `mot`.
            LaunchedEffect(mot) {
                if (pages.currentPage != mot && mot in verset.words.indices) pages.animateScrollToPage(mot)
            }
            LaunchedEffect(pages) {
                snapshotFlow { pages.settledPage }.collect { mot = it }
            }
            HorizontalPager(
                state = pages,
                pageSpacing = espace.m,
                contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = espace.page),
                modifier = Modifier.fillMaxWidth().weight(1f).padding(vertical = espace.m),
            ) { page ->
                WordCard(
                    script = script,
                    word = verset.words[page],
                    preferences = preferences,
                    entryOf = entryOf,
                    onOpenEntry = onOpenEntry,
                )
            }
        }
    }
}

@Composable
private fun Unavailable() {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(espace.s),
        modifier = Modifier.fillMaxWidth().padding(espace.page),
    ) {
        Text(
            stringResource(R.string.no_source_text),
            fontSize = 17.sp,
            color = ONTColors.inkStrong(theme),
        )
        Text(
            stringResource(R.string.witness_not_covering),
            fontSize = 13.sp,
            color = ONTColors.inkSoft(theme),
        )
    }
}

/** Un mot du verset : la forme, et sa translittération quand le vault l'a écrite. */
@Composable
private fun WordChip(word: SourceWord, chosen: Boolean, script: SourceScript, preferences: ReadingPreferences, onClick: () -> Unit) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    // Choisi : l'encre du fond sur l'or, comme la pastille d'iOS. Sinon, l'or
    // dit qu'une fiche existe, l'encre qu'il n'y en a pas encore.
    val encre = when {
        chosen -> ONTColors.background(theme)
        word.target != null -> ONTColors.accent(theme)
        else -> ONTColors.ink(theme)
    }
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier
            .clip(RoundedCornerShape(ONTRadius.highlight))
            .background(if (chosen) ONTColors.accent(theme) else androidx.compose.ui.graphics.Color.Transparent)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics {
                selected = chosen
                contentDescription = word.text
            }
            .padding(horizontal = espace.xs, vertical = 2.dp),
    ) {
        Text(
            word.text,
            fontFamily = script.family(preferences),
            fontSize = script.size(preferences, 28f).sp,
            color = encre,
        )
        word.transliteration?.let {
            // Les translittérations sont en Literata, partout.
            Text(it, style = hebreu(RoleDHebreu.Legende), color = encre.copy(alpha = 0.75f))
        }
    }
}

/**
 * La carte d'un mot : la forme, ce que l'ONT en dit, ou l'aveu qu'elle n'en
 * dit encore rien. Toucher la carte — ou son bouton — ouvre la fiche complète.
 */
@Composable
private fun WordCard(
    script: SourceScript,
    word: SourceWord,
    preferences: ReadingPreferences,
    entryOf: (CibleDuNiveauTrois) -> WordEntry?,
    onOpenEntry: (CibleDuNiveauTrois) -> Unit,
) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    val cible = word.target
    // La part d'une fiche de Shem pèse jusqu'à 2,4 Mo : lue hors du fil principal.
    // `entryOf` en clé : le lexique arrive en fond, et la fonction change alors.
    // `EntryLookup.Pending` tant que la lecture n'est pas revenue : sans ce
    // troisième état, la carte affichait « pas de fiche » le temps de la lire.
    val recherche by produceState<EntryLookup>(EntryLookup.Pending, cible, entryOf) {
        value = if (cible == null) {
            EntryLookup.Missing
        } else {
            withContext(Dispatchers.IO) { entryOf(cible) }?.let(EntryLookup::Found) ?: EntryLookup.Missing
        }
    }
    val fiche = (recherche as? EntryLookup.Found)?.entry
    // On n'ouvre que ce qui existe : une cible sans fiche ouvrirait « Fiche introuvable ».
    val ouvrable = cible.takeIf { fiche != null }
    val forme = RoundedCornerShape(ONTRadius.card)
    val typo = ONTTypography(
        preferences.textSize.toFloat(), theme, preferences.bodyFont,
        hebrewFace = preferences.interfaceHebrewFont,
    )

    Column(
        verticalArrangement = Arrangement.spacedBy(espace.s),
        modifier = Modifier
            .fillMaxSize()
            .clip(forme)
            .background(ONTColors.surface(theme))
            .border(1.dp, ONTColors.accent(theme).copy(alpha = 0.5f), forme)
            .then(if (ouvrable != null) Modifier.clickable { onOpenEntry(ouvrable) } else Modifier)
            .padding(espace.l),
    ) {
        Row(verticalAlignment = Alignment.Top) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                CompositionLocalProvider(LocalLayoutDirection provides script.direction) {
                    Text(
                        word.text,
                        fontFamily = script.family(preferences),
                        fontSize = script.size(preferences, 32f).sp,
                        color = ONTColors.ink(theme),
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
                (fiche?.title ?: word.transliteration)?.let {
                    Text(it, style = hebreu(RoleDHebreu.Rappel), color = ONTColors.accent(theme))
                }
                word.morphology?.let {
                    Text(it, fontSize = 12.sp, fontFamily = FontFamily.Monospace, color = ONTColors.inkSoft(theme))
                }
            }
            if (ouvrable != null) {
                IconButton(onClick = { onOpenEntry(ouvrable) }) {
                    Icon(
                        Icons.Filled.OpenInFull,
                        contentDescription = stringResource(R.string.expand_entry),
                        tint = ONTColors.accent(theme),
                    )
                }
            }
        }
        Box(Modifier.width(44.dp).height(2.dp).background(ONTColors.accent(theme)))

        val definition = fiche?.definition.orEmpty()
        Column(
            verticalArrangement = Arrangement.spacedBy(espace.s),
            modifier = Modifier.fillMaxWidth().weight(1f, fill = false).verticalScroll(rememberScrollState()),
        ) {
            when (emptyCardMessage(recherche)) {
                null -> for (bloc in definition) {
                    BlocDeFiche(bloc = bloc.inAppLanguage(), typo = typo, preferences = preferences)
                }
                EmptyCardMessage.LOADING -> Unit
                EmptyCardMessage.NO_DEFINITION -> Text(
                    stringResource(R.string.entry_without_definition),
                    fontSize = 16.sp,
                    color = ONTColors.inkSoft(theme),
                )
                EmptyCardMessage.NO_ENTRY -> {
                    Text(
                        stringResource(R.string.word_without_entry),
                        fontSize = 16.sp,
                        color = ONTColors.inkSoft(theme),
                    )
                    word.lemma?.let {
                        Text(stringResource(R.string.strong_number, it), fontSize = 12.sp, color = ONTColors.inkSoft(theme))
                    }
                }
            }
        }
    }
}

@Composable
private fun Pagination(canGoBack: Boolean, canGoForward: Boolean, onBack: () -> Unit, onForward: () -> Unit) {
    val theme = LocalReadingTheme.current
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        TextButton(onClick = onBack, enabled = canGoBack) {
            Icon(
                Icons.AutoMirrored.Filled.KeyboardArrowLeft,
                contentDescription = null,
                tint = if (canGoBack) ONTColors.accent(theme) else ONTColors.inkSoft(theme),
                modifier = Modifier.size(20.dp),
            )
            Text(
                stringResource(R.string.previous_verse),
                fontSize = 13.sp,
                color = if (canGoBack) ONTColors.accent(theme) else ONTColors.inkSoft(theme),
            )
        }
        Spacer(Modifier.weight(1f))
        TextButton(onClick = onForward, enabled = canGoForward) {
            Text(
                stringResource(R.string.next_verse),
                fontSize = 13.sp,
                color = if (canGoForward) ONTColors.accent(theme) else ONTColors.inkSoft(theme),
            )
            Icon(
                Icons.AutoMirrored.Filled.KeyboardArrowRight,
                contentDescription = null,
                tint = if (canGoForward) ONTColors.accent(theme) else ONTColors.inkSoft(theme),
                modifier = Modifier.size(20.dp),
            )
        }
    }
}

/** L'hébreu du témoin porte les teʿamim : la fonte du corpus, comme la lecture. */
private fun hebrewFamily(preferences: ReadingPreferences): FontFamily =
    ONTFonts.hebrewFamily(preferences.corpusHebrewFont)

private fun hebrewSize(preferences: ReadingPreferences, sizeForEzra: Float): Float =
    tailleHebraique(preferences.corpusHebrewFont, sizeForEzra)

/**
 * **Le nom du manifeste est une attribution, pas un titre** (iOS
 * `TemoinAffiche.court`). « Westminster Leningrad Codex + Open Scriptures Hebrew
 * Bible » déborderait en tête de feuille : on garde sa première part, avant le
 * « + » ou le tiret. Le nom entier reste dans [Witness.attribution], que les
 * licences exigent exact.
 */
/**
 * **Comment l'écriture d'un témoin se pose à l'écran** (iOS `SourceScript`,
 * #1008 ; décision d'iOS du 24 décembre 2026, sur les deux plateformes).
 *
 * La feuille est née avec un seul témoin, l'hébreu, et imposait sa direction
 * et sa police à tout ce qu'elle montrait : le grec, le latin ou le guèze s'y
 * seraient affichés à l'envers. La direction se **lit** dans
 * [SourceLanguage.rightToLeft], qui n'est pas recopiée ici.
 */
internal data class SourceScript(
    val direction: LayoutDirection,
    /** L'hébreu et l'araméen prennent la police hébraïque du lecteur ; le reste, la police de lecture. */
    val usesHebrewFace: Boolean,
    val usesSlavonicFace: Boolean = false,
) {
    companion object {
        private val HEBREW_FACE_LANGUAGES = setOf("he", "hbo", "arc")

        /** Sans témoin connu, l'écriture de la feuille d'origine : l'hébreu. */
        fun of(language: SourceLanguage?): SourceScript {
            val lang = language ?: SourceLanguage("he")
            return SourceScript(
                direction = if (lang.rightToLeft) LayoutDirection.Rtl else LayoutDirection.Ltr,
                usesHebrewFace = lang.code in HEBREW_FACE_LANGUAGES,
                usesSlavonicFace = lang.code == "cu",
            )
        }
    }

    fun family(preferences: ReadingPreferences): FontFamily = when {
        usesHebrewFace -> hebrewFamily(preferences)
        usesSlavonicFace -> ONTFonts.slavonic
        else -> ONTFonts.family(preferences.bodyFont)
    }

    /**
     * La taille hébraïque garde ses réglages par fonte. Les autres écritures
     * partent de la taille de lecture, dans la même proportion que l'hébreu
     * entre le verset (26), le mot (28) et la carte (32).
     */
    fun size(preferences: ReadingPreferences, sizeForEzra: Float): Float =
        if (usesHebrewFace) hebrewSize(preferences, sizeForEzra) else preferences.textSize.toFloat() * sizeForEzra / 26f
}

/**
 * Les témoins qui ont quelque chose à dire de l'unité. Quand aucun n'en a,
 * tous : la feuille dit alors l'absence sous leur nom, au lieu de se taire.
 */
internal fun <W> offeredWitnesses(candidates: List<Pair<W, List<SourceVerse>>>): List<Pair<W, List<SourceVerse>>> =
    candidates.filter { (_, verses) -> verses.any { !it.hasNoCounterpart } }.ifEmpty { candidates }

/** Le premier témoin qui répond au verset ouvert, sinon le premier tout court. */
internal fun initialWitness(offered: List<List<SourceVerse>>, rank: Int): Int =
    offered.indexOfFirst { it.getOrNull(rank)?.hasNoCounterpart == false }.coerceAtLeast(0)

/** Un bloc que le vault nomme porte ce nom, et non un numéro de chapitre. */
internal fun namedBlock(label: String, witnessName: String?): String =
    if (witnessName == null) label else "$label · $witnessName"

internal fun shortWitnessName(name: String): String {
    for (cut in listOf(" + ", " — ", " - ")) {
        val i = name.indexOf(cut)
        if (i >= 0) return name.substring(0, i)
    }
    return name
}

/** Le rang visé par un pas, borné à l'unité — un pas hors bornes ne bouge pas. */
internal fun stepVerse(rank: Int, step: Int, count: Int): Int {
    val target = rank + step
    return if (target in 0 until count) target else rank
}

/** Où en est la lecture de la fiche d'un mot. */
internal sealed interface EntryLookup {
    data object Pending : EntryLookup
    data object Missing : EntryLookup
    data class Found(val entry: WordEntry) : EntryLookup
}

internal enum class EmptyCardMessage { LOADING, NO_DEFINITION, NO_ENTRY }

/**
 * Ce que dit une carte qui n'a pas de définition à montrer — `null` quand elle
 * en a une. La règle, la même sur iOS depuis le 24 décembre 2026 :
 *
 * - fiche trouvée, définition vide → « Cette fiche n'a pas encore de définition. »
 * - cible sans fiche, ou aucune cible → « Ce mot n'a pas encore de fiche ONT. »
 *
 * Une cible sans fiche arrive quand les sources et les fiches ne sont pas de la
 * même génération (graphie `noach` d'un côté, `noaḥ` de l'autre).
 */
internal fun emptyCardMessage(lookup: EntryLookup): EmptyCardMessage? = when (lookup) {
    EntryLookup.Pending -> EmptyCardMessage.LOADING
    EntryLookup.Missing -> EmptyCardMessage.NO_ENTRY
    is EntryLookup.Found ->
        if (lookup.entry.definition.isEmpty()) EmptyCardMessage.NO_DEFINITION else null
}

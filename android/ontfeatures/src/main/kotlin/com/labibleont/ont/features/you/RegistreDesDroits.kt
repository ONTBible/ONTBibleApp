package com.labibleont.ont.features.you

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.metrics.ontSpacing
import com.labibleont.ont.designsystem.surfaces.ONTGroup
import com.labibleont.ont.designsystem.surfaces.ONTGroupDivider
import com.labibleont.ont.designsystem.surfaces.ONTPage
import com.labibleont.ont.designsystem.surfaces.ONTRow
import com.labibleont.ont.designsystem.surfaces.ONTSectionHeader
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.features.R
import com.labibleont.ont.features.text.zoneDeSaisie
import com.labibleont.ont.kit.account.ChangementDeDroits
import com.labibleont.ont.kit.account.DroitDuCompte
import com.labibleont.ont.kit.account.EchecDeDroits
import com.labibleont.ont.kit.account.EntreeDuRegistre
import com.labibleont.ont.kit.account.ErreurDeDroits
import com.labibleont.ont.kit.account.GestionDesDroits
import com.labibleont.ont.kit.account.ResultatDAccord
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.launch

/** Où en est une lecture — le registre, ou le journal. */
private sealed interface Lecture<out T> {
    data object EnCours : Lecture<Nothing>
    data class Lue<T>(val valeur: T) : Lecture<T>
    data class Echouee(val motif: EchecDeDroits) : Lecture<Nothing>
}

/** Une lecture qui traduit tout échec en motif — et laisse passer l'annulation. */
private suspend fun <T> lire(bloc: suspend () -> T): Lecture<T> = try {
    Lecture.Lue(bloc())
} catch (annulation: CancellationException) {
    throw annulation
} catch (e: ErreurDeDroits) {
    Lecture.Echouee(e.motif)
} catch (_: Exception) {
    Lecture.Echouee(EchecDeDroits.Serveur(0))
}

/** Le droit visé par une demande de retrait, le temps de la confirmation. */
private data class Retrait(val entree: EntreeDuRegistre, val droit: String)

/**
 * Le registre des droits — *qui* porte *quoi* —, et désormais l'endroit où on
 * l'accorde et le retire. **Une seule vue.**
 *
 * Le pendant de l'écran iOS, sur les choix de Gloire du 10 décembre 2026,
 * validés au sélecteur puis précisés : « je veux pouvoir tout faire
 * directement dans cette view ». Dans l'ordre :
 *
 * 1. par personne, **une ligne par droit connu** ;
 * 2. un droit du **socle** est verrouillé — cadenas et « socle », jamais un
 *    interrupteur : `ONT_DROITS` le donne, et le serveur ne le retire pas ;
 * 3. hors socle, un **interrupteur** : activer envoie aussitôt
 *    `accordés ∪ {droit}` ; désactiver demande une **confirmation**, puis
 *    envoie `accordés \ {droit}` ;
 * 4. « Ajouter une personne » est une section **de la même liste** ;
 * 5. le **journal** est en bas de la même vue, le plus récent d'abord ;
 * 6. **aucun optimisme** — voir plus bas.
 *
 * ## Aucun optimisme, et c'est ce qui tient l'écran vrai
 *
 * L'interrupteur n'a **pas d'état local**. Il lit `accordes` tel que le serveur
 * l'a rendu ; pendant la requête il est grisé, et c'est la réponse — ou son
 * absence — qui décide de ce qu'il montre. Un échec n'a donc rien à « défaire » :
 * l'interrupteur n'a jamais bougé, et un message dit pourquoi.
 *
 * Un état optimiste aurait demandé de deviner ce que le serveur ferait. Or il
 * peut faire autre chose que ce qu'on demande — il garde le socle quoi qu'on
 * envoie. L'écran montrerait alors un état que personne ne porte.
 *
 * ## Le fil
 *
 * Les trois fonctions sont fournies par l'appelant, qui les fait tourner hors
 * du fil principal. L'écran ne sait pas comment le serveur est joint.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
public fun RegistreDesDroits(
    charger: suspend () -> List<EntreeDuRegistre>,
    accorder: suspend (sujet: String, droits: Set<String>) -> ResultatDAccord,
    chargerLeJournal: suspend () -> List<ChangementDeDroits>,
    modifier: Modifier = Modifier,
) {
    var registre by remember { mutableStateOf<Lecture<List<EntreeDuRegistre>>>(Lecture.EnCours) }
    var journal by remember { mutableStateOf<Lecture<List<ChangementDeDroits>>>(Lecture.EnCours) }
    // Les personnes dont un `PUT` est en vol. **Tous** leurs interrupteurs sont
    // grisés, pas seulement celui qu'on a touché : deux bascules en vol
    // partiraient du même `accordes`, et la seconde effacerait la première.
    // Règle d'iOS, alignée avant la fusion de #460.
    var enCours by remember { mutableStateOf(emptySet<String>()) }
    // Le dernier échec, par sujet, dit sous ses lignes.
    var echecs by remember { mutableStateOf(emptyMap<String, EchecDeDroits>()) }
    var retrait by remember { mutableStateOf<Retrait?>(null) }
    var rafraichit by remember { mutableStateOf(false) }
    val portee = rememberCoroutineScope()

    suspend fun relireLeJournal() {
        journal = lire { chargerLeJournal() }
    }

    suspend fun relire() {
        registre = lire { charger() }
        relireLeJournal()
    }

    /** Envoie l'état voulu, puis affiche ce que le serveur a rendu. */
    suspend fun changer(entree: EntreeDuRegistre, droit: String, activer: Boolean) {
        val accordes = entree.accordes ?: return
        // Une seule requête à la fois par personne — même si une confirmation
        // de retrait arrive pendant qu'une autre bascule vole.
        if (entree.sujet in enCours) return
        enCours = enCours + entree.sujet
        try {
            val rendu = accorder(entree.sujet, GestionDesDroits.etatVoulu(accordes, droit, activer))
            val lu = registre
            if (lu is Lecture.Lue) {
                registre = Lecture.Lue(
                    lu.valeur.map { if (it.sujet == entree.sujet) GestionDesDroits.apresAccord(it, rendu) else it },
                )
            }
            echecs = echecs - entree.sujet
            relireLeJournal()
        } catch (annulation: CancellationException) {
            throw annulation
        } catch (e: ErreurDeDroits) {
            echecs = echecs + (entree.sujet to e.motif)
        } catch (_: Exception) {
            echecs = echecs + (entree.sujet to EchecDeDroits.Serveur(0))
        } finally {
            enCours = enCours - entree.sujet
        }
    }

    LaunchedEffect(Unit) { relire() }

    PullToRefreshBox(
        isRefreshing = rafraichit,
        onRefresh = {
            portee.launch {
                rafraichit = true
                relire()
                rafraichit = false
            }
        },
        modifier = modifier.fillMaxSize(),
    ) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
            ONTPage {
                when (val r = registre) {
                    Lecture.EnCours -> Attente()
                    is Lecture.Echouee -> Echec(r.motif) { portee.launch { relire() } }
                    is Lecture.Lue -> {
                        if (r.valeur.isEmpty()) Vide()
                        r.valeur.forEach { entree ->
                            Carte(
                                entree = entree,
                                enCours = entree.sujet in enCours,
                                echec = echecs[entree.sujet],
                                onActiver = { droit -> portee.launch { changer(entree, droit, activer = true) } },
                                onDemanderLeRetrait = { droit -> retrait = Retrait(entree, droit) },
                            )
                        }

                        // On n'offre d'ajouter que si le serveur sait accorder :
                        // un serveur d'avant #453 n'écrit pas `socle`, et son
                        // `PUT` n'existe pas.
                        if (r.valeur.isEmpty() || r.valeur.any { it.socle != null }) {
                            Spacer(Modifier.height(ontSpacing.xl))
                            AjouterUnePersonne(
                                registre = r.valeur,
                                accorder = accorder,
                                onAjoute = { portee.launch { relire() } },
                            )
                        }

                        Spacer(Modifier.height(ontSpacing.xl))
                        Journal(journal, registre = r.valeur) { portee.launch { relireLeJournal() } }
                    }
                }
                Spacer(Modifier.height(ontSpacing.xxl))
            }
        }
    }

    retrait?.let { demande ->
        ConfirmerLeRetrait(
            demande = demande,
            onConfirmer = {
                retrait = null
                portee.launch { changer(demande.entree, demande.droit, activer = false) }
            },
            onAnnuler = { retrait = null },
        )
    }
}

// ── Les états du registre ─────────────────────────────────────────────────

@Composable
private fun Attente() {
    val theme = LocalReadingTheme.current
    Box(Modifier.fillMaxWidth().padding(ontSpacing.xl), contentAlignment = Alignment.Center) {
        CircularProgressIndicator(color = ONTColors.brandInk(theme))
    }
}

@Composable
private fun Vide() {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    Spacer(Modifier.height(espace.m))
    ONTGroup {
        Text(
            stringResource(R.string.registre_vide),
            color = ONTColors.inkSoft(theme),
            fontSize = 15.sp,
            modifier = Modifier.padding(espace.m),
        )
    }
    Text(
        stringResource(R.string.registre_vide_pied),
        color = ONTColors.inkSoft(theme),
        fontSize = 13.sp,
        modifier = Modifier.padding(start = espace.l, end = espace.l, top = espace.s),
    )
}

/** Le message d'un échec — un refus et une panne n'appellent pas le même geste. */
@Composable
private fun message(motif: EchecDeDroits): String = when (motif) {
    EchecDeDroits.Refuse -> stringResource(R.string.registre_refuse)
    EchecDeDroits.NonConnecte -> stringResource(R.string.registre_session_expiree)
    EchecDeDroits.Injoignable -> stringResource(R.string.registre_injoignable)
    is EchecDeDroits.Serveur -> stringResource(R.string.registre_serveur)
    // Le message du serveur, tel quel — « sujet refusé », « droit inconnu ».
    is EchecDeDroits.Invalide -> motif.message.ifBlank { stringResource(R.string.accord_echoue) }
}

/**
 * Dire **pourquoi** on ne montre rien. On ne propose pas « Réessayer » à qui
 * n'a pas le droit : réessayer rendrait le même 403.
 */
@Composable
private fun Echec(motif: EchecDeDroits, onReessayer: () -> Unit) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    Spacer(Modifier.height(espace.m))
    ONTGroup {
        Text(
            message(motif),
            color = ONTColors.ink(theme),
            fontSize = 15.sp,
            modifier = Modifier.padding(espace.m),
        )
        if (motif != EchecDeDroits.Refuse) {
            ONTRow(
                titre = stringResource(R.string.reessayer),
                icone = Icons.Filled.Refresh,
                onClick = onReessayer,
            )
        }
    }
}

// ── Une personne, et ses droits ───────────────────────────────────────────

/** Le nom d'un droit connu, dans la langue de l'interface. */
@Composable
private fun libelle(droit: String): String = when (droit) {
    DroitDuCompte.WORKSHOP -> stringResource(R.string.droit_workshop)
    DroitDuCompte.ADMINISTRATION -> stringResource(R.string.droit_administration)
    DroitDuCompte.WORKSHOP_PREVIEW -> stringResource(R.string.droit_essai)
    // Une clé qu'un serveur plus récent connaît et pas nous : brute.
    else -> droit
}

@Composable
private fun Carte(
    entree: EntreeDuRegistre,
    enCours: Boolean,
    echec: EchecDeDroits?,
    onActiver: (String) -> Unit,
    onDemanderLeRetrait: (String) -> Unit,
) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    Spacer(Modifier.height(espace.m))
    ONTGroup {
        Column(
            modifier = Modifier.padding(start = espace.m, end = espace.m, top = espace.m),
            verticalArrangement = Arrangement.spacedBy(espace.s),
        ) {
            // Sélectionnable : c'est la valeur qu'on recopie quand on corrige
            // une faute. En chasse fixe pour un identifiant.
            SelectionContainer {
                Text(
                    entree.sujet,
                    color = ONTColors.inkStrong(theme),
                    fontSize = if (entree.nature == EntreeDuRegistre.Nature.IDENTIFIANT) 14.sp else 17.sp,
                    fontWeight = FontWeight.SemiBold,
                    fontFamily = if (entree.nature == EntreeDuRegistre.Nature.IDENTIFIANT) FontFamily.Monospace else null,
                )
            }
            Ligne(stringResource(R.string.registre_nature)) {
                Valeur(
                    when (entree.nature) {
                        EntreeDuRegistre.Nature.NOM -> stringResource(R.string.nature_nom)
                        EntreeDuRegistre.Nature.IDENTIFIANT -> stringResource(R.string.nature_identifiant)
                        null -> entree.natureBrute
                    },
                )
            }
            Ligne(stringResource(R.string.registre_designe)) {
                when (entree.designe) {
                    true -> Valeur(stringResource(R.string.oui), ONTColors.succes(theme))
                    false -> Valeur(stringResource(R.string.non), ONTColors.danger(theme), FontWeight.Bold)
                    null -> Valeur(stringResource(R.string.non_verifie), ONTColors.avertissement(theme))
                }
            }
            entree.nomActuel?.let { nom ->
                Ligne(stringResource(R.string.registre_nom_actuel)) { Valeur(nom) }
            }
            // Ce que le serveur déclare et que l'écran ne sait pas nommer :
            // montré, jamais proposé.
            val autres = entree.droits.filter { it !in GestionDesDroits.DROITS_CONNUS }
            if (autres.isNotEmpty()) {
                // Nommés quand l'app connaît leur nom (« Essai »), bruts sinon.
                val noms = autres.map { libelle(it) }
                Ligne(stringResource(R.string.autres_droits)) { Valeur(noms.joinToString(" · ")) }
            }
        }

        // ── Une ligne par droit connu ──
        for (droit in GestionDesDroits.DROITS_CONNUS) {
            ONTGroupDivider()
            LigneDeDroit(
                libelle = libelle(droit),
                ligne = GestionDesDroits.ligne(entree, droit),
                enCours = enCours,
                onActiver = { onActiver(droit) },
                onDemanderLeRetrait = { onDemanderLeRetrait(droit) },
            )
        }

        echec?.let {
            Text(
                message(it),
                color = ONTColors.danger(theme),
                fontSize = 14.sp,
                modifier = Modifier.padding(start = espace.m, end = espace.m, bottom = espace.m),
            )
        }
    }
}

@Composable
private fun LigneDeDroit(
    libelle: String,
    ligne: GestionDesDroits.Ligne,
    enCours: Boolean,
    onActiver: () -> Unit,
    onDemanderLeRetrait: () -> Unit,
) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .padding(horizontal = espace.m, vertical = espace.xs),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(libelle, color = ONTColors.ink(theme), fontSize = 16.sp, modifier = Modifier.weight(1f))
        when (ligne) {
            // Le socle : un cadenas et un mot, jamais un interrupteur.
            GestionDesDroits.Ligne.DuSocle -> {
                Icon(
                    Icons.Filled.Lock,
                    contentDescription = stringResource(R.string.socle_description),
                    tint = ONTColors.inkSoft(theme),
                    modifier = Modifier.size(18.dp),
                )
                Spacer(Modifier.size(espace.xs))
                Text(stringResource(R.string.socle), color = ONTColors.inkSoft(theme), fontSize = 15.sp)
            }
            // L'interrupteur lit l'état du **serveur**. Pas d'état local :
            // pendant la requête il est grisé, et c'est la réponse qui le fait
            // bouger — ou non.
            is GestionDesDroits.Ligne.Interrupteur -> Switch(
                checked = ligne.accorde,
                enabled = !enCours,
                onCheckedChange = { activer -> if (activer) onActiver() else onDemanderLeRetrait() },
            )
            is GestionDesDroits.Ligne.Lecture -> Valeur(
                stringResource(if (ligne.porte) R.string.oui else R.string.non),
            )
        }
    }
}

// ── Ajouter une personne — une section de la même liste ──────────────────

@Composable
private fun AjouterUnePersonne(
    registre: List<EntreeDuRegistre>,
    accorder: suspend (String, Set<String>) -> ResultatDAccord,
    onAjoute: () -> Unit,
) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    var sujet by remember { mutableStateOf("") }
    var droits by remember { mutableStateOf(emptySet<String>()) }
    var enCours by remember { mutableStateOf(false) }
    var echec by remember { mutableStateOf<EchecDeDroits?>(null) }
    val portee = rememberCoroutineScope()

    ONTSectionHeader(stringResource(R.string.ajouter_une_personne))
    ONTGroup {
        OutlinedTextField(
            value = sujet,
            onValueChange = {
                sujet = it
                echec = null
            },
            placeholder = { Text(stringResource(R.string.champ_sujet)) },
            singleLine = true,
            enabled = !enCours,
            isError = echec != null,
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done, autoCorrectEnabled = false),
            colors = TextFieldDefaults.colors(
                focusedContainerColor = ONTColors.surface(theme),
                unfocusedContainerColor = ONTColors.surface(theme),
                // Le texte saisi, explicitement : sans ces deux lignes il prend
                // la couleur du thème Material, et peut rester sombre sur une
                // nuit.
                focusedTextColor = ONTColors.ink(theme),
                unfocusedTextColor = ONTColors.ink(theme),
                focusedIndicatorColor = ONTColors.accent(theme),
                unfocusedIndicatorColor = ONTColors.separator(theme),
                cursorColor = ONTColors.accent(theme),
            ),
            modifier = Modifier
                .zoneDeSaisie().fillMaxWidth().padding(espace.m),
        )
        // Un 422 se dit **sous le champ**, avec le message du serveur.
        echec?.let {
            Text(
                message(it),
                color = ONTColors.danger(theme),
                fontSize = 14.sp,
                modifier = Modifier.padding(start = espace.m, end = espace.m, bottom = espace.s),
            )
        }
        for (droit in GestionDesDroits.DROITS_CONNUS) {
            ONTGroupDivider()
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 48.dp)
                    .padding(horizontal = espace.m, vertical = espace.xs),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(libelle(droit), color = ONTColors.ink(theme), fontSize = 16.sp, modifier = Modifier.weight(1f))
                Switch(
                    checked = droit in droits,
                    enabled = !enCours,
                    onCheckedChange = { droits = if (it) droits + droit else droits - droit },
                )
            }
        }
        ONTGroupDivider()
        // Ajouter ne demande rien de plus : c'est le retrait qui se confirme.
        //
        // **Atténué tant qu'il ne peut rien faire** — champ vide, aucun droit
        // coché, ou requête en cours. Sans cela la ligne avait l'air active et
        // ne répondait pas : vu à la capture du 10 décembre 2026. Un contrôle
        // inactif est exempté du seuil de contraste (WCAG 1.4.3), et c'est
        // précisément le signal voulu.
        val possible = sujet.isNotBlank() && droits.isNotEmpty() && !enCours
        ONTRow(
            titre = stringResource(R.string.ajouter),
            modifier = Modifier.alpha(if (possible) 1f else 0.4f),
            onClick = if (possible) {
                {
                    portee.launch {
                        enCours = true
                        try {
                            // **L'union** avec ce que la personne a déjà reçu,
                            // si elle est dans le registre : la route pose un
                            // état, et sans l'union ajouter retirerait.
                            accorder(sujet.trim(), GestionDesDroits.droitsAEnvoyer(sujet, droits, registre))
                            sujet = ""
                            droits = emptySet()
                            echec = null
                            onAjoute()
                        } catch (annulation: CancellationException) {
                            throw annulation
                        } catch (e: ErreurDeDroits) {
                            echec = e.motif
                        } catch (_: Exception) {
                            echec = EchecDeDroits.Serveur(0)
                        } finally {
                            enCours = false
                        }
                    }
                }
            } else {
                null
            },
        )
    }
}

// ── Le journal, en bas de la même vue ─────────────────────────────────────

@Composable
private fun Journal(
    journal: Lecture<List<ChangementDeDroits>>,
    registre: List<EntreeDuRegistre>,
    onReessayer: () -> Unit,
) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    ONTSectionHeader(stringResource(R.string.journal_des_changements))
    when (journal) {
        Lecture.EnCours -> Attente()
        is Lecture.Echouee -> Echec(journal.motif, onReessayer)
        is Lecture.Lue -> ONTGroup {
            if (journal.valeur.isEmpty()) {
                Text(
                    stringResource(R.string.journal_vide),
                    color = ONTColors.inkSoft(theme),
                    fontSize = 15.sp,
                    modifier = Modifier.padding(espace.m),
                )
            }
            // Du plus récent au plus ancien — l'ordre du serveur, retrié par
            // prudence.
            GestionDesDroits.trierLeJournal(journal.valeur).forEachIndexed { i, changement ->
                if (i > 0) ONTGroupDivider()
                LigneDuJournal(changement, auteur = GestionDesDroits.auteur(changement.par, registre))
            }
        }
    }
}

@Composable
private fun LigneDuJournal(changement: ChangementDeDroits, auteur: String) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    Column(
        modifier = Modifier.fillMaxWidth().padding(espace.m),
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                changement.sujet,
                color = ONTColors.inkStrong(theme),
                fontSize = 16.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.weight(1f),
            )
            Text(quand(changement.quand), color = ONTColors.inkSoft(theme), fontSize = 13.sp, textAlign = TextAlign.End)
        }
        Text(
            "${liste(changement.avant)}  →  ${liste(changement.apres)}",
            color = ONTColors.ink(theme),
            fontSize = 15.sp,
        )
        // `par` est un identifiant de compte : on montre le nom actuel que le
        // registre connaît pour lui, sinon ses huit premiers caractères.
        Text(
            stringResource(R.string.journal_par, auteur),
            color = ONTColors.inkSoft(theme),
            fontSize = 12.sp,
            fontFamily = FontFamily.Monospace,
        )
    }
}

/** Les droits d'un côté du changement, dans la langue de l'interface. */
@Composable
private fun liste(droits: List<String>): String =
    if (droits.isEmpty()) "—" else droits.map { libelle(it) }.joinToString(" · ")

/**
 * L'instant, dans le fuseau et la langue de l'appareil. Une date que le serveur
 * écrirait autrement que RFC 3339 s'affiche brute plutôt que de disparaître.
 */
private fun quand(rfc3339: String): String = runCatching {
    DateTimeFormatter.ofLocalizedDateTime(FormatStyle.SHORT)
        .withZone(ZoneId.systemDefault())
        .format(Instant.parse(rfc3339))
}.getOrDefault(rfc3339)

// ── La confirmation d'un retrait — la seule alerte de la vue ─────────────

@Composable
private fun ConfirmerLeRetrait(demande: Retrait, onConfirmer: () -> Unit, onAnnuler: () -> Unit) {
    val theme = LocalReadingTheme.current
    AlertDialog(
        onDismissRequest = onAnnuler,
        containerColor = ONTColors.surface(theme),
        titleContentColor = ONTColors.inkStrong(theme),
        title = {
            Text(stringResource(R.string.retirer_titre, libelle(demande.droit), demande.entree.sujet))
        },
        confirmButton = {
            TextButton(onClick = onConfirmer) {
                Text(stringResource(R.string.retirer), color = ONTColors.danger(theme), fontWeight = FontWeight.SemiBold)
            }
        },
        dismissButton = {
            TextButton(onClick = onAnnuler) {
                Text(stringResource(R.string.annuler), color = ONTColors.ink(theme))
            }
        },
    )
}

// ── Les petites pièces ────────────────────────────────────────────────────

/**
 * Un libellé et sa valeur, moitié-moitié : à grande taille de police, la valeur
 * passe à la ligne au lieu d'être rognée.
 */
@Composable
private fun Ligne(libelle: String, valeur: @Composable () -> Unit) {
    val theme = LocalReadingTheme.current
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ontSpacing.s)) {
        Text(libelle, color = ONTColors.inkSoft(theme), fontSize = 15.sp, modifier = Modifier.weight(1f))
        Box(Modifier.weight(1f), contentAlignment = Alignment.TopEnd) { valeur() }
    }
}

@Composable
private fun Valeur(texte: String, couleur: Color? = null, graisse: FontWeight? = null) {
    val theme = LocalReadingTheme.current
    Text(
        texte,
        color = couleur ?: ONTColors.ink(theme),
        fontSize = 15.sp,
        fontWeight = graisse,
        textAlign = TextAlign.End,
    )
}

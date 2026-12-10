package com.labibleont.ont.features.you

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Text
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
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.metrics.ontSpacing
import com.labibleont.ont.designsystem.surfaces.ONTGroup
import com.labibleont.ont.designsystem.surfaces.ONTPage
import com.labibleont.ont.designsystem.surfaces.ONTRow
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.features.R
import com.labibleont.ont.kit.account.EchecDeDroits
import com.labibleont.ont.kit.account.EntreeDuRegistre
import com.labibleont.ont.kit.account.ErreurDeDroits
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.launch

/** Où en est la lecture du registre. */
private sealed interface Lecture {
    data object EnCours : Lecture
    data class Lue(val entrees: List<EntreeDuRegistre>) : Lecture
    data class Echouee(val motif: EchecDeDroits) : Lecture
}

/**
 * Le registre des droits, en lecture seule — *qui* porte *quoi*.
 *
 * Le pendant de `RightsRegistryScreen` côté iOS (PR #440), et de `/admin` sur
 * le site.
 *
 * ## Une carte par sujet, et pas un tableau
 *
 * Le site montre un tableau à quatre colonnes ; un téléphone n'en tient pas
 * quatre sans les rendre illisibles, et le texte grandit avec la taille de
 * police du système. Chaque sujet devient donc une carte qui porte les mêmes
 * informations, dans le même ordre : sujet, nature, droits, désignation.
 *
 * ## La ligne qui justifie l'écran
 *
 * « Désigne un compte : non » est la seule information qui révèle un sujet mal
 * orthographié dans `ONT_DROITS`. Elle prend la couleur du **danger, en gras** ;
 * « non vérifié » prend celle de l'**avertissement**, parce que ce n'est pas une
 * accusation : la table n'a pas répondu.
 *
 * ## Le fil
 *
 * [charger] est fourni par l'appelant, qui le fait tourner hors du fil
 * principal. L'écran ne sait pas comment le registre arrive — seulement quoi en
 * dire.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
public fun RegistreDesDroits(
    charger: suspend () -> List<EntreeDuRegistre>,
    modifier: Modifier = Modifier,
) {
    var lecture by remember { mutableStateOf<Lecture>(Lecture.EnCours) }
    var rafraichit by remember { mutableStateOf(false) }
    val portee = rememberCoroutineScope()

    suspend fun relire() {
        lecture = try {
            Lecture.Lue(charger())
        } catch (annulation: CancellationException) {
            throw annulation
        } catch (e: ErreurDeDroits) {
            Lecture.Echouee(e.motif)
        } catch (_: Exception) {
            Lecture.Echouee(EchecDeDroits.Serveur(0))
        }
    }

    LaunchedEffect(Unit) { relire() }

    // Tirer pour relire — le `.refreshable` d'iOS. Le registre change quand
    // `ONT_DROITS` change côté serveur, et c'est précisément quand on vient de
    // le changer qu'on veut le relire sans quitter l'écran.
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
                when (val l = lecture) {
                    Lecture.EnCours -> Attente()
                    is Lecture.Lue -> if (l.entrees.isEmpty()) Vide() else l.entrees.forEach { Carte(it) }
                    is Lecture.Echouee -> Echec(l.motif) { portee.launch { relire() } }
                }
                Spacer(Modifier.height(ontSpacing.xxl))
            }
        }
    }
}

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

/**
 * Dire **pourquoi** on ne montre rien — un refus et une panne n'appellent pas le
 * même geste. On ne propose pas « Réessayer » à qui n'a pas le droit : réessayer
 * rendrait le même 403.
 */
@Composable
private fun Echec(motif: EchecDeDroits, onReessayer: () -> Unit) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    val message = when (motif) {
        EchecDeDroits.Refuse -> R.string.registre_refuse
        EchecDeDroits.NonConnecte -> R.string.registre_session_expiree
        EchecDeDroits.Injoignable -> R.string.registre_injoignable
        is EchecDeDroits.Serveur -> R.string.registre_serveur
    }
    Spacer(Modifier.height(espace.m))
    ONTGroup {
        Text(
            stringResource(message),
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

/** Un sujet du registre, et ce qu'on sait de lui. */
@Composable
private fun Carte(entree: EntreeDuRegistre) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    Spacer(Modifier.height(espace.m))
    ONTGroup {
        Column(
            modifier = Modifier.padding(espace.m),
            verticalArrangement = Arrangement.spacedBy(espace.s),
        ) {
            // Sélectionnable : c'est la valeur qu'on recopie dans `ONT_DROITS`
            // quand on corrige une faute. En chasse fixe pour un identifiant,
            // dont chaque caractère compte et qu'on compare à l'œil.
            SelectionContainer {
                Text(
                    entree.sujet,
                    color = ONTColors.inkStrong(theme),
                    fontSize = if (entree.nature == EntreeDuRegistre.Nature.IDENTIFIANT) 14.sp else 17.sp,
                    fontWeight = FontWeight.SemiBold,
                    fontFamily = if (entree.nature == EntreeDuRegistre.Nature.IDENTIFIANT) {
                        FontFamily.Monospace
                    } else {
                        null
                    },
                )
            }

            Ligne(stringResource(R.string.registre_nature)) {
                Valeur(
                    when (entree.nature) {
                        EntreeDuRegistre.Nature.NOM -> stringResource(R.string.nature_nom)
                        EntreeDuRegistre.Nature.IDENTIFIANT -> stringResource(R.string.nature_identifiant)
                        // Une nature que cette version ne connaît pas : on montre
                        // ce que le serveur a écrit plutôt que d'en deviner une.
                        null -> entree.natureBrute
                    },
                )
            }
            Ligne(stringResource(R.string.registre_droits)) {
                Valeur(if (entree.droits.isEmpty()) "—" else entree.droits.joinToString(" · "))
            }
            Ligne(stringResource(R.string.registre_designe)) {
                when (entree.designe) {
                    true -> Valeur(stringResource(R.string.oui), ONTColors.succes(theme))
                    false -> Valeur(
                        stringResource(R.string.non),
                        ONTColors.danger(theme),
                        FontWeight.Bold,
                    )
                    null -> Valeur(stringResource(R.string.non_verifie), ONTColors.avertissement(theme))
                }
            }
            entree.nomActuel?.let { nom ->
                Ligne(stringResource(R.string.registre_nom_actuel)) { Valeur(nom) }
            }
        }
    }
}

/**
 * Un libellé et sa valeur, côte à côte.
 *
 * ## Moitié-moitié, et chacun peut aller à la ligne
 *
 * Le texte grandit avec la taille de police du système — et pour Gloire, c'est
 * le réglage d'usage, pas un cas limite. Deux poids égaux garantissent que la
 * valeur garde toujours la moitié de la largeur : à grande taille, elle passe à
 * la ligne au lieu d'être rognée ou poussée hors de la carte.
 */
@Composable
private fun Ligne(libelle: String, valeur: @Composable () -> Unit) {
    val theme = LocalReadingTheme.current
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ontSpacing.s)) {
        Text(
            libelle,
            color = ONTColors.inkSoft(theme),
            fontSize = 15.sp,
            modifier = Modifier.weight(1f),
        )
        Box(Modifier.weight(1f), contentAlignment = Alignment.TopEnd) { valeur() }
    }
}

@Composable
private fun Valeur(
    texte: String,
    couleur: androidx.compose.ui.graphics.Color? = null,
    graisse: FontWeight? = null,
) {
    val theme = LocalReadingTheme.current
    Text(
        texte,
        color = couleur ?: ONTColors.ink(theme),
        fontSize = 15.sp,
        fontWeight = graisse,
        textAlign = TextAlign.End,
    )
}

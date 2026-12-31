package com.labibleont.ont.features.you

import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.Switch
import androidx.compose.ui.semantics.Role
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
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.filled.MenuBook
import androidx.compose.material.icons.filled.CollectionsBookmark
import androidx.compose.material.icons.filled.FormatSize
import androidx.compose.material.icons.filled.Key
import androidx.compose.material.icons.filled.Palette
import androidx.compose.material.icons.filled.WbTwilight
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.kit.reader.HebrewFont
import com.labibleont.ont.designsystem.metrics.ONTRadius
import com.labibleont.ont.designsystem.metrics.ontSpacing
import com.labibleont.ont.designsystem.surfaces.ONTGroup
import com.labibleont.ont.designsystem.surfaces.ONTGroupDivider
import com.labibleont.ont.designsystem.surfaces.ONTLargeTitle
import com.labibleont.ont.designsystem.surfaces.ONTPage
import com.labibleont.ont.designsystem.surfaces.ONTRow
import com.labibleont.ont.designsystem.surfaces.ONTSectionHeader
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.features.R
import com.labibleont.ont.features.text.rememberUnitWords
import com.labibleont.ont.kit.corpus.LibelleDUnite
import com.labibleont.ont.kit.reader.ReadingPreferences
import com.labibleont.ont.kit.reader.ReadingTheme
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/** Ce vers quoi une ligne de l'onglet Compte conduit. */
public enum class DestinationVous {
    LECTURE,
    VERSET_DU_JOUR,
    PARUTIONS,

    /** Le catalogue du design system — en développement seulement. */
    CATALOGUE,

    /**
     * Le registre des droits — *qui* porte *quoi*. Seulement proposé à un compte
     * qui porte le droit `administration` ; le serveur le refuse aux autres.
     */
    REGISTRE_DES_DROITS,

    /** La maquette de la Bible imprimée, à tourner au doigt (#1227). */
    PRINTED_BIBLE,

    /** Les éditions des textes d'origine, avec leur attribution (#1222). */
    SOURCE_TEXTS,

    /** Les licences des bibliothèques embarquées, engendrées depuis Gradle. */
    LICENCES,

    /** Les nouveautés de la version, à relire (#1195). */
    NOUVEAUTES,
}

/**
 * L'onglet Compte — « Vous » jusqu'au 10 décembre 2026 — un **hall**, pas un
 * déversoir de réglages.
 *
 * ## Pourquoi des sous-écrans et non une page unique
 *
 * La première version d'Android empilait tout : niveaux, taille, thème, fonte,
 * rappel. C'était lisible et ça ne ressemblait à rien — une colonne
 * d'interrupteurs séparés par des traits pleine largeur.
 *
 * iOS en fait un sommaire : quelques groupes encartés, chaque ligne menant à un
 * écran qui ne traite qu'une chose. Ce n'est pas une préférence esthétique.
 * C'est ce qui permet à l'écran du **verset du jour** d'exister séparément de
 * celui des **parutions** — la distinction que la PR #74 a établie côté iOS, et
 * qu'une page unique aurait effacée.
 *
 * On reprend donc la structure. Ce qui change, ce sont les gestes : le retour
 * système ferme un sous-écran, et les lignes suivent la cible tactile
 * d'Android.
 */
@Composable
public fun YouTab(
    /** Le grand titre dans le contenu : vrai en feuille, faux en onglet, où la barre le porte. */
    avecTitre: Boolean = true,
    preferences: ReadingPreferences,
    slotsRediges: Int,
    slotsTotal: Int,
    versets: Int,
    /**
     * Le nombre d'entrées du lexique.
     *
     * Il vaut zéro tant que le lexique n'a pas été chargé — c'est pourquoi
     * l'écran des onglets le charge aussi en arrivant ici, et pas seulement en
     * ouvrant l'onglet Lexique. Un compteur qui affiche zéro parce que la
     * donnée n'est pas venue ne se distingue pas d'un corpus vide.
     */
    entreesDeLexique: Int,
    /**
     * Le fournisseur de la session ouverte, ou `null` si personne ne l'est.
     *
     * Une chaîne et non un type du domaine : cet écran n'a pas à connaître
     * l'énumération des fournisseurs pour afficher un mot.
     */
    fournisseurConnecte: String?,
    /** La session s'est perdue sans que le lecteur l'ait demandé (iOS #1068). */
    sessionExpiree: Boolean = false,
    /**
     * Vrai si le compte connecté porte le droit `administration`.
     *
     * **Ce n'est pas une garde** : le serveur refuse le registre en 403 à qui
     * n'a pas le droit, quoi que l'écran affiche. Ce booléen ne fait que **ne
     * pas proposer** ce qui serait refusé. Faux par défaut, et faux sur toute
     * panne de `/droits` — voir `DroitsAffiches`.
     */
    peutAdministrer: Boolean = false,
    onAller: (DestinationVous) -> Unit,
    /** La version dont les nouveautés se relisent ici ; `null` quand elle n'en a pas. */
    releaseVersion: String? = null,
    onPreferences: (ReadingPreferences) -> Unit,
    onConnecter: (String) -> Unit,
    onDeconnecter: () -> Unit,
    onPasEncore: () -> Unit,
    /** « Synchroniser mes annotations » : n'a de sens qu'un compte ouvert. */
    consentement: Boolean = false,
    onConsentement: (Boolean) -> Unit = {},
    /**
     * Vrai en build de développement.
     *
     * Le catalogue n'a rien à faire dans une app livrée : il ne sert qu'à
     * repérer une dérive de style avant qu'elle n'atteigne un écran de lecture.
     */
    enDeveloppement: Boolean = false,
    modifier: Modifier = Modifier,
) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing

    Column(
        modifier = modifier
            .fillMaxWidth()
            .verticalScroll(rememberScrollState()),
    ) {
        ONTPage {
            // « Compte » et non plus « Vous » — Gloire, le 10 décembre 2026 :
            // « compte en FR, account en EN ». Le mot nomme l'écran ; il ne
            // s'adresse plus à la personne.
            // En onglet, le titre est dans la grande barre repliable ; en feuille,
            // ouverte depuis le panneau, aucune barre ne le porte.
            if (avecTitre) ONTLargeTitle(stringResource(R.string.compte))

            // ## L'administration, au-dessus du compte
            //
            // Placée par Gloire le 10 décembre 2026 : « juste en haut de la
            // section compte ». Elle ne rend **rien** pour un compte sans le
            // droit — ni titre, ni marge, ni ligne grisée. Une entrée désactivée
            // dirait à chaque lecteur qu'un écran existe et lui est fermé.
            if (peutAdministrer) {
                ONTSectionHeader(stringResource(R.string.administration))
                ONTGroup {
                    ONTRow(
                        titre = stringResource(R.string.registre_titre),
                        detail = stringResource(R.string.registre_sous_titre),
                        icone = Icons.Filled.Key,
                        onClick = { onAller(DestinationVous.REGISTRE_DES_DROITS) },
                        fin = { Chevron() },
                    )
                }
                Spacer(Modifier.height(espace.xl))
            }

            // Pas d'en-tête « Compte » sur ce groupe : le titre de l'écran, ou
            // celui de la feuille, le dit déjà. Retiré le 24 décembre 2026, avec
            // iOS, parce que la feuille l'affichait deux fois de suite.
            ONTGroup {
                Column(
                    modifier = Modifier.padding(espace.m),
                    verticalArrangement = Arrangement.spacedBy(espace.s),
                ) {
                    if (fournisseurConnecte == null) {
                        if (sessionExpiree) {
                            Text(
                                stringResource(R.string.session_expired_reconnect),
                                color = ONTColors.ink(theme),
                                fontSize = 15.sp,
                            )
                        }
                        BoutonDeConnexion(stringResource(R.string.continue_with, "Google")) { onConnecter("google") }
                        BoutonDeConnexion(stringResource(R.string.continue_with, "GitHub")) { onConnecter("github") }
                    } else {
                        // ## Ce qu'on montre d'un compte ouvert
                        //
                        // Le fournisseur, et rien d'autre. Le backend ne rend
                        // que des jetons à la connexion — pas d'adresse — et
                        // aller la chercher demanderait une route de plus pour
                        // afficher une ligne. iOS la montre parce qu'Apple la
                        // lui donne au passage.
                        Text(
                            stringResource(
                                R.string.signed_in_with,
                                when (fournisseurConnecte) {
                                    "google" -> "Google"
                                    "github" -> "GitHub"
                                    else -> fournisseurConnecte
                                },
                            ),
                            color = ONTColors.ink(theme),
                            fontSize = 15.sp,
                        )
                        // Le consentement est explicite et séparé : les
                        // annotations d'un lecteur de Bible révèlent des
                        // convictions religieuses (RGPD, article 9), et ne
                        // partent pas sur la foi d'une case noyée ailleurs.
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            modifier = Modifier
                                .fillMaxWidth()
                                .toggleable(value = consentement, role = Role.Switch, onValueChange = onConsentement)
                                .heightIn(min = 48.dp),
                        ) {
                            Text(
                                stringResource(R.string.sync_my_annotations),
                                color = ONTColors.ink(theme),
                                fontSize = 16.sp,
                                modifier = Modifier.weight(1f),
                            )
                            Switch(checked = consentement, onCheckedChange = null)
                        }
                        BoutonDeConnexion(stringResource(R.string.sign_out)) { onDeconnecter() }
                    }
                }
            }
            if (fournisseurConnecte != null) {
                Text(
                    stringResource(R.string.sync_consent_footer),
                    color = ONTColors.inkSoft(theme),
                    fontSize = 13.sp,
                    modifier = Modifier.padding(start = espace.l, end = espace.l, top = espace.s),
                )
            }
            Text(
                // Le dire avant qu'on se demande : rien n'oblige à créer un
                // compte. C'est une propriété de l'app, pas une concession.
                stringResource(if (fournisseurConnecte == null) R.string.no_account_needed else R.string.marks_stay),
                color = ONTColors.inkSoft(theme),
                fontSize = 13.sp,
                modifier = Modifier.padding(
                    start = espace.l,
                    end = espace.l,
                    top = espace.s,
                ),
            )

            Spacer(Modifier.height(espace.xl))

            ONTSectionHeader(stringResource(R.string.notifications))
            ONTGroup {
                ONTRow(
                    titre = stringResource(R.string.daily_verse),
                    // L'heure dans la forme de la langue — « 7:30 », « 7:30 AM »,
                    // « 7時30分 » —, et non un « %02d:%02d » écrit pour le français.
                    detail = if (preferences.daily.enabled) {
                        stringResource(
                            R.string.at_time,
                            LocalTime.of(preferences.daily.hour, preferences.daily.minute).format(
                                DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT)
                                    .withLocale(LocalConfiguration.current.locales[0]),
                            ),
                        )
                    } else {
                        stringResource(R.string.off)
                    },
                    icone = Icons.Filled.WbTwilight,
                    onClick = { onAller(DestinationVous.VERSET_DU_JOUR) },
                    fin = { Chevron() },
                )
                ONTGroupDivider()
                ONTRow(
                    titre = stringResource(R.string.new_releases),
                    detail = stringResource(R.string.when_book_published),
                    icone = Icons.AutoMirrored.Filled.MenuBook,
                    onClick = { onAller(DestinationVous.PARUTIONS) },
                    fin = { Chevron() },
                )
            }

            Spacer(Modifier.height(espace.xl))

            InterfaceSection(preferences.theme) { onPreferences(preferences.copy(theme = it)) }

            Spacer(Modifier.height(espace.xl))

            ONTSectionHeader(stringResource(R.string.reading))
            ONTGroup {
                ONTRow(
                    titre = stringResource(R.string.reading_settings),
                    detail = stringResource(R.string.reading_settings_subtitle),
                    icone = Icons.Filled.FormatSize,
                    onClick = { onAller(DestinationVous.LECTURE) },
                    fin = { Chevron() },
                )
            }

            Spacer(Modifier.height(espace.xl))

            // Juste avant le corpus, dont elle comble les livres manquants.
            ExternalBibleSection(preferences, onPreferences)

            Spacer(Modifier.height(espace.xl))

            ONTSectionHeader(stringResource(R.string.the_corpus))
            ONTGroup {
                ONTRow(
                    titre = stringResource(R.string.slots_written),
                    fin = { Valeur(stringResource(R.string.slots_ratio, slotsRediges, slotsTotal)) },
                )
                ONTGroupDivider()
                ONTRow(titre = stringResource(R.string.verses), fin = { Valeur("$versets") })
                ONTGroupDivider()
                ONTRow(titre = stringResource(R.string.lexicon_entries), fin = { Valeur("$entreesDeLexique") })
            }

            // ## Le pied qui dit pourquoi les chiffres sont bas
            //
            // Sans lui, « 4 / 70 » se lit comme un manque. Avec lui, comme un
            // chantier — ce qu'il est. iOS le porte depuis toujours ; Android
            // affichait les mêmes chiffres nus.
            //
            // Et le mot suit le registre : « chapitres » ou « parashiot ». Le
            // pluriel de *parashah* prend la marque hébraïque, pas le `s`
            // français — franciser l'intraduisible ici défferait exactement ce
            // que le réglage vient de faire.
            Text(
                stringResource(
                    R.string.restitution_in_progress,
                    LibelleDUnite.noms(preferences.french, rememberUnitWords()),
                ),
                color = ONTColors.inkSoft(theme),
                fontSize = 13.sp,
                modifier = Modifier.padding(
                    start = espace.l,
                    end = espace.l,
                    top = espace.s,
                ),
            )

            // ## Les crédits, que l'app taisait
            //
            // C'est le seul écran où le crédit paraît, donc le seul endroit où
            // la confusion des noms se verrait : **Gloire Bikouta** en public,
            // jamais « Sha'eliel », qui est le nom interne au vault.
            //
            // Et les deux licences de fontes ne sont pas une politesse : Ezra
            // SIL et Frank Ruhl Libre sont sous OFL, qui **exige** que la
            // mention accompagne la distribution. Une app qui les embarque sans
            // les créditer est en défaut, et le défaut voyage avec chaque
            // installation.
            Spacer(Modifier.height(espace.xl))
            ONTGroup {
                ONTRow(
                    titre = stringResource(R.string.printed_bible),
                    icone = Icons.Filled.CollectionsBookmark,
                    onClick = { onAller(DestinationVous.PRINTED_BIBLE) },
                    fin = { Chevron() },
                )
            }

            if (releaseVersion != null) {
                Spacer(Modifier.height(espace.xl))
                ONTGroup {
                    ONTRow(
                        titre = stringResource(R.string.whats_new),
                        onClick = { onAller(DestinationVous.NOUVEAUTES) },
                        fin = {
                            Valeur(releaseVersion)
                            Chevron()
                        },
                    )
                }
            }

            Spacer(Modifier.height(espace.xl))
            ONTSectionHeader(stringResource(R.string.credits))
            ONTGroup {
                ONTRow(titre = stringResource(R.string.translation), fin = { Valeur("Gloire Bikouta") })
                ONTGroupDivider()
                // Chaque fonte hébraïque embarquée est créditée : l'OFL l'exige (iOS #796).
                ONTRow(titre = stringResource(R.string.hebrew), fin = { Valeur(HebrewFont.entries.joinToString { it.label } + " — OFL") })
                ONTGroupDivider()
                ONTRow(titre = stringResource(R.string.language_slavonic), fin = { Valeur(SLAVONIC_FONT + " — OFL") })
                ONTGroupDivider()
                // Les crédits disent ce que l'app embarque, pas ce qu'elle
                // embarquait : « Titres — Frank Ruhl Libre » survivait ici
                // alors que les titres sont en Jost depuis août — iOS l'avait
                // corrigé le 10/12/26. Jost ONT est une fonte dérivée : l'OFL
                // demande de la créditer sous son propre nom (iOS #835).
                ONTRow(titre = stringResource(R.string.titles), fin = { Valeur("Jost, Jost ONT — OFL") })
                ONTGroupDivider()
                // Les six familles de corps embarquées, au choix du lecteur.
                // Georgia n'y est pas : on ne la distribue pas.
                ONTRow(titre = stringResource(R.string.body_fonts), fin = { Valeur(FONTES_DU_CORPS.joinToString() + " — OFL") })
                ONTGroupDivider()
                // La carte des personnes est sous CC BY 4.0 : qui est derrière
                // chaque nom, et la séparation des homonymes, viennent de
                // TIPNR. La licence exige l'attribution là où l'œuvre est
                // distribuée (iOS #895, 24 décembre 2026). La valeur ne se
                // traduit pas : ce sont des sources et une licence.
                ONTRow(titre = stringResource(R.string.people), fin = { Valeur("TIPNR — STEPBible.org, Tyndale House Cambridge — CC BY 4.0") })
                ONTGroupDivider()
                ONTRow(
                    titre = stringResource(R.string.source_texts),
                    onClick = { onAller(DestinationVous.SOURCE_TEXTS) },
                    fin = { Chevron() },
                )
                ONTGroupDivider()
                ONTRow(
                    titre = stringResource(R.string.open_source_licenses),
                    onClick = { onAller(DestinationVous.LICENCES) },
                    fin = { Chevron() },
                )
            }

            if (enDeveloppement) {
                Spacer(Modifier.height(espace.xl))
                ONTSectionHeader("Développement")
                ONTGroup {
                    ONTRow(
                        titre = "Design system",
                        detail = "jetons, surfaces, fontes, rendu",
                        icone = Icons.Filled.Palette,
                        onClick = { onAller(DestinationVous.CATALOGUE) },
                        fin = { Chevron() },
                    )
                }
            }

            Spacer(Modifier.height(espace.xxl))
        }
    }
}

@Composable
private fun Chevron() {
    val theme = LocalReadingTheme.current
    Icon(
        Icons.AutoMirrored.Filled.KeyboardArrowRight,
        contentDescription = null,
        tint = ONTColors.inkSoft(theme),
    )
}

private const val SLAVONIC_FONT = "Monomakh"

@Composable
private fun RowScope.Valeur(texte: String) {
    val theme = LocalReadingTheme.current
    // ## La valeur partage la ligne, elle ne la prend pas
    //
    // Sans poids, une `Row` mesure la valeur d'abord, et lui laisse toute la
    // largeur qu'elle demande : le titre héritait du reste — la largeur d'une
    // lettre — et « Hébreu » s'écrivait verticalement sous une liste de fontes
    // qui le recouvrait. Pondérée, la valeur occupe sa part et s'y aligne à
    // droite : la longue passe à la ligne, la courte reste au bord, et le
    // titre ne se coupe plus qu'entre deux mots.
    Text(
        texte,
        color = ONTColors.inkSoft(theme),
        fontSize = 15.sp,
        textAlign = TextAlign.End,
        modifier = Modifier.weight(1.4f).padding(start = ontSpacing.m),
    )
}

/**
 * Un bouton de connexion.
 *
 * Éteint tant que le compte n'existe pas, et **il le dit** : un bouton qui ne
 * répond pas sans expliquer pourquoi se lit comme un défaut de l'app.
 *
 * Pas de « Continuer avec Apple » : sur Android, il faudrait passer par le web,
 * et le lecteur qui a un compte Apple l'aura créé sur son iPhone. On l'ajoutera
 * quand la synchronisation existera, pas avant — annoncer trois fournisseurs
 * dont un ne marche pas est pire que d'en annoncer deux.
 */
@Composable
private fun BoutonDeConnexion(intitule: String, onAppui: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .clip(RoundedCornerShape(ONTRadius.pill))
            // **Plein**, pas délavé. Un bouton grisé se lit comme un défaut de
            // l'app ; celui-ci répond, et ce qu'il répond est qu'il n'est pas
            // encore branché. Dire « pas encore » vaut mieux que ne rien dire.
            .background(ONTColors.burgundy)
            .clickable(onClick = onAppui)
            .padding(horizontal = 16.dp, vertical = 12.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            intitule,
            color = ONTColors.gold,
            fontSize = 16.sp,
            textAlign = TextAlign.Center,
        )
    }
}

/** Les familles de corps embarquées, nommées comme leurs fonderies les nomment — le pendant de `fontesDuCorps` d'iOS. */
private val FONTES_DU_CORPS = listOf("Literata", "EB Garamond", "Spectral", "Source Serif 4", "Newsreader", "Jost")

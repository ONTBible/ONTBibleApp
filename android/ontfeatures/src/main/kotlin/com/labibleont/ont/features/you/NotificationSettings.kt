package com.labibleont.ont.features.you

import androidx.compose.runtime.remember
import android.icu.text.MeasureFormat
import android.icu.util.Measure
import android.icu.util.MeasureUnit
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.metrics.ontSpacing
import com.labibleont.ont.designsystem.surfaces.ONTGroup
import com.labibleont.ont.designsystem.surfaces.ONTGroupDivider
import com.labibleont.ont.designsystem.surfaces.ONTPage
import com.labibleont.ont.designsystem.surfaces.ONTRow
import com.labibleont.ont.designsystem.surfaces.ONTSectionHeader
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.ONTFonts
import com.labibleont.ont.features.R
import com.labibleont.ont.kit.reader.DailyVerseSchedule
import com.labibleont.ont.kit.reader.ReadingPreferences
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import kotlin.math.abs

/**
 * Le verset du jour.
 *
 * ## Son propre écran, et c'est le point
 *
 * Côté iOS, la PR #74 a séparé cet écran de celui des parutions bien que les
 * deux partagent **une seule** autorisation système : la distinction est de
 * nature, pas de réglage. Le verset du jour est **local** — l'appareil le pose
 * à l'heure choisie, rien ne sort du téléphone. Une parution est **poussée**
 * par le serveur.
 *
 * Sur Android la séparation va plus loin : ce sont deux **canaux**, que le
 * lecteur règle indépendamment depuis le système. On le lui dit ici, parce que
 * c'est une liberté qu'il n'a pas sur l'autre plateforme.
 */
@Composable
public fun DailyVerseSettings(
    preferences: ReadingPreferences,
    apercu: String?,
    onChange: (DailyVerseSchedule) -> Unit,
    modifier: Modifier = Modifier,
) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    val locale = LocalConfiguration.current.locales[0]
    val durees = remember(locale) { MeasureFormat.getInstance(locale, MeasureFormat.FormatWidth.SHORT) }
    val rappel = preferences.daily

    Column(modifier = modifier.fillMaxWidth().verticalScroll(rememberScrollState())) {
        ONTPage {
            ONTGroup {
                ONTRow(
                    titre = stringResource(R.string.daily_verse),
                    detail = stringResource(R.string.daily_verse_subtitle),
                    fin = {
                        Switch(
                            checked = rappel.enabled,
                            onCheckedChange = { onChange(rappel.copy(enabled = it)) },
                        )
                    },
                )
                if (rappel.enabled) {
                    ONTGroupDivider()
                    Column(modifier = Modifier.padding(espace.l)) {
                        Text(
                            LocalTime.of(rappel.hour, rappel.minute).format(
                                DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).withLocale(locale),
                            ),
                            fontFamily = ONTFonts.display,
                            fontSize = 34.sp,
                            color = ONTColors.accent(theme),
                        )
                        Text(
                            // À la minute près, parce que la minute est ce qui
                            // rend le rappel utilisable : 7 h 00 tombe dans le
                            // réveil, 7 h 12 dans le trajet.
                            stringResource(R.string.to_the_minute),
                            color = ONTColors.inkSoft(theme),
                            fontSize = 13.sp,
                            modifier = Modifier.padding(bottom = espace.s),
                        )
                        Row(horizontalArrangement = Arrangement.spacedBy(espace.xs)) {
                            for (pas in listOf(-60, -5, 5, 60)) {
                                FilterChip(
                                    selected = false,
                                    onClick = {
                                        val total =
                                            (rappel.hour * 60 + rappel.minute + pas + 1440) % 1440
                                        onChange(
                                            DailyVerseSchedule.borne(
                                                enabled = true,
                                                hour = total / 60,
                                                minute = total % 60,
                                            ),
                                        )
                                    },
                                    label = {
                                        Text(
                                            // La durée dans la forme de la langue
                                            // (« 1 h », « 10 min », « 1時間 ») : ICU
                                            // la sait, rien n'est à traduire.
                                            (if (pas > 0) "+" else "−") + durees.format(
                                                if (abs(pas) == 60) {
                                                    Measure(1, MeasureUnit.HOUR)
                                                } else {
                                                    Measure(abs(pas), MeasureUnit.MINUTE)
                                                },
                                            ),
                                            fontSize = 13.sp,
                                        )
                                    },
                                )
                            }
                        }
                    }
                }
            }

            Spacer(Modifier.height(espace.xl))

            apercu?.let {
                ONTSectionHeader(stringResource(R.string.today))
                ONTGroup {
                    Text(
                        it,
                        color = ONTColors.ink(theme),
                        fontSize = 15.sp,
                        modifier = Modifier.padding(espace.l),
                    )
                }
                Spacer(Modifier.height(espace.xl))
            }

            Text(
                stringResource(R.string.daily_verse_explanation),
                color = ONTColors.inkSoft(theme),
                fontSize = 13.sp,
                modifier = Modifier.padding(horizontal = espace.l),
            )
            Spacer(Modifier.height(espace.xxl))
        }
    }
}

/**
 * Les parutions.
 *
 * Annoncées, pas simulées : elles demandent le serveur de diffusion, qui existe
 * — les routes `/appareils` et `/diffuser` sont en place — mais que l'app
 * Android ne peut pas encore joindre.
 *
 * ## Ce que cet écran affirmait de faux
 *
 * Il disait qu'il faut un compte. **C'est l'inverse d'une décision explicite du
 * backend** : `POST /appareils` n'exige aucune authentification, et son
 * commentaire dit pourquoi — « obliger un lecteur à se créer un compte pour
 * être prévenu d'une parution reviendrait à faire payer la notification d'une
 * identité ».
 *
 * La vraie cause est structurelle, et elle n'est pas côté Android :
 *
 *     pub jeton: String,          // « le jeton APNs, 64 octets en hexadécimal »
 *     pub environnement: …,       // Production | Sandbox → hôtes d'Apple
 *
 * `Appareil.valide()` exige exactement soixante-quatre caractères
 * hexadécimaux : un jeton FCM, plus long et porteur de `:` et de `-`, serait
 * refusé à l'entrée. Et le diffuseur ne connaît que les hôtes d'Apple.
 *
 * Il faut donc, **côté backend** : une plateforme sur `Appareil`, une
 * validation qui accepte les deux formes, et un notificateur FCM. Rien de tout
 * cela ne dépend du compte.
 */
@Composable
public fun ParutionsSettings(modifier: Modifier = Modifier) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing

    Column(modifier = modifier.fillMaxWidth().verticalScroll(rememberScrollState())) {
        ONTPage {
            ONTGroup {
                ONTRow(
                    titre = stringResource(R.string.new_releases),
                    detail = stringResource(R.string.new_releases_subtitle),
                    fin = { Switch(checked = false, onCheckedChange = null, enabled = false) },
                )
            }
            Spacer(Modifier.height(espace.l))
            Text(
                stringResource(R.string.new_releases_explanation),
                color = ONTColors.inkSoft(theme),
                fontSize = 13.sp,
                modifier = Modifier.padding(horizontal = espace.l),
            )
            Spacer(Modifier.height(espace.xxl))
        }
    }
}

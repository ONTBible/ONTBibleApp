package com.labibleont.ont.notifications

import android.Manifest
import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.content.ContextCompat

/**
 * La demande d'autorisation des notifications, posée au lancement.
 *
 * ## Pourquoi au lancement
 *
 * Gloire, le 10 décembre 2026, côté iOS (#473) : « il faut que l'app demande
 * d'avoir le droit d'envoyer des notifs lorsqu'on l'ouvre […] elle peut
 * utiliser le système natif comme toutes les apps ». Android suit.
 *
 * Jusque-là, la demande ne partait que du réglage du verset du jour : la
 * plupart des lecteurs ne la voyaient jamais.
 *
 * ## Une fois par installation, comme iOS
 *
 * iOS retient la réponse et ne repose jamais la question. Android, lui, la
 * repose après un premier refus, et ne se tait qu'au second. Demander à chaque
 * lancement ferait donc revenir la boîte de dialogue chez qui a dit non :
 * on retient soi-même qu'on a demandé. Le réglage du verset du jour garde sa
 * propre demande, en contexte — c'est elle qui sert à qui change d'avis.
 *
 * ## Jamais sous automatisation
 *
 * La boîte de dialogue couvre l'écran : sous instrumentation ou pour une
 * capture de la vitrine, elle avalerait les touchers ou figurerait sur
 * l'image. `am start --ez noNotificationPrompt true` la fait taire, comme
 * `-noNotificationPrompt` sur iOS.
 *
 * Sous Android 13, rien à demander : la permission est accordée d'office.
 */
internal object LaunchNotificationPrompt {

    /** L'extra qui fait taire la demande : `am start --ez noNotificationPrompt true`. */
    const val NO_PROMPT_EXTRA: String = "noNotificationPrompt"

    private const val PREFERENCES = "notifications"
    private const val ASKED_KEY = "asked-at-launch"

    /** La décision, sans Android autour — c'est ce qui la rend éprouvable. */
    fun shouldAsk(sdk: Int, granted: Boolean, alreadyAsked: Boolean, automated: Boolean): Boolean =
        sdk >= Build.VERSION_CODES.TIRAMISU && !granted && !alreadyAsked && !automated

    fun shouldAsk(context: Context, intent: Intent?): Boolean = shouldAsk(
        sdk = Build.VERSION.SDK_INT,
        granted = Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED,
        alreadyAsked = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            .getBoolean(ASKED_KEY, false),
        automated = isAutomated(intent),
    )

    /** À appeler au moment où la boîte de dialogue part, pas à sa réponse. */
    fun markAsked(context: Context) {
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            .edit().putBoolean(ASKED_KEY, true).apply()
    }

    /** Sous une épreuve ou pour une capture, rien ne doit couvrir l'écran. */
    fun isAutomated(intent: Intent?): Boolean =
        intent?.getBooleanExtra(NO_PROMPT_EXTRA, false) == true ||
            (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && ActivityManager.isRunningInUserTestHarness()) ||
            ActivityManager.isUserAMonkey() ||
            isInstrumented()

    // Le runner d'AndroidX n'existe que dans un APK de test : sa présence dit
    // l'instrumentation, quel que soit le module qui la lance.
    private fun isInstrumented(): Boolean = runCatching {
        Class.forName("androidx.test.platform.app.InstrumentationRegistry")
    }.isSuccess
}

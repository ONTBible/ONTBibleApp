package com.labibleont.ont.notifications

import android.Manifest
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.text.format.DateFormat
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import com.labibleont.ont.MainActivity
import com.labibleont.ont.ONTApplication
import com.labibleont.ont.R
import com.labibleont.ont.data.remote.WorkshopUpdater
import com.labibleont.ont.features.R as FeaturesR
import java.text.SimpleDateFormat
import java.time.Instant
import java.util.Date
import java.util.Locale

/**
 * **« Atelier mis à jour »**, et son toucher qui relance l'app.
 *
 * Décision de Gloire du 16 décembre 2026 (iOS #714) : « en cliquant sur la
 * notif l'app se restart ». iOS interdit à une app de se relancer, et en joue
 * le geste visible. Android le permet : le toucher ouvre une tâche neuve
 * (`CLEAR_TASK`), l'activité est recréée, choisit son dossier à nouveau — la
 * génération neuve — et l'ouverture animée se rejoue.
 *
 * **Seule la réussite notifie.** Un échec de réseau reste tracé pour nous : un
 * téléphone hors ligne recevrait sinon une notification à chaque ouverture.
 */
internal object WorkshopNotification {

    private const val NOTIFICATION_ID = 2

    /** Ce que porte l'intention du toucher : `MainActivity` rejoue alors l'ouverture. */
    const val ACTION_RELANCER = "com.labibleont.ont.RELAUNCH_WORKSHOP"

    /**
     * L'action d'avant le renommage (24 décembre 2026) : une notification
     * affichée avant la mise à jour la porte encore, et son toucher doit
     * toujours rejouer l'ouverture.
     */
    private const val ANCIENNE_ACTION_RELANCER = "com.labibleont.ont.RELANCER_ATELIER"

    fun estUneRelance(action: String?): Boolean = action == ACTION_RELANCER || action == ANCIENNE_ACTION_RELANCER

    fun annoncer(context: Context, manifeste: WorkshopUpdater.Manifeste) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ActivityCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        val relancer = PendingIntent.getActivity(
            context,
            NOTIFICATION_ID,
            Intent(context, MainActivity::class.java)
                .setAction(ACTION_RELANCER)
                .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val corps = context.resources.getQuantityString(
            FeaturesR.plurals.workshop_updated_body,
            manifeste.unites,
            manifeste.unites,
            lisible(manifeste.genere, Locale.getDefault()),
        )
        val notification = NotificationCompat.Builder(context, ONTApplication.WORKSHOP_CHANNEL)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(context.getString(FeaturesR.string.workshop_updated))
            .setContentText(corps)
            .setContentIntent(relancer)
            .setAutoCancel(true)
            .build()
        context.getSystemService(NotificationManager::class.java)?.notify(NOTIFICATION_ID, notification)
    }

    /**
     * `2026-12-09T12:12:37Z` → `9 décembre, 13:12` à Paris : l'heure locale, dans
     * la langue du lecteur. L'estampille reste en UTC ; seul l'affichage est
     * local. Une estampille illisible s'affiche telle quelle plutôt que de
     * disparaître.
     */
    fun lisible(estampille: String, locale: Locale): String = runCatching {
        val gabarit = DateFormat.getBestDateTimePattern(locale, "dMMMMHHmm")
        SimpleDateFormat(gabarit, locale).format(Date.from(Instant.parse(estampille)))
    }.getOrDefault(estampille)
}

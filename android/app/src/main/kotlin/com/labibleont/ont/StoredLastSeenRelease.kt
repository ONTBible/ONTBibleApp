package com.labibleont.ont

import android.content.Context
import com.labibleont.ont.features.you.LastSeenRelease

/** La dernière version dont les nouveautés ont été vues, sur l'appareil. */
internal class StoredLastSeenRelease(context: Context) : LastSeenRelease {
    private val preferences = context.getSharedPreferences("whats-new", Context.MODE_PRIVATE)

    override var version: String?
        get() = preferences.getString(KEY, null)
        set(value) = preferences.edit().putString(KEY, value).apply()

    private companion object {
        const val KEY = "last-release-seen"
    }
}

/** Vrai quand l'app a déjà été mise à jour : elle a donc servi avant. */
internal fun wasUpdated(context: Context): Boolean {
    val info = context.packageManager.getPackageInfo(context.packageName, 0)
    return info.lastUpdateTime > info.firstInstallTime
}

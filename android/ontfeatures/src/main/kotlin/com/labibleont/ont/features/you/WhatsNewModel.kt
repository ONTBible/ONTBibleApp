package com.labibleont.ont.features.you

import androidx.annotation.StringRes
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.MenuBook
import androidx.compose.material.icons.automirrored.filled.Notes
import androidx.compose.material.icons.filled.FilterList
import androidx.compose.material.icons.filled.FilterNone
import androidx.compose.material.icons.filled.Language
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.lifecycle.ViewModel
import com.labibleont.ont.features.R

public data class ReleaseHighlight(val icon: ImageVector, @StringRes val title: Int, @StringRes val text: Int)

/**
 * Ce qu'une version apporte, en quelques lignes (iOS `ReleaseNotes`, #1195).
 *
 * Chaque version livrée a les siennes : une épreuve rougit si celle de
 * `versionName` n'en a pas. **Une ligne n'y entre que si elle est vraie sur
 * Android** : « la fiche entière en une capture » d'iOS n'y est pas, la capture
 * défilante du système s'arrête après un peu plus de deux écrans (#1183).
 */
public data class ReleaseNotes(val version: String, val highlights: List<ReleaseHighlight>) {
    public companion object {
        private val all = listOf(
            ReleaseNotes(
                "1.1.0",
                listOf(
                    ReleaseHighlight(Icons.AutoMirrored.Filled.MenuBook, R.string.whats_new_greek_title, R.string.whats_new_greek_text),
                    ReleaseHighlight(Icons.Filled.FilterList, R.string.whats_new_filters_title, R.string.whats_new_filters_text),
                    ReleaseHighlight(Icons.AutoMirrored.Filled.Notes, R.string.whats_new_paragraphs_title, R.string.whats_new_paragraphs_text),
                    ReleaseHighlight(Icons.Filled.Language, R.string.whats_new_languages_title, R.string.whats_new_languages_text),
                    ReleaseHighlight(Icons.Filled.FilterNone, R.string.whats_new_groups_title, R.string.whats_new_groups_text),
                ),
            ),
        )

        public fun of(version: String): ReleaseNotes? = all.firstOrNull { it.version == version }
    }
}

/** La dernière version dont le lecteur a vu les nouveautés. */
public interface LastSeenRelease {
    public var version: String?
}

/**
 * L'écran « Nouveautés », une fois par version, à la première ouverture qui
 * suit la mise à jour (#1195).
 *
 * @param hasReadBefore l'app avait déjà servi avant ce lancement. Qui vient de
 * l'installer n'a pas d'avant : tout lui est nouveau.
 * @param mayInterrupt faux pendant les épreuves et les captures. Rien n'est
 * alors montré **ni retenu**.
 */
public class WhatsNewModel(
    private val version: String,
    hasReadBefore: Boolean,
    mayInterrupt: Boolean,
    private val lastSeen: LastSeenRelease,
) : ViewModel() {

    /** Ce qui reste à montrer. */
    public var pending: ReleaseNotes? by mutableStateOf(null)
        private set

    public var isShown: Boolean by mutableStateOf(false)
        private set

    init {
        if (mayInterrupt) {
            val seen = lastSeen.version
            val notes = ReleaseNotes.of(version)
            if (seen != version && (hasReadBefore || seen != null) && notes != null) {
                pending = notes
            } else {
                lastSeen.version = version
            }
        }
    }

    /** À appeler une fois l'ouverture jouée. Vrai s'il y a quelque chose à lire. */
    public fun showIfPending(): Boolean {
        isShown = pending != null
        return isShown
    }

    /**
     * Retenu à la fermeture, et non à l'affichage : une app quittée avant n'a
     * peut-être rien montré.
     */
    public fun close() {
        isShown = false
        pending = null
        lastSeen.version = version
    }
}

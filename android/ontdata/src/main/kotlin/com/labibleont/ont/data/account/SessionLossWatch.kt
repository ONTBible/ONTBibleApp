package com.labibleont.ont.data.account

import android.content.Context
import com.labibleont.ont.kit.account.Session

/**
 * **Une session attendue et absente est perdue**, et le lecteur doit le savoir
 * (iOS #1068, #1062).
 *
 * Le 25 décembre 2026, un appareil a perdu sa session sans rien dire : un
 * renouvellement refusé efface le coffre, et la synchronisation s'arrêtait en
 * silence. Rien ne distinguait cette perte d'un départ voulu, puisque les deux
 * vident le même coffre.
 *
 * La marque vit donc **hors du coffre** : elle doit survivre à la perte de ce
 * qu'elle surveille.
 *
 * - posée à la connexion, et à chaque lancement où une session existe : les
 *   lecteurs déjà connectés sont couverts dès la mise à jour ;
 * - retirée au départ voulu, à l'effacement du compte, et quand le lecteur a
 *   répondu à l'annonce, qui ne revient donc pas au lancement suivant.
 *
 * **Un coffre illisible n'annonce rien** : Keystore en défaut, clé maîtresse
 * invalidée. On ne sait pas s'il reste une session, donc on ne conclut pas.
 */
public class SessionLossWatch(
    private val expected: ExpectedSessionStore,
    private val vaultReadable: () -> Boolean,
    private val session: () -> Session?,
) {
    /** Au lancement : vrai s'il faut annoncer une perte. */
    public fun atLaunch(): Boolean {
        if (session() != null) {
            expected.expectsSession = true
            return false
        }
        return isLost()
    }

    /**
     * Après une synchronisation : vrai si elle s'est terminée sur une session
     * effacée — le serveur a refusé le renouvellement pendant l'échange.
     */
    public fun afterSync(): Boolean = isLost()

    public fun signedIn() {
        expected.expectsSession = true
    }

    /** Déconnexion demandée, ou compte effacé : rien à annoncer. */
    public fun leftOnPurpose() {
        expected.expectsSession = false
    }

    /** Le lecteur a lu l'annonce : elle ne revient pas au lancement suivant. */
    public fun acknowledged() {
        expected.expectsSession = false
    }

    private fun isLost(): Boolean = expected.expectsSession && vaultReadable() && session() == null
}

/** Où vit la marque : n'importe où, sauf dans le coffre qu'elle surveille. */
public interface ExpectedSessionStore {
    public var expectsSession: Boolean
}

/** Des préférences ordinaires, en clair : la marque ne dit rien de secret. */
public class PreferencesExpectedSessionStore(context: Context) : ExpectedSessionStore {
    private val prefs = context.getSharedPreferences("session-attendue", Context.MODE_PRIVATE)

    override var expectsSession: Boolean
        get() = prefs.getBoolean(KEY, false)
        set(value) {
            prefs.edit().putBoolean(KEY, value).apply()
        }

    private companion object {
        const val KEY = "expects_session"
    }
}

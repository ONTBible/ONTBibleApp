package com.labibleont.ont.data.account

import com.labibleont.ont.kit.account.Session

/**
 * Ce que le service de compte demande au coffre : lire, écrire, effacer une
 * session. Rien d'autre.
 *
 * ## Pourquoi cette interface existe
 *
 * `CoffreDeJetons` ouvre `EncryptedSharedPreferences` avec une clé du Keystore :
 * il exige un `Context` Android, et ne se construit dans aucune épreuve JVM.
 * Sans cette interface, la règle la plus délicate du compte — **un seul
 * rafraîchissement à la fois** — n'aurait pu s'éprouver que sur un appareil.
 *
 * Ajoutée le 10 décembre 2026 avec le registre des droits, qui a fait de
 * `ServiceDeCompte` l'unique chemin de rafraîchissement. Voir
 * `UnSeulRafraichissementTest`.
 */
public interface CoffreDeSession {
    /** La session gardée, ou `null` — jamais une exception. */
    public fun lire(): Session?

    public fun ecrire(session: Session)

    /** Efface la session, et tout ce qui l'accompagne. */
    public fun effacer()
}

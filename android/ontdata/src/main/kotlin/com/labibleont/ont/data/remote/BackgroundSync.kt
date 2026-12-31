package com.labibleont.ont.data.remote

import com.labibleont.ont.kit.ports.Reporter

/**
 * **Une passe de la tâche de fond** : le corpus, puis les langues sources, et
 * la réponse à une seule question — faut-il que l'app ouverte relise son disque ?
 *
 * Le pendant du corps de `CorpusRefresh.handle` d'iOS, étendu aux sources par
 * décision d'iOS du 24 décembre 2026 (« un WorkManager à 12 h qui synchronise
 * corpus ET sources, puis oublier() et les signaux des modèles ») : la tâche de
 * fond d'iOS ne synchronise que le corpus, ses sources ne bougeant qu'au
 * lancement.
 *
 * ## Pourquoi ici, et pas dans le `Worker`
 *
 * Le `Worker` vit dans `app`, qui n'a pas d'épreuves JVM, et un `Worker` ne se
 * construit pas sans `Context`. Ce qui décide — qui remonte quoi, quand oublier
 * — tient sans Android ; on l'éprouve donc ici, avec des doublures
 * (`BackgroundSyncTest`). Le `Worker` ne fait plus que brancher les vrais
 * téléchargeurs.
 */
public object BackgroundSync {

    /**
     * Synchronise le corpus puis les sources, **l'un n'empêchant jamais
     * l'autre** : une panne du corpus laisse les sources se mettre à jour, et
     * inversement. Rend `true` quand quelque chose de neuf est posé.
     *
     * « Rien de neuf » et le réseau absent ne sont pas des erreurs : ils ne
     * laissent qu'une miette, ou rien.
     */
    public fun run(
        syncCorpus: () -> Int,
        syncSources: () -> SourcesUpdater.Result,
        reporter: Reporter,
    ): Boolean {
        val replacedCorpusFiles = runCatching(syncCorpus)
            .onFailure { reporter.report(it, "synchronisation du corpus") }
            .getOrDefault(0)
        val sources = runCatching(syncSources)
            .onSuccess { reportSources(it, reporter) }
            .onFailure { reporter.report(it, "synchronisation des sources") }
            .getOrNull()
        return shouldReload(replacedCorpusFiles, sources)
    }

    /**
     * Faut-il oublier les caches et prévenir les modèles ?
     *
     * Oui dès qu'un fichier du corpus est remplacé (iOS : `if neufs > 0 {
     * onUpdate() }`) ou qu'une génération de sources est désignée. Les sources
     * ne s'oublient jamais seules : fiches et sources basculent dans le même
     * geste, sans quoi les cibles de la feuille viseraient, le temps d'un
     * relancement, des fiches d'une autre génération (`noach` / `noaḥ`).
     */
    public fun shouldReload(replacedCorpusFiles: Int, sources: SourcesUpdater.Result?): Boolean =
        replacedCorpusFiles > 0 || sources is SourcesUpdater.Result.Installed

    /**
     * Ce qu'un résultat des sources laisse derrière lui : une miette pour le
     * repos et le réseau absent, une remontée pour tout autre refus — une garde
     * qui refuse sans le dire est un gel programmé (iOS `refreshSources`).
     */
    public fun reportSources(result: SourcesUpdater.Result, reporter: Reporter) {
        if (result.isRefusal && result != SourcesUpdater.Result.ManifestUnreachable) {
            reporter.report(IllegalStateException("sources : $result"), "synchronisation des sources")
        } else {
            reporter.breadcrumb("synchronisation des sources : $result")
        }
    }
}

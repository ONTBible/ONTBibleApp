package com.labibleont.ont.kit.reader

/**
 * Ce qu'un geste vient de fermer dans Récents : de quoi le nommer, et le
 * rouvrir (#1123).
 *
 * **La liste de ce qui est parti, pas une copie de tout l'état.** Le message
 * reste quelques secondes, et la lecture continue d'écrire dans l'onglet actif
 * pendant ce temps : remettre l'état d'avant effacerait ce qui s'est passé
 * depuis.
 */
public class ReadingTabsRemoval private constructor(
    internal val before: ReadingTabs,
    internal val after: ReadingTabs,
    internal val closedTabIds: Set<String>,
    internal val deletedGroupIds: Set<String>,
) {
    public val closedTabCount: Int get() = closedTabIds.size
    public val deletesAGroup: Boolean get() = deletedGroupIds.isNotEmpty()

    public companion object {
        /** `null` quand rien n'est parti : on ne confirme pas un geste sans effet. */
        public fun between(before: ReadingTabs, after: ReadingTabs): ReadingTabsRemoval? {
            val tabs = before.tabIds - after.tabIds
            val groups = before.groups.map { it.id }.toSet() - after.groups.map { it.id }.toSet()
            return if (tabs.isEmpty() && groups.isEmpty()) null else ReadingTabsRemoval(before, after, tabs, groups)
        }

        private val ReadingTabs.tabIds: Set<String> get() = groups.flatMap { it.tabs }.map { it.id }.toSet()
    }
}

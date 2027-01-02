package com.labibleont.ont.kit.reader

/**
 * Ce que Récents montre : les passages du corpus, ou les ḥuqqot (iOS #1286).
 * Les deux partagent les mêmes groupes ; on n'en voit qu'un à la fois.
 */
public enum class RecentsShelf {
    CORPUS,
    CHUQQOT,
    ;

    public fun holds(tab: ReadingTab): Boolean = of(tab) == this

    /** La carte que le liseré doré entoure. */
    public fun tabInReading(group: ReadingTabGroup): ReadingTab? = when (this) {
        CORPUS -> group.activeTab
        CHUQQOT -> group.chuqqahInReading
    }

    public companion object {
        public fun of(tab: ReadingTab): RecentsShelf = if (tab.chuqqahId == null) CORPUS else CHUQQOT
    }
}

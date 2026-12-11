package com.labibleont.ont.kit.reader

import java.util.UUID

/*
 * Récents — les onglets de lecture, en groupes (iOS #608, `ReadingTabs`).
 *
 * Le domaine pur : des valeurs immuables, et chaque geste rend un nouvel état.
 * Porté cas pour cas depuis iOS, épreuves comprises (`ReadingTabsTest`).
 *
 * - un **groupe principal**, au nom vide, qu'on ne supprime pas ;
 * - `open` ajoute **toujours** un onglet, qui devient l'actif — un résultat de
 *   recherche, un livre ouvert depuis le sommaire, la carte « + » ;
 * - `follow` fait suivre l'actif à la lecture, et en crée un s'il n'y en a pas ;
 * - fermer l'actif désigne le suivant, sinon le précédent, sinon rien.
 */

public data class ReadingTab(
    val id: String = UUID.randomUUID().toString(),
    val bookId: String,
    val chapterId: String,
    val verse: Int?,
    val openedAt: Long,
)

public data class ReadingTabGroup(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val tabs: List<ReadingTab> = emptyList(),
    val activeTabId: String? = null,
    val createdAt: Long,
) {
    /** Le principal est le seul au nom vide. */
    val isMain: Boolean get() = name.isEmpty()
    val activeTab: ReadingTab? get() = tabs.firstOrNull { it.id == activeTabId }
}

public class ReadingTabs private constructor(
    public val groups: List<ReadingTabGroup>,
    public val currentGroupId: String,
) {
    public val current: ReadingTabGroup
        get() = groups.firstOrNull { it.id == currentGroupId } ?: groups.first()

    private fun withCurrent(transform: (ReadingTabGroup) -> ReadingTabGroup): ReadingTabs =
        ReadingTabs(groups.map { if (it.id == current.id) transform(it) else it }, currentGroupId)

    /** Un nouvel onglet, qui devient l'actif. Rend aussi son identifiant. */
    public fun open(bookId: String, chapterId: String, verse: Int?, now: Long): Pair<ReadingTabs, String> {
        val tab = ReadingTab(bookId = bookId, chapterId = chapterId, verse = verse, openedAt = now)
        return withCurrent { it.copy(tabs = it.tabs + tab, activeTabId = tab.id) } to tab.id
    }

    /** L'actif suit la lecture ; sans actif, la lecture en devient un. */
    public fun follow(bookId: String, chapterId: String, verse: Int?, now: Long): ReadingTabs {
        val actif = current.activeTab ?: return open(bookId, chapterId, verse, now).first
        return withCurrent { g ->
            g.copy(tabs = g.tabs.map { if (it.id == actif.id) it.copy(bookId = bookId, chapterId = chapterId, verse = verse) else it })
        }
    }

    public fun activate(tabId: String): ReadingTabs =
        if (current.tabs.none { it.id == tabId }) this else withCurrent { it.copy(activeTabId = tabId) }

    public fun close(tabId: String): ReadingTabs {
        val g = current
        val t = g.tabs.indexOfFirst { it.id == tabId }
        if (t < 0) return this
        val reste = g.tabs.filterIndexed { i, _ -> i != t }
        val actif = when {
            g.activeTabId != tabId -> g.activeTabId
            reste.isEmpty() -> null
            else -> reste[minOf(t, reste.size - 1)].id
        }
        return withCurrent { it.copy(tabs = reste, activeTabId = actif) }
    }

    public fun closeAll(): ReadingTabs = withCurrent { it.copy(tabs = emptyList(), activeTabId = null) }

    /** Un groupe neuf, qui devient le courant. Un nom vide est réservé au principal. */
    public fun addGroup(named: String, now: Long): Pair<ReadingTabs, String?> {
        val nom = named.trim()
        if (nom.isEmpty()) return this to null
        val g = ReadingTabGroup(name = nom, createdAt = now)
        return ReadingTabs(groups + g, g.id) to g.id
    }

    public fun select(groupId: String): ReadingTabs =
        if (groups.none { it.id == groupId }) this else ReadingTabs(groups, groupId)

    public fun rename(groupId: String, to: String): ReadingTabs {
        val nom = to.trim()
        val g = groups.firstOrNull { it.id == groupId } ?: return this
        if (nom.isEmpty() || g.isMain) return this
        return ReadingTabs(groups.map { if (it.id == groupId) it.copy(name = nom) else it }, currentGroupId)
    }

    /** Jamais le principal ; supprimer le courant ramène au principal. */
    public fun delete(groupId: String): ReadingTabs {
        val g = groups.firstOrNull { it.id == groupId } ?: return this
        if (g.isMain) return this
        val reste = groups - g
        val courant = if (currentGroupId == groupId) (reste.firstOrNull { it.isMain } ?: reste.first()).id else currentGroupId
        return ReadingTabs(reste, courant)
    }

    override fun equals(other: Any?): Boolean =
        other is ReadingTabs && other.groups == groups && other.currentGroupId == currentGroupId

    override fun hashCode(): Int = 31 * groups.hashCode() + currentGroupId.hashCode()

    public companion object {
        public fun initial(now: Long): ReadingTabs {
            val main = ReadingTabGroup(name = "", createdAt = now)
            return ReadingTabs(listOf(main), main.id)
        }

        /**
         * **Un fichier abîmé se répare à la lecture** : sans groupe, un
         * principal neuf ; un groupe courant disparu, le premier.
         */
        public fun repaired(groups: List<ReadingTabGroup>, currentGroupId: String?, now: Long): ReadingTabs {
            val g = groups.ifEmpty { listOf(ReadingTabGroup(name = "", createdAt = now)) }
            val courant = currentGroupId?.takeIf { id -> g.any { it.id == id } } ?: g.first().id
            return ReadingTabs(g, courant)
        }
    }
}

/** Le port de stockage — `FileReadingTabsStore` dans `ontdata`. */
public interface ReadingTabsRepository {
    public val tabs: ReadingTabs
    public fun save(tabs: ReadingTabs)
}

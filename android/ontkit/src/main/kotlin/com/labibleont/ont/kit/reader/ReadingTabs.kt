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
 * - fermer l'actif désigne le suivant, sinon le précédent, sinon rien ;
 * - une ḥuqqah a sa carte, une par groupe, jamais active (#1288).
 */

/** Le « livre » sous lequel une carte de ḥuqqah est rangée, comme iOS. */
private const val CHUQQOT_SHELF = "chuqqot"

public data class ReadingTab(
    val id: String = UUID.randomUUID().toString(),
    val bookId: String,
    val chapterId: String,
    val verse: Int?,
    val openedAt: Long,
    /** Épinglé : « fermer les autres » l'épargne (iOS #636). */
    val isPinned: Boolean = false,
    /**
     * La dernière fois qu'on y est entré. Nul : jamais rouvert depuis
     * [openedAt], ou un fichier d'avant ce tri (#1270).
     */
    val reopenedAt: Long? = null,
    /** Voir [ReadingPosition.depth]. */
    val depth: Double? = null,
) {
    val lastOpenedAt: Long get() = reopenedAt ?: openedAt

    /** La profondeur à laquelle la carte montre la page, donc celle où elle se rouvre. */
    val arrivalDepth: Double get() = depth ?: 0.0

    /** La ḥuqqah que cette carte tient, ou `null` pour un passage de la Bible. */
    val chuqqahId: String? get() = chapterId.takeIf { bookId == CHUQQOT_SHELF }

    /** Faux pour une ḥuqqah : elle n'a qu'une carte par groupe (iOS #1290). */
    val canBeDuplicated: Boolean get() = chuqqahId == null

    /** La Bible ne reprend qu'un chapitre : une ḥuqqah n'est jamais la carte active. */
    internal val canBeActive: Boolean get() = chuqqahId == null
}

/** L'ordre dans lequel « Trier par » range les onglets, **et les garde** (#1270). */
public enum class ReadingTabOrder {
    /** Le dernier où l'on est entré en premier. */
    LAST_OPENED,

    /** La carte créée le plus récemment en premier, rouverte depuis ou non. */
    DATE_ADDED,

    /** L'ordre des livres du corpus, puis des unités, puis des versets. */
    CANON,

    /** L'ordre du lecteur : celui où il a posé ses cartes à la main. */
    MANUAL,
}

public data class ReadingTabGroup(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val tabs: List<ReadingTab> = emptyList(),
    val activeTabId: String? = null,
    val createdAt: Long,
    /**
     * Le tri que le groupe garde — « Dernière ouverture » tant que le lecteur
     * n'en a pas choisi un autre (Gloire, 1/01/27).
     */
    val order: ReadingTabOrder = ReadingTabOrder.LAST_OPENED,
) {
    /** Le principal est le seul au nom vide. */
    val isMain: Boolean get() = name.isEmpty()
    val activeTab: ReadingTab? get() = tabs.firstOrNull { it.id == activeTabId }

    /**
     * **La ḥuqqah en lecture** : la dernière ouverte (iOS #1292). Rien à retenir
     * de plus que les dates, et la fermer désigne d'elle-même la précédente.
     */
    val chuqqahInReading: ReadingTab? get() = tabs.filter { it.chuqqahId != null }.maxByOrNull { it.lastOpenedAt }
    internal val firstTabForTheBible: String? get() = tabs.firstOrNull { it.canBeActive }?.id

    /**
     * Tant que la carte est déjà la dernière ouverte, rien ne change, donc
     * rien ne s'enregistre.
     */
    internal fun markOpened(tabId: String, now: Long): ReadingTabGroup {
        val opened = tabs.firstOrNull { it.id == tabId }?.lastOpenedAt ?: return this
        val latestOther = tabs.filter { it.id != tabId }.maxOfOrNull { it.lastOpenedAt } ?: return this
        if (opened > latestOther) return this
        return copy(tabs = tabs.map { if (it.id == tabId) it.copy(reopenedAt = now) else it })
    }

    internal fun sorted(bookRank: Map<String, Int>): ReadingTabGroup {
        val comparator: Comparator<ReadingTab> = when (order) {
            ReadingTabOrder.MANUAL -> return this
            ReadingTabOrder.LAST_OPENED -> compareByDescending { it.lastOpenedAt }
            ReadingTabOrder.DATE_ADDED -> compareByDescending { it.openedAt }
            ReadingTabOrder.CANON -> {
                // Sans la place des livres, trier mélangerait tout.
                if (bookRank.isEmpty()) return this
                compareBy<ReadingTab> { bookRank[it.bookId] ?: Int.MAX_VALUE }
                    .then { a, b -> naturalCompare(a.chapterId, b.chapterId) }
                    .thenBy { it.verse ?: 0 }
            }
        }
        return copy(tabs = tabs.sortedWith(comparator))
    }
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
    public fun open(bookId: String, chapterId: String, verse: Int?, now: Long, depth: Double? = null): Pair<ReadingTabs, String> {
        val tab = ReadingTab(bookId = bookId, chapterId = chapterId, verse = verse, openedAt = now, depth = depth)
        return withCurrent { it.copy(tabs = it.tabs + tab, activeTabId = tab.id) } to tab.id
    }

    /** L'actif suit la lecture ; sans actif, la lecture en devient un. *
     * Ce n'est pas une ouverture : la place s'écrit aussi au lancement, ou
     * quand une page se prépare sans se montrer. Voir [enterActiveTab].
     */
    public fun follow(bookId: String, chapterId: String, verse: Int?, now: Long, depth: Double? = null): ReadingTabs {
        val actif = current.activeTab ?: return open(bookId, chapterId, verse, now, depth).first
        return withCurrent { g ->
            g.copy(tabs = g.tabs.map { if (it.id == actif.id) it.copy(bookId = bookId, chapterId = chapterId, verse = verse, depth = depth) else it })
        }
    }

    /**
     * Une ḥuqqah lue a sa carte, une seule par groupe : la relire la retrouve.
     * [block] est nul à l'ouverture, avant tout défilement : la place d'avant
     * est gardée. La carte active ne bouge pas, c'est celle de la Bible.
     */
    public fun followChuqqah(id: String, block: Int?, now: Long): ReadingTabs {
        val card = current.tabs.firstOrNull { it.chuqqahId == id }
            ?: return withCurrent {
                it.copy(tabs = it.tabs + ReadingTab(bookId = CHUQQOT_SHELF, chapterId = id, verse = block, openedAt = now))
            }
        return withCurrent { g ->
            val tabs = if (block == null) g.tabs else g.tabs.map { if (it.id == card.id) it.copy(verse = block) else it }
            g.copy(tabs = tabs).markOpened(card.id, now)
        }
    }

    public fun activate(tabId: String): ReadingTabs =
        if (current.tabs.none { it.id == tabId && it.canBeActive }) this
        else withCurrent { it.copy(activeTabId = tabId) }

    /**
     * Le lecteur entre dans la page de la carte active : elle est à l'écran.
     * C'est la seule chose que « Dernière ouverture » retient (iOS #1281).
     */
    public fun enterActiveTab(now: Long): ReadingTabs {
        val active = current.activeTab ?: return this
        return withCurrent { it.markOpened(active.id, now) }
    }

    public fun close(tabId: String): ReadingTabs {
        val g = current
        val t = g.tabs.indexOfFirst { it.id == tabId }
        if (t < 0) return this
        val reste = g.tabs.filterIndexed { i, _ -> i != t }
        val actif = when {
            g.activeTabId != tabId -> g.activeTabId
            reste.isEmpty() -> null
            else -> (reste.drop(t).firstOrNull { it.canBeActive } ?: reste.take(t).lastOrNull { it.canBeActive })?.id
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

    // ── Récents à la Safari (iOS #636) ─────────────────────────────────
    //
    // Une **sélection** peut tenir des onglets de plusieurs groupes : fermer,
    // déplacer et épingler cherchent dans tous les groupes, pas seulement le
    // courant.

    private fun mapGroups(transform: (ReadingTabGroup) -> ReadingTabGroup): ReadingTabs =
        ReadingTabs(groups.map(transform), currentGroupId)

    /** Retire [ids] d'un groupe ; un actif retiré passe la main au premier restant. */
    private fun ReadingTabGroup.without(ids: Set<String>): ReadingTabGroup {
        if (tabs.none { it.id in ids }) return this
        val reste = tabs.filter { it.id !in ids }
        val actif = if (activeTabId != null && activeTabId in ids) reste.firstOrNull { it.canBeActive }?.id else activeTabId
        return copy(tabs = reste, activeTabId = actif)
    }

    /** Ferme une sélection, prise dans tous les groupes. */
    public fun close(ids: Set<String>): ReadingTabs = mapGroups { it.without(ids) }

    /** Ferme tous les onglets du groupe courant sauf [tabId] — et les épinglés. */
    public fun closeOthers(tabId: String, among: Set<String>? = null): ReadingTabs {
        val g = current
        if (g.tabs.none { it.id == tabId }) return this
        // `among` : les cartes qu'on voit. Les autres ne bougent pas.
        val reste = g.tabs.filter { it.id == tabId || it.isPinned || (among != null && it.id !in among) }
        val actif = g.activeTabId?.takeIf { a -> reste.any { it.id == a } }
            ?: tabId.takeIf { g.activeTabId != null && reste.any { it.id == tabId && it.canBeActive } }
            ?: reste.firstOrNull { it.canBeActive }?.id
        return withCurrent { it.copy(tabs = reste, activeTabId = actif) }
    }

    /** Épingle ou désépingle un onglet, dans quelque groupe qu'il soit. */
    public fun setPinned(tabId: String, pinned: Boolean): ReadingTabs =
        mapGroups { g -> g.copy(tabs = g.tabs.map { if (it.id == tabId) it.copy(isPinned = pinned) else it }) }

    /** Une copie rangée juste après l'original, sans changer l'actif. */
    public fun duplicate(tabId: String, now: Long): Pair<ReadingTabs, String?> {
        val g = current
        val t = g.tabs.indexOfFirst { it.id == tabId }
        if (t < 0) return this to null
        val o = g.tabs[t]
        if (!o.canBeDuplicated) return this to null
        val copie = ReadingTab(
            bookId = o.bookId, chapterId = o.chapterId, verse = o.verse, openedAt = now,
            reopenedAt = o.lastOpenedAt, depth = o.depth,
        )
        val tabs = g.tabs.toMutableList().apply { add(t + 1, copie) }
        return withCurrent { it.copy(tabs = tabs) } to copie.id
    }

    /**
     * Glisser-déposer : la destination se compte **après** le retrait. Ranger à
     * la main met fin au tri ; reposer la carte à sa place ne range rien.
     */
    public fun move(tabId: String, to: Int): ReadingTabs {
        val g = current
        val t = g.tabs.indexOfFirst { it.id == tabId }
        if (t < 0) return this
        val tabs = g.tabs.toMutableList()
        val tab = tabs.removeAt(t)
        val place = to.coerceIn(0, tabs.size)
        if (place == t) return this
        tabs.add(place, tab)
        return withCurrent { it.copy(tabs = tabs, order = ReadingTabOrder.MANUAL) }
    }

    /**
     * Déplace une sélection vers un groupe — le courant compris. Ceux qui y
     * sont déjà ne bougent pas ; les autres arrivent à la fin, dans l'ordre de
     * leurs groupes puis de leurs places. Le groupe courant ne change pas.
     */
    public fun move(ids: Set<String>, toGroup: String): ReadingTabs {
        val destination = groups.firstOrNull { it.id == toGroup } ?: return this
        val partants = groups.filter { it.id != toGroup }.flatMap { g -> g.tabs.filter { it.id in ids } }
        if (partants.isEmpty()) return this
        return mapGroups { g ->
            when (g.id) {
                destination.id -> g.copy(tabs = g.tabs + partants, activeTabId = g.activeTabId ?: partants.firstOrNull { it.canBeActive }?.id)
                else -> g.without(ids)
            }
        }
    }

    /**
     * Trier le groupe courant, **et garder ce tri**. [bookRank] donne la place
     * de chaque livre dans le corpus ; un livre inconnu passe après les autres.
     */
    public fun arrange(by: ReadingTabOrder, bookRank: Map<String, Int> = emptyMap()): ReadingTabs =
        withCurrent { it.copy(order = by).sorted(bookRank) }

    /** Chaque groupe trié le reste, quoi qu'on y ait ouvert ou déplacé. */
    public fun keepSorted(bookRank: Map<String, Int>): ReadingTabs = mapGroups { it.sorted(bookRank) }

    /**
     * Réordonne les groupes, à la façon de `List.onMove` : la destination se
     * compte avant le retrait. Le principal reste toujours en tête.
     */
    public fun moveGroups(fromIndices: Set<Int>, toIndex: Int): ReadingTabs {
        val partants = fromIndices.sorted().map { groups[it] }
        val avant = fromIndices.count { it < toIndex }
        val reste = groups.filterIndexed { i, _ -> i !in fromIndices }.toMutableList()
        reste.addAll((toIndex - avant).coerceIn(0, reste.size), partants)
        val principal = reste.indexOfFirst { it.isMain }
        if (principal > 0) reste.add(0, reste.removeAt(principal))
        return ReadingTabs(reste, currentGroupId)
    }

    /**
     * **Rouvrir ce qu'un geste a fermé** (#1123) : les groupes à leur rang, les
     * onglets à leur place, l'onglet en lecture et le groupe courant d'avant.
     *
     * Les deux derniers ne reviennent que s'ils sont encore ceux que le geste
     * avait désignés : le lecteur qui a changé de groupe ou ouvert un onglet
     * depuis garde son choix.
     */
    public fun reopen(removal: ReadingTabsRemoval): ReadingTabs {
        val reopened = groups.toMutableList()
        removal.before.groups.forEachIndexed { rank, group ->
            if (group.id in removal.deletedGroupIds && reopened.none { it.id == group.id }) {
                reopened.add(minOf(rank, reopened.size), group)
            }
        }
        for (group in removal.before.groups) {
            if (group.id in removal.deletedGroupIds) continue
            val g = reopened.indexOfFirst { it.id == group.id }
            if (g < 0) continue
            val tabs = reopened[g].tabs.toMutableList()
            group.tabs.forEachIndexed { place, tab ->
                // Une ḥuqqah relue entre-temps a déjà sa carte, sous un autre identifiant.
                val held = tabs.any { it.id == tab.id || (tab.chuqqahId != null && it.chuqqahId == tab.chuqqahId) }
                if (tab.id in removal.closedTabIds && !held) tabs.add(minOf(place, tabs.size), tab)
            }
            val designated = removal.after.groups.firstOrNull { it.id == group.id }?.activeTabId
            val untouched = reopened[g].activeTabId == designated && tabs.any { it.id == group.activeTabId }
            reopened[g] = reopened[g].copy(tabs = tabs, activeTabId = if (untouched) group.activeTabId else reopened[g].activeTabId)
        }
        val next = ReadingTabs(reopened, currentGroupId)
        return if (currentGroupId == removal.after.currentGroupId) next.select(removal.before.currentGroupId) else next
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
            val g = groups.ifEmpty { listOf(ReadingTabGroup(name = "", createdAt = now)) }.map { grp ->
                // Un groupe qui a des onglets en a toujours un actif, et c'est
                // l'un des siens : le premier (iOS #636).
                if (grp.activeTab?.canBeActive == true) grp else grp.copy(activeTabId = grp.firstTabForTheBible)
            }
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

/** L'ordre naturel de `localizedStandardCompare` : « bereshit-2 » avant « bereshit-10 ». */
internal fun naturalCompare(a: String, b: String): Int {
    val morceaux = Regex("""\d+|\D+""")
    val x = morceaux.findAll(a).map { it.value }.toList()
    val y = morceaux.findAll(b).map { it.value }.toList()
    for (i in 0 until minOf(x.size, y.size)) {
        val (p, q) = x[i] to y[i]
        val c = if (p[0].isDigit() && q[0].isDigit()) p.toBigInteger().compareTo(q.toBigInteger()) else p.compareTo(q, ignoreCase = true)
        if (c != 0) return c
    }
    return x.size - y.size
}

package com.labibleont.ont.features.recents

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import com.labibleont.ont.kit.reader.ReadingTabGroup
import com.labibleont.ont.kit.reader.ReadingTabOrder
import com.labibleont.ont.kit.reader.ReadingTabs
import com.labibleont.ont.kit.reader.ReadingTabsRemoval
import com.labibleont.ont.kit.reader.ReadingTabsRepository
import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow

/**
 * Récents à l'écran : l'état des onglets, et chaque geste enregistré aussitôt
 * (iOS #608, `RecentsModel`). Un geste qui ne change rien n'écrit rien.
 */
public class RecentsModel(
    private val store: ReadingTabsRepository,
    private val maintenant: () -> Long = System::currentTimeMillis,
) : ViewModel() {

    public var tabs: ReadingTabs by mutableStateOf(store.tabs.keepSorted(emptyMap()))
        private set

    public val current: ReadingTabGroup get() = tabs.current

    /** La place de chaque livre dans le corpus, pour garder l'ordre du canon. */
    public var bookRank: Map<String, Int> = emptyMap()
        set(value) {
            if (field == value) return
            field = value
            change(tabs)
        }

    private fun change(next: ReadingTabs) {
        val suivant = next.keepSorted(bookRank)
        if (suivant == tabs) return
        tabs = suivant
        store.save(suivant)
    }

    /**
     * Ce qui vient d'être fermé, pour l'annoncer et pouvoir le rouvrir. Un flux
     * sans mémoire : une rotation d'écran ne redit pas un message passé.
     */
    public val removals: SharedFlow<ReadingTabsRemoval> get() = _removals
    private val _removals = MutableSharedFlow<ReadingTabsRemoval>(extraBufferCapacity = 1, onBufferOverflow = BufferOverflow.DROP_OLDEST)

    private fun remove(suivant: ReadingTabs) {
        val before = tabs
        change(suivant)
        ReadingTabsRemoval.between(before, tabs)?.let(_removals::tryEmit)
    }

    public fun reopen(removal: ReadingTabsRemoval): Unit = change(tabs.reopen(removal))

    public fun open(bookId: String, chapterId: String, verse: Int?) {
        change(tabs.open(bookId, chapterId, verse, maintenant()).first)
    }

    public fun follow(bookId: String, chapterId: String, verse: Int?, depth: Double? = null) {
        change(tabs.follow(bookId, chapterId, verse, maintenant(), depth))
    }

    public fun followChuqqah(id: String, block: Int?): Unit = change(tabs.followChuqqah(id, block, maintenant()))

    public fun activate(tabId: String): Unit = change(tabs.activate(tabId))

    public fun enterActiveTab(): Unit = change(tabs.enterActiveTab(maintenant()))
    public fun close(tabId: String): Unit = remove(tabs.close(tabId))
    public fun closeAll(): Unit = remove(tabs.closeAll())
    public fun addGroup(named: String): Unit = change(tabs.addGroup(named, maintenant()).first)
    public fun select(groupId: String): Unit = change(tabs.select(groupId))
    public fun delete(groupId: String): Unit = remove(tabs.delete(groupId))

    // ── Récents à la Safari (iOS #636) ─────────────────────────────────

    public fun close(ids: Set<String>): Unit = remove(tabs.close(ids))
    public fun closeOthers(tabId: String, among: Set<String>? = null): Unit = remove(tabs.closeOthers(tabId, among))
    public fun setPinned(tabId: String, pinned: Boolean): Unit = change(tabs.setPinned(tabId, pinned))
    public fun duplicate(tabId: String): Unit = change(tabs.duplicate(tabId, maintenant()).first)
    public fun move(tabId: String, to: Int): Unit = change(tabs.move(tabId, to))
    public fun move(ids: Set<String>, toGroup: String): Unit = change(tabs.move(ids, toGroup))
    public fun arrange(by: ReadingTabOrder): Unit = change(tabs.arrange(by, bookRank))
    public fun rename(groupId: String, to: String): Unit = change(tabs.rename(groupId, to))
    public fun moveGroups(fromIndices: Set<Int>, toIndex: Int): Unit = change(tabs.moveGroups(fromIndices, toIndex))

    /**
     * Un groupe neuf qui **reçoit** des onglets — « Déplacer vers › Nouveau
     * groupe… » ou « Nouveau groupe avec les onglets ouverts ». On reste où l'on
     * était, sauf [andOpen] : on suit alors les onglets dans leur groupe neuf.
     */
    public fun addGroup(named: String, moving: Set<String>, andOpen: Boolean = false) {
        val depart = tabs.currentGroupId
        val (avecGroupe, cree) = tabs.addGroup(named, maintenant())
        cree ?: return
        var suivant = avecGroupe
        if (moving.isNotEmpty()) suivant = suivant.select(depart).move(moving, cree)
        if (andOpen) suivant = suivant.select(cree)
        change(suivant)
    }
}

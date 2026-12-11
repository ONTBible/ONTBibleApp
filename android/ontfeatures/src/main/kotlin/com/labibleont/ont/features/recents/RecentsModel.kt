package com.labibleont.ont.features.recents

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import com.labibleont.ont.kit.reader.ReadingTabGroup
import com.labibleont.ont.kit.reader.ReadingTabs
import com.labibleont.ont.kit.reader.ReadingTabsRepository

/**
 * Récents à l'écran : l'état des onglets, et chaque geste enregistré aussitôt
 * (iOS #608, `RecentsModel`). Un geste qui ne change rien n'écrit rien.
 */
public class RecentsModel(
    private val store: ReadingTabsRepository,
    private val maintenant: () -> Long = System::currentTimeMillis,
) : ViewModel() {

    public var tabs: ReadingTabs by mutableStateOf(store.tabs)
        private set

    public val current: ReadingTabGroup get() = tabs.current

    private fun change(suivant: ReadingTabs) {
        if (suivant == tabs) return
        tabs = suivant
        store.save(suivant)
    }

    public fun open(bookId: String, chapterId: String, verse: Int?) {
        change(tabs.open(bookId, chapterId, verse, maintenant()).first)
    }

    public fun follow(bookId: String, chapterId: String, verse: Int?) {
        change(tabs.follow(bookId, chapterId, verse, maintenant()))
    }

    public fun activate(tabId: String): Unit = change(tabs.activate(tabId))
    public fun close(tabId: String): Unit = change(tabs.close(tabId))
    public fun closeAll(): Unit = change(tabs.closeAll())
    public fun addGroup(named: String): Unit = change(tabs.addGroup(named, maintenant()).first)
    public fun select(groupId: String): Unit = change(tabs.select(groupId))
    public fun delete(groupId: String): Unit = change(tabs.delete(groupId))
}

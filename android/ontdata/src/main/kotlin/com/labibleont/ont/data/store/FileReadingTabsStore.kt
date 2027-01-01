package com.labibleont.ont.data.store

import android.content.Context
import com.labibleont.ont.kit.ports.Reporter
import com.labibleont.ont.kit.ports.SilentReporter
import com.labibleont.ont.kit.reader.ReadingTab
import com.labibleont.ont.kit.reader.ReadingTabGroup
import com.labibleont.ont.kit.reader.ReadingTabOrder
import com.labibleont.ont.kit.reader.ReadingTabs
import com.labibleont.ont.kit.reader.ReadingTabsRepository
import java.io.File
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * Les onglets de Récents, sur le disque de l'appareil (iOS #608,
 * `FileReadingTabsStore`).
 *
 * Local, comme sur iOS : ils ne se synchronisent pas. **Un fichier abîmé se
 * répare à la lecture** — sans groupe, un principal neuf ; un groupe courant
 * disparu, le premier (`ReadingTabs.repaired`) ; illisible, il est mis de côté
 * et l'on repart d'un état neuf, plutôt que de bloquer l'onglet.
 *
 * L'écriture passe par un fichier provisoire renommé : un arrêt au milieu ne
 * laisse jamais un fichier à moitié écrit.
 */
public class FileReadingTabsStore(
    private val fichier: File,
    private val rapporteur: Reporter = SilentReporter,
    private val maintenant: () -> Long = System::currentTimeMillis,
) : ReadingTabsRepository {

    public constructor(context: Context, rapporteur: Reporter = SilentReporter) :
        this(File(context.filesDir, "recents.json"), rapporteur)

    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

    override var tabs: ReadingTabs = lire()
        private set

    override fun save(tabs: ReadingTabs) {
        this.tabs = tabs
        runCatching {
            val provisoire = File(fichier.parentFile, "${fichier.name}.tmp")
            provisoire.writeText(json.encodeToString(Fichier.serializer(), tabs.versFichier()))
            provisoire.renameTo(fichier)
        }.onFailure { rapporteur.report(it, "écriture des onglets de Récents") }
    }

    private fun lire(): ReadingTabs {
        if (!fichier.exists()) return ReadingTabs.initial(maintenant())
        return runCatching {
            val f = json.decodeFromString(Fichier.serializer(), fichier.readText())
            ReadingTabs.repaired(f.groups.map { it.versDomaine() }, f.currentGroupId, maintenant())
        }.getOrElse {
            rapporteur.report(it, "relecture des onglets de Récents")
            fichier.renameTo(File(fichier.parentFile, "recents.illisible.json"))
            ReadingTabs.initial(maintenant())
        }
    }

    @Serializable
    internal data class Fichier(val groups: List<Groupe> = emptyList(), val currentGroupId: String? = null)

    @Serializable
    internal data class Groupe(
        val id: String,
        val name: String,
        val tabs: List<Onglet> = emptyList(),
        val activeTabId: String? = null,
        val createdAt: Long = 0,
        // Absent d'un fichier d'avant le tri : le groupe prend celui par défaut.
        val order: String? = null,
    )

    @Serializable
    internal data class Onglet(
        val id: String,
        val bookId: String,
        val chapterId: String,
        val verse: Int? = null,
        val openedAt: Long = 0,
        // Absent d'un fichier d'avant l'épinglage : rien n'y est épinglé.
        val isPinned: Boolean = false,
        val reopenedAt: Long? = null,
        val depth: Double? = null,
    )

    private fun ReadingTabs.versFichier() = Fichier(
        groups = groups.map { g ->
            Groupe(
                g.id, g.name,
                g.tabs.map { Onglet(it.id, it.bookId, it.chapterId, it.verse, it.openedAt, it.isPinned, it.reopenedAt, it.depth) },
                g.activeTabId, g.createdAt, ORDER_NAMES.getValue(g.order),
            )
        },
        currentGroupId = currentGroupId,
    )

    private fun Groupe.versDomaine() = ReadingTabGroup(
        id = id,
        name = name,
        tabs = tabs.map { ReadingTab(it.id, it.bookId, it.chapterId, it.verse, it.openedAt, it.isPinned, it.reopenedAt, it.depth) },
        // Un actif qui ne désigne plus aucun onglet est oublié.
        activeTabId = activeTabId?.takeIf { a -> tabs.any { it.id == a } },
        createdAt = createdAt,
        order = ORDER_NAMES.entries.firstOrNull { it.value == order }?.key ?: ReadingTabOrder.LAST_OPENED,
    )

    private companion object {
        /** Les noms d'iOS, écrits dans le fichier : renommer un cas n'y change rien. */
        val ORDER_NAMES = mapOf(
            ReadingTabOrder.LAST_OPENED to "lastOpened",
            ReadingTabOrder.DATE_ADDED to "dateAdded",
            ReadingTabOrder.CANON to "canon",
            ReadingTabOrder.MANUAL to "manual",
        )
    }
}

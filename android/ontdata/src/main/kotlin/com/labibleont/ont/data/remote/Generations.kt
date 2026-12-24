package com.labibleont.ont.data.remote

import java.io.File
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.util.UUID

/**
 * **Des générations et un pointeur** — le montage qu'Android emploie là où iOS
 * remplace un dossier d'un seul geste.
 *
 * iOS bascule par `replaceItemAt`, atomique sur APFS. Linux ne sait pas
 * remplacer un dossier non vide d'un seul geste. Chaque génération s'écrit donc
 * dans son propre dossier, `gen-<uuid>`, et le fichier `actif` la désigne. Ce
 * fichier se remplace par un `rename`, qui est atomique : à aucun instant il ne
 * désigne une génération à moitié écrite.
 *
 * Né dans [WorkshopUpdater] (16 décembre 2026), partagé avec [SourcesUpdater]
 * le 24 décembre 2026 : deux écritures de la même bascule finiraient par
 * diverger, et c'est précisément sur la purge — qui efface — qu'un écart
 * coûterait le plus cher.
 *
 * Ce que chaque updater garde pour lui, c'est **la preuve** qu'une génération
 * est complète : le manifeste pour l'atelier, l'estampille pour les sources.
 * D'où [designated], qui rend un nom, et non une génération validée.
 */
internal object Generations {
    const val POINTER: String = "actif"
    private const val PREFIX = "gen-"

    /** Un nom neuf, que rien d'autre ne porte. */
    fun newName(): String = "$PREFIX${UUID.randomUUID()}"

    /**
     * Le nom que le pointeur désigne, ou `null` : pas de pointeur, pointeur
     * illisible, ou nom qui sortirait du dossier.
     */
    fun designated(dir: File): String? {
        val name = runCatching { File(dir, POINTER).readText().trim() }.getOrNull() ?: return null
        return name.takeUnless { it.isEmpty() || it.contains('/') || it.contains("..") }
    }

    /** Le pointeur se remplace par un `rename` : à aucun instant il ne désigne une génération à moitié. */
    fun designate(dir: File, generation: String) {
        val provisional = File(dir, "$POINTER.${UUID.randomUUID()}")
        try {
            provisional.writeText(generation)
            Files.move(
                provisional.toPath(),
                File(dir, POINTER).toPath(),
                StandardCopyOption.ATOMIC_MOVE,
                StandardCopyOption.REPLACE_EXISTING,
            )
        } finally {
            provisional.delete()
        }
    }

    /**
     * Retire les générations que plus personne ne lit, en gardant la désignée
     * et celle que l'app lit depuis son lancement.
     */
    fun purge(dir: File, inUse: File?) {
        // **La désignée ne se touche jamais**, même incomplète : on la lit
        // dans le pointeur, pas dans la génération validée, qui l'écarterait
        // faute de preuve. Et un pointeur présent mais illisible ne désigne
        // rien de sûr : alors on ne purge **rien** (contrat vérifié avec iOS,
        // 16 décembre 2026). Sans pointeur, rien n'est désigné.
        val pointer = File(dir, POINTER)
        val designated: String? = if (pointer.exists()) {
            designated(dir) ?: return
        } else {
            null
        }
        val keep = setOfNotNull(designated, inUse?.name)
        dir.listFiles().orEmpty()
            .filter { it.isDirectory && it.name.startsWith(PREFIX) && it.name !in keep }
            .forEach { it.deleteRecursively() }
        dir.listFiles().orEmpty()
            .filter { it.isFile && it.name.startsWith("$POINTER.") }
            .forEach { it.delete() }
    }
}

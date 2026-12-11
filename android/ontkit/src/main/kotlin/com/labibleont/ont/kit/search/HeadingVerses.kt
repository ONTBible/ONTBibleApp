package com.labibleont.ont.kit.search

import com.labibleont.ont.kit.corpus.Block
import com.labibleont.ont.kit.corpus.Chapter
import com.labibleont.ont.kit.corpus.plainText

/**
 * Le verset qu'ouvre chaque titre de section d'une unité.
 *
 * L'index donne `0` à un titre : il précède un verset sans en être un. Gloire,
 * le 11 décembre 2026 (iOS #608) : « il n'y a pas le verset » — un titre trouvé
 * doit mener quelque part. On lui donne donc le **premier verset qui le suit**
 * dans son unité.
 *
 * Le titre est retrouvé **par son texte plié** — celui que l'index range dans
 * `SearchRecord.t` —, pas par son rang : un rang se décale dès que la presse
 * saute un titre. La prose sans versets n'en a pas, et n'en reçoit pas.
 */
public object HeadingVerses {

    public fun openedBy(chapter: Chapter): Map<String, Int> {
        val opened = mutableMapOf<String, Int>()
        val waiting = mutableListOf<String>()
        for (block in chapter.blocks) {
            when (block) {
                is Block.Heading -> waiting += SearchEngine.fold(block.nodes.plainText())
                is Block.Verses -> block.verses.firstOrNull()?.n?.let { first ->
                    for (heading in waiting) opened.putIfAbsent(heading, first)
                    waiting.clear()
                }
                else -> Unit
            }
        }
        return opened
    }
}

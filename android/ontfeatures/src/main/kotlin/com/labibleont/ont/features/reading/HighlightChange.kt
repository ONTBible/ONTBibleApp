package com.labibleont.ont.features.reading

import com.labibleont.ont.kit.reader.Highlight

/** Ce qu'un geste a changé aux surlignages d'une unité : de quoi le nommer, et le défaire (#1102). */
public class HighlightChange private constructor(
    internal val chapterId: String,
    internal val before: Map<Int, Highlight>,
    internal val after: Map<Int, Highlight>,
) {
    internal val verses: Set<Int> get() = before.keys + after.keys

    public val isRemoval: Boolean get() = after.size < before.size

    internal companion object {
        /** `null` quand rien n'a changé : on ne confirme pas un geste sans effet. */
        fun between(chapterId: String, before: Map<Int, Highlight>, after: Map<Int, Highlight>): HighlightChange? =
            if (before == after) null else HighlightChange(chapterId, before, after)
    }
}

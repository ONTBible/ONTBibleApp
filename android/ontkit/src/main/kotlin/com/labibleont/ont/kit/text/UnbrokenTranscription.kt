package com.labibleont.ont.kit.text

import java.text.BreakIterator

/**
 * Une transcription « （…） » ne se coupe pas en fin de ligne (pendant d'iOS
 * #1018).
 *
 * En japonais et en chinois, le vault écrit la transcription du pays après
 * chaque nom et chaque mot d'or : « Alexandros（アレ゚ㇰサンㇳ゙ロㇲ′） ». Ces
 * écritures autorisent une coupure entre deux caractères quelconques, et un
 * titre long se coupait au milieu de la transcription. Relevé sur iOS le
 * 24 décembre 2026.
 *
 * U+2060 WORD JOINER (classe `WJ` d'UAX #14) entre chaque caractère de la
 * parenthèse, parenthèses comprises : la ligne se coupe avant « （ » ou après
 * « ） », jamais dedans.
 *
 * **À l'affichage seulement.** La recherche, le tri et les données gardent le
 * titre tel qu'écrit : un caractère invisible dans l'index empêcherait de
 * retrouver un nom par sa transcription.
 *
 * Le parcours se fait par **graphème**, pas par `Char` : un kana et sa marque
 * combinante (レ゚, ㇳ゙) restent un seul caractère, et rien ne s'insère entre eux.
 *
 * ## Trois bornes, les mêmes qu'iOS #1018
 *
 * - **Au-delà de [MAX_TRANSCRIPTION_LENGTH] graphèmes** entre « （ » et « ） »,
 *   rien n'est soudé : c'est de la prose, pas une transcription. La plus
 *   longue du vault en compte 23, sur 11 268.
 * - **Pas de joint juste après un séparateur de mots** (・ ＝ ゠ en japonais,
 *   · et - en chinois) : un nom
 *   composé se coupe entre ses mots, plutôt que d'être coupé de force au
 *   milieu d'un mot quand il dépasse la ligne.
 * - **Une parenthèse non fermée** laisse la suite du texte telle quelle.
 */
public object UnbrokenTranscription {
    public const val WORD_JOINER: Char = '\u2060'
    public const val MAX_TRANSCRIPTION_LENGTH: Int = 24
    private const val OPENING = "（"
    private const val CLOSING = "）"
    private val WORD_SEPARATORS = setOf("\u30FB", "\uFF1D", "\u30A0", "\u00B7", "\u002D")

    public fun display(text: String): String {
        if (!text.contains(OPENING)) return text
        val graphemes = graphemesOf(text)
        val result = StringBuilder(text.length * 2)
        var i = 0
        while (i < graphemes.size) {
            val grapheme = graphemes[i]
            if (grapheme != OPENING) {
                result.append(grapheme)
                i++
                continue
            }
            val closing = (i + 1 until graphemes.size).firstOrNull { graphemes[it] == CLOSING }
            if (closing == null) {
                graphemes.subList(i, graphemes.size).forEach(result::append)
                break
            }
            val transcription = graphemes.subList(i, closing + 1)
            if (closing - i - 1 > MAX_TRANSCRIPTION_LENGTH) {
                transcription.forEach(result::append)
            } else {
                result.append(OPENING)
                for (k in 1 until transcription.size) {
                    if (transcription[k - 1] !in WORD_SEPARATORS) result.append(WORD_JOINER)
                    result.append(transcription[k])
                }
            }
            i = closing + 1
        }
        return result.toString()
    }

    private fun graphemesOf(text: String): List<String> {
        val iterator = BreakIterator.getCharacterInstance().apply { setText(text) }
        val graphemes = mutableListOf<String>()
        var start = iterator.first()
        var end = iterator.next()
        while (end != BreakIterator.DONE) {
            graphemes += text.substring(start, end)
            start = end
            end = iterator.next()
        }
        return graphemes
    }
}

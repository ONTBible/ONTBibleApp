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
 */
public object UnbrokenTranscription {
    public const val WORD_JOINER: Char = '\u2060'
    private const val OPENING = "（"
    private const val CLOSING = "）"

    public fun display(text: String): String {
        if (!text.contains(OPENING)) return text
        val graphemes = BreakIterator.getCharacterInstance().apply { setText(text) }
        val result = StringBuilder(text.length * 2)
        var insideTranscription = false
        var start = graphemes.first()
        var end = graphemes.next()
        while (end != BreakIterator.DONE) {
            val grapheme = text.substring(start, end)
            if (insideTranscription) result.append(WORD_JOINER)
            result.append(grapheme)
            when (grapheme) {
                OPENING -> insideTranscription = true
                CLOSING -> insideTranscription = false
            }
            start = end
            end = graphemes.next()
        }
        return result.toString()
    }
}

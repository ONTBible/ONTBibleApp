/// Une transcription « （…） » ne se coupe pas en fin de ligne.
///
/// ## Le défaut
///
/// En japonais et en chinois, le vault écrit la transcription du pays après
/// chaque nom et chaque mot d'or : « Alexandros（アレ゚ㇰサンㇳ゙ロㇲ′） ». Ces
/// écritures autorisent une coupure entre deux caractères quelconques, et un
/// titre long se coupait donc au milieu de la transcription :
/// « （アレ゚ㇰサンㇳ゙ロ » en fin de ligne, « ㇲ′） » à la suivante. Le mot ne
/// se lit plus d'un seul souffle. Relevé sur simulateur le 24 décembre 2026.
///
/// ## Le geste
///
/// U+2060 WORD JOINER entre chaque caractère de la parenthèse, parenthèses
/// comprises. C'est la classe `WJ` d'UAX #14 : elle interdit la coupure de
/// part et d'autre, sans largeur ni glyphe. La ligne se coupe alors avant
/// « （ » ou après « ） », jamais dedans.
///
/// **À l'affichage seulement.** La recherche, le tri et les données gardent
/// le titre tel qu'écrit : un caractère invisible dans l'index empêcherait de
/// retrouver un nom par sa transcription.
///
/// Le parcours se fait par `Character`, donc par graphème : un kana et sa
/// marque combinante (レ゚, ㇳ゙) restent un seul caractère, et rien ne
/// s'insère entre eux.
public enum UnbrokenTranscription {
    static let wordJoiner: Character = "\u{2060}"
    static let opening: Character = "（"
    static let closing: Character = "）"

    public static func display(_ text: String) -> String {
        guard text.contains(opening) else { return text }
        var result = ""
        result.reserveCapacity(text.utf8.count * 2)
        var insideTranscription = false
        for character in text {
            if insideTranscription {
                result.append(wordJoiner)
            }
            result.append(character)
            if character == opening {
                insideTranscription = true
            } else if character == closing {
                insideTranscription = false
            }
        }
        return result
    }
}

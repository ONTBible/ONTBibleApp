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
///
/// ## Deux bornes
///
/// - **Après un séparateur de mots** — ・ ＝ ゠ en japonais, · et - en
///   chinois, relevés dans le vault —, la coupure reste permise :
///   un nom composé se coupe entre ses mots, comme à une espace. Sans quoi
///   « ヨーナーサ゚ーン・ベン′・ʿウッズィーエーㇽ゚ », à la taille d'un titre,
///   dépasserait la ligne et serait coupé de force, n'importe où.
/// - **Au-delà de `longestTranscription` caractères**, la parenthèse n'est
///   pas une transcription mais de la prose, et elle reste coupable. La plus
///   longue transcription du vault en compte 23 au 24 décembre 2026 ; le site
///   porte des parenthèses de prose japonaise jusqu'à 166.
public enum UnbrokenTranscription {
    static let wordJoiner: Character = "\u{2060}"
    static let opening: Character = "（"
    static let closing: Character = "）"
    static let wordSeparators: Set<Character> = ["・", "＝", "゠", "·", "-"]
    static let longestTranscription = 24

    public static func display(_ text: String) -> String {
        guard text.contains(opening) else { return text }
        var result = ""
        result.reserveCapacity(text.utf8.count * 2)
        var rest = Substring(text)
        while let start = rest.firstIndex(of: opening),
            let end = rest[start...].firstIndex(of: closing)
        {
            result += rest[..<start]
            let parenthesis = rest[start...end]
            result += parenthesis.count - 2 > longestTranscription
                ? String(parenthesis) : joined(parenthesis)
            rest = rest[rest.index(after: end)...]
        }
        result += rest
        return result
    }

    private static func joined(_ parenthesis: Substring) -> String {
        var result = ""
        var previous: Character?
        for character in parenthesis {
            if let previous, !wordSeparators.contains(previous) {
                result.append(wordJoiner)
            }
            result.append(character)
            previous = character
        }
        return result
    }
}

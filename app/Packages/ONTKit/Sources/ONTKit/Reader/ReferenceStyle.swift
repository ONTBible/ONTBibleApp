/// **Comment une ref s'écrit à l'écran** — « 1 : 6 ».
///
/// Gloire, le 11 décembre 2026 : « A : B plutôt que A:B, ou un demi-espace ».
/// C'est la règle de la typographie française devant un deux-points : une
/// **espace fine insécable** (U+202F), plus étroite qu'une espace, et qui
/// interdit de couper la ref en fin de ligne. Mise des deux côtés, par
/// symétrie.
///
/// À l'écran seulement : le texte copié ou partagé garde « 1:6 », la forme
/// que reconnaissent les autres apps et les moteurs de recherche.
public enum ReferenceStyle {
    /// Entre le chapitre et le verset.
    public static let chapterVerseSeparator = "\u{202F}:\u{202F}"

    /// « 1 : 6 » — une unité et un verset.
    public static func chapterVerse(_ unit: String, _ verse: String) -> String {
        unit + chapterVerseSeparator + verse
    }

    /// L'adresse à l'intérieur d'un livre déjà nommé — « 4 : 25 », « 4 », ou
    /// l'introduction, dont l'identifiant (« 0-intro ») ne se montre pas.
    public static func withinBook(
        _ bookId: String, chapterId: String, verse: Int?, introduction: String
    ) -> String {
        let prefix = bookId + "-"
        let unit = chapterId.hasPrefix(prefix) ? String(chapterId.dropFirst(prefix.count)) : chapterId
        let name = unit == "0-intro" ? introduction : unit
        guard let verse else { return name }
        return chapterVerse(name, "\(verse)")
    }
}

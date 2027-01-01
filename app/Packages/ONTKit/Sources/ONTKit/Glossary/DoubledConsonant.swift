/// Essai du 1er janvier 2027 : le *Y* redoublé qui ouvre le nom de YHWH, dans
/// un nom qui le porte, se dessine avec une barre — *ʾÉliȲāhū*. Les autres
/// consonnes redoublées gardent leurs deux lettres.
///
/// Gloire veut le lire avant de décider. Seul l'affichage change : le corpus,
/// les lemmes et la recherche gardent leurs deux lettres.
public enum DoubledConsonant {
    public static func displayed(_ text: String) -> String {
        text.replacing("YY", with: "\u{0232}")
    }
}

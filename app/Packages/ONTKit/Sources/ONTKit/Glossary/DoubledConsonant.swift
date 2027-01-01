/// Essai du 1er janvier 2027 : un *y* redoublé se dessine avec une barre.
///
/// Gloire veut le voir avant de décider. Seul l'affichage change : le corpus,
/// les lemmes et la recherche gardent leurs deux lettres.
public enum DoubledConsonant {
    public static func displayed(_ text: String) -> String {
        text.replacing("YY", with: "\u{0232}").replacing("yy", with: "\u{0233}")
    }
}

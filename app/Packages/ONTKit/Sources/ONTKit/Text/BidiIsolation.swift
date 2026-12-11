/// Isole un texte de la direction du paragraphe qui le reçoit.
///
/// ## Le défaut qu'il empêche
///
/// L'algorithme bidirectionnel d'Unicode donne à un paragraphe la direction de
/// son **premier caractère fort**. Dans l'interface hébraïque, « %@ טרם תורגם »
/// commence par un nom de livre latin — « Bereshit » — et la phrase hébraïque
/// entière se rangeait alors de gauche à droite. Au milieu d'une phrase, un
/// segment latin ou un nombre suivi d'un mot prend la direction de ce qui
/// l'entoure : Android a vu « 0 dans le texte · 0 dans les gloses » devenir
/// « dans le texte · 0 dans les gloses 0 ».
///
/// FSI (U+2068) et PDI (U+2069) font du segment un **isolat** : il est sauté
/// quand on cherche la direction du paragraphe, et il garde la sienne, entier
/// et dans son ordre. En gauche → droite, il ne change rien à l'écran.
///
/// ## Toujours, et au site de l'interpolation
///
/// Posé à chaque valeur interpolée qui n'est pas de la langue de l'interface —
/// un titre de livre, une référence, un `@nom`, une date —, **dans toutes les
/// langues** : un isolat conditionnel est une branche qui finira par manquer.
/// Et dans le code, pas dans le catalogue, où il serait oublié à la prochaine
/// clé.
///
/// **Pas sur un compte qui décide d'un pluriel.** L'isoler en ferait une
/// `String` : la clé passerait de `%lld` à `%@`, et le catalogue ne saurait plus
/// choisir entre « 1 unité » et « 2 unités ». Un nombre entre deux mots de la
/// langue de l'interface garde sa place sans aide.
public func bidiIsolated(_ text: String) -> String {
    "\u{2068}\(text)\u{2069}"
}

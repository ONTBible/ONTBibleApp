/// **Ce que l'app a ouvert** : les données du lecteur, ou un espace jetable
/// pour montrer l'app (#1353). Jamais mémorisé : chaque lancement rouvre
/// `.mine`.
public enum ReaderSpace: String, CaseIterable, Hashable, Sendable {
    case mine
    /// Un lecteur inventé, pour filmer et pour les captures.
    case demo
    /// Ce que voit une première installation.
    case empty
}

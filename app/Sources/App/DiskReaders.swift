import ONTData

/// Les lecteurs du corpus qui gardent en mémoire ce qu'ils ont lu du disque.
///
/// ## Une seule liste, parce qu'il y avait trois copies
///
/// Après une mise à jour du corpus, chacun doit oublier son cache, sans quoi
/// le fichier neuf attend le lancement suivant. Ce geste se fait à trois
/// endroits — la mise à jour au lancement, le réveil d'arrière-plan
/// (`CorpusRefresh`) et le rechargement de l'atelier —, et chacun recopiait
/// la liste des dépôts.
///
/// La prononciation n'était dans aucune des trois : construite en ligne et
/// passée à `LexiconModel`, personne n'en tenait la référence. Après une mise
/// à jour, la feuille restait celle d'avant jusqu'au lancement suivant.
/// Relevé par Android le 24 décembre 2026.
///
/// Un dépôt qui manque ici manque désormais partout, et l'épreuve
/// `DiskReadersTests` le voit.
struct DiskReaders: Sendable {
    let corpus: DiskCorpusRepository
    let glossary: DiskGlossaryRepository
    let shemot: ChainedShemotRepository
    let search: DiskSearchIndex
    let chuqqot: DiskChuqqotRepository
    let sources: DiskSourcesRepository
    let pronunciation: DiskPrononciationRepository

    func forgetAll() {
        corpus.oublier()
        glossary.oublier()
        shemot.oublier()
        search.oublier()
        chuqqot.oublier()
        sources.oublier()
        pronunciation.oublier()
    }
}

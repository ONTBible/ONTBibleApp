import Foundation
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
    let daily: DiskDailyVerseRepository
    /// Le lexique grec (#1063) : index et parts sous `lexiques/`.
    let sourceLexicon: DiskSourceLexiconRepository

    func forgetAll() {
        corpus.oublier()
        glossary.oublier()
        shemot.oublier()
        search.oublier()
        chuqqot.oublier()
        sources.oublier()
        pronunciation.oublier()
        daily.forget()
        sourceLexicon.oublier()
    }

    /// Fait lire un autre dossier à chacun : l'aperçu du mode développeur du
    /// Mac, qui reconstruit le corpus depuis le vault.
    ///
    /// Jusqu'au 24 décembre 2026, seuls le corpus, le lexique et les sources
    /// suivaient : l'aperçu montrait les fiches des noms, la recherche, les
    /// chuqqot et la prononciation du corpus publié, sous un texte reconstruit.
    ///
    /// - Parameter sources: le dossier des langues sources, qui n'est pas
    ///   toujours celui du corpus — voir `Composition.sourcesFolder`.
    func watchAll(_ corpusFolder: URL, sources sourcesFolder: URL) {
        corpus.regarder(corpusFolder)
        glossary.regarder(corpusFolder)
        shemot.regarder(corpusFolder)
        search.regarder(corpusFolder)
        chuqqot.regarder(corpusFolder)
        pronunciation.regarder(corpusFolder)
        daily.watch(corpusFolder)
        sourceLexicon.regarder(corpusFolder)
        sources.regarder(sourcesFolder)
    }
}

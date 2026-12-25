package com.labibleont.ont.data.remote

import android.content.Context
import com.labibleont.ont.data.bundle.SourceLexiconShelf
import com.labibleont.ont.kit.corpus.Block
import com.labibleont.ont.kit.glossary.SourceLexiconEntry
import com.labibleont.ont.kit.ports.SourceLexiconRepository
import java.io.File

/**
 * Le lexique d'une langue source, **disque ou bundle, jamais les deux** (#1063).
 *
 * Les Shemot recouvrent le bundle fichier par fichier. Ici ce serait faux :
 * une fiche ajoutée peut renommer une part, et un index neuf du disque pointerait
 * alors vers une part que ni le disque ni le bundle ne portent sous ce nom. Le
 * disque n'est donc lu que s'il porte toute une génération — l'index et chaque
 * part qu'il nomme ; sinon, l'index et les parts du bundle, ensemble.
 */
public class DiskSourceLexiconRepository internal constructor(
    private val disk: () -> SourceLexiconShelf,
    private val bundle: () -> SourceLexiconShelf,
) : SourceLexiconRepository {

    public constructor(
        context: Context,
        language: String,
        dossier: File = CorpusUpdater.dossierParDefaut(context),
    ) : this(
        disk = {
            SourceLexiconShelf(
                language = language,
                lire = { path -> runCatching { File(dossier, path).takeIf { it.exists() }?.readText() }.getOrNull() },
                existe = { path -> File(dossier, path).exists() },
            )
        },
        bundle = {
            SourceLexiconShelf(
                language = language,
                lire = { path ->
                    runCatching { context.assets.open("data/$path").bufferedReader().use { it.readText() } }.getOrNull()
                },
                existe = { path -> runCatching { context.assets.open("data/$path").close() }.isSuccess },
            )
        },
    )

    // L'étagère retenue, avec ses caches ; l'oubli la fait choisir de nouveau.
    @Volatile
    private var chosen: SourceLexiconShelf? = null

    private fun shelf(): SourceLexiconShelf =
        chosen ?: synchronized(this) {
            chosen ?: disk().takeIf { it.isComplete() }.let { it ?: bundle() }.also { chosen = it }
        }

    override fun all(): List<SourceLexiconEntry> = shelf().entries().orEmpty()

    override fun definition(key: String): List<Block>? = shelf().definition(key)

    /** Après une synchronisation : le disque porte peut-être une génération neuve. */
    public fun oublier() {
        chosen = null
    }
}

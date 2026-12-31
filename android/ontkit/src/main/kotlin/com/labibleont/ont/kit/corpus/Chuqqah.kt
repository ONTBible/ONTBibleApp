package com.labibleont.ont.kit.corpus

/**
 * Une **ḥuqqah** — חֻקָּה, ce qui est *gravé* et qui demeure : un énoncé
 * permanent de l'ontologie hébraïque.
 *
 * Une fiche de lexique explique **un mot** ; une ḥuqqah énonce **une règle du
 * réel**. Le texte vient tel quel de `chuqqot/<nom>.md` dans le vault, en blocs,
 * comme le corpus : ses intraduisibles et ses Shemot se touchent sans code de
 * plus (iOS `Chuqqah`).
 *
 * Seules les ḥuqqot **publiées** arrivent jusqu'ici : la garde vit dans le
 * pipeline. Un énoncé permanent « en attente de validation » se contredirait
 * lui-même (décision de l'auteur, 9 septembre 2026).
 */
public data class Chuqqah(
    /** Le nom du fichier, slugifié. C'est aussi la cible d'un renvoi `((…))`. */
    val id: String,
    /** Une phrase entière, pas une étiquette. */
    val title: String,
    /** L'ordre de lecture — il ordonne, il ne nomme pas : jamais affiché. */
    val rank: Int,
    val blocks: List<Block>,
)

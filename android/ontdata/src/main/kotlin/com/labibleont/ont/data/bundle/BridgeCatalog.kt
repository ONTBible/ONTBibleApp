package com.labibleont.ont.data.bundle

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/**
 * La table des noms reçus, lue dans `Ponts.xcstrings` — le catalogue d'iOS,
 * embarqué tel quel dans les assets.
 *
 * Un `.xcstrings` est du JSON : le relire ici évite une seconde table qu'il
 * faudrait tenir à jour à la main, et qui divergerait la première fois qu'un
 * livre entre dans le vault. `check-translations.py` garde déjà celle-ci.
 *
 * Seules les valeurs `translated` sont retenues : une traduction à revoir
 * afficherait un nom dont personne n'a répondu.
 */
public object BridgeCatalog {

    private val json = Json { ignoreUnknownKeys = true }

    public fun parse(text: String): Map<String, Map<String, String>> {
        val strings = json.parseToJsonElement(text).jsonObject["strings"] as? JsonObject ?: return emptyMap()
        return strings.mapValues { (_, entry) ->
            val localizations = entry.jsonObject["localizations"] as? JsonObject ?: return@mapValues emptyMap()
            localizations.mapNotNull { (language, value) ->
                val unit = value.jsonObject["stringUnit"] as? JsonObject ?: return@mapNotNull null
                if (unit["state"]?.jsonPrimitive?.content != "translated") return@mapNotNull null
                val name = unit["value"]?.jsonPrimitive?.content?.takeUnless { it.isBlank() } ?: return@mapNotNull null
                language to name
            }.toMap()
        }
    }

    /** Le chemin dans les assets — voir `copierLesDonnees` dans `app/build.gradle.kts`. */
    public const val ASSET_PATH: String = "data/Ponts.xcstrings"

    /** Les gloses traduites, `Gloses.xcstrings` d'iOS (#710) : même forme, même lecture. */
    public const val GLOSSES_ASSET_PATH: String = "data/Gloses.xcstrings"
}

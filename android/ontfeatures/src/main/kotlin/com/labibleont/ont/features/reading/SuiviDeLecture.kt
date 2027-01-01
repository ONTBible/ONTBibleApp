package com.labibleont.ont.features.reading

import androidx.compose.runtime.Stable

/**
 * Ce que la liseuse sait de l'endroit où le lecteur en est.
 *
 * ## Ce qu'il répare
 *
 * La position de reprise n'était écrite qu'au **toucher** d'un verset — donc en
 * le sélectionnant. Qui lit en faisant défiler, sans jamais rien désigner, ne
 * déplaçait jamais sa reprise : « Reprendre » pointait le dernier verset touché,
 * parfois d'une tout autre séance. C'était l'usage principal, pas un cas limite.
 *
 * ## Pourquoi au verset et non au bloc
 *
 * Un premier correctif retenait le premier verset du **bloc** en tête d'écran,
 * parce que le bloc est l'élément de liste. En prose continue, un bloc est une
 * section entière dans un seul `Text` : la reprise ramenait alors au début de la
 * section au lieu de l'endroit qu'on lisait. iOS a connu exactement ce défaut et
 * l'a réparé — tant que les blocs valaient un verset, il ne se voyait pas, et
 * c'est la fusion en prose qui l'a révélé.
 *
 * ## Là où Android peut faire mieux qu'iOS, et le fait
 *
 * iOS estime la part de hauteur de chaque verset **au prorata des signes
 * affichés**, faute de pouvoir demander sa mise en page au moteur de texte : une
 * approximation qui vaut à un verset près, et qui se trompe entre un verset
 * serré et un verset aéré.
 *
 * Compose rend cette mise en page dans `TextLayoutResult`. On lit donc les
 * bornes **réelles** de chaque verset au lieu de les estimer. Le résultat est le
 * même à l'usage, il est simplement exact.
 *
 * ## La garde d'ouverture
 *
 * Reprise d'iOS telle quelle : tant que le lecteur n'a rien fait défiler,
 * [aRetenir] rend `null`. Ouvrir une unité, la lire sans bouger et la quitter ne
 * déplace donc pas la position — elle reste là où la restauration l'avait posée,
 * ce qui est exactement ce qu'on veut.
 */
@Stable
public class SuiviDeLecture {

    /**
     * Les bornes verticales de chaque verset, en coordonnées de la racine.
     *
     * ## Une carte ordinaire, et il faut que ça le reste
     *
     * Ni `mutableStateMapOf`, ni aucun état observable : rien ici ne doit
     * déclencher de recomposition. [situer] est appelée à chaque mise en page
     * de chaque bloc visible, c'est-à-dire très souvent pendant un défilement.
     *
     * Rendre cette carte observable coûterait une recomposition par entrée et
     * par sortie de verset — le prix se paierait par image, sur le geste le
     * plus courant de l'app. Le défilement vient tout juste d'être ramené à
     * 10 ms par image ; ce serait le premier endroit où il repartirait.
     *
     * iOS a exactement la même fragilité, pour la même raison : son
     * `SuiviDeLecture` est une classe ordinaire et non `@Observable`, et son
     * calcul de parts — 0,27 ms pour trente versets — ne tourne aujourd'hui
     * qu'à l'évaluation du corps. Le rendre observable les facturerait par
     * image des deux côtés.
     */
    private val bornes = sortedMapOf<Int, ClosedFloatingPointRange<Float>>()

    private var aDefile = false

    /** Le lecteur a touché au défilement — la position peut désormais bouger. */
    public fun defile() {
        aDefile = true
    }

    /** Où se trouve ce verset à l'écran. Appelé à chaque mise en page. */
    public fun situer(verset: Int, haut: Float, bas: Float) {
        if (bas > haut) bornes[verset] = haut..bas
    }

    /**
     * Ce verset n'est plus composé — on ne sait plus où il est.
     *
     * Sans cet oubli, ses bornes se figent à leur dernière valeur connue, qui
     * est **dans** la fenêtre puisque c'est là qu'il était quand on l'a mesuré
     * pour la dernière fois. Il resterait donc « visible » pour toujours, et
     * comme on retient le plus petit numéro, le verset 1 gagnerait à chaque
     * fois — quel que soit l'endroit où le lecteur est descendu.
     *
     * iOS n'a pas ce problème : sa sonde signale l'entrée **et la sortie** du
     * champ. Ici, la sortie du champ n'est pas un événement — c'est l'absence
     * d'événements. Il faut donc la prendre là où elle se manifeste : quand le
     * composable est mis au rebut.
     */
    /** Les bornes d'un verset à l'écran, en coordonnées de la racine — pour le focus d'arrivée. */
    public fun borne(verset: Int): ClosedFloatingPointRange<Float>? = bornes[verset]

    public fun oublier(versets: Iterable<Int>) {
        versets.forEach(bornes::remove)
    }

    /** À l'ouverture d'une autre unité. */
    public fun recommence() {
        bornes.clear()
        aDefile = false
    }

    /** La place à retenir : le verset, et où la ligne de lecture y tombe. */
    public data class Place(val verse: Int, val depth: Double?)

    /**
     * La place à retenir — `nil` tant que le lecteur n'a rien fait défiler.
     *
     * **Le verset que traverse la ligne de lecture**, au milieu de l'écran, et
     * non celui du haut (Gloire, 1/01/27, iOS #1277) : c'est là qu'on lit. À
     * défaut, le plus proche. Une seule ligne à l'écran suffit à concourir : un
     * verset plus haut que l'écran n'était sinon jamais retenu.
     *
     * [atTop] : la page n'a pas quitté son début, et sa place est [firstPlace],
     * pour que la carte montre le titre.
     */
    public fun aRetenir(fenetreHaut: Float, fenetreBas: Float, line: Float, atTop: Boolean, firstPlace: Int): Place? {
        if (!aDefile) return null
        if (atTop) return Place(firstPlace, null)
        val nearest = bornes.entries
            .filter { (_, borne) -> borne.endInclusive > fenetreHaut && borne.start < fenetreBas }
            .minByOrNull { (_, borne) -> maxOf(borne.start - line, line - borne.endInclusive, 0f) }
            ?: return null
        val borne = nearest.value
        val depth = (line - borne.start) / (borne.endInclusive - borne.start)
        return Place(nearest.key, depth.coerceIn(0f, 1f).toDouble())
    }
}

/** La ligne de lecture, en part de la hauteur entre la barre du haut et le bas de l'écran (iOS `middleShare`). */
internal const val READING_LINE_SHARE = 0.45f

/**
 * De combien défiler pour rendre une place : [depth] du verset sur la ligne de
 * lecture. Sans lui — une place venue d'un autre appareil —, le verset se
 * centre sur elle, ou montre son début s'il ne tient pas.
 */
internal fun scrollToRestore(top: Float, height: Float, windowTop: Float, line: Float, depth: Double?): Float =
    if (depth != null) top + (depth * height).toFloat() - line
    else top - maxOf(windowTop, line - height / 2)

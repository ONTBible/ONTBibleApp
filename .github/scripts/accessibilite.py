#!/usr/bin/env python3
"""Déclarer l'étiquette d'accessibilité, sans deviner les noms des champs.

## Ce qu'Apple montre, et ce qu'il exige

Depuis le 5 octobre 2026, une fiche porte une **Accessibility Nutrition
Label** : neuf cases qui disent si l'on peut se servir de l'app avec VoiceOver,
en gros texte, à fort contraste, et le reste.

Sa barre n'est pas « l'app en a un peu » :

  « users must be able to complete ALL of the app's primary tasks with that
  feature » — Apple

Déclarer une case qu'on ne tient pas trompe exactement les gens qui en
dépendent, et se vérifie en revue. On ne déclare donc que ce qui a été mesuré.

## Les trois que l'ONT tient, et pourquoi

    Dark Interface        aucune couleur en dur, rien ne force le clair
    Larger Text           @ScaledMetric(relativeTo: .body) dans tout le DS
    Sufficient Contrast   10,42:1 et 7,97:1 — AAA, où WCAG exige 4,5

Les six autres sont laissées à `false` jusqu'à ce qu'elles soient tenues.
`AUDIT.md`, à côté, porte la mesure de chacune.

## Pourquoi ce script lit avant d'écrire

**Les noms des neuf attributs ne sont documentés nulle part** : ni la référence
d'Apple ni la spec OpenAPI ne les nomment, et les implémentations tierces
parlent de « tous les `supports*` » sans les lister.

Un nom deviné est pire qu'un nom absent : la requête passe, l'attribut inconnu
est ignoré en silence, et l'on croit avoir déclaré.

  On ne devine pas un nom de champ. On lit ce que le serveur rend, et l'on
  n'écrit que ce qu'on a lu.

Le script demande donc la déclaration existante, lit les noms qu'Apple lui
rend, et n'écrit que ceux qu'il reconnaît. Ce qu'il ne reconnaît pas, il le
nomme à l'écran plutôt que de l'inventer.

## Et il ne crée pas la première déclaration

Il faut une déclaration par famille d'appareils, et leurs valeurs ne sont pas
documentées non plus. La première se fait en un clic dans App Store Connect —
`App Accessibility`, puis le questionnaire. Le script tient ensuite ce qui
existe.

  Un geste manuel qu'on fait une fois vaut mieux qu'un geste automatique qui
  se trompe à chaque fois.
"""

import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from asc import Client, application  # noqa: E402

# Ce qu'on déclare, dit en mots. La correspondance avec les vrais noms se fait
# plus bas, sur ce qu'Apple rend — pas sur ce qu'on suppose.
TENUES = {
    "darkinterface": "Dark Interface — aucune couleur en dur, rien ne force le clair",
    "largertext": "Larger Text — @ScaledMetric(relativeTo: .body) dans tout le DS",
    "sufficientcontrast": "Sufficient Contrast — 10,42:1 et 7,97:1, niveau AAA",
}


def normaliser(nom: str) -> str:
    """`supportsSufficientContrast` → `sufficientcontrast`.

    On compare des formes réduites, parce qu'on ignore la casse exacte
    qu'Apple emploie et qu'on refuse de la deviner.
    """
    sans = nom[len("supports"):] if nom.lower().startswith("supports") else nom
    return "".join(c for c in sans.lower() if c.isalnum())


def main() -> int:
    try:
        c = Client()
        app = application(c)
        decls = c.get(f"apps/{app}/accessibilityDeclarations")["data"]
    except Exception as e:  # noqa: BLE001 — on rapporte, on ne traite pas
        print(f"::warning::Étiquette d'accessibilité non posée : {str(e)[:180]}")
        print("  Elle se remplit à la main : App Store Connect → App "
              "Accessibility.")
        return 0

    if not decls:
        print("Aucune déclaration n'existe encore.")
        print("  La première se crée en un clic : App Store Connect → "
              "App Accessibility → le questionnaire.")
        print("  Ce script tiendra ensuite ce qui existe.")
        return 0

    for d in decls:
        attributs = d.get("attributes", {})
        famille = attributs.get("deviceFamily", "?")
        etat = attributs.get("state", "?")
        print(f"\n  déclaration {famille} ({etat})")

        # **Les noms viennent du serveur, jamais d'ici.**
        drapeaux = {k: v for k, v in attributs.items() if isinstance(v, bool)}

        # **On imprime ce qu'Apple rend, toujours — même quand rien ne bouge.**
        #
        # Ces neuf noms ne sont documentés nulle part : ni dans la référence
        # d'Apple, ni dans la spec OpenAPI 4.6.1. Cette réponse-ci est la seule
        # source au monde qui les porte. Or ils ne se lisaient que lorsqu'un
        # PATCH partait — une déclaration **déjà conforme** les emportait donc
        # avec elle, et le jour où tout est juste est précisément le jour où
        # l'on n'apprend plus rien.
        #
        #   Un diagnostic qui ne parle qu'en cas d'écart se tait quand il a
        #   raison, et c'est là qu'il aurait le plus à dire.
        print(f"    {len(drapeaux)} drapeaux : {', '.join(sorted(drapeaux))}")
        autres = {k: v for k, v in attributs.items()
                  if not isinstance(v, bool)
                  and k not in ("deviceFamily", "state")}
        if autres:
            rendu = ", ".join(f"{k}={v!r}" for k, v in sorted(autres.items()))
            print(f"    hors drapeaux : {rendu}")

        if not drapeaux:
            print("    aucun attribut booléen rendu — rien à poser")
            continue

        voulu = {}
        reconnues = set()
        for nom in drapeaux:
            cle = normaliser(nom)
            if cle in TENUES:
                voulu[nom] = True
                reconnues.add(cle)
            else:
                voulu[nom] = False

        for cle in TENUES:
            if cle not in reconnues:
                print(f"    ⚠ « {cle} » n'a pas d'équivalent parmi "
                      f"{len(drapeaux)} attributs rendus — non posé")

        if voulu == drapeaux:
            print("    déjà conforme")
            continue

        try:
            c.patch(
                f"accessibilityDeclarations/{d['id']}",
                {
                    "data": {
                        "type": "accessibilityDeclarations",
                        "id": d["id"],
                        "attributes": {**voulu, "publish": True},
                    }
                },
            )
        except Exception as e:  # noqa: BLE001
            print(f"    ::warning:: refus d'Apple : {str(e)[:150]}")
            continue

        for nom, val in sorted(voulu.items()):
            if val:
                print(f"    ✓ {nom}")
        print(f"    {sum(voulu.values())} déclarée(s) sur {len(voulu)}, publiée")

    return 0


if __name__ == "__main__":
    sys.exit(main())
